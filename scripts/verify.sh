#!/bin/bash
# 安装后自检：驱动绑定 / 模块来源 / 固件 / 扫描
set -u

IFACE=${1:-wlp3s0}
ok=0
fail=0

chk() { # chk <描述> <结果:0成功>
	if [ "$2" = 0 ]; then
		echo "  [ OK ] $1"
		ok=$((ok+1))
	else
		echo "  [FAIL] $1"
		fail=$((fail+1))
	fi
}

echo "== 1. 设备与驱动绑定"
out=$(lspci -knn 2>/dev/null | grep -A3 '14c3:7927')
echo "$out" | sed 's/^/    /'
echo "$out" | grep -q 'Kernel driver in use: mt7925e'
chk "14c3:7927 已绑定 mt7925e" $?

echo "== 2. 模块来源（应为 updates/dkms）"
src=$(modinfo -n mt7925e 2>/dev/null)
echo "    $src"
echo "$src" | grep -q 'updates/dkms'
chk "mt7925e 来自 DKMS 安装路径" $?

echo "== 3. 固件"
for f in WIFI_MT6639_PATCH_MCU_2_1_hdr.bin WIFI_RAM_CODE_MT6639_2_1.bin; do
	sz=$(stat -c%s "/lib/firmware/mediatek/mt7927/$f" 2>/dev/null || echo 0)
	echo "    $f  $sz bytes"
	[ "$sz" -gt 1000 ]
	chk "固件 $f 大小正常" $?
done

echo "== 4. 接口"
ip -br link show "$IFACE" 2>/dev/null | sed 's/^/    /'
ip link show "$IFACE" >/dev/null 2>&1
chk "接口 $IFACE 存在" $?

echo "== 5. 内核日志中的固件版本"
sudo dmesg 2>/dev/null | grep -E 'mt7925e.*(WM Firmware Version|ASIC revision)' | tail -2 | sed 's/^/    /'
sudo dmesg 2>/dev/null | grep -q 'mt7925e.*WM Firmware Version'
chk "固件已加载" $?

echo "== 6. 扫描（会临时拉起接口）"
sudo ip link set "$IFACE" up 2>/dev/null
sleep 1
n=$(sudo iw dev "$IFACE" scan 2>/dev/null | grep -c '^BSS')
echo "    扫到 $n 个 BSS"
[ "$n" -gt 0 ]
chk "可以扫描到无线网络" $?

echo "== 7. 蓝牙模块来源"
for m in btusb btmtk; do
	p=$(modinfo -n "$m" 2>/dev/null)
	echo "    $p"
	echo "$p" | grep -q 'updates/dkms'
	chk "$m 来自 DKMS 安装路径" $?
done

echo "== 8. 蓝牙控制器"
hciconfig hci0 2>/dev/null | head -4 | sed 's/^/    /'
hciconfig hci0 2>/dev/null | grep -q 'UP RUNNING'
chk "hci0 处于 UP RUNNING" $?
sudo dmesg 2>/dev/null | grep -q 'Device setup in'
chk "蓝牙初始化完成（Device setup）" $?

echo
echo "结果：$ok 项通过，$fail 项失败"
[ "$fail" = 0 ] || echo "失败项请参考 docs/troubleshooting.md"
exit 0
