# CF 未通过项明细（测试命令 + 失败点）

CUST_FACING 全表里**如实失败/按预期红**的项，逐项展开：套件执行了什么命令、
断在哪一步、哪个字段不对、期望值与实际值各是多少。第一部分（CF-001 … CF-056）是
2026-11-30 那轮 10 项；**2026-12-07 那轮的 12 条失败在文件末尾，编号 1–12，逐个解决用**。
均为固件行为与模板/参考机的差异，非脚本错误（脚本改动已随各项记录在
`ALN_TEST_LOG.md` / `IT_PROGRESS.md`）。

- DUT：`2001:50:7:34:d06c:6155:b4ff:cac5`，SW `00.04.007ER5-20261127073840-PROD.img`
- 命令格式：`gnmic` / `grpcurl` 跑在 DUT 自己上面（SSH exec 通道），目标 `127.0.0.1:9339`（gNMI）/ `127.0.0.1:9338`（gRPC）
- 每项给出该失败用例实际执行的命令（取自该次运行的 output.xml）与失败断言（字段、期望、实际）
- 2026-12-07 `run_20261207_130311_CUST_FACING`：DUT `SCMLSA2603003A`，开局 SW `00.04.008` → 跑完 `00.04.009`；CF 全表 141 条用例 127 过、12 失败、2 跳过

---

## CF-001 — Sanity Check（0/1）

**命令**（在 DUT 上跑 sanity 脚本，套件读它的汇总行）：

```
/usr/bin/amp-gnmi-check.sh     # 内部对每个 gNMI 树跑 gnmic get + jq 校验
```

**失败点**（脚本 15 项检查，2 项 FAIL）：

| 检查项                                                                    | 期望               | 实际（DUT 回答）                                                                                                                                                   |
| ------------------------------------------------------------------------- | ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| sanity 汇总 `Failed`                                                    | **0**        | **2**（Total: 15; Run: 15; Passed: 13; Failed: 2）                                                                                                           |
| `test_NorthPortMonitorStatus_Get`：north-port-monitor-status 对象叶子数 | **5** 个叶子 | **7** 个（enabled、measured-rx-adc-backoff-db、rx-adc-clip-count、rx-adc-input-power-dbmv-tcp、rx-adc-lna-gain-db、rx-adc-lna-gain-frozen、rx-adc-lna-mode） |
| `test_RF_Components_GetSetGet`：rf-components 对象顶层叶子数            | **14**       | **≠14**（本固件树多了 index 化节点等）                                                                                                                      |

sanity 脚本写死了期望的叶子数，与 DUT 实际树不符——待确认（脚本期望 vs 固件树）。

---

## CF-003 — 出厂配置与参考对比（2/3）

**命令**（CF-003-2 对比运行配置与出厂默认）：

```
cat /mnt/sc_nonvol/rfboard_data.json            # 运行配置（reference）
cat /mnt/sc_nonvol/rfboard_data.json.default    # 出厂默认（default）
cat /card0/amp/sc_amp_cfg.json                  # RFB 硬件配置
```

**失败点**：

| 字段                       | 期望                           | 实际                                                          |
| -------------------------- | ------------------------------ | ------------------------------------------------------------- |
| 顶层字段 **comcast** | 出厂默认里要有（reference 有） | 默认文件里**没有**（`default_missing = ['comcast']`） |

出厂默认文件 `rfboard_data.json.default` 缺 `comcast` 字段。

---

## CF-014 — 重启后 clish / 文件 / HAL 三接口一致性

**命令**（只读三处 → 重启 → 只读三处 → 断言三处一致；重启前不读取、不断言）：

```
cat /proc/sys/kernel/random/boot_id     # 重启前 boot id，用于证明真的重启了
reset                                   # 发重启
cat /proc/sys/kernel/random/boot_id     # 等 boot id 变化
configure ds-profile north / south      # clish 视图（5 个）
configure us-profile north / south
configure spectrum
cat /mnt/sc_nonvol/ampapp_data.json     # 文件（north/south/spectrum 三段）
cliwrapper_client -s /tmp/brcmhal.sock -c north / south / spectrum   # HAL 三块
```

**语义**（2026-12-02 与台架确认）：模板标题写 "all configurations must remain
identical to those before the reboot"，但 User Guide 3.5 的 `commit` 说明是
"saved in non-vol memory, please reboot the eAMP to apply changes"——配置写进
non-vol，**重启后才生效**。所以重启前 HAL 未加载 non-vol 值是预期行为，测试只在
**重启后**比对三接口是否互相一致，不读重启前。生成器已按此重写（`sheet_cust_facing2.py`
的 `_config_cross_check()`），旧版 before/after 比对已删除。

**12-02 实测（`run_20261202_111637`，旧版套件的误报现场）**：

`downstream_plus_interference_to_downstream_ratio_db`（north 独有，1/256 dB 定点）：

| 时刻 | 文件 `ampapp_data.json` | HAL 运行值 | 三接口一致？ |
|---|---|---|---|
| 重启前 | 3.03515625 | 3.0 | 不一致（**允许**，HAL 未加载） |
| 重启后 | 3.03515625 | 3.03515625 | ✓ 一致 |

旧版套件按"重启前后一致"把 HAL 3.0→3.03515625 标红——**误报**：这是残留 non-vol
值在重启后被 HAL 加载（收敛），不是配置丢失。与 11-30 的 `disable_dac` 失败同一类
（DUT 残留值、重启后才生效），只是这次换了个字段。

