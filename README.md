# MT7927 (Filogic 380) Linux 驱动 · DKMS 版

> 在 **Ubuntu 22.04 + 内核 6.8** 上免升级内核，点亮 MediaTek **MT7927** 的 WiFi 7 与蓝牙 5.4（PCI `14c3:7927` / USB `0489:e10f`）。

基于内核 6.8 自带的 `mt7925` 与 `btusb`/`btmtk` 驱动移植 MT7927 支持，打包成两个独立 DKMS 模块，内核小版本升级后自动重建。

## 特性

- 不升级系统内核，直接在 6.8 上加载独立 `mt7925e` 模块
- WiFi 7（802.11be）能力上报，2.4G / 5G / 6G 频段可用（6G 受法规域限制）
- 双频并发（DBDC）已显式开启
- 蓝牙 5.4 可用：`hci0` 正常初始化，可扫描、配对
- 接口 down/up、`systemctl reboot`、关机均正常
- 两个 DKMS 包（WiFi / 蓝牙）各自独立，`6.8.0-xxx` 内核升级后自动重编

## 已验证环境

| 项 | 值 |
|---|---|
| 发行版 | Ubuntu 22.04.5 LTS |
| 内核 | `6.8.0-149-generic` |
| 主板 | Gigabyte Z790 AORUS PRO X |
| 网卡 | MediaTek MT7927（`14c3:7927`，Subsystem `105b:e0fd`） |
| 固件 | 厂商包 `DRV_WiFi_MTK_MT7925_MT7927_*`（`WIFI_MT6639_*` / `BT_RAM_CODE_MT6639_*`） |
| WiFi 状态 | 驱动加载、双频扫描、down/up、重启/关机全部通过 |
| 蓝牙状态 | `hci0` 初始化通过，MAC `14:AC:60:F9:C2:72`，冷启动与 `systemctl reboot` 均可用 |

> 蓝牙的 USB ID 是模组厂的 `0489:e10f`（Foxconn 封装），与 PCI 侧的 `14c3:7927` 不同，详见 [`docs/bt-support.md`](docs/bt-support.md)。

## 安装

### 方式一：发布版 .deb（推荐，已内置固件）

