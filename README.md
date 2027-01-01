<div align="center">

# Remix mini U-Boot / UMS

**Android 5.1 Root 与 Armbian 镜像之间的无 SD 卡引导桥**

[English](README.en.md)

![Device](https://img.shields.io/badge/Device-Remix%20mini-0A84FF?style=flat-square)
![Bridge](https://img.shields.io/badge/Bridge-Android%205.1%20%E2%86%92%20UMS-5E5CE6?style=flat-square)
![Host](https://img.shields.io/badge/Host-macOS%20%2B%20Linux%20%2B%20Windows-30363D?style=flat-square)
![Boot](https://img.shields.io/badge/Boot-TOC0-2EA043?style=flat-square)

[快速开始](#快速开始) · [发布件](#发布件) · [写入 UMS](#写入-ums) · [冷启进入 UMS](#冷启进入-ums) · [写入 Armbian](#写入-armbian) · [安全边界](#安全边界) · [致谢](#致谢)

</div>

---

本仓库提供三个经过校验的 TOC0 引导件：先把 eMMC 暴露为 `UMS disk 0`，再在整盘写入 Armbian 或 LibreELEC 后引导系统。

上一步：[Android 5.1 Root](https://github.com/Mobius-W/remix-mini-android51-root) · 下一步：[Remix mini Armbian](https://github.com/Mobius-W/remix-mini-armbian)

> [!WARNING]
> 只能使用下方列出的精确 Release 文件。引导件只写入 eMMC 用户区 LBA16；不要修改镜像、重建签名链、烧写 eFuse/ROTPK，或写硬件 `boot0`/`boot1`/`boot2`。

## 快速开始

```text
Android 5.1 root
  → 写入 UMS TOC0 到 LBA16
  → 冷启挂载 UMS disk 0
  → 整盘写入 Armbian
  → 写入 TOC0-DTB 到 LBA16
  → 冷启进入 Armbian
```

1. 从 Android 5.1 Root 运行 `write_ums_android.sh`。
2. 冷启并确认主机出现 `UMS disk 0`。
3. 按 [Armbian 刷写说明](https://github.com/Mobius-W/remix-mini-armbian/blob/production-main/armbian/docs/%E5%BC%95%E5%AF%BC%E8%AF%B4%E6%98%8E.md) 写入镜像与 TOC0-DTB。

## 发布件

| 文件 | 大小 | SHA256 | 用途 |
| --- | ---: | --- | --- |
| `uboot-ums-toc0.bin` | 904,509 | `794ffc4c35f66c1fe342885bae2d2358296c911c579421d186589fbe83a92ea6` | 从 Android Root 写入，暴露 eMMC 为 UMS |
| `uboot-toc0-dtb.bin` | 921,021 | `dcc7d2115f2d9f600c5ca1490b5890c6c515a1fb83c5bc2c7d0a35965570d03b` | 写入镜像后覆盖 LBA16，引导 Armbian；**2027-01-01 重编 v2 BL31**（与实机验证的 `uboot-toc0-le.bin` BL31 区域逐字节一致，不再依赖 el3probe；旧件 `3319177b…` 归档 `.trash-toc0dtb-v1-20270101/`） |
| `uboot-toc0-le.bin` | 921,021 | `d4d4922a2791fe35777163c3fd90788c9884a76ac9e0267d66d493f6e889efbc` | 写入镜像后覆盖 LBA16，引导 **LibreELEC**（`sysboot` 读 `extlinux/extlinux.conf`）；BL31 先释放 DMA 门控与复位再写 `DMA_SEC=0xff`，**2026-12-31 实机冷启进 Kodi，外设全通过**（Release `v1.1`） |

```sh
shasum -a 256 -c SHA256SUMS   # macOS
sha256sum -c SHA256SUMS       # Linux
```

## 写入 UMS

前提：Android 5.1、完整 Root、可用 ADB 与 UMS Release 引导件。在本仓库目录执行：

```sh
# 连接多台 ADB 设备时，先设置目标序列号。
export ANDROID_SERIAL=<serial>
bash tools/write_ums_android.sh /path/to/uboot-ums-toc0.bin
```

<details>
<summary><b>脚本校验与备份行为</b></summary>

脚本会校验引导件、机型、平台、Android 版本、eMMC 容量与 ADB 身份；备份并校验 LBA0 至引导件末尾后，要求输入 `WRITE-REMIX-MINI-UMS`。随后补零到 512 字节边界，写入 LBA16，并完整回读比对。

仅在脚本输出 sector16 回读 PASS 后继续。

**两种 root 环境都实测可写盘（2026-12-04 / 12-05）**

eMMC 用户区 LBA16 可从 **Android 5.1 root** 或 **Armbian root** 任一环境直接写入，
两条路径都实测成功刷机，不必先回到某个特定系统：

| 环境 | 设备节点 | 写入内容 | 实测结果 |
|---|---|---|---|
| Android 5.1 root（ADB） | `/dev/block/mmcblk0` | `uboot-ums-toc0.bin` → sector16 | 回读 md5 一致，冷启出 UMS disk 0（15.6 GB） |
| Armbian root（SSH） | `/dev/mmcblk2` | `uboot-toc0-dtb.bin` → sector16 | `dd ... bs=512 seek=16 conv=notrunc` 回读校验后冷启进 Armbian |

两条路径写的是**不同的引导件、不同阶段的扇区**：Android 侧写 UMS 引导器用来挂盘，
Armbian 侧写 TOC0-DTB 用来恢复正常引导（例如救砖后）。核心结论是 **root 权限下
`sector16` 直写这条通道在两个系统上都成立**，因此刷机不必依赖特定系统版本。
Android 侧的推荐入口仍是 `tools/write_ums_android.sh`（含机型/容量校验与回读）。

> 注意：引导件不是 512 字节整数倍时（如 921,037 B），在 macOS 上要用 buffered
> `/dev/diskN` 而不是 raw `/dev/rdiskN`，否则尾部字节被拒；Linux `/dev/mmcblk*` 无此问题。

**已知坑（2026-12-05 实测）**

- Android 5.1 的 `adbd` 本身就以 root 运行。此时 `adb shell su -c ...` 会掉进交互式 su 提示符并**永久挂起**（实测卡 30 分钟无输出）。脚本现在先探测一次 `adb shell id`，是 `uid=0` 就走直连路径，否则才用 `su -c`。
- `ro.board.platform` 在这台机器上是 `rabbit`（Jide 的营销名），不是 SoC。脚本的 SoC 校验改为同时看 `/proc/cpuinfo` 的 `Hardware: sun50iw1p1`。
- 不需要 LBA0 备份时，设置 `NO_BACKUP_ACK=YES-WRITE-UMS-NO-BACKUP`；仍然需要 `ACK=WRITE-REMIX-MINI-UMS`（或交互输入）才会写盘。

</details>

## 冷启进入 UMS

拔下 OTG，断电，将 OTG 接到主机，再正常上电。

主机应显示 `UMS disk 0`。已测 2+16G 设备报告 `15,634,268,160` 字节；刷写前不要挂载其分区。

## 写入 Armbian

使用主仓库提供的 [macOS / Linux / Windows 刷写说明](https://github.com/Mobius-W/remix-mini-armbian/blob/production-main/armbian/docs/%E5%BC%95%E5%AF%BC%E8%AF%B4%E6%98%8E.md)。主机脚本会整盘写入 Armbian、回读校验，将 `uboot-toc0-dtb.bin` 补齐 512 字节后写入 LBA16，再完整回读。

## 安全边界

这些引导件只替换 eMMC 用户区 LBA16。不要修改镜像、重建签名链、烧写 `rotpk.bin` 或 eFuse，或写 eMMC 硬件 `boot0`/`boot1`/`boot2`。

## 致谢

[ayufan-pine64/boot-tools](https://github.com/ayufan-pine64/boot-tools)、[r4nd3l/revived_remix_mini_pc](https://github.com/r4nd3l/revived_remix_mini_pc)、U-Boot、TF-A 与 Allwinner sunxi 社区。

## 支持作者

本 README 内容均由作者的 AI 助手完成。如果这个项目帮到了你，欢迎通过下方二维码支持作者。

![微信收款码](assets/wechat-pay.png)