**新套件断言**：
- 文件 == HAL：north/south/spectrum 三块逐字段数值比对。注意**文件与 HAL 的浮点
  序列化精度不同**（文件 31.8 vs HAL 31.799999237060547；文件 2.740000009536743
  vs HAL 2.74）——同一逻辑值字节不同，所以新增 `IT COMMON - Dicts Should Match
  Numerically`（递归、数字四舍五入 2 位比对），不能用字符串整块相等。
- clish == 文件：ds-profile north/south 的 name/起止频率/起止功率；us-profile
  north/south 的 rlsp（↔ 文件 alignment 段 np/sp_legacy_rlsp）；spectrum 的六个
  频率范围 + `Total subbands` + `Total frequency exclusions`。

状态：生成器已改、全树 dryrun 323/0 通过、数值比对关键字用 12-02 真实数据离线
验证通过；**2026-12-02 已在 DUT 复测通过**（`run_20261202_131522_CF015_retest`，
1/1：文件==HAL 三块 + clish 18 处字段全部一致）。

---

## CF-035 — gNMI SET amp-identification（2/2，根因：套件命令 bug，已修复）

**命令**（CF-035-2，一次性 SET 9 个 device-location 字段）——修复后每个 path 前都有 `--update`：

```
gnmic -u gnmi -p sercommgnmi -a 127.0.0.1:9339 --insecure set \
  --update /amp-identification/device-location/description:::string:::"Location" \
  --update /amp-identification/device-location/geo/latitude/direction:::string:::NORTH \
  --update /amp-identification/device-location/geo/latitude/degrees:::uint:::37 \
  --update /amp-identification/device-location/geo/latitude/minutes:::uint:::47 \
  --update /amp-identification/device-location/geo/latitude/seconds:::uint:::30 \
  --update /amp-identification/device-location/geo/longitude/direction:::string:::WEST \
  --update /amp-identification/device-location/geo/longitude/degrees:::uint:::122 \
  --update /amp-identification/device-location/geo/longitude/minutes:::uint:::25 \
  --update /amp-identification/device-location/geo/longitude/seconds:::uint:::10
```

**原来的失败点**（修复前）：

| 检查项   | 期望          | 实际（DUT 回答）                                                           |
| -------- | ------------- | -------------------------------------------------------------------------- |
| SET 响应 | 含 `UPDATE` | `internal set failed: Invalid input param`（rpc error, code = Internal） |

**根因（2026-12-02 确认）**：不是固件拒绝，是**套件命令 bug**——`IT COMMON - Gnmi
Set And Return` 只写了一次 `--update`，后面 8 个 path 是裸参数。gnmic 的 `set`
只读可重复的 `--update` flag（`CreateSetRequest` 只遍历 `SetUpdate`），裸 path 被
**静默丢弃**，于是设备侧只收到 1 个 update；amp-controller 的
`AmpRfiMgrHandler::HandleAmpDeviceLocation` 要求至少 9 个 update 字段（
`DEVICE_LOCATION_MIN_EXP_SIZE = 9`），1 < 9 → `Invalid input param` →
gnmi_target 转成 `code = Internal`。修复：包装层改为每个 path 前都写 `--update`。

**修复后实测**（`run_20261202_132453_CF036_retest`）：**2/2 通过**——SET 被接受
（含 UPDATE）、GET 回读 9 字段全部等于写入值、合法性校验通过；用例在 FINALLY 里把
DUT 原有的 location（sercomm / NORTH 0 0 0 / EAST 0 0 0）写回。

**同病项**：CF-036（ds-profile 14 updates）、CF-040（spectrum-allocation 13
updates）之前同报 `Invalid input param`——同一命令 bug，套件 spec 待修复（去掉
"固件拒绝"备注、补恢复）+ 待复测。

---

## CF-036 — gNMI 原子 SET ds-profile（2/2，根因：套件命令 bug，已修复）

**命令**（CF-036-2，双端口 14 个 update 一次发）：

```
gnmic -u gnmi -p sercommgnmi -a 127.0.0.1:9339 --insecure set --update \
  /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/data-set-name:::string:::TEST_PROFILE \
  /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-min-freq-dbmv:::float:::26.00 \
  /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-max-freq-dbmv:::float:::45.00 \
  /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/min-frequency-hertz:::uint:::108000000 \
  /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/max-frequency-hertz:::uint:::1217000000 \
  ...（south 同 5 个） \
  /ds-profile/step[step-index=0]/step-db:::float:::0 \
  /ds-profile/step[step-index=0]/step-frequency-hz:::uint:::1002000000 \
  /ds-profile/oob[oob-index=0]/center-frequency-hz:::uint:::100000000 \
  /ds-profile/oob[oob-index=0]/channel-bandwidth-hz:::uint:::2000000 \
  /ds-profile/oob[oob-index=0]/channel-power-dbmv-tcp:::float:::2.0
```

**失败点**：

| 检查项   | 期望          | 实际（DUT 回答）                             |
| -------- | ------------- | -------------------------------------------- |
| SET 响应 | 含 `UPDATE` | `internal set failed: Invalid input param` |

**根因（2026-12-02 确认）**：同 CF-035——`IT COMMON - Gnmi Set And Return`
只写一次 `--update`，其余 path 被 gnmic 静默丢弃，设备侧只收到 1 个 update；
ds-profile 模型需要全部字段 → `Invalid input param`。非固件限制。包装层已修（每
path 配 `--update`）。

**修复后实测**（`run_20261202_133050_CF037_retest`）：**2/2 通过**——原子 SET 被
接受、双端口读回一致且等于写入值（TEST_PROFILE/26.00/45.00/108M-1217M）、step/oob
写入生效；FINALLY 恢复验证通过：ds-profile 回到 Profile-3/31.8/48/108M-1218M、
step 0 还原、模板新增的 oob 被 `--delete` 移除（DUT 原本无 oob）。

