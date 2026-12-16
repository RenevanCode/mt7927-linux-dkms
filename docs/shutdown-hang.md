# 事故复盘：关机 / 重启黑屏卡死（NULL 指针）

## 现象

驱动装好、扫描正常，但：

- `sudo reboot` / 关机 → 黑屏后一直卡住，只能长按电源
- `sudo ip link set wlp3s0 down` → 整机立刻失去响应（ping 全丢、SSH 断、屏幕全黑）
- `sudo systemctl stop NetworkManager` → 同样卡死（NM 停止前会把无线接口 down 掉）

共同点：**都在"删除 5G 接口"这条路径上**。

## 抓证据的过程（可复用）

1. ftrace 函数跟踪（`trace_pipe` 流式抓）定位到 `ip` 进程卡在这条链上：

```
ip → __dev_close_many → dev_deactivate_many → ieee80211_stop → ieee80211_do_stop
   → drv_remove_interface → mt792x_remove_interface → mt76_wcid_cleanup  ← 断在这里
```

2. 挂死太彻底，`dmesg -w` 和 journald 都来不及落盘，改用 **EFI pstore + 自动 panic**：

```bash
echo 1 > /proc/sys/kernel/hardlockup_panic
echo 1 > /proc/sys/kernel/softlockup_panic
echo 10 > /proc/sys/kernel/panic
```

挂死后内核 panic → 重启（10 秒）→ dump 落到 `/sys/fs/pstore/`，
systemd-pstore 又会归档到 `/var/lib/systemd/pstore/<时间戳>/`。

3. 从归档里读到了真正的 Oops：

```
BUG: kernel NULL pointer dereference, address: 0000000000000024
Oops: 0002 [#1] PREEMPT SMP NOPTI
RIP: 0010:_raw_spin_lock_bh+0x17/0x60
Call Trace:
 ? mt76_wcid_cleanup+0xb3/0x270 [mt76]
 ? mt76_connac_mcu_uni_add_dev+0x174/0x1d0 [mt76_connac_lib]
 mt792x_remove_interface+0x149/0x190 [mt792x_lib]
```

## 根因

`mt76_wcid_cleanup()` 的第一行：

```c
struct mt76_phy *phy = dev->phys[wcid->phy_idx];
...
spin_lock_bh(&phy->tx_lock);          /* 偏移 0x24 */
```

移植时为了让固件按频段工作，把 `mvif->mt76.band_idx` 在 5G 下设成了 1，
又顺手把它赋给了 WCID：

```c
mvif->sta.wcid.phy_idx = mvif->mt76.band_idx;   /* 5G → 1 */
msta->wcid.phy_idx     = mvif->mt76.band_idx;   /* 5G → 1 */
```

但驱动只注册了 `dev->phys[0]`，`dev->phys[1] == NULL`：
`&phy->tx_lock` 就等于 `0x0 + 0x24`，于是 `spin_lock_bh` 在 0x24 上自旋 → Oops。

关机时 NetworkManager 停止会 deactivate 无线设备 → 删 5G vif → 必崩，
表现就是"黑屏卡死"。

## 修复

固件用的 `band_idx` 保持不变（MCU 命令、TXD 需要 0/1），
但 WCID 的 `phy_idx` 必须指回真实 phy：

```c
/* mt76/mt7925/main.c */
mvif->sta.wcid.phy_idx = dev->mphy.band_idx;   /* 恒 0 */
msta->wcid.phy_idx     = dev->mphy.band_idx;   /* 恒 0 */
```

修复后：

| 操作 | 结果 |
|---|---|
| `ip link set wlp3s0 down` | 正常返回 |
| `ip link set wlp3s0 up` | 正常 |
| `systemctl reboot` | 正常重启，自动回到系统 |

## 附带教训

- 排查期间我曾误判成"固件不回 MCU 删除命令"、"`.shutdown` teardown 卡死"，
  先后给 `mt792x_stop()`、`mt792x_remove_interface()`、`mt7925_pci_shutdown()`
  打跳过补丁 —— **全部无效**，因为崩溃点在 `mt76_wcid_cleanup()`。
  这些补丁最终都已撤回，仓库里没有残留。
- 一个很隐蔽的坑：手工 `make modules_install` 和 DKMS 会生成两份同名 `.ko`，
  `/lib/modules/$(uname -r)/updates/` 根目录那份会**遮住** `updates/dkms/` 里的新版，
  导致"改了代码不生效"。用 `modinfo -n <mod>` 确认实际解析到的路径。
