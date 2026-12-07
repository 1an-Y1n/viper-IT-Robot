# ALN / PAB 复测记录表（2026-11-30）

> 本轮复测的背景：ALN 之前的失败基本都是 eCM offline 级联导致。修复后逐项复跑：
> ① ALN-001/ALN-003 增加"恢复出厂"首用例（清掉残留 lineup 状态）；
> ② eCM online 判定改为 `sc_cli get_pab_status` 的 `eCM online` 字段（amphal 报告不可靠）；
> ③ 重启判定改为 boot-id（uptime 比较在重连慢时会失效）。
>
> DUT：`2001:50:7:34:d06c:6155:b4ff:cac5`（admin），序列号 SCMLSA2603003A。
> IT-ENV-001 的 2 个已知环境失败（固件服务器 200、序列号不匹配）不计入套件结果。

## 汇总表

| 套件 | 运行目录 | 结果 | 总耗时 | 状态 | 备注 |
| --- | --- | --- | --- | --- | --- |
| ALN-001 | `result/run_20261130_140124` | 4/4 通过 | 5.7 min | ✅ | 首用例恢复出厂（修复 NAFE 失败）；首次 0/3 失败=残留 Mid-Split 状态 |
| ALN-002 | `result/run_20261130_140922` | 12/12 通过 | 9.2 min | ✅ | |
| ALN-003 | `result/run_20261130_144307` | 13/13 通过 | 14.2 min | ✅ | 中间一次（142001）case7 重启判定竞态失败已修（boot-id）；首次 133337 13/13 过 11.4min |
| ALN-004 | `result/run_20261130_150527` | 16/16 通过 | 15.1 min | ✅ | 首次 150315 因 us-profile 残留"commit 后等通路"bug 挂 case3，已修；Full FDX AUTO 校准全流程过 |
| ALN-005 | `result/run_20261130_152128` | 17/17 通过 | 17.4 min | ✅ | Partial FDX 无 dummy DS；manual 校准两轮全过 |
| ALN-006 | `result/run_20261130_154548` | 17/17 通过 | 15.8 min | ✅ | Partial FDX 有 dummy DS（bidi）；manual 校准两轮全过 |
| ALN-007 | 跳过（需手动 RLSP 测量） | — | — | ⏭️ | 套件本身 robot:skip |
| ALN-008 | `result/run_20261130_160305` | 4/4 通过 | 6.1 min | ✅ | CLISH 校准模式（auto/semi-auto/manual）全过 |
| ALN-009 | `result/run_20261130_161145` | 1/1 通过 | 0.4 min | ✅ | gNMI 触发 ALIGN_DOWNSTREAM_STAGE_1 |
| ALN-010 | `result/run_20261130_161225` | 1/1 通过 | 0.4 min | ✅ | gNMI 触发 ALIGN_DOWNSTREAM_STAGE_2 |
| ALN-011 | `result/run_20261130_161248` | 1/1 通过 | 0.5 min | ✅ | gNMI 触发 ALIGN_DOWNSTREAM_STAGE_3 |
| ALN-012 | `result/run_20261130_161355` | 1/1 通过 | 0.4 min | ✅ | gNMI 触发 ALIGN_UPSTREAM |
| ALN-013 | `result/run_20261130_161504` | 2/2 通过 | 0.1 min | ✅ | gNMI GET amp-alignment 容器 + 各 stage |
| ALN-014 | `result/run_20261130_161526` | 4/4 通过 | 3.6 min | ✅ | gRPC 启动校准 auto/semi-auto/manual + 状态 |
| ALN-015 | `result/run_20261130_161950` | 4/4 通过 | 1.0 min | ✅ | RF board 标志/station mode/NAFE 比/gain delta（读-改-恢复） |

## 逐用例明细

### ALN-001（`run_20261130_140124`，4/4 通过，339s）

| 用例 | 耗时 | 结果 |
| --- | --- | --- |
| 1 恢复出厂 | 333s | ✅ |
| 2 NAFE BO1 校准 | 0s | ✅ |
| 3 NAFE BO2 校准 | 2s | ✅ |
| 4 ALLNAFE 校准 | 4s | ✅ |

