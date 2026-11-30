# Remix mini U-Boot / UMS

No-SD-card bridge between Android 5.1 root and the Armbian image.
无 SD 卡安装流程中的 Android 5.1 Root → UMS → Armbian 引导桥接。

- Previous / 上一步：[Android 5.1 Root](https://github.com/Mobius-W/remix-mini-android51-root)
- Next / 下一步：[Remix mini Armbian](https://github.com/Mobius-W/remix-mini-armbian)
- Download / 下载：[Release](https://github.com/Mobius-W/remix-mini-ums-uboot/releases/latest)

## Files / 文件

| File / 文件 | Size / 大小 | SHA256 | Purpose / 用途 |
|---|---:|---|---|
| `uboot-ums-toc0.bin` | 904,509 | `794ffc4c35f66c1fe342885bae2d2358296c911c579421d186589fbe83a92ea6` | Write from Android root to expose eMMC as UMS / 从 Android Root 写入，将 eMMC 暴露为 UMS |
| `uboot-toc0-dtb.bin` | 921,037 | `3319177bae410fafa164264af06438f822119eb51eef3d98c9f9929fc7b95fad` | Write after the image to boot Armbian / 整盘写镜像后覆盖 sector16，引导 Armbian |

Use the exact Release files. / 请使用 Release 中的精确发布件。

```sh
shasum -a 256 -c SHA256SUMS   # macOS
sha256sum -c SHA256SUMS       # Linux
```

## 1. Install UMS from Android root / 从 Android Root 写入 UMS

Requirements / 前提：Android 5.1, root, ADB, and the UMS Release binary.

From this repository / 在本仓库目录执行：

```sh
# Set ANDROID_SERIAL if multiple ADB devices are connected.
# 连接多台 ADB 设备时，先 export ANDROID_SERIAL=<序列号>
bash tools/write_ums_android.sh release/uboot-ums-toc0.bin
```

The script verifies the bootloader, model, platform, Android version, eMMC capacity, and ADB identity. It backs up LBA0 through the bootloader end, checks the backup, then asks for `WRITE-REMIX-MINI-UMS`. It pads the image to 512 bytes, writes LBA16, and reads the complete result back for comparison.
脚本校验引导件、机型、平台、Android 版本、eMMC 容量和 ADB 身份；备份并校验 LBA0 至引导件末尾后，要求输入 `WRITE-REMIX-MINI-UMS`。随后补零到 512 字节边界，写入 LBA16，并完整回读比对。

Continue only when the script prints the sector16 readback PASS line.
仅在脚本输出 sector16 回读 PASS 后继续。

## 2. Boot into UMS / 冷启进入 UMS

Disconnect OTG, power off, connect OTG to the host, then power on normally.
拔下 OTG，断电，将 OTG 接到电脑，再正常上电。

Expected / 预期：the host displays `UMS disk 0`; the tested 2+16G unit reports 15,634,268,160 bytes.
主机应显示 `UMS disk 0`；已测 2+16G 容量为 15,634,268,160 字节。

## 3. Flash Armbian / 写入 Armbian

Follow the [host flashing guide](https://github.com/Mobius-W/remix-mini-armbian/blob/production-main/armbian/docs/%E5%BC%95%E5%AF%BC%E8%AF%B4%E6%98%8E.md). The host script writes the full image, verifies it, pads and writes `uboot-toc0-dtb.bin` to LBA16, then reads it back.
按[主机刷写说明](https://github.com/Mobius-W/remix-mini-armbian/blob/production-main/armbian/docs/%E5%BC%95%E5%AF%BC%E8%AF%B4%E6%98%8E.md)操作。主仓库脚本会整盘写镜像、回读校验，将 `uboot-toc0-dtb.bin` 补零对齐后写入 LBA16，再完整回读。

## Safety / 安全边界

Only eMMC user-area LBA16 is replaced by these bootloaders. Do not modify the image, rebuild the signed chain, burn `rotpk.bin` or eFuse, or write eMMC hardware `boot0`/`boot1`/`boot2`.
这些引导件只替换 eMMC 用户区 LBA16。请勿修改镜像、重建签名链、烧写 `rotpk.bin` 或 eFuse，或写 eMMC 硬件 `boot0`/`boot1`/`boot2`。

## Credits / 致谢

[ayufan-pine64/boot-tools](https://github.com/ayufan-pine64/boot-tools), [r4nd3l/revived_remix_mini_pc](https://github.com/r4nd3l/revived_remix_mini_pc), U-Boot, TF-A, and the Allwinner sunxi community.
