# 蓝牙（BT 5.4）适配记录

MT7927 的 WiFi 走 PCIe（`mt7925e`），蓝牙走芯片内部的 **USB** 功能，两套驱动完全独立。
本仓库的 `mt7925e` 能跑，不代表蓝牙能用。

## 硬件识别

```
usb 1-14: New USB device found, idVendor=0489, idProduct=e10f
usb 1-14: Product: Wireless_Device
usb 1-14: Manufacturer: MediaTek Inc.
```

USB ID 是模组厂的 `0489:e10f`（Foxconn / Hon Hai 封装），不是常见的 `0e8d:*`，
所以 6.8 内核的 `btusb` 不认识它；同一设备的 PCI 侧仍是 `14c3:7927`。

未打补丁时的现象：

```
Bluetooth: hci0: Opcode 0x0c03 failed: -16          # HCI_Reset 返回 EBUSY
hciconfig: BD Address 00:00:00:00:00:00, DOWN        # 控制器停在 ROM 态
bluetoothctl show → No default controller available
```

## 需要的改动

见 [`bt/README.md`](../bt/README.md) 的 5 处改动表。两个关键点：

1. **设备 ID 与固件名**：`0489:e10f` 要显式挂 `BTUSB_MEDIATEK`；芯片寄存器读回的
   `dev_id` 是 `0x0000`，要折算成 `0x6639` 才能匹配固件名
   `mediatek/mt7927/BT_RAM_CODE_MT6639_2_1_hdr.bin`
2. **section 过滤**：`BT_RAM_CODE_MT6639_2_1_hdr.bin` 里有 9 个 section，只有 5 个
   是蓝牙需要下发的：

| # | sectype | 下载地址 | 大小 | dlmode | 处理 |
|---|---|---|---|---|---|
| 0 | 0x00010002 | 0xe0900000 | 64,256 | 0x00000101 | 下发 |
| 1 | 0x00010002 | 0x00900000 | 53,824 | 0x00000101 | 下发 |
| 2 | 0x00030002 | 0xe0917800 | 131,008 | 0x00000101 | 下发 |
| 3 | 0x00030002 | 0x0090fc00 | 177,472 | 0x00000101 | 下发 |
| 4 | 0x00030002 | 0x00941000 | 61,760 | 0x00010101 | 下发 |
| 5 | 0x00030002 | 0x00941000 | 55,104 | 0x00020100 | 跳过 |
| 6 | 0x00030002 | 0x00a00000 | 32,704 | 0x00800100 | 跳过 |
| 7 | 0x00030002 | 0x00a0a000 | 111,488 | 0x00810100 | 跳过 |
| 8 | — | — | 0 | — | 空段 |

规则就是 `dlmode & 0xff == 0x01` 才下发。不加过滤时，下发到非蓝牙段会让芯片
崩溃并输出 coredump：

```
Bluetooth: hci0: Mediatek coredump end
Bluetooth: hci0: Execution of wmt command timed out
Bluetooth: hci0: Failed to send wmt func ctrl (-110)
```

## 最坑的一点：失败后芯片会卡在 USB 层

固件下载一旦失败，芯片停在异常态，**不再响应 USB 枚举**：

```
usb 1-14: device descriptor read/64, error -110
usb 1-14: device not accepting address 7, error -62
```

此时 `modprobe -r btusb` / `modprobe btusb`、sysfs 的 unbind/bind、USB reset 全部无效，
任何重新初始化都会 `Failed to get device id (-110)`。**唯一恢复方式是彻底断电**
（关机后断开电源或关排插 10 秒以上，普通 `reboot` 不切断模块 3.3V 供电）。

这也解释了排查过程中的一个假象：第一次带过滤的补丁装好后仍然失败，因为芯片还是上一轮
崩溃留下的挂死状态；断电重启后一次就通了。

## 成功时的日志

```
Bluetooth: hci0: MTK firmware: mediatek/mt7927/BT_RAM_CODE_MT6639_2_1_hdr.bin
Bluetooth: hci0: HW/SW Version: 0x00000000, Build Time: 20250606201235
Bluetooth: hci0: MT6639 sections: 9 total, 5 downloaded, 3 skipped
Bluetooth: hci0: Device setup in 357218 usecs
Bluetooth: hci0: AOSP extensions version v1.00

hci0:   BD Address: 14:AC:60:F9:C2:72  ACL MTU: 1021:8  SCO MTU: 240:8
        UP RUNNING
        HCI Version: (0xd)   # BT 5.4
        Manufacturer: MediaTek, Inc. (70)
```

冷启动与 `systemctl reboot` 均验证通过（setup 耗时 0.4~1.7 秒）。

## 遗留小问题

- `HCI Enhanced Setup Synchronous Connection command is advertised, but not supported`
  只是 mSBC 宽带语音（高清通话）未协商，普通蓝牙音频/键鼠/传输不受影响
- 蓝牙音频、BLE 外设等实际配对场景尚未逐一验证