---

## CF-040 — gNMI SET spectrum-allocation（1/1，根因：套件命令 bug，已修复）

**命令**（CF-040-1，初始 GET 通过后 SET）：

```
gnmic -u gnmi -p sercommgnmi -a 127.0.0.1:9339 --insecure set --update \
  /spectrum-allocation/ds-begin-hz:::uint:::108000000 \
  /spectrum-allocation/ds-end-hz:::uint:::1218000000 \
  /spectrum-allocation/us-legacy-begin-hz:::uint:::5000000 \
  /spectrum-allocation/us-legacy-end-hz:::uint:::85000000 \
  /spectrum-allocation/us-extended-begin-hz:::uint:::108000000 \
  /spectrum-allocation/us-extended-end-hz:::uint:::684000000 \
  /spectrum-allocation/subband-modes[subband-index=0]/subband-mode:::string:::SUBBAND_MODE_BIDIRECTIONAL \
  /spectrum-allocation/subband-modes[subband-index=1]/subband-mode:::string:::SUBBAND_MODE_BIDIRECTIONAL \
  /spectrum-allocation/subband-modes[subband-index=2]/subband-mode:::string:::SUBBAND_MODE_BIDIRECTIONAL \
  /spectrum-allocation/frequency-exclusions[index=0]/start-hz:::uint:::383000000 \
  /spectrum-allocation/frequency-exclusions[index=0]/end-hz:::uint:::396000000 \
  /spectrum-allocation/frequency-exclusions[index=0]/ds-fe-type:::string:::DS_FE_PASS_OTHER \
  /spectrum-allocation/frequency-exclusions[index=0]/us-fe-type:::string:::US_FE_EXCLUDED
```

**失败点**：

| 检查项   | 期望          | 实际（DUT 回答）                             |
| -------- | ------------- | -------------------------------------------- |
| SET 响应 | 含 `UPDATE` | `internal set failed: Invalid input param` |

**根因（2026-12-02 确认）**：同 CF-035——`IT COMMON - Gnmi Set And Return`
只写一次 `--update`，其余 path 被 gnmic 静默丢弃，设备侧只收到 1 个 update →
`Invalid input param`。非固件限制。包装层已修（每 path 配 `--update`）。

**修复后实测**（`run_20261202_133108_CF041_retest`）：**1/1 通过**——13 条 update
全被接受、6 频率 + 3 subband mode（BIDIRECTIONAL）+ exclusion 4 字段读回等于写入
值；FINALLY 恢复验证通过：subband 回到 SUBBAND_MODE_DS_ONLY、模板新增的
frequency-exclusions[index=0] 被 `--delete` 移除（DUT 原本无排除）。
（初始 GET 断言已修：恢复出厂后无频段排除，`frequency-exclusions` 空时被 gNMI
省略。）

---

## CF-044 — gNMI SET ds-output-eq-db（3/3，已修复并复测通过）

**原失败点**（套件用模板的带 index 路径）：

| 用例       | 命令                                                         | 检查项                                           | 期望       | 实际（DUT 回答）                                                    |
| -------- | ---------------------------------------------------------- | --------------------------------------------- | -------- | ------------------------------------------------------------- |
| CF-044-1 | `gnmic get --path /rf-components/ds-output-eq-db[index=*]` | 路径 `ds-output-eq-db[index=0]/equalization-db` | 存在、可读    | **不存在**——通配 GET 返回的是叶子 `"ds-output-eq-db": 11.7`（无 index key） |
| CF-044-2 | `sc_rfboard_cli get_var_tilt 2`                            | `SP_DS_1.2G_VEQ config`                       | **19.0** | **11.70**（SET 落在不存在的路径上，没生效）                                  |
| CF-044-3 | `cat /mnt/sc_nonvol/rfboard_data.json`                     | `sp_ds_1p2g_veq_tilt_db`                      | **19.0** | **11.7**（文件未写入）                                               |

**根因**：本固件里 `ds-output-eq-db` 是**叶子**（值直接挂在节点上），不是模板的带
index 的 list（CAMP-2540 `missing "index"` 同类）——模板的
`[index=0]/equalization-db` 路径在树里不存在，SET 落空。

**修复（2026-12-02，按台架确认的正确命令）**：SET 改用**叶子路径**
`--update /rf-components/ds-output-eq-db:::float:::19.0`（及
`ds-output-eq-volatile-db:::float:::11.0`）——实测 SET 被接受，config 与文件都
变成 19.0（`get_var_tilt 2` 显示 `config = 19.00 dB`，`rfboard_data.json` 同步）。

**两个固件行为（已记入 IT_DUT_REFERENCE）**：
1. **volatile 叶子读回的是 config 值**：SET volatile→11.0 后 CLI 显示
   `volatile = 11.00`，但 gNMI 叶子 `ds-output-eq-volatile-db` 一直读回 config
   （19）——volatile 无法经 gNMI 读回，套件改为跳过该读回、由 CF-044-2 的
   `sc_rfboard_cli` 校验（`_rf_set_case` 新增 `skip_readback`）。
2. **rfboard_data.json 落盘很慢（固件机制）**：SET 后文件要很久才写入；套件
   CF-044-3 改为**先 reboot 再读文件**（重启后文件就是持久值）。

**修复后实测**（`run_20261202_142545_CF045_retest`）：**3/3 通过**——SET 叶子路径
生效、gNMI 读回 nonvolatile=19.0、CLI config=19.0/volatile=11.0、reboot 后文件
`sp_ds_1p2g_veq_tilt_db`=19.0；teardown 恢复 11.7（出厂默认，default=11.70 dB）。