### ALN-002（`run_20261130_140922`，12/12 通过，552s）

| 用例 | 耗时 | 结果 |
| --- | --- | --- |
| 1 北口 ds-profile | 29s | ✅ |
| 2 南口 ds-profile | 29s | ✅ |
| 3 legacy RLSP | 1s | ✅ |
| 4 频谱（DDD） | 49s | ✅ |
| 5 配置态 MID_SPLIT | 1s | ✅ |
| 6 重启 | 209s | ✅ |
| 7 频谱检查 | 1s | ✅ |
| 8 PAB FreeRun + eCM | 93s | ✅ |
| 9 校准开关 | 1s | ✅ |
| 10 四 stage | 135s | ✅ |
| 11 JXP/US DAC | 5s | ✅ |
| 12 清标志 | 0s | ✅ |

### ALN-003（`run_20261130_144307`，13/13 通过，851s）

| 用例 | 耗时 | 结果 |
| --- | --- | --- |
| 1 恢复出厂 | 346s | ✅ |
| 2 北口 ds-profile | 28s | ✅ |
| 3 南口 ds-profile | 28s | ✅ |
| 4 legacy RLSP | 1s | ✅ |
| 5 频谱（Mid-Split） | 30s | ✅ |
| 6 配置态 MID_SPLIT | 1s | ✅ |
| 7 重启（boot-id 判定） | 210s | ✅ |
| 8 频谱检查 | 1s | ✅ |
| 9 PAB FreeRun + eCM | 82s | ✅ |
| 10 校准开关 | 1s | ✅ |
| 11 四 stage | 118s | ✅ |
| 12 JXP/US DAC | 5s | ✅ |
| 13 清标志 | 0s | ✅ |

### ALN-004（`run_20261130_150527`，16/16 通过，908s）

| 用例 | 耗时 | 结果 |
| --- | --- | --- |
| 1 北口 ds-profile | 29s | ✅ |
| 2 南口 ds-profile | 28s | ✅ |
| 3 us-profile RLSP + legacy | 9s | ✅ |
| 4 频谱（Full FDX bidi） | 63s | ✅ |
| 5 配置态 FDX_FINE | 1s | ✅ |
| 6 NP SoC target TCP 29 | 0s | ✅ |
| 7 重启 | 181s | ✅ |
| 8 频谱检查 | 1s | ✅ |
| 9 PAB FreeRun（FDX 配置）+ eCM | 62s | ✅ |
| 10 CM SNMP operational | 0s | ✅ |
| 11 AUTO 校准 | 137s | ✅ |
| 12 NAFE 校准（NP DS 关闭） | 62s | ✅ |
| 13 应用 NAFE 输出 + 恢复 TCP | 0s | ✅ |
| 14 重启 | 181s | ✅ |
| 15 二次校准（manual ds1/ds2/ds3/us1） | 152s | ✅ |
| 16 清标志 | 0s | ✅ |

### ALN-005（`run_20261130_152128`，17/17 通过，1041s）

| 用例 | 耗时 | 结果 |
| --- | --- | --- |
| 1 北口 ds-profile | 57s | ✅ |
| 2 南口 ds-profile | 57s | ✅ |
| 3 us-profile RLSP + legacy | 24s | ✅ |
| 4 频谱（Partial FDX，freq-exclusion） | 76s | ✅ |
| 5 NP SoC target TCP 29 | 0s | ✅ |
| 6 配置态 FDX_FINE | 1s | ✅ |
| 7 重启 | 179s | ✅ |
| 8 频谱检查 | 1s | ✅ |
| 9 PAB FreeRun + eCM | 93s | ✅ |
| 10 校准开关 | 1s | ✅ |
| 11 首次 manual 校准 | 156s | ✅ |
| 12 JXP tilt | 0s | ✅ |
| 13 NAFE 校准（NP DS 关闭） | 62s | ✅ |
| 14 干扰比 + target TCP | 0s | ✅ |
| 15 重启 | 179s | ✅ |
| 16 二次 manual 校准 | 155s | ✅ |
| 17 清标志 | 0s | ✅ |

### ALN-006（`run_20261130_154548`，17/17 通过，946s）

