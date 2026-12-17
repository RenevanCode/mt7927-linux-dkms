# bt/ —— 蓝牙部分（btusb + btmtk）

源码取自 Linux **6.8** 的 `drivers/bluetooth/`：`btusb.c`、`btmtk.c`、`btmtk.h`，
以及 `btusb.c` 依赖的 `btrtl.h`、`btintel.h`、`btbcm.h`。

MT7927 的蓝牙是 combo 芯片内部的 USB 功能，USB ID 被模组厂写成 **`0489:e10f`**
（Foxconn / Hon Hai 封装，厂商串仍是 `MediaTek Inc.`），所以内核 6.8 不会把它识别成
MediaTek 设备，需要显式打补丁。

## 改动清单（5 处，全部在 btusb.c / btmtk.c）

| # | 文件 | 内容 |
|---|---|---|
| 1 | `btusb.c` 设备表 | 新增 `{ USB_DEVICE(0x0489, 0xe10f), .driver_info = BTUSB_MEDIATEK \| BTUSB_WIDEBAND_SPEECH }`，避免落到通用 `0xe0/0x01/0x01` 条目 |
| 2 | `btusb.c` `btusb_mtk_setup()` | `dev_id` 读到 `0x7927` 或 `0x0000` 时折算为 `0x6639`（芯片 CHIPID 读回 0） |
| 3 | `btusb.c` `btusb_mtk_setup()` | `switch` 增加 `case 0x6639`，固件名 `mediatek/mt7927/BT_RAM_CODE_MT6639_2_%x_hdr.bin`；并打印实际文件名便于排障 |
| 4 | `btusb.c` `btusb_mtk_reset()` | MT7925 的复位分支扩展为 `0x7925 \|\| 0x6639` |
| 5 | `btmtk.c` `btmtk_setup_firmware_79xx()` | 新增 `_ex` 版本带 `dev_id`：MT6639 只下发 `dlmode byte0 == 0x01` 的 section（9 段里下发 5 段），其余段会让芯片卡死；原 3 参数函数保留为包装 |

此外，把上游后来删掉的 `hdev->dev_type` / `HCI_AMP` / `HCI_QUIRK_VALID_LE_STATES`
相关代码去掉了，否则在较新的 6.8 头文件上编译不过。

移植过程、固件段表和踩坑见 [`../docs/bt-support.md`](../docs/bt-support.md)。