---

## CF-046 — gNMI SET legacy-us-input-atten（0/3）

**命令与失败点**：

| 用例       | 命令                                                                                                                                                                                                                                   | 检查项                                                | 期望       | 实际（DUT 回答）                               |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------- | -------- | ---------------------------------------- |
| CF-046-1 | `gnmic set --update /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db:::float:::17.5gnmic set --update .../legacy-us-input-atten[port=AMP_PORT_MAIN][index=1]/attenuation-db:::float:::19.5`然后 GET 读回 | 叶子 `legacy-us-input-atten[index=0]/attenuation-db` | **17.5** | **19.5**（60s 轮询未到）——SET 两条都返回 UPDATE 被接受 |
| CF-046-2 | `sc_rfboard_cli get_attenuation 6`                                                                                                                                                                                                   | `US_LEGACY_ATT_BEFORE_LNA config`                  | **17.5** | **19.50**（index=1 的目标值落到了 BEFORE_LNA 上）  |
| CF-046-3 | `cat /mnt/sc_nonvol/rfboard_data.json`                                                                                                                                                                                               | `us_legacy_att_before_lna_attenuation_db`          | **17.5** | **19.5**                                 |
| CF-046-3 | `cat /mnt/sc_nonvol/rfboard_data.json`                                                                                                                                                                                               | `us_legacy_att_after_lna_attenuation_db`           | **19.5** | **10.0**（AFTER_LNA 从未被写）                 |

**根因（受控探测证实，非读反）**：`legacy-us-input-atten` 树里**只有一个条目**
（`[port=AMP_PORT_MAIN]`，无 index key）——index 选择器被接受但**塌缩**：index=0 和
index=1 读写同一个分量 BEFORE_LNA。只 SET index=0→12.3 后，index0 和 index1 都读回
12.3；模板的 index1=AFTER_LNA 在本固件**不可达**（恒 10.0）。CAMP-2540 同类。

**修复（2026-12-02，按台架确认的可用命令）**：`[index=0]`（BEFORE_LNA）是真的、
可设——套件只 SET `[port=AMP_PORT_MAIN][index=0]/attenuation-db:::float:::17.5`，
验证 gNMI 读回 + CLI BEFORE_LNA config=17.5 + 文件（reboot 后读，
`_rf_file_case` 轮询 600s）；AFTER_LNA 的 index1 命令会被接受但塌缩到 BEFORE_LNA、
本固件 gNMI 设不了 AFTER_LNA——记录为固件偏差（IT_DUT_REFERENCE）。
`_rf_teardown` 恢复 SET 加重试（reboot 后 AMP 未就绪的瞬时失败）。

**修复后实测**（`run_20261202_151044_CF047_retest`）：**3/3 通过**——SET 17.5
生效（gNMI/CLI/文件三处一致）、teardown 恢复 8。

---

## CF-052 — 容器字段语义（11/11，已剔除 wbfft-capture）

**wbfft-capture 的偏差（2026-12-02 代码证据确认，用例已从 CF-052 剔除）**：
amp-yang-models 的 11 个 YANG 模块里没有 wbfft 模块，gnmi_target 编译进
gNMI schema（gostruct.Device）没有 wbfft-capture 节点——GET 自然
`NotFound`。WBFFT 在这版固件上是 **gNOI RPC 服务**（`gnoi.wbfft.v1.WbfftCapture/GetWbfftCapture`，跑在 amp-controller 9338 端口，`AmpWbfftCapture.cpp` + `wbfft_capture.proto`），不是 gNMI 路径。User Guide 9.x 的
`wbfft-capture/...` gNMI 命令表是**文档写了但固件未实现的模型**；捕获功能由
CF-053 的 gRPC 用例覆盖（`grpcurl ... 127.0.0.1:9338 gnoi.wbfft.v1.WbfftCapture/GetWbfftCapture`）。

其余 11 条全部通过（4 个 list 字段 FOR 循环修复后）。

---

## CF-056 — DS Tracker 升级与配置（2/4，升级/SET 实机通过，时序项待定）

**根因（2026-12-02 台架重跑证实，非命令问题）**：原 0/3 是**测试当时的设备就绪
状态**——rfimgr 的 `m_is_ds_tracker_ready` 初始 false，**只有收到 dstracker 的
`RFI_DsTrackerReadyEvent` 才置 true**（ampRfiMgr.cpp:793-806）；置位前
`SetDpmConfiguration` 一律回 `"Dstracker is not ready."`（ampRfiMgr.cpp:2082-2104）。
**007ER5 上 dstracker 部署且运行（v0.7.20）**；"not deployed"是 00.04.006 旧记录。

**套件补全模板全流程**（2026-12-02）：
- **新增 CF-056-1 UpgradeDpm**（原套件缺这步）：`grpcurl ... gnoi.ds_periodic_maintanence.v1.DownstreamPeriodicMaintanence/UpgradeDpm -d '{"server_address": "2001:50:7:19::111", "file_path": "/amp-dsTracker-v0.7.20-2026_09_16", "sha256_checksum": "17ffe941..."}'`——**实机验证成功**：二进制部署、进程启动
- SET 前加进程就绪轮询（300s）
- monitor/syslog 检查原已含 STAGE_1..5 + `Cached DS telemetry`（模板流程 3/4/5）

