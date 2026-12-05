# Remix mini FEL-to-UMS Memory Loading Guide

## Purpose

This SPL allows you to **load U-Boot via FEL and automatically enter UMS mode** without needing Android root or writing to eMMC. Perfect for:
- Emergency recovery when Android is broken
- Testing hardware without modifying eMMC
- Rapid prototyping with USB storage access

## Key Differences from Standard UMS

| Aspect | Standard UMS (uboot-ums-toc0.bin) | FEL-to-UMS (this build) |
|---|---|---|
| **Installation** | Write to eMMC sector16 | Load via `sunxi-fel` only |
| **Persistence** | Survives power cycle | Volatile (RAM only) |
| **Boot flow** | BROM → SPL → U-Boot → UMS | FEL → U-Boot → UMS |
| **Use case** | Production flashing | Emergency/debug mode |
| **Requires Android root** | Yes | No |

## Installation & Usage

### Prerequisites

```bash
# Install sunxi-tools (on macOS/Linux)
brew install sunxi-tools    # macOS
sudo apt-get install sunxi-tools  # Linux
```

### Download

Get the latest build from [Releases](https://github.com/Mobius-W/remix-mini-ums-uboot/releases/tag/fel-ums-latest):
- `remix-mini-fel-ums.bin` - TOC0-wrapped SPL for FEL loading
- `SHA256SUMS` - Integrity check

### Load via FEL

```sh
# Put box into FEL mode: hold reset button while connecting OTG cable
# (or use pin shorting method if reset button doesn't work)

# Load U-Boot via FEL
sunxi-fel uboot remix-mini-fel-ums.bin

# Wait 3-5 seconds for UMS to initialize
sleep 5

# Verify UMS disk appeared (macOS example)
diskutil list | grep "UMS disk 0"

# On Linux, check block devices
lsblk | grep "disk 0"
```

### Flash eMMC from UMS

Once UMS appears, use standard flashing tools:

```sh
# macOS example
IMG=/path/to/Armbian.img
sudo DISK=/dev/diskN RAW=/dev/rdiskN \
  IMG="$IMG" \
  EXPECT_DISK_BYTES=15634268160 \
  bash tools/flash_armbian_macos.sh
```

**Important**: This is the same as writing to a cold-booted UMS mode. The difference is:
- Cold boot = BROM loads from eMMC → U-Boot → UMS
- FEL mode = FEL loads U-Boot → UMS (no eMMC access yet)

## Technical Details

### Why FEL-to-UMS Works

The Allwinner BROM has special handling for FEL mode:
1. When no valid eGON.BT0 signature found → returns `BOOT_DEVICE_BOARD`
2. U-Boot's `spl_board_load_image()` detects this and sets `fel_booted=1`
3. Bootcmd still executes `ums 0 mmc 1` to expose eMMC as USB disk
4. Host sees UMS disk and can flash normally

### Configuration Highlights

```bash
# configs-fel/remix-mini-fel-ums_defconfig
CONFIG_SPL_IMAGE_TYPE_SUNXI_TOC0=y     # TOC0 header required (BROM validation)
CONFIG_USB_MUSB_SUNXI=y                  # USB gadget on OTG port
CONFIG_CMD_USB_MASS_STORAGE=y            # UMS command support
CONFIG_BOOTCOMMAND="ums 0 mmc 1"         # Auto-enter UMS on startup
```

### Security Notes

- **TOC0 header is still required** - BROM validates format even in FEL mode
- This is NOT a security bypass - it's a legitimate development/debug feature
- No eFuse/ROTPK changes needed
- Safe for production use (no permanent modifications)

## Troubleshooting

### FEL Mode Not Detected

```sh
# Check USB device
lsusb | grep "Allwinner"

# Try different FEL detection methods
sunxi-fel version
sunxi-fel info
```

### UMS Disk Not Appearing

```sh
# Check kernel logs (Linux)
dmesg | tail -20

# Manually trigger UMS in U-Boot console (if serial available)
=> ums 0 mmc 1
```

### Wrong MMC Device Number

If UMS shows wrong capacity, the MMC numbering may differ:
```bash
# Try mmc 0 instead of mmc 1
CONFIG_BOOTCOMMAND="ums 0 mmc 0"
```

Rebuild with modified config if needed.

## Comparison with Other Methods

| Method | Requires Android Root | Persists After Power | Speed | Use Case |
|---|---|---|---|---|
| **FEL-to-UMS** | ❌ No | ❌ No | Fast | Debug/emergency |
| **Cold-boot UMS** | ✅ Yes | ✅ Yes | Medium | Production flashing |
| **eMMC write via FEL** | ❌ No | N/A | Slow | Not recommended |

## Credits

Based on u-boot-sunxi FEL loading infrastructure:
- `SPL_LOAD_IMAGE_METHOD("FEL", ...)` detection
- TOC0 header wrapping for BROM compatibility
- USB gadget mass storage support

## Support

For issues, open a GitHub issue or refer to the main [Armbian repository](https://github.com/Mobius-W/remix-mini-armbian).

---

**Note**: This is a development/debug tool. For production flashing, use the standard `uboot-ums-toc0.bin` with Android root installation.