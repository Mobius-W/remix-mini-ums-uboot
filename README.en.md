<div align="center">

# Remix mini U-Boot / UMS

**No-SD-card boot bridge between Android 5.1 root and the Armbian image**

[简体中文](README.md)

![Device](https://img.shields.io/badge/Device-Remix%20mini-0A84FF?style=flat-square)
![Bridge](https://img.shields.io/badge/Bridge-Android%205.1%20%E2%86%92%20UMS-5E5CE6?style=flat-square)
![Host](https://img.shields.io/badge/Host-macOS%20%2B%20Linux%20%2B%20Windows-30363D?style=flat-square)
![Boot](https://img.shields.io/badge/Boot-TOC0-2EA043?style=flat-square)

[Quick start](#quick-start) · [Release files](#release-files) · [Install UMS](#install-ums) · [Boot into UMS](#boot-into-ums) · [Flash Armbian](#flash-armbian) · [Safety](#safety) · [Credits](#credits)

</div>

---

This repository provides three verified TOC0 bootloaders: the first exposes eMMC as `UMS disk 0`; the others boot Armbian or LibreELEC after the full image has been written.

Previous: [Android 5.1 Root](https://github.com/Mobius-W/remix-mini-android51-root) · Next: [Remix mini Armbian](https://github.com/Mobius-W/remix-mini-armbian)

> [!WARNING]
> Use only the exact Release files listed below. The bootloaders write only to eMMC user-area LBA16; do not modify the image, rebuild the signed chain, burn eFuse/ROTPK, or write hardware `boot0`/`boot1`/`boot2`.

## Quick start

```text
Android 5.1 root
  → write UMS TOC0 to LBA16
  → cold boot: UMS disk 0
  → write the full Armbian image
  → write TOC0-DTB to LBA16
  → cold boot: Armbian
```

1. Run `write_ums_android.sh` from Android 5.1 root.
2. Cold boot and confirm that `UMS disk 0` appears on the host.
3. Follow the [Armbian flashing guide](https://github.com/Mobius-W/remix-mini-armbian/blob/production-main/armbian/docs/%E5%BC%95%E5%AF%BC%E8%AF%B4%E6%98%8E.en.md) to write the image and TOC0-DTB.

## Release files

| File | Size | SHA256 | Purpose |
| --- | ---: | --- | --- |
| `uboot-ums-toc0.bin` | 904,509 | `794ffc4c35f66c1fe342885bae2d2358296c911c579421d186589fbe83a92ea6` | Written from Android root to expose eMMC as UMS |
| `uboot-toc0-dtb.bin` | 921,021 | `dcc7d2115f2d9f600c5ca1490b5890c6c515a1fb83c5bc2c7d0a35965570d03b` | Written over LBA16 after the image to boot Armbian; **rebuilt 2027-01-01 with v2 BL31** (BL31 region byte-identical to the on-device-verified `uboot-toc0-le.bin`; no longer relies on el3probe; old 3319177b... archived in .trash-toc0dtb-v1-20270101/) |
| `uboot-toc0-le.bin` | 921,021 | `d4d4922a2791fe35777163c3fd90788c9884a76ac9e0267d66d493f6e889efbc` | Written over LBA16 after the image to boot **LibreELEC** (`sysboot` reads `extlinux/extlinux.conf`); BL31 releases the DMA gate and reset before writing `DMA_SEC=0xff`. On-device verified 2026-12-31 (Release `v1.1`) |

```sh
shasum -a 256 -c SHA256SUMS   # macOS
sha256sum -c SHA256SUMS       # Linux
```

## Install UMS

Prerequisites: Android 5.1, complete root, working ADB, and the UMS Release bootloader. Run from this repository:

```sh
# Set the target serial when multiple ADB devices are connected.
export ANDROID_SERIAL=<serial>
bash tools/write_ums_android.sh /path/to/uboot-ums-toc0.bin
```

<details>
<summary><b>Verification and backup behavior</b></summary>

The script verifies the bootloader, model, platform, Android version, eMMC capacity and ADB identity. It backs up and verifies LBA0 through the end of the bootloader, then asks for `WRITE-REMIX-MINI-UMS`. It pads the image to 512 bytes, writes LBA16, and compares the complete readback.

Continue only after the sector16 readback PASS line.

**Both root environments can write the disk (verified 2026-12-04 / 12-05)**

eMMC user-area LBA16 can be written directly from **Android 5.1 root** or **Armbian root**.
Both paths were verified to flash successfully; you do not need to return to a specific OS first:

| Environment | Device node | Written payload | Verified result |
|---|---|---|---|
| Android 5.1 root (ADB) | `/dev/block/mmcblk0` | `uboot-ums-toc0.bin` → sector16 | Readback md5 matched; cold boot exposes UMS disk 0 (15.6 GB) |
| Armbian root (SSH) | `/dev/mmcblk2` | `uboot-toc0-dtb.bin` → sector16 | `dd ... bs=512 seek=16 conv=notrunc`, readback verified, cold boot into Armbian |

The two paths write **different bootloaders at different stages**: Android writes the UMS
loader to mount the disk, Armbian writes TOC0-DTB to restore normal boot (e.g. after a
rescue). The takeaway is that **direct sector16 writes under root work in both systems**,
so flashing is not tied to one particular OS version. The recommended Android-side entry
is still `tools/write_ums_android.sh` (model/capacity checks and readback included).

> Note: when the loader is not a multiple of 512 bytes (e.g. 921,037 B), use the buffered
> `/dev/diskN` on macOS instead of raw `/dev/rdiskN`, otherwise trailing bytes are rejected;
> Linux `/dev/mmcblk*` has no such issue.

**Known pitfalls (measured 2026-12-05)**

- `adbd` already runs as root on Android 5.1. In that state `adb shell su -c ...` drops into an interactive su prompt and hangs forever (30 minutes with no output in our run). The script now probes `adb shell id` once and uses the direct path when it is already `uid=0`.
- `ro.board.platform` reports `rabbit` (a Jide marketing name), not the SoC. The SoC check now also accepts `Hardware: sun50iw1p1` from `/proc/cpuinfo`.
- To skip the LBA0 backup set `NO_BACKUP_ACK=YES-WRITE-UMS-NO-BACKUP`; a write still requires `ACK=WRITE-REMIX-MINI-UMS` (or the interactive prompt).

</details>

## Boot into UMS

Disconnect OTG, power off, connect OTG to the host, then power on normally.

The host should show `UMS disk 0`. The tested 2+16G unit reports `15,634,268,160` bytes; do not mount its partitions before flashing.

## Flash Armbian

Use the [macOS / Linux / Windows flashing guide](https://github.com/Mobius-W/remix-mini-armbian/blob/production-main/armbian/docs/%E5%BC%95%E5%AF%BC%E8%AF%B4%E6%98%8E.en.md) from the main repository. The host script writes the full Armbian image, verifies it, pads `uboot-toc0-dtb.bin` to 512 bytes, writes it to LBA16, and reads it back.

## Safety

These bootloaders replace only eMMC user-area LBA16. Do not modify the image, rebuild the signed chain, burn `rotpk.bin` or eFuse, or write eMMC hardware `boot0`/`boot1`/`boot2`.

## Credits

[ayufan-pine64/boot-tools](https://github.com/ayufan-pine64/boot-tools), [r4nd3l/revived_remix_mini_pc](https://github.com/r4nd3l/revived_remix_mini_pc), U-Boot, TF-A, and the Allwinner sunxi community.

## Support the author

This README was completed by the author's AI assistant. If this project helped you, you are welcome to support the author with the QR code below.

![WeChat Pay QR code](assets/wechat-pay.png)