**实机复测**（`run_20261202_160535_CF056_retest`）：**2/4 通过**——UpgradeDpm ✓、
SetDpmConfiguration ✓（SUCCESS、读回全对）、loop `DS_TRACKER_RUNNING_ENABLED` ✓、
进程在跑 ✓、stages 1-3 翻 true ✓。**待时序**：stages 4-5 观察 150s 仍 false
（`number_of_aggregation: 60` 聚合周期）、syslog telemetry 每周期一次未到
（period 3600s）——非功能失败，待轮询或记时序偏差。1800s reboot 冷启动为台架观察项。

---

# 2026-12-07 `run_20261207_130311_CUST_FACING` 的 12 条失败

DUT `SCMLSA2603003A`（`2001:50:7:34:d06c:6155:b4ff:cac5`），开局 SW `00.04.008`
（`Viper_LE-CAMP-00.04.008-20261203112406-PROD.img`），本次发布 `00.04.009`
（`Viper_LE-CAMP-00.04.009-20261206222731-PROD.img`）。CF 全表 **141 条用例：127 过、
12 失败、2 跳过**；61 个套件里 51 个全绿；用时 6079 s。每条的「命令 / 失败点 / 原因 /
待办」都取自这次的 `result/run_20261207_130311_CUST_FACING/`（`output.xml` 与各用例的
`.log`）。**除 6、7、8 之外，其余 9 条都发生在 00.04.008 上**——那时 DUT 还没升到
00.04.009（CF-022 把镜像刷进 flash 却在重启前中断，CF-050 的 `UPDATE_NOW` 才真正升级）。

**当前状态（2026-12-07 15:50）**：#1、#2 已按用户口径取消——CF-003 只比 version，不比字段名
（改完 `cf003_20261207_154809` 2/2 通过）；#9 已在 00.04.009 上复测通过
（`cf046_20261207_150428` 3/3），是 00.04.008 的行为；#4 主体在 00.04.009 上已通过，暴露的还原 bug 已改
（`cf015_20261207_161411` CF-015-4 通过）；#5 按用户口径取消（升级前的版本不检查），#6 已改
（`upgradefw` 之后先等管理路径再带重试读 boot id，`cf022_20261207_164142` 2/2）。
#7 / #8 按用户要求改成「衰减表里没有任何差值（没人按 ICS 按钮）就 skip」（`ics_20261207_165431` 两条 SKIP）。
#11 / #12 已解决（短周期 30 s + 轮询，`cf056_20261207_172016` 4/4）。**12 条全部收口**：10 条已解决；
剩 2 条是 #3（north-afe-atten 被拒）与 #10（`UPDATE_ROLL_BACK` 不支持）——**都已定为固件偏差，
脚本不改，只记录**。

| # | 用例 | 一句话 | 分类 |
| --- | --- | --- | --- |
| 1 | CF-003-2 | `rfboard_data.json.default` 缺参照里的 `comcast` | 出厂默认文件（**已按新口径取消**） |
| 2 | CF-003-3 | 运行中的 `ampapp_data.json` 缺 `step_down_size_db` | 配置迁移（**已按新口径取消**） |
| 3 | CF-015-3 | `north-afe-atten` / `ds-output-atten` 的 SET 被固件拒 | 固件（模板 PARTIAL PASS；**用户确认脚本不改**） |
| 4 | CF-015-4 | 重启后文件没落盘（00.04.008）——**00.04.009 上已通过**（主体 + 还原） | 固件落盘 → 已解决 |
| 5 | CF-022-2 | 开局 DUT 不在本次发布上（用例的前提） | 前提（**已按用户口径取消**） |
| 6 | CF-022-3 | 刷写成功，之后 ROOT 会话读 boot id 超时 | 脚本健壮性（**已改**） |
| 7 | CF-025-1 | ICS 8 dB：没人按按钮 | 台架步骤（**已改成 skip**） |
| 8 | CF-026-1 | ICS 16 dB：没人按按钮 | 台架步骤（**已改成 skip**） |
| 9 | CF-046-3 | gNMI SET 17.5 之后文件一直是 8.0（重启 + 16 分钟轮询） | 固件落盘（**00.04.009 上已通过**） |
| 10 | CF-050-3 | `UPDATE_ROLL_BACK` 不支持 | 固件（**已定：脚本不改**） |
| 11 | CF-056-3 | DS Tracker 五个 stage 还是 false | 时序（**已解决：短周期 + 轮询**） |
| 12 | CF-056-4 | syslog 里还没有 `Cached DS telemetry stage:0` | 时序（**已解决：短周期 + 轮询**） |

两条跳过：CF-023-2（那时镜像还没重启生效）、CF-024-1（DS Tracker 应用还在板上）。
两条**通过但不算数**：CF-023-3、CF-024-3 拿 `wbfft_captures/wbfft_capture_after_fw_upgrade.*`
（2026-12-04 留下的 00.04.707 抓频）当参照，详见 `IT_PROGRESS.md` 顶部 2026-12-07 一节。

---

## 1. CF-003-2 — RF board 出厂默认缺 `comcast`（已按新口径取消）

**已解决（2026-12-07）**：用户确认这一项只比 version，不比字段名。用例里的字段名比对已删除，
CF-003 现在是两个用例（RF board 三份一组、AMP 两份一组），`cf003_20261207_154809` 2/2 通过。
下面保留当时的现场。

**命令**：

```
cat /mnt/sc_nonvol/rfboard_data.json            # 运行配置
cat /mnt/sc_nonvol/rfboard_data.json.default    # 出厂默认
cat /card0/amp/sc_amp_cfg.json                  # 参照（取 RFB_DFT 段）
```

**失败点**：`Should Be Empty ${default_missing}`，日志里
`The fields of the reference that the default does not carry: ['comcast']`。

| 检查项 | 期望 | 实际 |
| --- | --- | --- |
| 默认文件的字段名集合 ⊇ 参照（RFB_DFT）的字段名集合 | 没有缺的 | 缺 **`comcast`** |

