# 排障

先跑 `sudo ./scripts/verify.sh <接口名>`，它会逐项检查绑定、模块来源、固件、扫描。

## 驱动没加载 / 没有 `wlp3s0`

```bash
lspci -knn | grep -A3 14c3:7927
sudo dmesg | grep -iE 'mt7925|mt7927'
```

常见日志与含义：

| 日志 | 原因 |
|---|---|
| `Direct firmware load ... failed with error -22` | 固件缺失 / 文件为空（见下） |
| `probe ... failed with error -2` | 同上，找不到固件 |
| 完全没有 `14c3:7927` 的 `Kernel driver in use` | 不是本驱动版本，或设备没被识别 |
| `MT7927 raw CHIPID=0x0000, forcing 0x7927` + `ASIC revision: 79270000` | 正常 |

### 固件被写成 0 字节

硬断电（长按电源）时有概率把刚写入的固件冲成 0 字节：

```bash
ls -l /lib/firmware/mediatek/mt7927/
# 出现 0 字节文件 → 重新执行 fetch-firmware.sh，然后 sync
sudo ./scripts/fetch-firmware.sh /path/to/vendor.zip
sudo sync
```

### 两份同名模块互相遮蔽

手工 `make modules_install` 与 DKMS 会分别产出 `.ko`：

```
/lib/modules/$(uname -r)/updates/*.ko          ← 手工装的，会遮住下面那份
/lib/modules/$(uname -r)/updates/dkms/*.ko     ← DKMS 装的
```

确认实际生效的是哪一份：

```bash
modinfo -n mt7925e
```

清理手工残留（只删本驱动，别动 nvidia / r8126 等）：

```bash
cd /lib/modules/$(uname -r)/updates
sudo rm -f mt76.ko mt76-connac-lib.ko mt792x-lib.ko \
           mt7921-common.ko mt7921e.ko mt7925-common.ko mt7925e.ko
sudo depmod -a
```

## 能扫描但连不上

- 确认 `iw reg get` 的 country 设置，6GHz 受法规域限制
- 5G 扫不到时检查 DBDC 是否真的打开（`iw phy` 里应有两个 band 的能力）
- 只验证过 WiFi；**蓝牙未适配**，`btusb` 会认到设备但固件不匹配

## `wlp3s0` 显示 `NO-CARRIER`

未关联热点时的正常状态。注意 `iw dev wlpX scan` 需要接口已经 `up`：

```bash
sudo ip link set wlp3s0 up
sudo iw dev wlp3s0 scan | head
```

## 重启/关机卡死

历史版本出现过（根因见 [shutdown-hang.md](shutdown-hang.md)），当前版本已修复。
如果仍复现，用 pstore 抓栈：

```bash
echo 1 | sudo tee /proc/sys/kernel/hardlockup_panic
echo 1 | sudo tee /proc/sys/kernel/softlockup_panic
echo 10 | sudo tee /proc/sys/kernel/panic
# 复现后机器会自动 panic + 重启，dump 在：
sudo ls -lt /var/lib/systemd/pstore/ | head
```

## 不建议热卸载

```bash
# 不推荐
sudo modprobe -r mt7925e
```

改配置、换版本、卸载，请直接 `reboot`。
