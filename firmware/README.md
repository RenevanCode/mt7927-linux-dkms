# firmware/

固件**不放在本仓库**里，避免再分发闭源二进制。

运行时需要放到 `/lib/firmware/mediatek/mt7927/`：

```
WIFI_MT6639_PATCH_MCU_2_1_hdr.bin
WIFI_RAM_CODE_MT6639_2_1.bin
BT_RAM_CODE_MT6639_2_1_hdr.bin      # 蓝牙用，WiFi 不需要
```

获取方式（二选一）：

1. **主板/整机厂商官网**的 WiFi 驱动包 —— 推荐，固件按厂商打包，匹配度最好
2. MediaTek 的 MT7925/MT7927 通用驱动包

拿到 zip 后用脚本提取：

```bash
sudo ./scripts/fetch-firmware.sh /path/to/DRV_WiFi_MTK_MT7925_MT7927_*.zip
```

脚本会在压缩包里按文件名搜索（同名多份时取最大的一份），
释放到 `/lib/firmware/mediatek/mt7927/` 并 `sync`。

> 本目录留空即可，仅用于本地放固件（已在 `.gitignore` 中排除 `*.bin`）。