三个文件的 `header.version` 都是 8（CF-003-1 通过）。运行中的 `rfboard_data.json` **有**
`comcast` 段（`hot_swap_time`），只有 `.default` 没有。

**历史**：11-30 同一发现（`run_20261130_164119`），至今未变。

**待办**：确认是出厂默认文件生成时漏了 `comcast`（固件 / 工厂脚本），还是模板的参照不该把
`comcast` 算进去（`hot_swap_time` 看起来是运行期字段）。

---

## 2. CF-003-3 — 运行中的 AMP 应用配置缺 `step_down_size_db`（已按新口径取消）

**已解决（2026-12-07）**：同第 1 条——CF-003 只比 version，不比字段名。下面保留当时的现场。

**命令**：

```
cat /mnt/sc_nonvol/ampapp_data.json          # 运行配置
cat /card0/amp/ampapp_data.json.default      # 出厂默认
```

**失败点**：`Should Be Empty ${current_missing}`，日志里
`The fields of the default that the running configuration does not carry: ['step_down_size_db']`。

| 检查项 | 期望 | 实际 |
| --- | --- | --- |
| 运行配置的字段名集合 ⊇ 默认的字段名集合 | 没有缺的 | 缺 **`step_down_size_db`** |

两个文件 `header.version` 都是 7（版本这一条通过）。

**历史**：11-30（007ER5）这一条是过的；00.04.008 上新增。

**待办**：确认 00.04.008 的配置迁移为什么没补这个字段；00.04.009 上是否还在（现在 DUT 已在
00.04.009 上，可以直接复测 CF-003）。

---

## 3. CF-015-3 — `north-afe-atten` / `ds-output-atten` 的 SET 被固件拒（00.04.009 上同样被拒）

**2026-12-07 在 00.04.009 上复测**（`cf015_20261207_155056`）：回答与 00.04.008 完全一样——
`north-afe-atten 10.5` → `Failed to get the active configuration of north-afe-attenuation-db`，
`ds-output-atten 10.5` → `Failed to get the active configuration of ds-output-attenuation-db`；
恢复用的 `north-afe-atten 0.00` / `ds-output-atten 0.00` 是 `Syntax error: Illegal parameter`
（两位小数）。**用户确认（2026-12-07）**：这是固件存在的现实问题，脚本没有问题、不需要改——用例保持模板期望，
这一条在本固件上就是红的，作为固件偏差报出去。

**命令**（clish `rf-components` 视图，13:26）：

```
north-afe-atten 10.5     →  Failed to get the active configuration of north-afe-attenuation-db
ds-output-atten 10.5     →  Failed to get the active configuration of ds-output-attenuation-db
north-afe-atten 0.00     →  Syntax error: Illegal parameter      （恢复尝试）
ds-output-atten 0.00     →  Syntax error: Illegal parameter
show rf-components       →  两个分量都没变（0.00）
```

**失败点**：用例断言的是**模板的期望**（回答里不能带
`Failed to get the active configuration of ...`），所以在这版固件上是红的：
`The template expects the set of the north-afe-atten to succeed.: ' | Failed to get the active
configuration of north-afe-attenuation-db' contains '...'`

**历史**：11-30 同款（`run_20261130_cf016b`），模板这一项标 PARTIAL PASS。

**待办**：确认这两个分量在本固件上是否真的不可设（还是 clish 的命令名 / 参数不对——命令被
接受但读不到 active config）；若确实不可设，决定用例是保持模板期望还是改成如实记录被拒。

---

## 4. CF-015-4 — 重启后 `rfboard_data.json` 里两项没落盘（00.04.009 上主体已通过）

**2026-12-07 在 00.04.009 上复测**（`cf015_20261207_155056`）：主体全部通过——九项 SET、clish 读回、
重启后文件里六个值都对（`ds_hybrid_pa_bias_ma` 310.0、`sp_ds_1p2g_veq_tilt_db` 10.1、
`sp_ds_att_attenuation_db` 10.5、`us_fdx_out_att_attenuation_db` 10.5、`us_fdx_out_vceq_tilt_db` 5.5、
`us_legacy_att_before_lna_attenuation_db` 10.5）。**现在红在 FINALLY 的还原**：板上
`us-fdx-attenuation-db` 的原值是 **14.12（两位小数）**，clish 的衰减 PTYPE 只收一位小数，
`us-fdx-atten 14.12` → `Syntax error: Illegal parameter`，断言在 FINALLY 里抛错，后面的
`north-port-switch-path` 还原也没执行（这个值重启后自己回到了 `ds`）。已手动还原：gNMI SET
`/rf-components/us-fdx-attenuation-db` = 14.12，九个分量核对都在原值。**已解决（2026-12-07）**：还原改成逐项独立（一个失败不跳过其它）+ 两位小数的原值用 gNMI 写回 +
最后统一核对九个分量；`cf015_20261207_161411` 里 CF-015-4 通过（clish 拒绝 `us-fdx-atten 14.12`，
gNMI 写回 14.12，跑完九个分量都在原值）。

下面是 00.04.008 上的现场。

**命令**：clish `rf-components` 里设九个分量（13:26:56–13:27:11）→ `show rf-components`
读回（九项都对）→ `reset` 重启（13:27:26）→ `cat /mnt/sc_nonvol/rfboard_data.json`（13:32:09）。

**失败点**：`8.0 is not 10.5`（读回值 vs 写入值）。

