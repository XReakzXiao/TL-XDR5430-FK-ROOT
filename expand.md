# 扩展说明

本文说明本项目在不刷机的情况下，通过替换路由器覆盖层文件实现的两项扩展：锁 160MHz 与手动指定发射功率。操作前请先按 [README.md](README.md) 取得 root 权限，并确认设备为 TL-XDR5430易展版 V3.0、固件为 1.0.8 Build 240624 Rel.66504。

本仓库只提供增量替换文件和操作说明，不提供整机固件或刷机包。

## 目录

- [一、锁 160MHz](#一锁-160mhz)
- [二、手动指定 dBm](#二手动指定-dbm)
- [三、不刷机替换文件](#三不刷机替换文件)
- [四、已知限制](#四已知限制)

## 一、锁 160MHz

### 1. 原有校验与运行时补丁

官方 1.0.8 固件的 `/bin/dms` 中，`IsBandWidthLegal()` 位于虚拟地址 `0x35A7E4`。该函数对 5GHz 频段只接受 `bandwidth` 不大于 3 的配置；网页枚举中 `bandwidth=5` 才代表 160MHz，因此直接向网页配置写入 160MHz 会被校验拒绝。

本项目不修改只读的 `/bin/dms`，而是在每次启动 DMS 时把它复制到内存盘 `/tmp/dms`，再修改副本：

- 原始指令位于文件偏移 `0x35A7F4`，共 4 字节：`03 00 51 E3`，即 `cmp r1,#3`。
- `/etc/dms-160.patch` 是 4 字节的 `05 00 51 E3`，即 `cmp r1,#5`。
- `/etc/init.d/dms` 负责：
  - 复制 `/bin/dms` 到 `/tmp/dms`；
  - 用 `dd` 把补丁写入 `/tmp/dms` 的偏移 `3516404`；
  - 以补丁版启动 DMS。
- 复制、写入或启动失败时，启动脚本会回退到 `/bin/dms`，避免管理服务完全不可用。

补丁前的 `/bin/dms` 摘要：

```text
MD5    91e629d2198337aead6ddd365c244097
大小   5,632,552 字节
```

补丁后的运行时 `/tmp/dms` 摘要：

```text
MD5    2f77b404da441bf92b3ae8f598c67b5d
```

### 2. 页面变化

无线设置页面 `/web/pc/WlanNetwork2Band.htm` 和备用页面 `/web/pc/WlanNetwork2BandBS.htm` 已调整为：

- 5GHz 频宽下拉列表新增 `160MHz` 选项，对应底层 `bandwidth=5`。
- 保留“查看当前协商速度”按钮和结果表。
- 点击按钮后约延迟 1 秒读取底层实际状态；读取期间按钮禁用，约 1 秒内不能重复点击，不显示“读取中”等加载提示。
- 显示结果来自驱动实际状态，不是网页中保存的配置值。

读取逻辑由 `/etc/wlan_nego.sh` 完成：

- 用 `iw dev wifi0 info` 与 `iw dev wifi1 info` 读取 2.4GHz、5GHz 的实际频宽。
- 用 `iwconfig ath0` 与 `iwconfig ath1` 读取实际工作模式。

网页通过局域网辅助程序 `/usr/sbin/wlannego` 的只读接口 `http://192.168.5.2:8099/wlan_nego` 获取结果（路由器地址不同时替换 IP）。该程序只绑定 `br-lan`，不参与公网转发。

### 3. 启用与验证

完成第三部分的文件替换并重启后，按以下步骤启用：

1. 打开路由器后台，进入无线设置中的 5GHz 设置。
2. 信道选择 `36`。
3. 工作模式选择支持 802.11ax 的选项。
4. 频宽选择 `160MHz`，保存并应用。
5. 进入无线设置页面，点击“查看当前协商速度”。页面约 1 秒后显示实际结果。本机实测结果：

   ```text
   5GHz 信道 36（5180 MHz）
   实际频宽 160 MHz
   中心频率 5250 MHz
   实际模式 IEEE 802.11axa
   2.4GHz 实际频宽 40 MHz
   实际模式 IEEE 802.11ng
   ```

   示例截图：

   ![无线设置页面的“查看当前协商速度”示例：2.4G 为 40MHz，5G 为 160MHz](images/wireless-160mhz.png)

6. 也可以通过 SSH 检查实际状态：

   ```sh
   iw dev wifi1 info | grep -E 'channel|width|center1'
   iwconfig ath1 | grep -E 'IEEE|Tx-Power'
   md5sum /tmp/dms /bin/dms
   ps w | grep -E '/tmp/dms|wlannego|wlan_power_guard'
   ```

   `/tmp/dms` 的 MD5 应为 `2f77b404da441bf92b3ae8f598c67b5d`，`/bin/dms` 应保持为 `91e629d2198337aead6ddd365c244097`。

重启后可能先以 80MHz 启动，经过 DFS PreCAC 后自动升到 160MHz，实测约需 1 至 2.5 分钟。不同地区法规、雷达检测、信道占用和客户端能力都会影响最终协商结果，因此 160MHz 是“允许并优先使用 160MHz”，并不保证任何环境下始终维持 160MHz。

## 二、手动指定 dBm

### 1. 页面操作步骤

插件页面 `/autoPlugin/wlanPower/wlanPower.htm` 的“信号强度调节”包含四个选项：

| 选项 | 作用 |
|---|---|
| 节能 | 预设 24 dBm |
| 常规 | 预设 27 dBm |
| 增强 | 预设 30 dBm |
| 手动 | 输入 24 至 30 的整数 dBm，自行指定 |

使用时按以下步骤操作：

1. 打开路由器后台的“应用管理”，进入“信号强度调节”。
2. 如要自行指定功率，点击“手动”输入框，填写 `24` 至 `30` 之间的整数。
3. 点击“查看当前发射功率”按钮左侧的“确定”按钮，或者按回车。
4. 设置成功后，“确定”按钮会短暂显示“已设置”，约 1.5 秒后恢复为“确定”；“手动”选项保持高亮，输入框显示实际生效的 dBm 值。
5. 点击“查看当前发射功率”，约等待 1 秒后读取并显示底层 `iwconfig` 的实际值，例如 `30 dBm`。读取期间按钮禁用，约 1 秒内不能再次点击；2.4GHz 与 5GHz 数值不同时分别显示。
6. 输入超出 24 至 30 时会提示“请输入 24 到 30 之间的整数”。输入框失焦不会自动提交，点击节能、常规或增强会退出并清除手动模式。

示例截图：

![信号强度调节页面示例：节能、常规、增强、手动输入与确定按钮](images/signal-power.png)

页面只使用 dBm，不显示其他功率单位或换算值。

### 2. 后端与持久化

辅助程序 `/usr/sbin/wlannego` 是 ARM 静态程序，监听 8099 并绑定 `br-lan`，提供以下接口：

- `/wlan_nego`：读取实际频宽与工作模式。
- `/wlan_power`：读取 2.4GHz、5GHz 当前发射功率和手动状态。
- `/wlan_power_state`：读取手动模式状态。
- `/wlan_power_set/<24..30>?k=<令牌>`：写入手动功率。
- `/wlan_power_auto/<24|27|30>?k=<令牌>`：应用预设并清除手动状态。

写接口需要网页内嵌的令牌。该服务只应留在可信局域网内，不要映射到公网。

手动模式的持久化方式：

- `/etc/wlan_power.sh set <dBm>` 校验 24 至 30 的整数后写入 `/etc/wlan_power_manual`，并通过 `iwconfig ath0 txpower`、`iwconfig ath1 txpower` 应用。
- `/etc/wlan_power.sh auto <24|27|30>` 删除 `/etc/wlan_power_manual` 并应用预设。
- `/etc/wlan_power_guard.sh` 每 5 秒读取 `/etc/wlan_power_manual`。如果无线配置重载、驱动重启或其它操作把功率改掉，守护脚本会把 `ath0`、`ath1` 重新写回手动目标值。
- `/etc/init.d/wlannego` 同时启动辅助程序和守护脚本；开机时由 `/etc/rc.d/S90wlannego` 调用。因此手动设置重启后仍会生效，直到用户切换回三档预设或删除手动状态文件。

### 3. 上限说明

该机型的无线驱动和硬件实测最高可用设置为 **30 dBm**。最终可调范围为 **24 至 30 dBm**，前端与后端都会拒绝 23、31、36 等范围外数值。若填写 30，读到的是 30 dBm；实际无线芯片、信道、法规和固件状态仍可能影响底层最终行为，界面以 `iwconfig` 回读值为准。

### 4. 周期读取与 Flash 写入说明

- `wlan_power_guard.sh` 每 5 秒只检查 `/etc/wlan_power_manual` 是否存在并读取其中的目标值，不会周期性重写该文件。只有检测到 `ath0`、`ath1` 当前发射功率与目标值不一致时，才调用 `iwconfig` 重新设置驱动；驱动设置保存在运行内存中，不写入 Flash。
- `/etc/init.d/dropbear` 的守护循环每 5 秒检查并刷新内存中的 iptables 规则和 `/tmp` 下的 PID 文件，不写覆盖层。仓库中修改过的两个无线页面只在用户打开页面或点击按钮时发起读取请求，没有设置周期性轮询；点击后的 1 秒和 1.5 秒延时也都是一次性定时器。
- `/var` 指向内存盘 `/tmp`。DMS 的运行时副本 `/tmp/dms`、PID 文件、系统日志以及 DMS 核心转储路径都在 `/tmp`（tmpfs）中；相关挂载使用 `noatime`。原厂的 `service-recover` 每 3 秒检查 DMS 进程与 `/tmp/dms_pid`，同样只读取内存状态，不写 Flash。
- 真正写入 `mtd7` 的时机是初次部署、保存路由器配置、手动功率点击“确定”、切换功率预设、恢复出厂设置等用户操作。没有这些操作时，守护脚本不会周期性地写入或擦除 Flash。

## 三、不刷机替换文件

### 1. 替换前提

- 已按 [README.md](README.md) 取得 root 权限，SSH 能正常登录。
- 确认设备为 TL-XDR5430易展版 V3.0，固件为 1.0.8 Build 240624 Rel.66504。
- 所有文件都写入覆盖层 `/tmp/overlay/root` 对应的 `mtd7`（JFFS2），不写入内核或只读 SquashFS，也不需要刷机；正常重启后仍然存在。
- 不要覆盖 `/bin/dms`。该文件必须保持原厂只读版本，启动脚本只给 `/tmp/dms` 副本打补丁。
- 不要把 `增量/files/` 直接覆盖到其他型号、其他硬件版本或其他固件版本。

### 2. 增量文件清单

`增量/files/` 内的路径与路由器根目录一一对应。仓库只包含下列增量文件：

| 类别 | 目标路径 | 权限 | 大小（字节） | MD5 | 作用 |
|---|---|---:|---:|---|---|
| 扩展 | `/usr/sbin/wlannego` | 755 | 12,492 | `848d90e4ff06908faf4f23a99424f750` | 协商状态与功率辅助程序 |
| 扩展 | `/etc/init.d/wlannego` | 755 | 767 | `65326fc2506f28b40067f3169805aed3` | 启动辅助程序与守护脚本 |
| 扩展 | `/etc/wlan_nego.sh` | 755 | 828 | `b9150732ba4d8dc73ef343d367fa11ae` | 读取实际频宽与模式 |
| 扩展 | `/etc/wlan_power.sh` | 755 | 2,550 | `9c38fae72fd6fce5df5304d1f1d37382` | 校验、应用和查询 dBm |
| 扩展 | `/etc/wlan_power_guard.sh` | 755 | 904 | `9ad85e94fccb4fcbf253e8010044aeda` | 每 5 秒回写手动 dBm |
| 扩展 | `/etc/init.d/dms` | 755 | 985 | `b894c8903b8d2c8d504f54967d01ce65` | 运行时给 DMS 副本打补丁 |
| 扩展 | `/etc/dms-160.patch` | 644 | 4 | `dfcb127cc0fc94aef07d47f77cd843f9` | 4 字节 160MHz 校验补丁 |
| 扩展 | `/autoPlugin/wlanPower/wlanPower.htm` | 644 | 31,313 | `3c40ec3044e066c8c1b67d635ec7a791` | 信号强度调节插件页面 |
| 扩展 | `/web/pc/WlanNetwork2Band.htm` | 755 | 69,784 | `c33ebab56257d4774d7ac2df72561f94` | 主无线设置页面 |
| 扩展 | `/web/pc/WlanNetwork2BandBS.htm` | 755 | 65,473 | `55efbcc8f701c2993a1a796409204018` | 备用无线设置页面 |
| 基础 | `/usr/sbin/dropbearmulti` | 755 | 587,984 | `c83b037cb48139035b5975d3f3841c70` | Dropbear v2020.81 多合一程序 |
| 基础 | `/etc/init.d/dropbear` | 755 | 2,088 | `53dc6409df88e281961e5b7d07be46b5` | SSH 启动脚本 |
| 基础 | `/etc/profile` | 755 | 654 | `8e303bd0cb6d00fd7be1e71af3e672f9` | 已停用受限 psh 的登录脚本 |

完整 SHA-256 和逐文件说明见 `增量/文件清单.md`。`/etc/passwd`、`/etc/shadow`、SSH 主机私钥不在仓库中公开提供，请按 [README.md](README.md) 自行生成；也请不要上传自己设备上的这些文件。

如果修改过 `增量/files/etc/init.d/dropbear` 中的 LAN IP 或网段，该文件的 MD5 会变化，这是预期情况。

### 3. 备份原厂网页和 DMS 启动文件

以下步骤在 SSH 登录后的路由器上执行。先备份本仓库会覆盖的原厂文件：

```sh
mkdir -p /root/tpcfg-backup
tar -cf /root/tpcfg-backup/web-files.tar \
  /etc/init.d/dms \
  /web/pc/WlanNetwork2Band.htm \
  /web/pc/WlanNetwork2BandBS.htm \
  /autoPlugin/wlanPower/wlanPower.htm
```

如果设备上已经存在 `/usr/sbin/wlannego` 或其它将被覆盖的旧文件，也请自行保存原文件，以便回退。

### 4. 上传增量文件

从电脑上下载或克隆本仓库后，在**电脑本地**进入仓库根目录（即能看到 `增量`、`README.md` 和 `expand.md` 的目录）。使用下面的 `tar` 通过 SSH 管道把增量文件上传到路由器。Windows 建议使用 cmd 或 Git Bash，不建议使用把管道数据转成文本的旧版 PowerShell；目录路径含空格或中文且终端无法识别时，请先切换到仓库根目录或改用 Git Bash。

```sh
tar -C 增量/files -cf - . | ssh -p 2222 root@192.168.5.2 "tar -xf - -C /"
```

如果路由器地址不是 `192.168.5.2`，请替换命令中的 IP。命令会按 `增量/files/` 的相对路径把文件解压到路由器的 `/`，例如 `etc/init.d/dms` 对应 `/etc/init.d/dms`。执行时会提示输入 root 密码；输入 [README.md](README.md) 中自己设置的密码。

命令正常结束后不会覆盖 `/bin/dms`，也不会修改其它没有列出的文件。

### 5. 设置权限、启动链接并重启

使用 SSH 登录路由器：

```sh
ssh -p 2222 root@192.168.5.2
```

在路由器的 SSH 会话中逐行执行下面的权限设置：

```sh
chmod 755 /usr/sbin/wlannego /etc/init.d/wlannego /etc/wlan_nego.sh
chmod 755 /etc/wlan_power.sh /etc/wlan_power_guard.sh
chmod 755 /etc/init.d/dms /web/pc/WlanNetwork2Band.htm /web/pc/WlanNetwork2BandBS.htm
chmod 644 /etc/dms-160.patch /autoPlugin/wlanPower/wlanPower.htm
chmod 755 /usr/sbin/dropbearmulti /etc/init.d/dropbear /etc/profile
```

创建两个开机启动链接，并检查 Dropbear 启动脚本：

- `/etc/rc.d/S90wlannego` 指向 `../init.d/wlannego`。
- `/etc/rc.d/S99zdropbear` 指向 `/etc/init.d/dropbear`。

确认第 2 节的基础文件已按 [README.md](README.md) 设置好 root 密码并生成主机密钥后，执行：

```sh
ln -sf ../init.d/wlannego /etc/rc.d/S90wlannego
ln -sf /etc/init.d/dropbear /etc/rc.d/S99zdropbear
sync
reboot
```

路由器会断开 SSH 连接并重启。等待路由器恢复后，再通过网页或 SSH 继续配置。

### 6. 部署后的核对

SSH 重新登录后，可执行下面的命令核对文件：

```sh
md5sum /usr/sbin/wlannego /etc/init.d/wlannego /etc/wlan_nego.sh
md5sum /etc/wlan_power.sh /etc/wlan_power_guard.sh /etc/init.d/dms /etc/dms-160.patch
md5sum /autoPlugin/wlanPower/wlanPower.htm /web/pc/WlanNetwork2Band.htm /web/pc/WlanNetwork2BandBS.htm
ls -l /etc/rc.d/S90wlannego /etc/rc.d/S99zdropbear
ps w | grep -E '/tmp/dms|wlannego|wlan_power_guard|dropbear'
```

前三条 `md5sum` 的结果应当与第 2 节表格中的 MD5 一致；如果修改过 Dropbear 启动脚本的地址或网段，最后一个基础文件的 MD5 会不同。`ps w` 应能看到 `/tmp/dms`、`/usr/sbin/wlannego` 和 `/etc/wlan_power_guard.sh` 等进程。无线协商速度与 dBm 的进一步验证分别见前面两节。

### 7. 回退

1. 如果只想停止扩展服务，在路由器上执行 `/etc/init.d/wlannego stop`，并删除 `/etc/rc.d/S90wlannego`。
2. 要恢复原厂 DMS 启动脚本和网页，在确认 `/root/tpcfg-backup/web-files.tar` 已备份后执行：

   ```sh
   tar -xf /root/tpcfg-backup/web-files.tar -C /
   rm -f /etc/dms-160.patch /etc/rc.d/S90wlannego
   rm -f /etc/init.d/wlannego /etc/wlan_nego.sh /etc/wlan_power.sh /etc/wlan_power_guard.sh
   rm -f /usr/sbin/wlannego /etc/wlan_power_manual
   sync
   reboot
   ```

   如果 `/usr/sbin/wlannego` 在部署前已经存在，请不要删除，而是恢复你自己的原文件。扩展服务停止后，无线页面和 DMS 会回到原厂行为；Dropbear SSH 与 root 登录不会因为这一步自动移除。
3. 如需连 root 登录一起撤掉，可使用 [README.md](README.md) 中脚本生成的 `/etc/profile.vendor-psh.bak`、`/etc/passwd.before-ssh.bak`、`/etc/shadow.before-ssh.bak` 恢复原文件，并删除 `/etc/init.d/dropbear`、`/etc/rc.d/S99zdropbear`、`/etc/dropbear_host_rsa`、`/etc/dropbear_host_ecdsa` 以及 `/usr/sbin/dropbearmulti` 后再重启。此操作不是必须的，普通用户请保持能正常登录 root 后再修改。
4. 恢复出厂设置可能清空 `mtd7` 覆盖层，一起删除 root 环境和扩展文件。请仅在确认能承担后果时操作，并提前保存自己的原文件和配置。

## 四、已知限制

1. 160MHz 依赖 5GHz 信道、DFS/PreCAC、法规、环境和客户端能力；开机初期显示 80MHz 并不代表失效，应等待后再查看实际状态。
2. 该机无线最高实测上限为 30 dBm，最终可调范围为 24 至 30 dBm。不同无线接口在状态变化时应以 `iwconfig` 实际回读为准。
3. 辅助程序 8099 和 SSH 2222 只供局域网管理使用，不应在路由器或上级光猫上配置公网端口映射。
4. 更宽的频宽和更高的发射功率会增加干扰、发热和功耗，也可能违反所在地区的无线电管理规定；这些风险由使用者自行承担。

---

[返回 README](README.md)
