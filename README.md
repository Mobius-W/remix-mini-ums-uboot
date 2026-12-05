# Remix mini U-Boot / UMS

为 Remix mini（Allwinner H64）提供无 SD 卡的 eMMC 大容量存储通道和 Armbian TOC0-DTB 引导件。

- 上游：[Armbian 主仓库](https://github.com/Mobius-W/remix-mini-armbian)
- 初始 Root：[Android 5.1 Root](https://github.com/Mobius-W/remix-mini-android51-root)
- 下载：[Release](https://github.com/Mobius-W/remix-mini-ums-uboot/releases/latest)

## 已验证发布件

| 文件 | 大小 | SHA256 | 用途 |
|---|---:|---|---|
| `uboot-ums-toc0.bin` | 904509 | `794ffc4c35f66c1fe342885bae2d2358296c911c579421d186589fbe83a92ea6` | Android 5.1 root 写 sector16，冷启后暴露 eMMC |
| `uboot-toc0-dtb.bin` | 921037 | `3319177bae410fafa164264af06438f822119eb51eef3d98c9f9929fc7b95fad` | Armbian 整盘写完后覆盖 sector16 |

两者头均为 `TOC0.GLH`。UMS 引导件 `bootcmd=ums 0 mmc 1`。不要用标准 eGON、FEL 直载 UMS 或历史 artifact 替代这两个文件。

```sh
# 在 Release 下载目录（两个 bin 与 SHA256SUMS 同级）
shasum -a 256 -c SHA256SUMS        # macOS
sha256sum -c SHA256SUMS            # Linux

# 若从源码仓库运行，文件位于 release/ 子目录
(cd release && shasum -a 256 -c ../SHA256SUMS)
```

## 使用流程

### 1. Android 5.1 root 写 UMS

下载 Release 后：

```sh
mkdir -p release
# 将 uboot-ums-toc0.bin 放入 release/；多台设备时先 export ANDROID_SERIAL=<实际序列号>
bash tools/write_ums_android.sh release/uboot-ums-toc0.bin
```

脚本要求 `adb shell su -c id` 返回 `uid=0`，核对 `ro.product.device=rm1g`、`sun50iw1` 平台、Android 5.1、eMMC 容量与 ADB 序列；默认把 LBA0 到引导件末尾备份到主机，校验备份长度、SHA256 并再次读回比对，然后要求输入 `WRITE-REMIX-MINI-UMS`。自动补齐 512 字节边界后写入 `/dev/block/mmcblk0` 的 LBA16，再通过 `adb exec-out` 完整回读比对。若设备弹 root 授权，请在设备上允许。非交互执行可用 `ACK=WRITE-REMIX-MINI-UMS`；只有明确不需要备份时才设置 `NO_BACKUP_ACK=YES-WRITE-UMS-NO-BACKUP`。

### 2. 冷启进入 UMS

拔 OTG、断电、把 OTG 接到电脑、正常上电。macOS 应看到 `UMS disk 0`；Linux 应看到型号为 `UMS disk 0` 的 USB 块设备。2+16G 实机容量为 `15634268160` 字节（30,535,680 扇区）。

### 3. 写 Armbian 并补引导件

使用主仓库的 `flash_armbian_macos.sh`、`flash_armbian_linux.sh` 或 `flash_armbian_windows.ps1`。脚本会整盘写镜像、完整回读、把 `uboot-toc0-dtb.bin` 补零到 512 对齐后写到 LBA16，再完整回读。

## 源码与 CI

- `configs-fel/remix-mini-fel-ums_defconfig`: FEL-to-UMS memory loading (no eMMC write)
- `configs/remix-mini-ums_defconfig`：UMS gadget，`bootcmd=ums 0 mmc 1`
- `configs/remix-mini-toc0-dtb_defconfig`：从 eMMC rootfs 加载 DTB 后启动 Armbian
- `dts/sun50i-h64-remix-mini.dts`：统一命名后的 U-Boot 板级 DTS
- `.github/workflows/build.yml`：构建 UMS TOC0
- `.github/workflows/toc0-dtb.yml`：构建新路径 TOC0-DTB
- `.github/workflows/fel-ums.yml`: Build FEL-to-UMS SPL

U-Boot 固定在 commit `10adf52ed29d31c72fa06c1d9ee311d47c537215`，TF-A 固定在 `510355478850fb9bb4b064554d3dc2416b8b4b96`。CI 生成的钥匙仅用于本地 TOC0 包装，不写入 eMMC，也不作为设备 ROTPK 使用。

只发布本 README 列出的支持路径和 Release 文件；历史 FEL/eGON/修复实验不参与当前刷写流程，也不随本仓库发布。

## DTB 路径

已验证 TOC0-DTB 读取历史路径：

```text
/boot/dtb/allwinner/sun50i-h64-remix-mini-pc.dtb
```

当前实机基线保留该历史路径的兼容副本；生产 DTS 已统一为 `sun50i-h64-remix-mini.dtb`，新 CI 直接检查新路径。若新 DTB 加载失败，U-Boot 回退内嵌 DTB，Wi-Fi 通常仍可用于 SSH 排障。

已验证 Release 的启动标记是 `RM1G-UBOOT-DTB-START`，这是历史发布件本身携带的字符串；后续源码构建使用 `REMIX-MINI-UBOOT-DTB-START` 并读取新路径。三平台刷写脚本默认固定已验证 Release 的 SHA256；若要改用新 CI 构建，必须先独立验证，再显式覆盖 `EXPECT_BOOT_SHA256`，不能混用两组哈希。

## 安全边界

只使用 Release 中带哈希的精确文件；不重建签名链、不烧 `rotpk.bin`、不写 eFuse、不碰 eMMC 硬件 boot0/boot1/boot2。BootROM 的精确熔丝状态没有安全世界直读证据，因此这里只陈述已验证的 TOC0 格式要求。

## 致谢

- [ayufan-pine64/boot-tools](https://github.com/ayufan-pine64/boot-tools)
- [r4nd3l/revived_remix_mini_pc](https://github.com/r4nd3l/revived_remix_mini_pc)
- U-Boot、TF-A 和 Allwinner sunxi 社区
