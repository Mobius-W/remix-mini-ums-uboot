#!/bin/bash
# Write the verified UMS TOC0 to eMMC sector16 from Android 5.1 root.
# Destructive: this replaces the bootloader at LBA 16. Run only on Remix mini.
set -euo pipefail

BOOT="${1:-${BOOT:-release/uboot-ums-toc0.bin}}"
EMMC_DEV="${EMMC_DEV:-/dev/block/mmcblk0}"
EXPECT_SHA256="${EXPECT_SHA256:-794ffc4c35f66c1fe342885bae2d2358296c911c579421d186589fbe83a92ea6}"
EXPECT_BYTES=904509
BACKUP="${BACKUP:-remix-emmc-lba0-$(date -u +%Y%m%dT%H%M%SZ).bin}"
BACKUP_TMP=""
ACK="${ACK:-}"
REMOTE=/data/local/tmp/remix-ums-toc0.bin

die(){ echo "ERROR: $*" >&2; exit 1; }
for cmd in adb python3 cmp mktemp date tr; do
  command -v "$cmd" >/dev/null || die "required command missing: $cmd"
done
[ -f "$BOOT" ] || die "bootloader not found: $BOOT"
[ "$EMMC_DEV" = /dev/block/mmcblk0 ] || die "refusing unexpected target: $EMMC_DEV"

TMP=$(mktemp -d /tmp/remix-ums.XXXXXX)
ADB=(adb)
[ -z "${ANDROID_SERIAL:-}" ] || ADB+=(-s "$ANDROID_SERIAL")

# adbd on Remix mini 5.1 already runs as root.  Calling `adb shell su -c ...`
# in that state drops into an interactive su prompt and blocks forever
# (observed 2026-12-05: a 30-minute stall with no output).  Smoke-test the
# shell once and use the direct path when it is already uid=0.
SHELL_IS_ROOT=no
root_cmd(){      # $1: command string; stdout kept, stderr discarded by caller
  if [ "$SHELL_IS_ROOT" = yes ]; then
    "${ADB[@]}" shell "$1"
  else
    "${ADB[@]}" shell su -c "$1"
  fi
}
root_exec_out(){ # $1: command string; binary-safe stdout via exec-out
  if [ "$SHELL_IS_ROOT" = yes ]; then
    "${ADB[@]}" exec-out "$1"
  else
    "${ADB[@]}" exec-out su -c "$1"
  fi
}

cleanup(){
  [ -z "$BACKUP_TMP" ] || rm -f -- "$BACKUP_TMP"
  rm -rf "$TMP"
  root_cmd "rm -f '$REMOTE'" >/dev/null 2>&1 || true
}
trap cleanup EXIT

python3 - "$BOOT" "$TMP/ums.padded" "$EXPECT_SHA256" "$EXPECT_BYTES" <<'PY'
import hashlib
import pathlib
import sys

src, dst = map(pathlib.Path, sys.argv[1:3])
expected_sha, expected_bytes = sys.argv[3], int(sys.argv[4])
data = src.read_bytes()
actual_sha = hashlib.sha256(data).hexdigest()
if actual_sha != expected_sha:
    raise SystemExit(f"bootloader SHA256 mismatch: {actual_sha}")
if len(data) != expected_bytes:
    raise SystemExit(f"bootloader size mismatch: {len(data)}")
if data[:8] != b"TOC0.GLH":
    raise SystemExit("bootloader is not TOC0.GLH")
if b"bootcmd=ums 0 mmc 1" not in data:
    raise SystemExit("UMS bootcmd missing")
pad = (-len(data)) % 512
dst.write_bytes(data + b"\0" * pad)
print(f"verified {actual_sha}")
print(f"padded UMS bootloader: {len(data)} -> {dst.stat().st_size} bytes (+{pad})")
PY
PADDED_SIZE=$(python3 -c 'import os,sys; print(os.path.getsize(sys.argv[1]))' "$TMP/ums.padded")
SECTORS=$((PADDED_SIZE / 512))
[ "$SECTORS" -gt 0 ] || die "padded bootloader is empty"

[ "$("${ADB[@]}" get-state 2>/dev/null)" = device ] || die "no adb device; set ANDROID_SERIAL if needed"
ADB_SERIAL=$("${ADB[@]}" get-serialno | tr -d '\r') || die "cannot read adb serial"
[ -n "$ADB_SERIAL" ] || die "adb serial is empty"
# Lock every later command to the device that passed the identity checks.
ADB=(adb -s "$ADB_SERIAL")
_shell_id=$("${ADB[@]}" shell id 2>/dev/null | tr -d '\r' || true)
case "$_shell_id" in *uid=0*) SHELL_IS_ROOT=yes ;; esac
ROOT_ID=$(root_cmd id 2>/dev/null | tr -d '\r') || die "Android root unavailable"
grep -q 'uid=0' <<< "$ROOT_ID" || die "Android root unavailable"

