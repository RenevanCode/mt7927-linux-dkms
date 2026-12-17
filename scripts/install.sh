#!/bin/bash
# 安装 MT7927 驱动（DKMS）：WiFi + 蓝牙
#   sudo ./install.sh             安装 WiFi 与蓝牙
#   sudo ./install.sh --wifi-only 只安装 WiFi
set -e

PKG_WIFI=mt7927-68
VER_WIFI=1.0
PKG_BT=mt7927-bt
VER_BT=1.0

SRC=$(cd "$(dirname "$0")/.." && pwd)
FW=/lib/firmware/mediatek/mt7927
WITH_BT=yes

[ "$1" = "--wifi-only" ] && WITH_BT=no

[ "$(id -u)" = 0 ] || { echo "请用 sudo 运行：sudo $0"; exit 1; }

command -v dkms >/dev/null 2>&1 || {
	echo "缺少 dkms，请先安装：sudo apt install dkms build-essential linux-headers-\$(uname -r)"
	exit 1
}

[ -d "/lib/modules/$(uname -r)/build" ] || {
	echo "缺少内核头文件，请先安装：sudo apt install linux-headers-$(uname -r)"
	exit 1
}

if [ ! -s "$FW/WIFI_RAM_CODE_MT6639_2_1.bin" ] || [ ! -s "$FW/WIFI_MT6639_PATCH_MCU_2_1_hdr.bin" ]; then
	echo "WiFi 固件缺失（$FW）。请先运行："
	echo "  sudo $SRC/scripts/fetch-firmware.sh /path/to/vendor-driver.zip"
	exit 1
fi

echo "==> 部署 WiFi 源码到 /usr/src/$PKG_WIFI-$VER_WIFI"
install -d "/usr/src/$PKG_WIFI-$VER_WIFI"
rm -rf "/usr/src/$PKG_WIFI-$VER_WIFI/mt76"
cp -a "$SRC/mt76" "/usr/src/$PKG_WIFI-$VER_WIFI/"
cp "$SRC/dkms.conf" "/usr/src/$PKG_WIFI-$VER_WIFI/"

echo "==> WiFi：DKMS 构建与安装（内核 $(uname -r)）"
dkms remove -m "$PKG_WIFI" -v "$VER_WIFI" --all >/dev/null 2>&1 || true
rm -rf "/var/lib/dkms/$PKG_WIFI/$VER_WIFI"
dkms add     -m "$PKG_WIFI" -v "$VER_WIFI"
dkms build   -m "$PKG_WIFI" -v "$VER_WIFI"
dkms install -m "$PKG_WIFI" -v "$VER_WIFI" --force
depmod -a

if [ "$WITH_BT" = yes ]; then
	if [ ! -s "$FW/BT_RAM_CODE_MT6639_2_1_hdr.bin" ]; then
		echo
		echo "==> 跳过蓝牙：缺少 $FW/BT_RAM_CODE_MT6639_2_1_hdr.bin"
		echo "    补齐后重新运行本脚本即可（WiFi 已装好，不会重复构建）"
	else
		echo "==> 部署蓝牙源码到 /usr/src/$PKG_BT-$VER_BT"
		install -d "/usr/src/$PKG_BT-$VER_BT"
		rm -rf "/usr/src/$PKG_BT-$VER_BT/bt"
		cp -a "$SRC/bt" "/usr/src/$PKG_BT-$VER_BT/"
		cp "$SRC/dkms-bt.conf" "/usr/src/$PKG_BT-$VER_BT/dkms.conf"

		echo "==> 蓝牙：DKMS 构建与安装"
		dkms remove -m "$PKG_BT" -v "$VER_BT" --all >/dev/null 2>&1 || true
		rm -rf "/var/lib/dkms/$PKG_BT/$VER_BT"
		dkms add     -m "$PKG_BT" -v "$VER_BT"
		dkms build   -m "$PKG_BT" -v "$VER_BT"
		dkms install -m "$PKG_BT" -v "$VER_BT" --force
		depmod -a
	fi
fi

echo
echo "==> 完成。请重启生效：sudo reboot"
echo "    重启后自检：sudo $SRC/scripts/verify.sh"
