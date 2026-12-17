#!/bin/bash
# 卸载 MT7927 驱动（WiFi + 蓝牙）
#   sudo ./uninstall.sh          仅卸载模块，保留固件
#   sudo ./uninstall.sh --purge  连固件一起删除
set -e

PKG_WIFI=mt7927-68
VER_WIFI=1.0
PKG_BT=mt7927-bt
VER_BT=1.0

[ "$(id -u)" = 0 ] || { echo "请用 sudo 运行：sudo $0"; exit 1; }

echo "==> 移除 DKMS 模块"
dkms remove -m "$PKG_WIFI" -v "$VER_WIFI" --all 2>/dev/null || echo "（未找到 $PKG_WIFI/$VER_WIFI，跳过）"
rm -rf "/var/lib/dkms/$PKG_WIFI/$VER_WIFI" "/usr/src/$PKG_WIFI-$VER_WIFI"

dkms remove -m "$PKG_BT" -v "$VER_BT" --all 2>/dev/null || echo "（未找到 $PKG_BT/$VER_BT，跳过）"
rm -rf "/var/lib/dkms/$PKG_BT/$VER_BT" "/usr/src/$PKG_BT-$VER_BT"

depmod -a

if [ "$1" = "--purge" ]; then
	echo "==> 删除固件"
	rm -rf /lib/firmware/mediatek/mt7927
fi

echo "==> 卸载完成，重启后系统将回落到内核自带驱动（如支持）"