check_device(){
  local model platform hw release sectors bytes device_type
  model=$("${ADB[@]}" shell getprop ro.product.device 2>/dev/null | tr -d '\r')
  platform=$("${ADB[@]}" shell getprop ro.board.platform 2>/dev/null | tr -d '\r')
  # Jide ships ro.board.platform=rabbit (a marketing name), not the SoC.
  # /proc/cpuinfo reports Hardware: sun50iw1p1 on this board.
  hw=$("${ADB[@]}" shell "sed -n 's/^Hardware[[:space:]]*:[[:space:]]*//p' /proc/cpuinfo" 2>/dev/null | tr -d '\r')
  release=$("${ADB[@]}" shell getprop ro.build.version.release 2>/dev/null | tr -d '\r')
  sectors=$(root_cmd "cat /sys/block/mmcblk0/size" 2>/dev/null | tr -d '\r[:space:]')
  [ "$(printf '%s' "$model" | tr '[:upper:]' '[:lower:]')" = rm1g ] \
    || die "not a Remix mini (ro.product.device=$model)"
  case "$platform|$hw" in
    *sun50iw1*) ;;
    *) die "unexpected SoC: ro.board.platform=$platform Hardware=$hw" ;;
  esac
  case "$release" in 5.1|5.1.*) ;; *) die "expected Android 5.1, found $release" ;; esac
  [[ "$sectors" =~ ^[0-9]+$ ]] || die "cannot read eMMC sector count"
  bytes=$((sectors * 512))
  [ "$bytes" -ge 7000000000 ] && [ "$bytes" -le 17000000000 ] \
    || die "unexpected eMMC capacity: $bytes bytes"
  root_cmd "test -b '$EMMC_DEV'" >/dev/null 2>&1 \
    || die "$EMMC_DEV is not a block device on Android"
  device_type=$(root_cmd "cat /sys/block/mmcblk0/device/type" 2>/dev/null | tr -d '\r[:space:]' || true)
  [ -z "$device_type" ] || [ "$device_type" = MMC ] || die "mmcblk0 device type is $device_type, not MMC"
  [ "$("${ADB[@]}" get-serialno | tr -d '\r')" = "$ADB_SERIAL" ] || die "adb device changed"
  echo "device=$model platform=$platform android=$release emmc=$bytes bytes serial=$ADB_SERIAL"
}

echo "=== verify target before any write ==="
check_device

if [ "${NO_BACKUP_ACK:-}" = YES-WRITE-UMS-NO-BACKUP ]; then
  echo "WARNING: sector-area backup skipped by explicit NO_BACKUP_ACK."
else
  [ ! -e "$BACKUP" ] && [ ! -L "$BACKUP" ] || die "backup already exists: $BACKUP"
  case "$BACKUP" in -*) die "backup path must not start with -" ;; esac
  BACKUP_SECTORS=$((16 + SECTORS))
  BACKUP_TMP=$(mktemp "${BACKUP}.tmp.XXXXXX")
  echo "=== back up LBA0..$((BACKUP_SECTORS - 1)) to $BACKUP ==="
  root_exec_out "dd if='$EMMC_DEV' bs=512 count=$BACKUP_SECTORS 2>/dev/null" > "$BACKUP_TMP"
  BACKUP_BYTES=$(python3 -c 'import os,sys; print(os.path.getsize(sys.argv[1]))' "$BACKUP_TMP")
  [ "$BACKUP_BYTES" -eq $((BACKUP_SECTORS * 512)) ] || die "short sector-area backup"
  BACKUP_SHA256=$(python3 - "$BACKUP_TMP" <<'PY'
import hashlib
import sys
h = hashlib.sha256()
with open(sys.argv[1], "rb") as f:
    for chunk in iter(lambda: f.read(1024 * 1024), b""):
        h.update(chunk)
print(h.hexdigest())
PY
)
  root_exec_out "dd if='$EMMC_DEV' bs=512 count=$BACKUP_SECTORS 2>/dev/null" > "$TMP/backup-readback.bin"
  cmp "$BACKUP_TMP" "$TMP/backup-readback.bin" || die "sector-area backup readback mismatch"
  # Publish only a complete, independently verified backup; ln never overwrites.
  ln "$BACKUP_TMP" "$BACKUP"
  rm -f -- "$BACKUP_TMP"
  BACKUP_TMP=""
  echo "backup verified: $BACKUP_BYTES bytes sha256=$BACKUP_SHA256"
fi

echo "=== recheck target after backup ==="
check_device
if [ "$ACK" != WRITE-REMIX-MINI-UMS ]; then
  echo "This will overwrite $EMMC_DEV starting at LBA16 with $PADDED_SIZE bytes."
  printf 'Type WRITE-REMIX-MINI-UMS to continue: ' >&2
  read -r reply
  [ "$reply" = WRITE-REMIX-MINI-UMS ] || die "confirmation did not match; nothing written"
fi

"${ADB[@]}" push "$TMP/ums.padded" "$REMOTE" >/dev/null
check_device
root_cmd "dd if='$REMOTE' of='$EMMC_DEV' bs=512 seek=16 && sync"

echo "== Full UMS bootloader readback =="
root_exec_out "dd if='$EMMC_DEV' bs=512 skip=16 count=$SECTORS 2>/dev/null" > "$TMP/readback.bin"
cmp "$TMP/ums.padded" "$TMP/readback.bin" || die "sector16 readback mismatch"
echo "PASS: sector16 readback matches ($PADDED_SIZE bytes)."
echo "Unplug OTG, power off, connect OTG to the host, then power on normally."