从 [Releases](https://github.com/RenevanCode/mt7927-linux-dkms/releases/latest) 下载 `mt7927-dkms_1.1_all.deb`，**WiFi 与蓝牙固件都已打包在内**，不需要另外准备厂商驱动包：

```bash
sudo dpkg -i mt7927-dkms_1.1_all.deb
sudo reboot
```

这个包会同时注册两个 DKMS 模块：`mt7927-68`（WiFi）和 `mt7927-bt`（蓝牙）。

卸载：

```bash
sudo dpkg -r mt7927-dkms          # 保留固件
sudo dpkg --purge mt7927-dkms     # 连固件一起删
```

> 旧版本 `mt7927-68-dkms_1.0_all.deb`（仅 WiFi）可直接用上面的命令覆盖安装，
> 包内声明了 `Conflicts/Replaces: mt7927-68-dkms`，会自动替换。

### 方式二：源码 + 脚本

```bash
# 1. 取源码
git clone https://github.com/RenevanCode/mt7927-linux-dkms
cd mt7927-linux-dkms

# 2. 依赖
sudo apt install -y dkms build-essential "linux-headers-$(uname -r)" unzip

# 3. 装固件（需自备厂商驱动包，见下方"固件"）
sudo bash scripts/fetch-firmware.sh /path/to/DRV_WiFi_MTK_MT7925_MT7927_*.zip

# 4. 安装驱动（WiFi + 蓝牙；只装 WiFi 加 --wifi-only）
sudo bash scripts/install.sh

# 5. 重启生效
sudo reboot
```

### 方式三：纯源码包（DKMS 源码树）

`mt7927-68-dkms.tar.gz` 不含固件，需先把固件放到 `/lib/firmware/mediatek/mt7927/`：

```bash
sudo tar xzf mt7927-68-dkms.tar.gz -C /usr/src   # 得到 /usr/src/mt7927-68-1.0
sudo dkms add     -m mt7927-68 -v 1.0
sudo dkms build   -m mt7927-68 -v 1.0
sudo dkms install -m mt7927-68 -v 1.0 --force
sudo depmod -a
sudo reboot
```

蓝牙包独立安装（源码在 `bt/`，配置为根目录的 `dkms-bt.conf`）：

```bash
sudo install -d /usr/src/mt7927-bt-1.0
sudo cp -a bt /usr/src/mt7927-bt-1.0/ && sudo cp dkms-bt.conf /usr/src/mt7927-bt-1.0/dkms.conf
sudo dkms add -m mt7927-bt -v 1.0 && sudo dkms build -m mt7927-bt -v 1.0 \
  && sudo dkms install -m mt7927-bt -v 1.0 --force && sudo depmod -a
sudo reboot
```

卸载（方式二、三）：`sudo bash scripts/uninstall.sh`，或手工：

```bash
sudo dkms remove -m mt7927-68 -v 1.0 --all
sudo depmod -a
```

### 验证

重启后应出现 `wlp3s0`：

```bash
lspci -knn | grep -A2 14c3:7927     # 应显示 Kernel driver in use: mt7925e
iw dev                              # 应能看到 wlp3s0
sudo ip link set wlp3s0 up
sudo iw dev wlp3s0 scan | head      # 验证能扫到热点
```

验证脚本：`sudo bash scripts/verify.sh wlp3s0`

## 蓝牙

蓝牙是 combo 芯片内部的 USB 功能，走 `btusb` + `btmtk`，与 WiFi 模块互不影响。
`scripts/install.sh` 会一并安装 `mt7927-bt` 这个 DKMS 包（只装 WiFi 用 `--wifi-only`）。

```bash
hciconfig -a                        # 应显示真实 MAC 与 UP RUNNING
bluetoothctl show                   # 应出现 Controller
bluetoothctl --timeout 10 scan on   # 应能列出周围设备
```

三个关键点（完整记录见 [`docs/bt-support.md`](docs/bt-support.md)）：

- USB ID 是 `0489:e10f`（模组厂封装），需显式挂 `BTUSB_MEDIATEK`；芯片 `dev_id` 读回 `0x0000`，折算为 `0x6639`
- 固件 `BT_RAM_CODE_MT6639_2_1_hdr.bin` 含 9 个 section，只下发 `dlmode byte0 == 0x01` 的 5 个，其余会让芯片崩溃
- **初始化失败后芯片会卡在 USB 层**，`modprobe -r`、sysfs unbind/bind 都救不回来，只能彻底断电（关机后断电源 10 秒以上）

## 固件

固件**不随本仓库源码分发**（版权归 MediaTek / 主板厂商所有）；只有发布版 `.deb` 里为了安装方便打包了一份。两种获取方式：

1. **主板/整机厂商官网**的 WiFi 驱动包（推荐，固件按厂商打包，最匹配）
2. MediaTek 通用驱动包（本仓库验证用的是 `DRV_WiFi_MTK_MT7925_MT7927_TP_W11_64_V5603998_20250709R.zip`）

需要这三个文件，释放到 `/lib/firmware/mediatek/mt7927/`：

```
WIFI_MT6639_PATCH_MCU_2_1_hdr.bin
WIFI_RAM_CODE_MT6639_2_1.bin
BT_RAM_CODE_MT6639_2_1_hdr.bin      # 蓝牙用，WiFi 不需要
```

`scripts/fetch-firmware.sh` 会自动从 zip 里搜索并释放这三个文件。

> MT6639 固件是按厂商编译的，换主板厂商时建议用对应的那份；WiFi 部分一般可通用。

## 工作原理

内核 6.8 的 `mt7925` 驱动已支持 MT7925，MT7927（Filogic 380）与之同源但硬件细节不同。本仓库在原驱动上做了 16 处移植，核心包括：

- 设备表加 `14c3:7927`；CHIPID 寄存器读出为 `0x0000`，强制改写为 `0x7927`
- 固件路径切到 `mediatek/mt7927/WIFI_MT6639_*`
- 新增 CBTOP remap（CONNINFRA 唤醒 + WF/BT 地址映射）与 `mt7927_chip_init()`
- RX 环布局改为 4 / 6 / 7，中断位改为 BIT(12)/BIT(14)/BIT(15)
- prefetch 改用打包寄存器，调整 SET_OWN / CLR_OWN 时序
- 强制 `MT792x_FW_CAP_CNM`，显式开 DBDC，`band_idx` 按频段取 0/1
- WCID 的 `phy_idx` 固定取真实 phy（`dev->mphy.band_idx`）
- 关闭 runtime PM / deep sleep（combo 芯片与蓝牙共用电源域）

逐条说明和踩坑记录见 [`docs/porting-notes.md`](docs/porting-notes.md)；
关机黑屏卡死的根因分析见 [`docs/shutdown-hang.md`](docs/shutdown-hang.md)。

## 已知问题

- **不建议 `modprobe -r mt7925e` / `modprobe -r btusb` 热卸载**：未验证，历史上热卸载出过问题。改配置/换版本请直接 `reboot`
- 6GHz 受当前法规域限制，能否用取决于 `iw reg get` 的 country 设置
- 蓝牙 mSBC 宽带语音未协商（`HCI Enhanced Setup Synchronous Connection ... not supported`），不影响键鼠/传输类设备
- 仅验证内核 6.8；其他 6.x 版本理论上兼容，需自测

## 目录结构

```
.
├── mt76/                 # 内核 6.8 mt76 源码子集 + MT7927 移植（WiFi）
│   ├── mt7925/           # mt7925e 驱动主体（改动集中在这里）
│   ├── mt7921/           # 同源驱动（仅一起编译，未改动逻辑）
│   └── Kbuild            # 只编译 mt76 / mt76-connac-lib / mt792x-lib / mt7921 / mt7925
├── bt/                   # 内核 6.8 蓝牙源码 + MT7927 移植（btusb / btmtk）
├── dkms.conf             # DKMS 配置（WiFi 包 mt7927-68）
├── dkms-bt.conf          # DKMS 配置（蓝牙包 mt7927-bt）
├── scripts/
│   ├── install.sh        # 依赖检查 + 固件检查 + 安装 WiFi 与蓝牙
│   ├── uninstall.sh      # 卸载（--purge 连固件一起删）
│   ├── fetch-firmware.sh # 从厂商 zip 提取 WiFi + 蓝牙固件
│   └── verify.sh         # 安装后自检
├── docs/
│   ├── porting-notes.md  # WiFi 16 处移植说明
│   ├── bt-support.md     # 蓝牙适配记录（设备 ID、固件段表、卡死恢复）
│   ├── shutdown-hang.md  # 关机黑屏卡死根因（NULL deref）与抓证据方法
│   └── troubleshooting.md
└── firmware/             # 固件放这里（不进 git）
```

## 上游状态

MT7927 的支持正在进入内核主线（6.17+ 内核已含部分支持，后续版本会逐步完善）。
**能升级内核的话优先用发行版自带的新内核**，升级到 Ubuntu 24.04 + `linux-hwe-6.17` 或更新版本即可，不需要本仓库。
本仓库面向"必须留在 6.8 内核"的场景。

## 许可

内核模块代码派生自 Linux 内核 `mt76`，遵循 **GPL-2.0**，见 [LICENSE](LICENSE)。
固件不在本仓库内，版权归原厂商。

## 致谢

- Linux 内核 `mt76` / `mt7925` 驱动
- [jetm/mediatek-mt7927-dkms](https://github.com/jetm/mediatek-mt7927-dkms)：MT7927 主线化移植的重要参考
- [ehausig/mt7927](https://github.com/ehausig/mt7927)：早期探索