| 文件字段 | 写入 | 重启后文件里 |
| --- | --- | --- |
| `us_legacy_att_before_lna_attenuation_db` | 10.5 | **8.0** |
| `us_fdx_out_att_attenuation_db` | 10.5 | **31.5** |
| `sp_ds_att_attenuation_db` | 10.5 | 10.5 ✓ |
| `sp_ds_1p2g_veq_tilt_db` | 10.1 | 10.1 ✓ |
| `us_fdx_out_vceq_tilt_db` | 5.5 | 5.5 ✓ |
| `ds_hybrid_pa_bias_ma` | 310 | 310 ✓ |

**原因**：`legacy-us-input-atten` 与第 9 条是同一件事（00.04.008 上不落盘，重启后也不落）；
`us-fdx-atten` 可能是落盘慢——clish 设完 **16 s** 就重启了，而 CF-048（gNMI SET + 轮询）是过的。

**待办**：与第 9 条一起确认；`us-fdx-atten` 要不要在重启前等落盘（或轮询到文件变了再重启）。

---

## 5. CF-022-2 — 前提：开局 DUT 不在本次发布上（已按用户口径取消）

**已解决（2026-12-07）**：用户确认升级前的版本不需要检查，升级后的版本照常检查。
原来的用例 2（读版本并要求 DUT 已在本次发布上）删掉，开局版本只在升级用例里记日志；
套件从 3 个用例变成 2 个。下面保留当时的现场。

**命令**：`cat /sc_versions.txt` + `show version`

**失败点**：`Should Contain ${file} SW_VERSION=00.04.009`，实际
`SW_VERSION=00.04.008`（`BUILD_DATETIME=20261203112406`、`IMAGE_NAME=Viper_LE-CAMP-00.04.008-20261203112406`）。

**原因**：用例 2 的第 4 步要求「DUT 已在本次发布上」（spec 的注释：台架 DUT 本来就跑着本次
发布，升级只是重刷同一版）。这次开局是上一版 00.04.008，前提不成立。

**待办**：决定 campaign 的开局状态——要么开局先把 DUT 刷到本次发布（台架步骤），要么把
用例 2 改成「记录开局版本」不做断言。

---

## 6. CF-022-3 — 刷写成功，之后 ROOT 会话读 boot id 超时（已改）

**已解决（2026-12-07）**：`upgradefw` 之后先等管理路径回来（`Wait For Dut Management Path
To Come Back`），再带重试读 boot id（最多 5 次；失败的会话由库重建）。`cf022_20261207_164142`
2/2 通过——这次 ROOT 会话一次就答了，重试没有被触发；`reset` 后 boot id 变了、升级后版本
核对通过。下面保留 00.04.008 上的现场。

**命令**（clish，13:37:46–13:41:45）：

```
upgradefw 2001:50:7:19::111 Viper_LE-CAMP-00.04.009-20261206222731-PROD.img
  Started downloading... / File Download completed / Writing to flash...
  Successfully upgraded the image          ← 刷写成功
```

**失败点**：下一条 `echo IT_BEGIN;cat /proc/sys/kernel/random/boot_id;echo IT_END` 在 ROOT
会话上 15 s 等不到 `bash-3.2#`：
`Send "echo IT""_BEGIN;cat /proc/sys/kernel/random/boot_id;echo IT""_END" => FAIL<>Timeout
reached while waiting for prompt: bash-3.2#`。库随后重建了会话，但用例已经中断，没走重启和
版本核对。

**补充**：`debug ssh show idle-timeout` 是 `unset`，不是空闲超时；ROOT 会话在 4 分钟刷写期间
闲置。

**后果**：镜像写进 flash 但没重启 → CF-023-2 因此跳过；直到 CF-050 的 `UPDATE_NOW` 才升级并
重启（14:12 SET → 14:18 回来，`SW_VERSION=00.04.009`、`is-active: true`）。

**待办**：长命令之后先重建 ROOT 会话再读（或给这条读加重试）；确认刷写期间会话为什么没响应。

---

## 7. CF-025-1 — ICS 8 dB：没人按按钮（已改成 skip）

**已解决（2026-12-07）**：按用户要求，衰减表里没有任何一项带差值（没人按 ICS 按钮）时用例 `Skip`，
并提示按按钮是台架步骤；表里带差值时照常断言 8.00 dB（±0.05）。`ics_20261207_165431` 实测 SKIP。
下面保留当时的现场。

**命令**：`sc_rfboard_cli get_attenuation 0`（读 RF 板衰减表）

**失败点**：断言「有一项 volatile 与 config 的差值正好 8.00 dB（±0.05）」，实际三项差值都是
0.00：`NP_DS_ATT_BETWEEN_LNAS: 0.00 dB`、`SP_DS_ATT: 0.00 dB`、
`US_LEGACY_ATT_AFTER_LNA: 0.00 dB`。

**原因**：ICS 按钮是物理按键，本次没人按（CF-027「不按」那一条是过的）。

**待办**：台架步骤——按一次 ICS 按钮后重跑 CF-025；或者把这一项改成需要人工前置的 skip。

---

## 8. CF-026-1 — ICS 16 dB：没人按按钮（已改成 skip）

**已解决（2026-12-07）**：同第 7 条，差值 16.00 dB；`ics_20261207_165431` 实测 SKIP。

同第 7 条，期望差值 16.00 dB，实际差值全 0.00。**待办**：按两次 ICS 按钮后重跑 CF-026。

---

## 9. CF-046-3 — gNMI SET 17.5 之后 `rfboard_data.json` 一直是 8.0（00.04.009 上已通过）

**已在 00.04.009 上复测通过**（`cf046_20261207_150428`，3/3：gNMI 17.5、CLI config 17.5、
重启后文件 `us_legacy_att_before_lna_attenuation_db: 17.5`）——是 00.04.008 的行为。
下面保留 00.04.008 上的现场。

