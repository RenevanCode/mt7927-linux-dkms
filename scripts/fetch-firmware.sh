#!/bin/bash
# 从厂商 Windows 驱动包（zip）中提取 MT7927 WiFi/蓝牙固件
#   sudo ./fetch-firmware.sh /path/to/DRV_WiFi_MTK_MT7925_MT7927_*.zip
set -e

DEST=/lib/firmware/mediatek/mt7927
FILES=(
	WIFI_MT6639_PATCH_MCU_2_1_hdr.bin
	WIFI_RAM_CODE_MT6639_2_1.bin
	BT_RAM_CODE_MT6639_2_1_hdr.bin
)

ZIP="$1"
if [ -z "$ZIP" ] || [ ! -f "$ZIP" ]; then
	echo "用法: sudo $0 <厂商驱动包.zip>"
	echo
	echo "固件不随本仓库分发，请从主板厂商官网或 MediaTek 下载"
	echo "MT7925/MT7927 的 Windows 驱动包，再指向本脚本。"
	exit 1
fi

command -v unzip >/dev/null 2>&1 || { echo "缺少 unzip，请先安装：sudo apt install unzip"; exit 1; }

SUDO=""
[ "$(id -u)" = 0 ] || SUDO=sudo

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "==> 解包 $ZIP"
unzip -q "$ZIP" -d "$TMP"

$SUDO mkdir -p "$DEST"
missing=0
for f in "${FILES[@]}"; do
	# 同名文件可能有多份（不同子目录），取最大的那个
	p=$(find "$TMP" -type f -iname "$f" -printf '%s %p\n' 2>/dev/null | sort -rn | head -1 | cut -d' ' -f2-)
	if [ -n "$p" ]; then
		$SUDO cp -f "$p" "$DEST/$f"
		echo "  + $f ($(stat -c%s "$p") bytes)"
	else
		echo "  ! 未找到 $f"
		missing=1
	fi
done

$SUDO chmod 644 "$DEST"/*.bin 2>/dev/null || true
$SUDO sync

echo
ls -l "$DEST"
if [ "$missing" = 1 ]; then
	echo
	echo "警告：WIFI_* 两个文件必须存在，否则驱动加载会报 -22。"
	exit 1
fi
echo
echo "==> 固件就绪：$DEST"