| 用例 | 耗时 | 结果 |
| --- | --- | --- |
| 1 北口 ds-profile | 29s | ✅ |
| 2 南口 ds-profile | 29s | ✅ |
| 3 us-profile RLSP + legacy | 10s | ✅ |
| 4 频谱（Partial FDX bidi + freq-exclusion） | 128s | ✅ |
| 5 NP SoC target TCP 29 | 0s | ✅ |
| 6 配置态 FDX_FINE | 1s | ✅ |
| 7 重启 | 200s | ✅ |
| 8 频谱检查 | 1s | ✅ |
| 9 PAB FreeRun + eCM | 53s | ✅ |
| 10 校准开关 | 1s | ✅ |
| 11 首次 manual 校准 | 152s | ✅ |
| 12 JXP tilt | 0s | ✅ |
| 13 NAFE 校准（NP DS 关闭） | 12s | ✅ |
| 14 干扰比 + target TCP | 0s | ✅ |
| 15 重启 | 180s | ✅ |
| 16 二次 manual 校准 | 151s | ✅ |
| 17 清标志 | 0s | ✅ |

### ALN-008（`run_20261130_160305`，4/4 通过，366s）

| 用例 | 耗时 | 结果 |
| --- | --- | --- |
| 1 AUTO 校准 | 117s | ✅ |
| 2 SEMI-AUTO（DS1 起）校准 | 117s | ✅ |
| 3 MANUAL 各 stage（ds1/ds2/ds3/us1） | 126s | ✅ |
| 4 校准状态 | 6s | ✅ |

## 运行历史（含失败尝试，供追溯）

| 运行目录 | 结果 | 失败点 |
| --- | --- | --- |
| `run_20261130_133337` | ALN-003 13/13 过（11.4 min） | 无 |
| `run_20261130_140124` | ALN-001 4/4 过（5.7 min） | 无 |
| `run_20261130_140922` | ALN-002 12/12 过（9.2 min） | 无 |
| `run_20261130_142001` | ALN-003 中止 | case7 重启判定竞态（uptime 比较失效），已修复为 boot-id |
| `run_20261130_144307` | ALN-003 13/13 过（14.2 min） | 无 |
| `run_20261130_150315` | ALN-004 中止 | case3 us-profile 的"commit 后等通路"bug（并发会话残留），已修复 |
| `run_20261130_150527` | ALN-004 16/16 过（15.1 min） | 无 |
---

# PAB 复测记录（2026-11-30）

> 一次性跑完整 PAB sheet（16 套件，`run_20261130_162229_PAB`）。
> eCM 判定已改为 `sc_cli get_pab_status` 的 `eCM online` 字段（PAB-001-3 / PAB-016-1）。
> IT-ENV-001 已 **5/5 全过**：固件服务器 = 测试机 IPv6 `2001:50:7:19::111`
> （DUT 在 IPv6 管理网，IPv4 不通；URL 加方括号，`IT COMMON - Firmware Http Url` /
> `ViperFirmware` 已支持）；序列号已更新为 `SCMLSA2603003A`；上传改为
> "服务器已有同尺寸镜像则跳过"。**大流量路径曾因 IPv6 MTU 黑洞（路径 MTU ≈1420，
> 服务器按 1500 发包）在 ~106KB 处断流**——已通过给 DUT 网段加 `mtu 1400` 路由解决。

## PAB 汇总表

| 套件 | 运行结果 | 套件耗时 | 备注 |
| --- | --- | --- | --- |
| PAB-001 | 3/3 通过 | 1.6 min | 配置 + FreeRun + eCM（PAB 字段） |
| PAB-002 ~ PAB-009 | 各 1~2/1~2 通过 | ~0s | gNMI GET PAB result 容器 / stage1~7 |
| PAB-010 / PAB-011 | 各 2/2 通过 | ~0s | gRPC 配置/状态 + CLI 交叉核对 |
| PAB-012 | 2/2 通过 | ~0s | gRPC SET 配置 + 读回 |
| PAB-013 | 3/3 通过 | 0.9 min | gRPC START + 等一轮结束 |
| PAB-014 | 3/3 通过 | ~0s | gRPC STOP + 静止检查 |
| PAB-015 | 3/3 通过 | 0.9 min | gRPC RESTART + 等一轮结束 |
| PAB-016 | 2/2 通过 | 5.7 min | 恢复出厂 + FreeRun boot-up（含 338s 重启等待） |

