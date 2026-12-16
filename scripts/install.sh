#!/bin/bash
# 安装 MT7927 驱动（DKMS）
set -e

PKG=mt7927-68
VER=1.0
SRC=$(cd "$(dirname "$0")/.." && pwd)
FW=/lib/firmware/mediatek/mt7927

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
	echo "固件缺失（$FW）。请先运行："
	echo "  sudo $SRC/scripts/fetch-firmware.sh /path/to/vendor-driver.zip"
	exit 1
fi

echo "==> 部署源码到 /usr/src/$PKG-$VER"
install -d "/usr/src/$PKG-$VER"
rm -rf "/usr/src/$PKG-$VER/mt76"
cp -a "$SRC/mt76" "/usr/src/$PKG-$VER/"
cp "$SRC/dkms.conf" "/usr/src/$PKG-$VER/"

echo "==> DKMS 构建与安装（内核 $(uname -r)）"
dkms remove -m "$PKG" -v "$VER" --all >/dev/null 2>&1 || true
dkms add     -m "$PKG" -v "$VER"
dkms build   -m "$PKG" -v "$VER"
dkms install -m "$PKG" -v "$VER" --force
depmod -a

echo
echo "==> 完成。请重启生效：sudo reboot"
echo "    重启后自检：sudo $SRC/scripts/verify.sh"
