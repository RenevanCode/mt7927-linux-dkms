# 源码来源

本目录是 **Linux 6.8 内核 `drivers/net/wireless/mediatek/mt76/` 的源码副本**，
仅保留编译 MT7925/MT7927 所需的部分（`mt76x02_*`、`usb`、`sdio` 等文件保留但未参与编译，
见 `Kbuild`）。

在此基础上做了 MT7927（Filogic 380）支持移植。改动的文件：

```
mt76/mt7925/pci.c           设备表加入 14c3:7927；probe/shutdown
mt76/mt7925/init.c          MT7927 初始化序列、chip_init、EEPROM 解析
mt76/mt7925/mcu.c           固件路径、MCU 命令差异
mt76/mt7925/mac.c           TXD/RXD 字段、band_idx 处理
mt76/mt7925/main.c          band_idx、WCID phy_idx（关机崩溃修复）、DBDC
mt76/mt7925/regs.h          新增寄存器定义
mt76/mt792x_core.c          CBTOP remap、RX 环/中断位、prefetch
mt76/mt792x_dma.c           ring 配置
mt76/mt792x.h               is_mt7927()、能力位
mt76/mt76_connac_mcu.c      部分命令 payload 差异
mt76/Kbuild                 仅编译所需模块
```

逐条说明见 [`../docs/porting-notes.md`](../docs/porting-notes.md)。

> 想对比官方源码：`apt source linux` 或下载 kernel.org 的 `linux-6.8`，
> 再与本目录 `diff -ru` 即可得到完整补丁。