**合计：16 套件 / 29 用例全部通过，套件执行时间 9.2 min。**

## PAB 逐用例明细

| 套件 | 用例 | 耗时 | 结果 |
| --- | --- | --- | --- |
| PAB-001 | 1 Preset 配置 | 1s | ✅ |
| PAB-001 | 2 触发 FreeRun + 状态 | 97s | ✅ |
| PAB-001 | 3 eCM online（PAB 字段） | 0s | ✅ |
| PAB-002 | 1 GET PAB result 容器 | 0s | ✅ |
| PAB-002 | 2 各 stage 叶子检查 | 0s | ✅ |
| PAB-003 ~ PAB-009 | 1 GET stage-1 ~ stage-7 result | 各 0s | ✅ |
| PAB-010 | 1 GET 配置（gRPC） | 0s | ✅ |
| PAB-010 | 2 gRPC/CLI 交叉核对 | 0s | ✅ |
| PAB-011 | 1 GET 状态（gRPC） | 0s | ✅ |
| PAB-011 | 2 gRPC/CLI 交叉核对 | 0s | ✅ |
| PAB-012 | 1 SET 配置（gRPC） | 1s | ✅ |
| PAB-012 | 2 GET 读回核对 | 0s | ✅ |
| PAB-013 | 1 START 命令 | 0s | ✅ |
| PAB-013 | 2 START 后状态 | 0s | ✅ |
| PAB-013 | 3 等一轮结束 | 55s | ✅ |
| PAB-014 | 1 STOP 命令 | 1s | ✅ |
| PAB-014 | 2 STOP 后状态 | 1s | ✅ |
| PAB-014 | 3 PAB 静止检查 | 0s | ✅ |
| PAB-015 | 1 RESTART 命令 | 0s | ✅ |
| PAB-015 | 2 RESTART 后状态 | 0s | ✅ |
| PAB-015 | 3 等一轮结束 | 52s | ✅ |
| PAB-016 | 1 FreeRun boot-up（恢复出厂+重启） | 338s | ✅ |
| PAB-016 | 2 配置核对 | 0s | ✅ |

---

# CF 复测记录（2026-11-30，逐项）

> CUST_FACING 逐项测试；失败即停下确认是否为脚本问题。
> 已确认脚本问题并修复：CF-002（账号 admin + HAL 改 cliwrapper）。
> 已确认如实失败：CF-003-2（`comcast` 字段仅存在于内嵌出厂数据，部署文件无——模板/固件侧差异）。
> IT-ENV-001 已 **5/5 全过**：固件服务器 = 测试机 IPv6 `2001:50:7:19::111`
> （DUT 在 IPv6 管理网，IPv4 不通；URL 加方括号，`IT COMMON - Firmware Http Url` /
> `ViperFirmware` 已支持）；序列号已更新为 `SCMLSA2603003A`；上传改为
> "服务器已有同尺寸镜像则跳过"。**大流量路径曾因 IPv6 MTU 黑洞（路径 MTU ≈1420，
> 服务器按 1500 发包）在 ~106KB 处断流**——已通过给 DUT 网段加 `mtu 1400` 路由解决。

