# 360 T7 纯 AP 云编译配方（对齐旧机驱动 + FW，双漏洞修复）

## 配方核对
- **源码底座**：`padavanonly/immortalwrt-mt798x-6.6`（`openwrt-24.10-6.6`，Linux `6.6`）
- **目标机型**：`qihoo_360t7`（108M `ubi` 分区布局与旧机 `360,t7` 逐字节一致）
- **无线驱动**：`mt_wifi 7.6.6.1`（已内置 SAEnguine `023~042` 全部 20 个安全补丁，且额外关闭了编译期 WPS：`MTK_WSC_INCLUDED=n`）
- **Wi-Fi FW**：`mt7981-fw-20240823`（编译前自动从 `hanwckf` 拉取并校验 SHA256 与旧机一致）
- **uhttpd**：强制升级到 `2026-11-05~93b05e0b`（修复 `GHSA-788h-w5m4-j5xv` CVSS 9.8 与 `CVE-2026-102338` CVSS 7.5）
- **精简定位**：仅保留纯 AP 必需组件 + 中文 LuCI + MTK Wi-Fi 配置页 + HTTPS + 基础排障工具；移除 `zerotier`/`upnp`/`eqos`/`wrtbwmon`/`pppoe`/`6in4`/USB 存储等冗余包

## 使用方式（3 步）
1. 在 GitHub 新建一个仓库（或直接 fork [cs2021hv001/360T7-ImmortalWrt24.10-padavanonly](https://github.com/cs2021hv001/360T7-ImmortalWrt24.10-padavanonly) 后替换文件），上传本目录全部文件（注意保留 `.github/workflows/build-360t7-ap.yml` 路径）。
2. 进入仓库 **Actions** → 选择 `Build 360T7 Pure AP` → 点击 **Run workflow**。
3. 编译完成后在 **Releases** 或 **Artifacts** 下载 `sysupgrade.bin` 和 `SHA256SUMS.txt`。

## 刷入前提醒
- 先在旧机备份：`for p in mtd1 mtd3 mtd4 mtd6 mtd7; do dd if=/dev/$p of=/tmp/$p.bin; done` 并 `scp` 保存到电脑。
- 本配方为 `24.10` + `qihoo,360t7`（旧机是 `21.02` + `360,t7`），**切勿保留旧配置**，使用 `sysupgrade -n -F <sysupgrade.bin>` 或从 U-Boot 刷入。
- 刷完首次登录默认 `192.168.1.1`（已启用 `redirect_https='1'`，用 HTTPS 访问），配好管理密码 / SSH 公钥后再切回纯 AP（`wan` 桥入 `br-lan`、关 DHCP 服务端）。
