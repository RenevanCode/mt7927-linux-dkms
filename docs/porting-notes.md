# MT7927 移植笔记（基于内核 6.8 的 mt7925 驱动）

目标：在不升级内核的前提下让 `14c3:7927` 工作。所有改动都在 `mt76/` 下，
主要集中在 `mt76/mt7925/`，少量在 `mt76/mt792x_*.c`、`mt76/mt76_connac_*.c`。

调试设备：Gigabyte Z790 AORUS PRO X + MT7927（`14c3:7927`，Subsystem `105b:e0fd`），
内核 `6.8.0-149-generic`，固件 `WIFI_MT6639_*`（Build Time 20250606）。

## 1. 设备识别

- `mt7925/pci.c`：`pci_device_id` 表加 `{ PCI_VDEVICE(MTK, 0x7927) }`
- `mt792x.h`：`is_mt7925()` 认 `0x7927`，新增 `is_mt7927()`

**关键坑**：MT7927 的 CHIPID 寄存器读出来是 `0x0000`，不是 `0x7927`。
必须在 probe 早期强制改写，否则整个 chip 判定分支都走不进去：

```
mt7925e 0000:03:00.0: MT7927 raw CHIPID=0x0000, forcing 0x7927
mt7925e 0000:03:00.0: ASIC revision: 79270000
```

## 2. 固件路径

厂商固件是 MT6639 系列，不在 `linux-firmware` 里：

```
mediatek/mt7927/WIFI_MT6639_PATCH_MCU_2_1_hdr.bin
mediatek/mt7927/WIFI_RAM_CODE_MT6639_2_1.bin
```

`mt7925/mcu.c` 里按 `is_mt7927()` 切换文件名。固件按厂商打包（`BT_RAM_CODE` 尤其明显），
换主板品牌时建议用对应厂商那份。

## 3. CBTOP remap

不 remap 的话 ROM 阶段的 WFDMA 初始化直接失败。需要在 CONNINFRA 唤醒后做：

- WF / BT 地址映射（HIF 与 CONNINFRA 之间的窗口）
- 片内 CR 访问切到 remap 后的基址

## 4. `mt7927_chip_init()`

比 MT7925 多一段初始化序列：

1. CBInfra RGU 复位
2. MCU own（置位后需等 ROM 释放）
3. 轮询 `ROMCODE_INDEX == 0x1d1e`（MT7927 的 ROM 完成标志）
4. MCIF remap

## 5. RX 环布局

| 环 | MT7925 | MT7927 |
|---|---|---|
| band0 数据 | 4 | 4 |
| MCU_WM（命令响应） | 6 | 6 |
| data2 / MCU_WA | 7 | 7 |

中断使能位相应改为 **BIT(12) / BIT(14) / BIT(15)**。
环数量和 IDX 对不上时表现为：能收 MCU 事件但收不到命令响应，或干脆 DMA 起不来。

## 6. prefetch

MT7927 改成"打包"寄存器写法：`0xf0 ~ 0xfc` 一组，另加
`MT_WFDMA0_GLO_CFG_EXT1 = 0x2b4`。逐条写会丢配置。

## 7. SET_OWN / CLR_OWN 时序

- 首次 CLR_OWN 必须跳过（此时 CBTOP 还没 remap，ROM 初始化必失败）
- SET_OWN / CLR_OWN 收敛到 DMA ring setup **之前**做一次
- `mcu_init` 里不要再重复一次，否则刚配好的 ring / prefetch 会被擦掉

这条是"能加载固件但一发包就挂"的常见原因。

## 8. GLO_CFG 细节

- 补 `ADDR_EXT_EN`（否则 64bit 地址高位丢失）
- 清 `CSR_LBK_RX_Q_SEL_EN`（否则回环模式干扰正常收包）

## 9. FW_CAP

强制 `MT792x_FW_CAP_CNM`，并恢复原始 mac80211 ops 集合，
否则认证阶段用到的 CNM 通路缺失，表现为连不上但扫描正常。

## 10. DBDC

显式调 `mt7925_mcu_set_dbdc()` 打开双频并发。不开的话只有 2.4G 能扫到，
5G 扫描结果为空。

## 11. band_idx

给**固件**看的 `band_idx` 按频段取 0（2.4G）/ 1（5G/6G）：

```c
mvif->mt76.band_idx = (band != NL80211_BAND_2GHZ) ? 1 : 0;
```

ROC grant / abort 也带显式 dbdcband。**但这只影响 MCU 命令与 TXD**，
不能拿去当 WCID 的 `phy_idx` —— 见第 12 条。

## 12. WCID 的 phy_idx 必须指向真实 phy（重要）

`mt76/mac80211.c` 的 `mt76_wcid_cleanup()`：

```c
struct mt76_phy *phy = dev->phys[wcid->phy_idx];
...
spin_lock_bh(&phy->tx_lock);
```

驱动只注册了 `dev->phys[0]`，`dev->phys[1]` 是 NULL。
如果把 `wcid->phy_idx` 跟着上面的 `band_idx` 设成 1，删除 5G 接口时就会在
`&phy->tx_lock`（地址 `0x24`）上空指针崩溃 → 整机黑屏卡死。

正确写法：

```c
mvif->sta.wcid.phy_idx = dev->mphy.band_idx;   /* 恒 0 */
msta->wcid.phy_idx     = dev->mphy.band_idx;   /* 恒 0 */
```

详细事故复盘见 [shutdown-hang.md](shutdown-hang.md)。

## 13. 电源管理

关闭 runtime PM / deep sleep：MT7927 是 WiFi + BT combo，两者共用 CONNINFRA 电源域，
主机侧单方面进 DS 会把蓝牙一起带走（也会让 MCU 命令超时）。

## 14. mac_reset

直接返回 `-EOPNOTSUPP`，需要恢复时重载模块/重启，避免走半成品复位流程。

## 15. 其他顺带修改

- `mt7925/init.c`：EEPROM/EFUSE 解析按 MT7927 的能力位调整（不支持的项目直接跳过，别让 `-EINVAL` 中断初始化）
- `mt7925/mac.c`：TXD 的 `TGID` 字段用 `band_idx`，MT7927 需要按频段区分
- `mt76_connac_mcu.c`：部分命令的 payload 版本号按 MT7927 走

## 16. 验证顺序（建议）

1. `lspci -knn` 确认绑定到 `mt7925e`
2. `dmesg` 确认 `ASIC revision: 79270000` + `WM Firmware Version`
3. `iw dev` 看到接口
4. `iw dev wlpX scan` 扫到 BSS（先 `ip link set up`）
5. `ip link set down/up` 不崩
6. `sudo reboot` 能正常重启
7. 最后再测真实热点关联（认证 + DHCP + ping）