| 套件 | 运行目录 | 结果 | 备注 |
| --- | --- | --- | --- |
| CF-001 | `run_20261130_163702` | 0/1 | DUT sanity 脚本 2 项失败（NorthPortMonitorStatus / RF_Components），待确认 |
| CF-002 | `run_20261130_165756` | 4/4 通过 | 已修复（admin 账号 + cliwrapper HAL） |
| CF-003 | `run_20261130_164119` | 2/3 | CF-003-2 如实失败（comcast 字段缺） |
| CF-004 | `run_20261130_170726` | 2/2 通过 | 恢复出厂 + sc_nonvol，teardown 还原备份 |
| CF-005 | `run_20261130_171722` | 1/1 通过 | syslog 备份检查 |
| CF-006 | `run_20261130_171738` | 4/4 通过 | 出厂文件 + nonvol + EC PNM 统计 |
| CF-007 | `run_20261130_171759` | 2/2 通过 | show version / details |
| CF-008 | `run_20261130_173321` | 1/1 通过 | 配 north，不再恢复（供 CF-009 对齐） |
| CF-009 | `run_20261130_175616` | 1/1 通过 | south 配置，双端口同步对齐；south oob commit 容忍失败（模板行为） |
| CF-010 | `run_20261130_175828` | 1/1 通过 | us-profile north RLSP 读-改-恢复 |
| CF-011 | `run_20261130_180310` | 1/1 通过 | us-profile south RLSP 读-改-恢复 |
| CF-012 | `run_20261130_180335` | 1/1 通过 | 频谱配置 + HAL/文件核对 + 恢复 |
| CF-013 | `run_20261130_180534` | 2/2 通过 | 加/删 freq-exclusion |
| CF-014 | `run_20261130_180701` | 0/1 | 如实失败：重启后 HAL 多出 disable_dac 字段（DUT 残留 DAC 状态） |
| CF-015 | `run_20261130_cf016b` | 3/4 | CF-015-3 按预期红（固件拒绝 north-afe-atten/ds-output-atten，模板 PARTIAL PASS 同款）；CF-015-4 修复恢复值格式（ATTVALUE 2.00→2.0）后通过；9 个分量已清回出厂值 |
| CF-016 | `run_20261130_cf017d` | 5/5 通过 | CF-016-5 修复：flag 校验目标从 rfboard_data.json 改为 **ampapp_data.json**（源码确认 `set_auto_adj_legacy_vatt`/`set_ignore_np_ds_calib_adj` 路由到 sc-nonvol，非 rfboard_data.json）；落盘即时、无需重启；JXP tilt 仍在 rfboard_data.json 核对 |
| CF-017 | `run_20261130_cf018` | 11/11 通过 | 次选命令全过（board/频率/raw 写 3 项/adjust/EEPROM/温度/2 flag/calib_reset 读表写回/json 核对） |
| CF-018 | `run_20261130_cf019` | 1/1 通过 | sc_cli north AFE target TCP（set 回显 + 读回数值比对 + 恢复） |
| CF-019 | `run_20261130_cf020` | 1/1 通过 | sc_cli backoff（set 静默，读回为唯一证据） |
| CF-020 | `run_20261130_cf021` | 2/2 通过 | mgmtip show 字段校验 + static 往返（当前地址、去网关、FINALLY 恢复带网关） |
| CF-021 | `run_20261130_cf022` | 2/2 通过 | ASC AGC 开关（清 calib flag 看 FSM enabled，日志等级/模式/flag 全恢复） |
| CF-022 | `run_20261130_cf023e` | 3/3 通过 | HTTP 升级全流程（`upgradefw` 下载+刷写 → reset → boot-id → 版本核对）；曾失败于 **IPv6 MTU 黑洞**（~106KB 断流 → LoadMgr 卡死 → `LoadMgrInitiateSSD Failed`），MTU 路由修复 + 重启后全过 |
| CF-023 | `run_20261130_cf024d` + `cf024e` | 3/3 通过（两次运行） | WBFFT 频谱升级前后比对：before=00.04.005、after=007ER5，指标由台架脚本计算。**修复：抓频文件改拉到测试机本地 `wbfft_captures/`**（nonvol_active 不跨升级保留） |
| CF-024 | `run_20261130_cf025` | 3/3 通过 | 降级后频谱比对（00.04.005 vs before 00.04.005）；DS Tracker app 已按前置要求删除；同样拉到本地比较 |
| CF-025~032 | — | 跳过 | LED/ICS 功能需人工按键与目视观察（ICS 8/16 dB、LED 状态机），不实测；套件已文档复核 |
| CF-033 | `run_20261130_cf034` | 1/1 通过 | gNMI capabilities 检查（版本/模型/编码/JSON） |
| CF-034 | `run_20261130_cf035` | 1/1 通过 | gNMI 全树 walk |
| CF-035 | `run_20261130_cf036` | 1/2 | CF-035-1 GET amp-identification 过；CF-035-2 如实失败：SET device-location 9 字段被固件拒（`internal set failed: Invalid input param`，IT_DUT_REFERENCE 已记录） |
| CF-036 | `run_20261130_cf037` | 1/2 | CF-036-1 GET 双端口 ds-profile 过；CF-036-2 按预期红：原子 SET ds-profile 被固件拒（`Invalid input param`） |
| CF-037 | `run_20261130_cf038b` | 2/2 通过 | 开头加恢复出厂（`restore factory config`，解决 CF-008/009 遗留 profile 名不一致）后双端口 ds-profile 比对通过 |
| CF-038 | `run_20261130_cf039b` | 1/1 通过 | gNMI SET north rlsp；修复 jq 输出带 ANSI 色码（`jq -r` → `jq -Mr`）后数值比对通过 |
| CF-039 | `run_20261130_cf040` | 1/1 通过 | gNMI SET south rlsp |
| CF-040 | `run_20261130_cf041b` | 0/1 按预期红 | SET /spectrum-allocation 被固件拒（`Invalid input param`，IT_DUT_REFERENCE 已记录）；初始 GET 断言已修（frequency-exclusions 空时被 gNMI 省略） |
| CF-041 | `run_20261130_cf042c` | 3/3 通过 | rf-components 展示（gNMI/clish）；按模板修正：去掉参考机硬编码范围（模板无范围要求，只要三处一致），改"gNMI 值必须是实数" + 修正 attenuation-db 键提取 |
| CF-042 | `run_20261130_cf043d` | 2/2 通过 | gNMI SET north AFE 衰减；**修复：SET 值从固定 19/20/21 改为 GET 原值 +1/+2/+3**（大值会切断 RF 链路致设备无响应/eCM offline，实测复现两次）；RF 板核对改容差比对（7.908 vs 7.91） |
| CF-043 | `run_20261130_cf044` | 1/1 通过 | gNMI 读 SP_DS_ATT（两条下游衰减路径） |
| CF-044 | `run_20261130_cf045` | 0/3 按预期红 | SET ds-output-eq-db 的索引路径在本固件不存在（`ds-output-eq-db` 是叶子非 list，IT_DUT_REFERENCE 已记录——CAMP-2540 同类）；SET 不生效、文件未写入 |
| CF-045 | `run_20261130_cf046b` | 3/3 通过 | gNMI SET 三个 PA bias；修复：rfboard_data.json 落盘等待 60s→180s（CF-016 经验：PA bias 落盘慢） |
| CF-046 | `run_20261130_cf047c` + 受控探测 | 0/3 如实失败 | SET legacy-us-input-atten（US_LEGACY_ATT_BEFORE_LNA）并读回；**根因（受控探测证实，非读反）：index 选择器塌缩**——树里只有一个 `legacy-us-input-atten[port=AMP_PORT_MAIN]` 条目（无 index key），index=0/1 读写同一分量 BEFORE_LNA（只 SET index=0→12.3 后 index0 和 index1 都读回 12.3）；模板的 index1=AFTER_LNA 在本固件不可达（始终 10.0）；gNMI SET 不写 rfboard_data.json（config 已 12.3 文件仍 8.0）——CAMP-2540 missing index 同类。DUT 已恢复（gNMI 8/8、CLI 8.00/10.00、文件 8.0/10.0） |
| CF-047 | `run_20261130_cf048` | 3/3 通过 | gNMI SET us-fdx-equalization-db（US_FDX_OUT_VCEQ）11→9.5：gNMI 读回/CLI config/文件 us_fdx_out_vceq_tilt_db 三处一致；teardown 恢复 11 |
| CF-048 | `run_20261130_cf049` | 3/3 通过 | gNMI SET us-fdx-attenuation-db（US_FDX_OUT_ATT）31.5→18.5：三处一致（含文件落盘）；teardown 恢复 31.5——31.5→18.5 大跳变未挂设备，印证 CF-042 挂死是 index 节点特有、普通叶子无碍 |
| CF-049 | `run_20261130_cf050` | 2/2 通过 | gNMI SET north-port-switch-path UPSTREAM→DOWNSTREAM 均成功并读回，CLI get_np_monitor_input=downstream；**IT_DUT_REFERENCE 旧记录（00.04.006ER3：SET 被拒 `failed RfiPalCfg::setNorthPortSwitch`）在 007ER5 已修复**；teardown 恢复 DOWNSTREAM |
| CF-050 | — | 跳过 | gNMI 触发固件升级（BENCH）；经用户确认跳过（CF-022 已实测升级全流程；重跑会触发同版重刷 ~20 分钟重启） |
| CF-051 | `run_20261130_cf052` | 1/1 通过 | gNMI SET `/system-control/reset-control/reset`=RESET_HARD 硬重启；SSH 会话按预期断开、uptime 证明真正重启，~4-5 分钟恢复（007ER5 不变） |
| CF-052 | `run_20261130_cf053b` | 11/12 | 容器字段语义 12 条；**修复：4 个 list 字段（ds-monitor-stage-status/segments/ec-convergence/ec-measurement）的 FOR 循环 `IN ${list}`→`IN @{list}`**（`${list}` 被当单个元素、整表作一项迭代——CF-050-4 同款潜在 bug 一并修）；CF-052-12 wbfft-capture 按预期红（本固件无此树，capability 却宣告 wbfft-capture-v1） |
| CF-053 | `run_20261130_cf054` | 1/1 通过 | GRPC：WBFFT capture（**007ER5 有真实数据**，ER3 无）；2026-12-07 按新模板从旧 CF-054 拆出（原 run 里是第 1 条） |
| CF-054 | `run_20261130_cf054` | 3/3 通过 | GRPC 硬件安装三步（原 run 里是第 2~4 条）：GetPreAlignmentStatus（与 get_pab_status+gNMI 一致）、SetInitialConfiguration（**007ER5 成功**，ER3 HAL 拒绝；改写了 ds/us-profile 已手动恢复出厂 Profile-3+rlsp8）、StartCalibration（**完整跑完 SUCCESS**，ER3 第一阶段就失败）；IT_DUT_REFERENCE 三处旧限制已更新 |
| CF-055 | `run_20261130_cf055` | 2/2 通过 | gRPC US FDX DAC power mode：GET + SET ENABLED/DISABLED 读回一致，恢复原值（volatile） |
| CF-056 | `run_20261130_cf056` | 0/3 如实失败 | DS Tracker：SET DPM 配置被拒 `Dstracker is not ready.`（CF-024 前置已删 app；**注意 GetDpmConfiguration 可读**——只有 SET 失败）、loop 状态 IDLE≠RUNNING_ENABLED、无 dstracker 进程；SET 被拒故 DPM 配置未变 |
| CF-057 | `run_20261130_cf057c` | 1/1 通过 | SSH 登录 banner 配置/核对/移除；**修复：banner 输入模式无提示符**——等默认提示符会超时并触发库重建会话（丢失输入模式），改为第 1 步等输出尾部（`...without leading spaces`）、第 2 步等文本回显 |
| CF-058 | `run_20261130_cf058` | 2/2 通过 | SSH 认证设置 + idle timeout（BENCH）：password/public-key-auth 开→禁（固件拒绝禁用的分支断言）、idle-timeout 60s 读写，teardown 全还原 |
| CF-059 | `run_20261130_cf059c` | 4/4 通过 | 用户/密钥管理：用户增删+哈希密码、客户端 key 导入/覆盖/删除、host key 生成/清除、无密码用户+当前用户 key；**修复：key 读取 strip 前导换行（Marked 通道）+ 当前用户改从 SSH 设置取（${SSH_DUT_IT}[username]，本 DUT=admin 非 amp_admin）** |
| CF-060 | `run_20261130_cf060` | 2/2 通过 | SSH 到 eCM：eCM OPERATIONAL + ping 0% 丢包 + ssh 要求密码（Permission denied）；HttpPoD 密码生成是台架步骤，脚本只验 DUT 能答的部分 |
| CF-061 | `run_20261130_cf061c` | 4/4 通过 | sc_msc_cli 9 命令；**修复：controller setter 在 007ER5 已实现但只能沿优先级上调（NONE<ASC<MGC<PAB=ALN，下调被拒 `Failed to set`）——改用被拒分支断言；state setter 仍是 no-op；MGC timeout 断言去多余冒号** |