**命令**（13:53）：

```
gnmic set --update /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db:::float:::17.5
  → UPDATE 被接受；gNMI 读回 17.5 ✓；sc_rfboard_cli get_attenuation 6 的 BEFORE_LNA config = 17.5 ✓
reset                                       # 重启（13:53:44）
cat /mnt/sc_nonvol/rfboard_data.json        # 每 5 s 读一次，共 119 次，13:53:44 → 14:09:54（约 16 分钟）
```

**失败点**：`The non-volatile file of the RF board does not carry the values that were written.`

| 文件字段 | 写入 | 轮询期间的文件值 |
| --- | --- | --- |
| `us_legacy_att_before_lna_attenuation_db` | 17.5 | **8.0**（119 次全是 8.0） |

**历史**：12-02 在 007ER5 上这一条是过的（`run_20261202_151044_CF047_retest` 3/3，文件 reboot
后变成 17.5）。00.04.008 上不落盘。

**待办**：确认 00.04.008 的落盘路径（sc-rfboard 是否把 BEFORE_LNA 写进 nonvol）；在 00.04.009
上复测 CF-046；与第 4 条是同一件事。

---

## 10. CF-050-3 — `UPDATE_ROLL_BACK` 不支持（已定：脚本不改）

**用户确认（2026-12-07）**：保持模板期望，脚本不改——这一条在本固件上就是红的，作为固件偏差报出去
（同 CF-015-3）。依据：模板要求 9.18.2 的六个 update-type 都被接受并反映；脚本照模板整包发
（mac-address / file-name / server-address / update-type，值前不带空格），服务器原话是
`Unsupported updateType`；007ER5 / 00.04.008 / 00.04.009 三版固件都如此；DUT 上没有 .yang 文件，
模型侧无法再确认。

**命令**：`gnmic set --update /software-upgrade/{mac-address,file-name,server-address,update-type}`，
五个类型依次 PUSH_ONLY / STAGE_ONLY / ACTIVATE / DEACTIVATE / ROLL_BACK（每个类型等升级活动
结束再发下一个）。

**失败点**：`These update types were not accepted and reflected: ['UPDATE_ROLL_BACK:
accepted=False, reflected=False, settled=True | target "127.0.0.1:9339" set request failed: ...
rpc error: code = Internal desc = internal set failed: Unsupported updateType ...']`

| 类型 | 接受 | 反映 |
| --- | --- | --- |
| PUSH_ONLY / STAGE_ONLY / ACTIVATE / DEACTIVATE | ✓ | ✓ |
| `UPDATE_ROLL_BACK` | ✗ | ✗（`Unsupported updateType`） |

**历史**：12-04 的 CF-051 复测里同样是 ROLL_BACK 被拒。

**副作用**：DEACTIVATE 之后 `software-upgrade-status` 里 00.04.009 的 `is-active` 变成 false
（14:35:52 读到），CF-051 的硬复位之后又回到 `is-active: true`。

**待办**：确认 ROLL_BACK 在本固件是否实现（User Guide 9.18.2 列了它）；若未实现，用例是保持
模板期望还是记为固件偏差。

---

## 11. CF-056-3 — DS Tracker 五个 stage 还是 false（已解决）

**已解决（2026-12-07）**：tracker 每个配置的周期才出一轮结果，模板的 3600 s 要等一小时。
按用户思路把用例 2 的 `period_in_seconds` 改成 **30 s**（其余照模板），用例 3/4 轮询到五个 stage
都 true / syslog 里出现五个 stage 的遥测为止（超时 300 s），teardown 把周期恢复成 3600 s。
板上受控试验：30 s 时约 86 s 后五个 stage 全 true、`quiet-data-count` 197、syslog 里 5 条遥测；
`cf056_20261207_172016` 4/4 通过，结束后配置已核对是 3600 s。下面保留当时的现场。

**命令**：`gnmic get --path ds-monitor-data`（14:43:49）

**失败点**：断言五个 stage 的 `last-stage-status` 为 true，实际
`The stage DS_MONITOR_STAGE_1 of the DS Tracker is not successful: {'failed-count': 0,
'last-failure-timestamp': '', 'last-stage-status': False, 'stage': 'DS_MONITOR_STAGE_1'}`
（五个 stage 一样）。

| 叶子 | 值 |
| --- | --- |
| `current-loop-state-status` | `DS_TRACKER_RUNNING_ENABLED` ✓ |
| 五个 `DS_MONITOR_STAGE_n.last-stage-status` | 全 false |
| `failed-adjustment-count` / `quiet-data-count` / `non-quiet-data-count` | 0 / 0 / 0 |
| `version` | `0.7.20` |

**原因**：tracker 进程在跑（`/images/ds-tracker/app/dstracker`），但起来才几分钟，聚合周期
（`number_of_aggregation: 60`）没到。

**待办**：用例要不要等一个完整周期（模板 period 3600 s）再断言，或记为时序偏差。

---

## 12. CF-056-4 — syslog 里还没有遥测（已解决）

**已解决（2026-12-07）**：同第 11 条——短周期 + 轮询，`cf056_20261207_172016` 通过。

**命令**：`ps aux | grep -i track`（进程在）→ `cat /dev/shm/syslog | grep -i 'cached DS telemetry'`

**失败点**：`The syslog does not hold the telemetry of the stage 0: | : '' does not contain
'Cached DS telemetry stage:0'`（grep 结果为空）。

**原因**：同第 11 条，遥测每周期写一次（模板 3600 s），还没到。

**待办**：同第 11 条。
