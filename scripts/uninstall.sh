#!/bin/bash
# 卸载 MT7927 驱动
#   sudo ./uninstall.sh          仅卸载模块，保留固件
#   sudo ./uninstall.sh --purge  连固件一起删除
set -e

PKG=mt7927-68
VER=1.0

[ "$(id -u)" = 0 ] || { echo "请用 sudo 运行：sudo $0"; exit 1; }

echo "==> 移除 DKMS 模块"
dkms remove -m "$PKG" -v "$VER" --all 2>/dev/null || echo "（未找到已安装的 $PKG/$VER，跳过）"
rm -rf "/usr/src/$PKG-$VER"
depmod -a

if [ "$1" = "--purge" ]; then
	echo "==> 删除固件"
	rm -rf /lib/firmware/mediatek/mt7927
fi

echo "==> 卸载完成，重启后系统将回落到内核自带驱动（如支持）"
