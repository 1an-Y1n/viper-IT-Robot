# LE IT 自动化进度 (DZ300-1757)

把 LE IT 测试模板 `Viper_LE-CAMP-00.04.008_IT_20261204.xlsx` 的每个测试项
变成 Robot Framework 自动化脚本。这份文件记录**逐项复核**的进度：每复核一项，
在这里写清楚「测试项的目的与内容 → 测试步骤 → 脚本怎么写的 → 实测有没有通过」。

| | |
| --- | --- |
| 模板 | `Viper_LE-CAMP-00.04.008_IT_20261204.xlsx`（2026-12-07 起；编号与旧模板 `Viper_LE-CAMP-00.04.006_IT_20261111.xlsx` 不同，见下面 2026-12-07 的说明）(Jira DZ300-1757) |
| 范围 | ASC / ALIGNMENT / CUST_FACING / PAB 四个表，132 个测试项 / 132 行（新模板把旧模板里各占两行的 ASC-003、CF-054 拆成两项；CHANGELIST 不在本次范围）。**CUST_FACING 已按新模板重编号，ASC 仍是旧编号** |
| DUT | 用户提供的 cm0 IPv6；2026-11-24 实测序列号 `SCMLSA26200016`，HW `06.05`，SW `00.04.006`，与历史目标 `.233` 一致 |
| 换过的 DUT | `172.21.48.230` / `SCMLSA2619005A` / HW 06.05 / SW 00.04.006（被别人占用）→ `172.21.48.226` / `SCMLSC25240006` / HW 04.0 / SW 00.04.006ER3（自己复位过两次）→ **`.233`**。模板是照着**正式版 00.04.006 + HW 06.05** 写的，现在这台正好对上 |
| 工程 | `viper_robot/viper-IT-Robot`（独立 Git 仓库）；旧项目 `dz1757_autotest/robot_viper` 保留作迁移参考 |
| 工作流 | `AGENT.md`（逐项复核的步骤、生成器怎么用、实机怎么探、不能做的事） |
| 复核顺序 | 按模板 sheet 顺序：PAB → ALIGNMENT → ASC → CUST_FACING |

## 2026-12-09 PAB-002~009 统一为「确保 PAB 完成 → 读 pab-result → 查 stage」

用户要求 PAB-002 和 PAB-003~009 同构（`IT/_generator/sheet_pab.py`）：

- 每条先 `sc_cli get_pab_status` 断言 `Completed=Yes` / `eCM online=Yes` /
  `Running Mode=FREERUN`；未完成则按 PAB-001 流程恢复 FreeRun（stop →
  free_run → 等管理路径恢复 → 等终态字段），**最多 3 次**，超过即 fail
- 再 `gnmic ... get --path pab-result` 读整个容器：PAB-002 查 stage-1~7
  都存在且 status=OK；PAB-003~009 各查**单个** stage
  （003→stage-1 … 009→stage-7）存在且 status=OK
- **叶子完整性检查已从这些项移除**（用户要求 003~009 与 002 同构、只查
  stage）；58 个叶子的清单仍存档在 `STAGE_LEAVES` 供对照
- 页面数据已重新生成；`Gnmi Leaf Should Exist` 的显示改为被查的叶子名
  （不再显示 `${container}`）
- 实机：PAB-002（45 步）、PAB-003（21 步）、PAB-009（21 步）均 PASS；
  dryrun 全量 0 failed
- ⚠️ 运行时长：PAB 未完成时单条最多要等管理路径 600s + 终态 300s（每次重试），
  campaign 排期要按最坏情况算

## 2026-12-09 全部套件合并为「一项一用例」（PAB / ALIGNMENT / CUST_FACING）

用户要求：所有测试脚本都只有一个用例。在生成器 `IT/_generator/writer.py`
新增 `merge_suite_cases`，`build.py` 对 PAB / ALIGNMENT / CUST_FACING 三个
sheet 的每个套件把多个用例合并成一个：

- body 按顺序拼接；doc 步骤跨用例连续重新编号（Step 1..N）；tags 合并去重；
  log 用第一个用例的（整个套件写同一个文件）；case 变量合并保留
- 结果：PAB 16 项、ALIGNMENT 15 项、CF 61 项全部为 1 个用例（共 92）
- ASC 保持原有的用例结构（不在 review 范围）
- dryrun：IT 137 tests / 0 failed / 18 skipped（合并前 325）；实机验证
  PAB-002（1 用例 18 步）、PAB-010（1 用例 18 步）均通过
- 页面的用例数同步更新（gen_data 读取合并后的 spec）

## 2026-12-10 CF-022 升级失败立即中断；upgradefw 超时 300 → 600

用户报告：升级失败时测试没中断，还在轮询等待；超时 300 可能太短。探测确认：
`upgradefw` 启动失败时**命令立即返回** "Failed to start upgrade"
（`LoadMgrInitiateSSD Failed`），而 `software-upgrade-status` 树**根本不出现**
（NotFound）——`Wait For Software Upgrade Status` 会傻等满 900 秒。
修复（dryrun 通过，未实机——升级固件需用户确认）：
- `upgradefw` 超时 300 → **600**（下载大镜像 + 写 flash）
- 命令返回后检查输出：含 fail/error → **立即 Fail**（不再进 gNMI 轮询）
- `Wait For Software Upgrade Status`：status 出现 INVALID/FAILED/ERROR →
  **立即 Fail**（兜底升级中途失败）
- 页面数据已重新生成（flow 4 显示超时 600 秒）

## 2026-12-08 CF-022 升级后不再和 old fw 对比；移植 708 的写入校验

用户要求：CF-022 的断言改成「升级后不和 old fw 做对比」。已改（未提交）：

- **删掉「不是旧版本」的断言**：`Should Not Contain    ${file}    SW_VERSION=${old_version}`
  连同算 `old_version` 的那行、用例变量 `old_image` 一起去掉。升级前的镜像仍然读
  `/sc_versions.txt` 记在日志里（`The version of the DUT before the upgrade: …`），
  只是不再参与断言。`${FW_IMAGE_OLD}` 变量本身保留——`IT_Env.resource` 还要用它查
  服务器上的两个镜像。
- **升级后仍然查在测镜像**：`SW_VERSION=${version}` + `IMAGE_NAME=${new_image_name}`
  （镜像名带 build 时间戳，比原来的 `IMAGE_NAME=Viper_LE-CAMP-${version}` 严：
  同一个 release 的两个 build 也能区分）+ clish `show version` 里有 `${version}`。
- **移植 708 分支的写入校验**（`0f37633`，用户确认）：`upgradefw` 包 TRY/EXCEPT
  （timeout 1800 → 300），新增公共关键字 `IT COMMON - Wait For Software Upgrade Status`
  轮询 gNMI `software-upgrade-status[file-name=…]` 直到 `is-next-active=true` +
  `status=VALID`；原来「必须回 `Successfully upgraded the image`」的断言去掉
  （708 上写完 flash 后 clish 会话不回来，`run_20261208_143156` 因此挂了 1897 s）。
- 用例数不变（2）；dryrun 全树 331 tests / 0 failed（IT 326：303 passed + 23 skipped），
  `robotcode analyze code` Errors: 0。**还没在实机上跑**。

**为什么**：12-07 的两个 campaign 里 NEW / OLD 都是同一个 release 的两个 build
（009：`…-20261207071037` ← `…-20261206222731`；708：`…-20261207071328` ←
`…-20261206222431`），`SW_VERSION` 一样，「升级后不能带旧版本」这条断言永远不可能通过
——`run_20261207_175553`（009）和 `run_20261207_180259`（708）的 CF-022-2 都是这么挂的。
升级本身是成功的：日志里 `Successfully upgraded the image` → `reset` → boot id 变 →
`/sc_versions.txt` 已经是 NEW build。

## 2026-12-08 CF-001 开头先恢复出厂（sanity 的结果依赖 DUT 状态）

用户要求：CF-001 在最开始执行恢复出厂命令。已改（未提交）：

- `IT/_generator/sheet_cust_facing.py` 新增 `_factory_reset_case()`，放到 CF-001 的
  `cases` 最前面；原来的 sanity 用例顺延成 `[CF-001-2]`。用例数 1 → 2，
  日志 `CF-001-0_factory_reset.log` / `CF-001-1_sanity.log`。
- 这一条和 CF-037 开头那条完全一致（同一套关键字，不重复造）：
  读 boot id → `restore factory config`（`Run Keyword And Ignore Error`，命令的回包
  会在断连时丢掉，所以不判它的输出）→ `Wait For Dut To Have Rebooted` 比 boot id
  证明真的重启了 → `Wait For Dut To Come Back`（含等 gNMI 回来）。实测 CF-037 这条
  在 708 设备上 5 分半回来（`run_20261207_180259` 20:16:52 → 20:22:27）。
- **为什么**：sanity 读的是 DUT 的状态（gNMI 树），上一项留下的残留会让它报失败。
  708 campaign `run_20261207_180259` 里 CF-001 就红了 2 项
  （`test_RF_Components_GetSetGet`、`test_SpectrumAllocation_Get`）；
  708 分支的记录也写了「校准失败残留会让 sanity 报 4 项失败，恢复出厂后全绿」。
- 没有加 `bench=True`：CF-037 同样恢复出厂也不带 BENCH tag，保持一致，
  `./run_it.sh -e BENCH` 不会因此把 CF-001 排除掉。
- dryrun 通过（`IT_ENV IT/CUST_FACING/CF-001` 2/2）；**还没在实机上跑**。
  恢复出厂后 sanity 用例第一步「等到没有 alignment 在跑」仍是 300 s 超时，
  如果新出厂的机器跑一轮 PAB/alignment 超过 5 分钟，需要把这一步放宽
  （或像 ALN-002~006 那样加一条等 PAB `DONE`/`IDLE` 的用例）。

**2026-12-09 首次实机：写修复脚本失败，根因在 ViperSSH 库（已修），复跑通过。**

- 第一次实机在 `Write Sanity Fix Script On Dut` 失败：
  `Timeout while waiting for the prompt of the shell after sending 6011 characters. Received: ''`
  ——`write_file` 把整个 base64 here-doc（6011 字符）**一次 sendall** 发给 DUT 的 pty，
  pty 输入缓冲只有 4096 字节，尾部（here-doc 结束符）被吞，bash 永远等不到结束
  → 120 s 等 prompt 超时 → 会话重建但命令不重发 → FAIL。
  台架探针复现：一次性发送 5866 字符 25 s 零回显；**逐行发送**完整执行
  （here-doc 闭合、`RC=0`、文件 4261 字节正确）。2000 字节分块也不行。
- 修复：`lib/Viper/ViperSSH.py` `_cmd_recv` 的 `send_all` 分支改为**逐行发送 + 20 ms 间隔**。
  影响面：`send_all=True` 只有 `write_file`（`Write Sanity Fix Script On Dut`）这一个调用点。
- 复跑 CF-001：**PASS**（rc=0，30 步）——脚本 4261 字节写入并 sha256 校验通过，
  sanity 检查 `Total: 15; Run: 15; Passed: 15; Failed: 0`。

## 2026-12-08 ALN-002/003/004/005/006 按模板补 preconditions、频点改回 Procedure 的值

用户核对模板后提出两点，都改了：

1. **Preconditions 没做**。模板 ALN-002/003/004/005/006 的 Preconditions 都是
   「1. `restore factory config` + reboot；2. 重启后等 PAB `Running Status = DONE` /
   `Current Stage = IDLE`」，脚本之前只有 ALN-001/ALN-003 做了 factory reset，
   第二条哪里都没做，ALN-002/004/005/006 直接从配 lineup 开始。
   新增 `_pab_idle_case`（读 `sc_cli get_pab_status`，`Wait For Dut Cli Fields` 等
   DONE/IDLE，超时 1800 s），并把 `_factory_reset_case` + `_pab_idle_case` 放到
   五条套件最前面；ALN-003 原本就有 factory reset，只补了「等 PAB」。
   lineup 守卫的判定从「前 4 条」改成「前 6 条」（2 条 precondition + 4 条 lineup），
   否则 RLSP / spectrum 失败不会再跳过后面的用例。

   > 这也解释了 ALN-005 的 commit 为什么慢：没做 factory reset，ALN-005 是在
   > ALN-004 校准过的单位上直接改 lineup 的。同样的 commit 在没校准的单位上是
   > 5–6 s（ALN-002/003/004），校准之后 north 62–63 s、south >180 s。

2. **clish 里的数值以 Procedure 列为准**（用户明确要求）。之前脚本按 Expected Output
   列写，和 Procedure 列不一致，这次全部改成 Procedure 的值：

| 套件 | ds-profile（north / south） |
| --- | --- |
| ALN-002 | profile-3，110000000~1216000000 Hz，31.8 / 45.0 dBmV |
| ALN-003 | profile-3，110000000~1216000000 Hz，31.8 / 45.0 dBmV |
| ALN-004 | profile-4，110000000~1216000000 Hz，32.0 / 53.0 dBmV |
| ALN-005 | profile-3，110000000~1096000000 Hz，36.0 / 46.4 dBmV |
| ALN-006 | profile-3，110000000~1096000000 Hz，31.8 / 46.4 dBmV |

其余 clish 数值（spectrum、PAB `set_pab_config`、target TCP、rlsp、interference
ratio、legacy rlsp 等）逐条对过，和用户给的 Procedure 一致。用例数：ALN-002 14、
ALN-003 14、ALN-004 18、ALN-005 19、ALN-006 19。dryrun 全过。

**还没对齐的地方（有意保留，或需要模板作者定）**

- **Expected Output 列还是旧数值**（ALN-002/003 写 120000000~1002000000、ALN-004 写
  108000000~1218000000、ALN-005 写 384000000~1098000000、ALN-006 写 108000000/31.8）。
  和 Procedure 列矛盾，这次按用户的指示以 Procedure 为准，Expected Output 列需要模板作者改。
- **spectrum 用例多几步「housekeeping」**：模板直接给 `subband 0/1/2 us`，脚本会先
  `subband add us` 补足三个 subband、再 `remove freq-exclusion` 清掉残留的 exclusion，
  因为出厂/上一轮留下的 spectrum 形状不一定是三个 subband。设的值和模板一致。
- **eCM 检查**：模板是 `sc_amphal_cli get_ecm_status` / `snmpget`，脚本用 PAB status 的
  `eCM online=Yes`（这版固件上 amphal 的状态不可靠，已记录）。
- **ALN-004 第二次 pass 的 target TCP**：模板 Procedure 写死了 `24.5`（现场日志的值），
  Expected Output 写的是「AFE 输入 TCP − 0.2 dB，不低于 23.5」；脚本按 Expected Output 算。
- **ALN-008** 也有同样的 precondition（factory reset + 等 PAB），这次没动（用户没要求）；
  它在 .233 上是 4/4 通过的。

## 2026-12-08 ALN-004 第二次校准之后 DUT 静默：两条读命令改成带重试

2026-12-07 的全表 campaign（`run_20261207_175553_PAB_ALIGNMENT_CUST_FACING`）里
ALN-004 只挂了最后两条：

- **ALN-004-15**（第二遍手动校准）：ds1/ds2/ds3/us1 四个 stage 都 `Result: SUCCESS`，
  最后一条 `show calibration-status` 等 15 s 没等到 `FDX-AMP(calibration)>`
  （18:44:21 发出，15.6 s 超时）。它一挂，后面的 `Clish Exit View` 和四条
  `STAGE_xx, Status: ALIGNED` 断言都没执行。
- **ALN-004-16**（清校准标志）：紧接着的 `sc_cli get_calib_req_config_flag`
  走 **root 会话**，同样 15.6 s 超时；`set_calib_req_config_flag false` 没执行，
  `ALN-004-calib_req_flag.log` 是空文件。

两个**独立**会话同时不响应约 30 s（18:44:21 → 约 18:44:53），18:44:54 ALN-005 的第一条
命令 0.6 s 就回了。所以不是「上一条把会话留在视图里」，是设备那 30 s 没回。

**2026-12-08 单独重跑 ALN-004：16/16 通过**（`result/aln004_20261208_111136`，936 s）。
同一位置 `show calibration-status` 6.0 s 返回、四个 stage 全 ALIGNED，
`get_calib_req_config_flag` 0.04 s 返回 `flag: false`。

**改法（用户定：用 `Wait Until Keyword Succeeds` 重试）**

- 新增 `IT COMMON - Clish View Command With Retry`（`resource/Common/IT_Common.resource`）：
  先按原样发一次；没回来就用 `Wait Until Keyword Succeeds    3x    10 s` 重复
  `IT COMMON - Clish Enter View And Run`（进视图 + 发命令）。超时后库会把会话重建到
  clish **顶层**，所以重试必须先进视图再发，不能只重发命令。
- `ALN-004-15` 的 `show calibration-status` 改用它；`ALN-002/-003/-004/-005/-006`
  的「清校准标志」第一条读改成
  `Wait Until Keyword Succeeds    3x    10 s    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag`
  （root 会话重建后就在 root 层，直接重发即可）。**写操作不重试。**
- 生成器 `IT/_generator/sheet_alignment.py` 改完重新生成 `IT/ALIGNMENT/`（15 个套件），
  套件本身没有手改。

**实测（不只是 dryrun）**：新关键字在台子上探过两次（`/tmp/probe_retry`，两条都 PASS）——
从视图内调用一次就过；从 clish 顶层调用时第一次故意失败（等不到视图提示符，回来的提示符是
`FDX-AMP>`），重试进视图后成功。dryrun 另外 16/16 通过。

**顺带确认的一件事**：`resp_timeout` 是**空闲超时**（等不到下一段数据才算超时），不是整条
命令的时限——`show calibration-status` 慢到 6 s 也不会超 2 s 的 timeout，只有设备**完全静默**
才会触发。所以那次 15 s 超时真的是设备不吭声，不是「命令慢」。记到 `IT_CONVENTIONS.md` 了。

## 2026-12-07 CUST_FACING 按新模板重编号（CF-005 补齐，旧 CF-054 拆成 CF-053 / CF-054）

新模板 `Viper_LE-CAMP-00.04.008_IT_20261204.xlsx`（和 `Viper_LE-CAMP-00.04.707_IT_20261203.xlsx`
编号一致）把旧模板 `Viper_LE-CAMP-00.04.006_IT_20261111.xlsx` 的编号改了，**内容没有增删**：
61 个测试项的 Summary / Description / Procedure / Expected Output 新旧逐项完全一致，
新模板只多了 Verified Version 和 Preconditions 两列。

| 旧模板 | 新模板 | 内容 |
| --- | --- | --- |
| 没有 CF-005（CF-004 之后直接跳到 CF-006） | CF-005 | syslog backup |
| CF-006 … CF-053 | CF-005 … CF-052 | 每一项 −1（syslog backup、factory 文件 + EC PNM、show version、…、没有专门用例的 gNMI 容器） |
| CF-054（两行） | CF-053 | wbfft capture（gRPC） |
| CF-054（两行） | CF-054 | HW installation（gRPC 三步） |
| CF-001 … CF-004、CF-055 … CF-061 | 不变 | |

这一轮做的：

- 生成器 `IT/_generator/sheet_cust_facing*.py` 的 id 和交叉引用全部重编号；旧 CF-054 的
  规格拆成 `CF-053`（1 条：WBFFT capture）和 `CF-054`（3 条：GetPreAlignmentStatus /
  SetInitialConfiguration / StartCalibration，spectrum 还原的 teardown 留在 CF-054）。
- 重新生成 `IT/CUST_FACING/`：**61 个套件**（原来 60 个），CF-005 是新增的目录，
  CF-053 / CF-054 是拆出来的两个套件。
- 文档和资源里的编号一起改：`IT_PROGRESS.md`（本文件）、`IT/README.md`、
  `IT_DUT_REFERENCE.md`、`IT_CONVENTIONS.md`、`ALN_TEST_LOG.md`、`CF_FAILURE_DETAILS.md`、
  `IT_PROGRESS_REPORT_20261130.md`、`unfinished_tests/README.md`、`images/README.md`、
  `tools/run_items.sh`、`variables/fw_variables.robot`、`resource/Common/IT_Common.resource`。
- 校验：全树 dry run `323 tests, 300 passed, 0 failed, 23 skipped`——和重编号前一样，用例总数
  不变（旧 CF-054 的 4 条拆成 CF-053 的 1 条 + CF-054 的 3 条）；`robotcode analyze code`
  `Files: 144, Errors: 0, Warnings: 23, Infos: 0, Hints: 32`——Files 从 143 变成 144，多出来的
  就是新拆出的 CF-053，Errors / Warnings / Hints 与重编号前一致。
- **历史 result 目录名不改**（例如 `result/run_20261127_104219_CF-015` 仍是旧编号下的那次运行），
  本文件里引用它们的地方保持原样。
- **ASC 没有动**：新模板同样把旧模板的两行 ASC-003 拆成 ASC-003（reset-agc-config）和
  ASC-004（ASC Disable），旧 ASC-004…ASC-039 变成新 ASC-005…ASC-040；自动化仍是旧编号，
  下一轮再对齐。

## 2026-12-07 CF 全表实机复测（`run_20261207_130311_CUST_FACING`）

用户更新了 `variables/dut_variables.robot`（DUT `2001:50:7:34:d06c:6155:b4ff:cac5`，
序列号 `SCMLSA2603003A`，就是之前那台旧板子）和 `variables/fw_variables.robot`
（本次发布 `Viper_LE-CAMP-00.04.009-20261206222731-PROD.img`，上一版
`Viper_LE-CAMP-00.04.008-20261203112406-PROD.img`）。两个镜像原本只在 `~/Downloads`，
已放进 `images/`，否则 `IT-ENV-001-1` 直接红。

- 环境检查 5/5 通过；CF 全表 **141 条用例：127 过、12 失败、2 跳过**（连环境检查 146 条：
  132 过、12 失败、2 跳过）；**61 个套件里 51 个全绿**；用时 6079 s。
- **CF-001 通过**：sanity `Total: 15; Run: 15; Passed: 15; Failed: 0`——retest4 剩下的
  `test_RF_Components_GetSetGet` 是另一台板子（00.04.707，18 个顶层键）才有的问题。
- 开局 DUT 是 00.04.008；CF-022 把 00.04.009 刷进 flash 但用例在重启前中断，CF-050 的
  `UPDATE_NOW` 才真正升级并重启。**跑完 DUT 在 00.04.009 上，`is-active: true`**。

失败的 12 条按原因分四类：

| 原因 | 用例 | 说明 |
| --- | --- | --- |
| 00.04.008 的固件行为 | CF-015-3、CF-015-4、CF-046-3、CF-050-3 | north-afe-atten 的 SET 被拒；`legacy-us-input-atten`（和 CF-015-4 里的 `us-fdx-atten`）重启后没落进 `rfboard_data.json`；`UPDATE_ROLL_BACK` 不支持 |
| 台架步骤没做 | CF-025-1、CF-026-1 | ICS 按钮要人按，衰减表里没有 8 / 16 dB 的差值 |
| 时序 | CF-056-3、CF-056-4 | DS Tracker 刚起来几分钟，五个 stage 的 `last-stage-status` 还是 false、syslog 里还没有 `Cached DS telemetry stage:0` |
| 前提 / 脚本 | CF-022-2、CF-022-3 | 开局 DUT 不在本次发布上（用例 2 的前提不成立）；`upgradefw` 刷写成功（`Successfully upgraded the image`），但 4 分钟刷写之后 ROOT 会话读 boot id 超时（`debug ssh show idle-timeout` 是 `unset`，不是空闲超时），用例在重启前中断 |

**已解决的十条**：CF-003-2 / CF-003-3——用户口径是这一项只比 version（RF board 三份、AMP 两份各一组），字段名比对删掉，改完在 00.04.009 上实测 2/2（`cf003_20261207_154809`）；CF-046-3——在 00.04.009 上复测 3/3 通过（`cf046_20261207_150428`），是 00.04.008 的行为；CF-015-4——还原逻辑改掉后 `cf015_20261207_161411` 通过；CF-022-2 / CF-022-3——升级前的版本不再检查（原用例 2 删除），`upgradefw` 之后先等管理路径再带重试读 boot id，`cf022_20261207_164142` 2/2 通过。CF-025-1 / CF-026-1——按用户要求改成「衰减表里没有任何差值（没人按 ICS 按钮）就 skip」，`ics_20261207_165431` 两条 SKIP。CF-056-3 / CF-056-4——按用户思路把周期改成 30 s（模板 3600 s），用例 3/4 轮询到出结果，teardown 恢复 3600 s，`cf056_20261207_172016` 4/4。**12 条全部收口**：10 条已解决；剩 2 条是 CF-015-3（固件拒绝 north-afe-atten / ds-output-atten）与 CF-050-3（`UPDATE_ROLL_BACK` 不支持）——**都已定为固件偏差，脚本不改，只记录**。

两条跳过：CF-023-2（那时镜像还没重启生效）、CF-024-1（DS Tracker 应用还在板上）。

**两条「通过」不算数**：`wbfft_captures/wbfft_capture_after_fw_upgrade.*` 是 2026-12-04 留下的
00.04.707 抓频，CF-023-3 和 CF-024-3 拿它当「升级后 / 降级前」的参照，和今天抓的 00.04.008
比，版本戳不同就往下走了（用例本身只查两个抓频来自不同固件、bin 数相同，四个指标是台架脚本算的）。
现在 DUT 已在 00.04.009 上，**再跑一次 CF-023 才是真正的升级前后比较**（CF-024 要先删掉
DS Tracker 应用）。

另外记一个坑：CF-022 / CF-050 / CF-004 的用例里用 `${version}` 存固件版本，而 `run_it.sh`
给整轮跑注入了一个全局 `${VERSION}`（run 目录名）。Robot 变量名不分大小写，所以赋值之前读
`${version}` 读到的是 run 目录名（CF-022-3 失败后 live 页面上的期望值就是
`SW_VERSION=run_20261207_130311_CUST_FACING`）。赋值之后没问题，但这个名字要换掉。

## 2026-12-04 CF-001 改用内置的修正脚本（已上实机，还剩 1 项失败）

- CF-001 不再跑固件的 `/usr/bin/amp-gnmi-check.sh`：套件把 `resource/Sanity_test/` 里的
  5 个修正脚本写到 DUT `/data/Sanity_test/`，再从那里跑 `./amp-gnmi-check_fix.sh`。
- 实机 `run_20261204_172851_CF001_retest4`：部署与回读校验通过，sanity 汇总
  `Total: 15; Run: 15; Passed: 14; Failed: 1`，这一项仍然是红的。
- DS / US profile 和 rf-components 的修正在 00.04.008 那台板子上都已生效（两项 profile 检查通过，
  板上值已还原）。17:25 手动重启过一次，那台板子的升级状态恢复正常（00.04.008 `is-active: true`）。
- retest4 跑在换上来的另一台板子上（`SCMLSC2636001B` / 00.04.707）：失败项是
  `test_RF_Components_GetSetGet`，那台 `/rf-components` 有 18 个顶层键（多一个标量
  `ds-output-attenuation-db`），rf-components 修正脚本写死 17 个键。
  详见下面 CUST_FACING 一节的 CF-001。

## 2026-11-24 新环境配置与本地验证

- 已在本机找到[旧项目配置](../../dz1757_autotest/robot_viper/variables/)和历史
  `result/`，模板及 User Guide 也已迁移；用户确认当前没有固件源码。
- 已将旧项目的三个变量文件迁移到本项目 `variables/`，保留原有 SSH 账号和
  密码，仅将 SSH host 改为用户提供的 cm0 IPv6。文件权限为 `0600`，已确认被
  Git 忽略。gNMI/gRPC 仍指向 DUT 内部 loopback。旧文件未改动。
- 目标 IPv6 的路由查询成功，ping 2/2、0% 丢包；已通过 tether 成功 SSH，并
  以只读 `show version` 和 DUT 内 loopback gNMI
  `get --path '/amp-identification/serial-number'` 核对设备身份：序列号
  `SCMLSA26200016`、HW `06.05`、SW `00.04.006`。设备身份与历史台架 `.233`
  一致。`TETHER_PASSWORD` 只从忽略的变量文件读出并临时传给本次 tether 进程，
  未保存为 shell 配置或输出。ASC-002 普通重启及恢复出厂后均通过同一 IPv6
  成功重连。
  固件服务器、镜像和 CM SNMP 地址也仍需按实际台架核实。
- 用户允许只读状态核验后，在 ASC-002 测试前通过 tether 查询到 AGC：
  `Legacy enable=true`、
  `Fdx enable=false`、`NP input adjust count=3`、`Track eCM power enable=false`；
  ASC 为 `FreeRun` / `inputInterval=120`，eCM 为 `Operational`，ADU 为
  `TRACKING`。这是测试前快照；后续按授权完成了完整 ASC-002 序列。
- 用 DUT 上无参数 `sc_cli set_agc_config`（只显示用法）实测当前 00.04.006
  的 18 项 ID：`3=LEGACY_FLAG`、`4=FDX_FLAG`、`8=TRACK_ECM_POWER_FLAG`；
  与 ASC-002 模板的 `3 1` / `8 1` 一致。无参数调用回答
  `Invalid number of inputs 0` 后打印帮助，是预期用法输出，不是设置失败。
  User Guide 10.10 的 13 项 ID 表与这个 DUT 版本不一致。
- ASC-002 完整实现和实机复核已完成，1/1 通过；测试后的 AGC 工厂默认值已
  核对，详见下方 ASC-002 记录。
- 已独立重建 `.venv`：Python **3.12.16**、Robot Framework **7.4.2**、
  RobotCode **2.8.0**、Robocop **9.4.0**；uv **0.13.9** 位于用户目录，
  未替换系统 Python。VS Code 已安装 RobotCode 扩展；解释器切换工具虽返回
  成功，Pylance 回读仍为 `/usr/bin/python3`，编辑器切换尚未确认生效。
  当前 VS Code 打开的是上级 `DZ300-1757`，需在该工作区选择本项目
  `.venv/bin/python` 并重载确认；终端验证均显式使用项目解释器。
  PyPI 直连超时，依赖安装使用清华 PyPI 镜像；Python 运行时来自官方 GitHub
  发布包，并与官方 `SHA256SUMS` 校验一致。
- 本地回归：unittest **43/43**；RobotCode 全树分析 **154 文件、0 错误**
  （17 warnings、27 hints）；全树 dry-run **315 项、305 passed、10 skipped、
  0 failed**。当前 ASC-003 保留两个用例；ASC-004 因北口信号控制 API 尚未实现而
  保留 `robot:skip`，测试内容仍完整实现。
  `uv pip check` 确认 50 个已安装包兼容。
- ASC-002 已完成实机验证。ASC-003 首轮实机为 **1 passed / 1 failed**；失败是
  FDX=true 设置后重启，CLI 在 120 秒内仍读到 false。后续重跑在删除 AGC 活动
  文件并启动重启后被会话中断；只读 `show version` 确认 DUT 已重新上线且身份
  未变，但中断后的 AGC 文件和标志状态尚未核实。详见下方 ASC-003 记录。
- tether 首次按默认 `~/.ssh/id_rsa` 认证失败；用户明确授权从 DUT 变量配置
  读取密码并配置 tether。已仅通过子进程环境传入 `TETHER_PASSWORD` 完成版本
  与序列号读取；未将密码持久化进 shell 配置、命令参数或 Git。

> ⚠️ **2026-11-20 的一个坑**：脚本走的是 `variables/dut_variables.robot` 里的
> `SSH_DUT_IT`（`.233`），而 tether 的目标在 **shell 的环境变量**里
> （`TETHER_DEVICE_HOST`）。这一轮 shell 里的这个变量还是 `.230`（`~/.bashrc`
> 里已经改成 `.233` 了，但 shell 是改之前起的，tether 的 daemon 也是改之前
> 起的、一直连着 `.230`）。结果是：**tether 看到的数和脚本看到的数不是同一台
> 机器**，害我把「文件里的值过不了重启」这个结论记到了 `.233` 头上（其实是在
> `.230` 上看到的，`.233` 那一轮根本没重启）。
> 每次用 tether 之前先确认目标：
> `tether --status` 或者在 shell 里 `echo $SSH_CONNECTION`（在设备上看），
> 不确定就用 `tether --once amp_admin@172.21.48.233 "cmd"` 显式指定。

## 参考资料

模板的每一条期望都指向 SERCOMM LE User Guide 的章节。这份 User Guide 已经抽成
markdown 在 `3_camp/okf-bundle`（`chapters/` 是按章切好的文档，`raw/` 是 PDF 原文，
`index.md` 是目录）。逐项复核时以它为权威依据，实机为最终事实。

| Sheet | User Guide 章节 |
| --- | --- |
| PAB | 6 Pre-Alignment Procedure（配置与 FreeRun）、12 gRPC（PAB 服务） |
| ALIGNMENT | 4 Legacy US Cal Error、5 Configurations For Different Lineups、7 Calibration Procedure、9 gNMI 数据模型（alignment 容器）、12 gRPC（Calibration 服务） |
| ASC | 8 Automatic Signal Conditioning、10 Other Useful Commands（ASC/AGC 配置） |
| CUST_FACING | 1 Basic Operation（LED/ICS）、2 Directory and Files、3 Comcast CLI、9 gNMI、11 Firmware Upgrade、12 gRPC、13 DS Tracker、14 SSH、15 FAQ |

## 每次跑的证据放在哪

```bash
.venv/bin/robotcode robot --variable VERSION:run_20261119_1119 -d result/run_20261119_1119 IT
```

`--variable VERSION:` 决定命令原始日志落在 `result/<VERSION>/<suite>/`，
`-d` 决定 Robot 自己的 output.xml / log.html / report.html 落在哪。
两者用同一个名字，就是一个自包含的目录，跑完的证据单独留一份。

命令日志**按次追加**（同一个 suite 跑两次，内容接在后面），
所以留档要靠上面这个独立的目录。

每个用例现在有自己的日志文件（`PAB-002-1_gnmi.log` 这种），
不再是一个 suite 一个大文件。做法见 `IT_CONVENTIONS.md` 的
「Where the logs go」。

## 已知的 User Guide 与实机不一致的地方

逐项对照时发现的，先记在这里，到对应条目时再确认：

- **「恢复出厂配置」自己会重启 DUT**：User Guide 10.3 只写了
  `FDX-AMP>$ restore factory config`，没说它会重启。实机实测：**它会把配置
  换成出厂数据并立刻重启 DUT**（命令发出后 15 s 内 SSH 就断了，约 40 s 后回来）。
  所以「恢复出厂 → 设管理 IP → 重启」这个顺序在实机上做不到——
  重启发生在设 IP 之前。详见下面的「恢复出厂与管理 IP」

- **AGC 配置项编号**：User Guide 10.10 的 13 项 ID 表称
  `3 = SP_PSETMAX_MARGIN`、`6 = LEGACY_FLAG`、`8 = NP_INPUT_ADJUST_COUNT`、
  `11 = TRACK_ECM_POWER_FLAG`；当前台架 00.04.006 的
  `sc_cli set_agc_config` 无参数帮助实测为 18 项，其中
  `3 = LEGACY_FLAG`、`4 = FDX_FLAG`、`8 = TRACK_ECM_POWER_FLAG`。
  ASC-002 模板的 `3 1` / `8 1` 与当前 DUT 的用法一致，不能直接套用 User
  Guide 的 ID 表。项目旧脚本的说明误写 legacy 为 index 4（4 是 FDX）；
  必须以当前 DUT 的帮助输出为准。

## 状态取值

| 状态 | 含义 |
| --- | --- |
| 未开始 | 还没有逐项复核过 |
| 核对中 | 正在逐项审阅；此状态不代表已完成或通过 |
| 已复核 | 已确认目的、步骤、脚本与实测结果 |
| 已复核（文档复核，未实测） | 目的、步骤、脚本已按模板 / User Guide / DUT 参考逐条核对并收紧断言，但本轮没有上实机；实机验证待补。CUST_FACING 全表是这一档 |
| 跳过 | 模板条目不自动化，理由写在条目里 |

## 恢复出厂与管理 IP（台子上的前置条件，实测）

PAB-016、CF-004、CF-014 这些条目都要「恢复出厂配置并重启」这一步，
它不在脚本里，是台子上的动作。这里记下 2026-11-19 在 `172.21.48.230`
上把这条流程走通时量到的东西。

**管理 IP 在哪、开机时从哪来**

- 配置存在 AMP 的 nonvol store 里，落在 `/mnt/sc_nonvol/ampapp_data.json`：
  `"management": {"interface": {"address", "gateway", "mode", "netmask"}}`
- 开机时 `/etc/network/interfaces` 里 eth0 是 `iface eth0 inet manual`，
  pre-up 钩子 `/usr/bin/scPortBringup.sh up eth0` 去读
  `sc_cli get_mgmt_port_config`，把地址/掩码/网关配到 eth0 上
  → **开机拿到的管理 IP 就是这个文件里的值**
- 改管理 IP 的命令：`mgmtip show | dhcp | static ip <ip> net-mask <mask> gateway <gw>`
  （User Guide 10.6）。它实际调 `sc_cli set_mgmt_port_config`，然后
  `systemctl restart sc_eth0` 让新地址立刻生效

**「配置文件有没有被改」——会，而且立刻就改**

`mgmtip static ...` 之后 `/mnt/sc_nonvol/ampapp_data.json` 被重写，
**同一秒内写了 4 次**（DUT journal 里 `sc-nonvol` 的
`WriteToFile: successfully wrote /mnt/sc_nonvol/ampapp_data.json (atomic, size=...)`），
不用等 60 s 的 debounce。写是原子写，文件不会写坏。

**「恢复出厂」会重启 DUT**

`restore factory config` → `/usr/bin/reset.sh RESET_FACTORY` →
`gnmic set /system-control/reset-control/reset = RESET_FACTORY`，
AMP 收到后把配置换成出厂数据并**自己重启 DUT**：
命令发出后 15 s 内 SSH 断开，约 40 s 后设备回来。
所以「恢复出厂 → 设管理 IP → 检查文件 → 重启」这个顺序做不到，
重启发生在设 IP 之前。

**那恢复出厂之后 IP 会不会变**

- 这台 DUT **不会变**：恢复出厂换上的出厂数据里就是 `172.21.48.230`，
  重启后照旧用这个地址，Robot 照旧连得上
- 出厂数据是这台机器自己的（台子出厂时烤进去的，
  见 `/mnt/nonvol_active/change_ip.sh`），**不是镜像里的默认值**：
  镜像里的 `/card0/amp/ampapp_data.json.default` 写的是 `192.168.2.103`
- 所以**没有烤过台子地址的机器**，恢复出厂后会变成 `192.168.2.103`，
  从台架上就连不上了。那种机器只能靠串口把地址改回来

**恢复出厂只能用一次（重要）**

源码 `libsc_cal.cpp` 的 `libsc_cal_factory_reset()` 做完恢复之后会
**把出厂文件删掉**：

```c
unlink("/mnt/sc_factory/rfboard_data.json.factory");
unlink("/mnt/sc_factory/ampapp_data.json.factory");
unlink("/mnt/sc_nonvol/calibrated_flag");
...
```

而恢复的来源正是那个 `/mnt/sc_factory/ampapp_data.json.factory`
（`ScNonVolData` 的三个路径：user=`/mnt/sc_nonvol/ampapp_data.json`、
factory=`/mnt/sc_factory/ampapp_data.json.factory`、
default=`/card0/amp/ampapp_data.json.default`）。

所以这台 DUT 恢复出厂之后，**那个出厂文件已经不在了**：
再执行一次 `restore factory config`，AMP 的配置**不会被换回出厂数据**
（`ResetFromFileName` 打不开文件就返回 false，store 保持原样），
但它仍然会删 `calibrated_flag`、删 syslog 备份、并重启。
要再恢复一次，**得让台子把出厂文件重新放回去**。

## 进度总表

### PAB（16 项，16 项有脚本）

| ID | 模块 | 脚本 | 用例 | 状态 |
| --- | --- | --- | --- | --- |
| PAB-001 | PAB \| Sercomm CLI | `IT/PAB/PAB-001/#PAB-001.robot` | 1 | 已复核；**2026-12-09 优化：3 条用例合并为 1 条**（配置预设+FreeRun+终态检查一体），删除重复的 eCM 轮询；实机 1/1 通过（约 55 s） |
| PAB-002 | PAB \| GNMI Result (Container & Stage 1~7) | `IT/PAB/PAB-002/#PAB-002.robot` | 2 | 已复核（2/2 通过） |
| PAB-003 | PAB \| GNMI Result (Container & Stage 1~7) | `IT/PAB/PAB-003/#PAB-003.robot` | 1 | 已复核（1/1 通过） |
| PAB-004 | PAB \| GNMI Result (Container & Stage 1~7) | `IT/PAB/PAB-004/#PAB-004.robot` | 1 | 已复核（1/1 通过） |
| PAB-005 | PAB \| GNMI Result (Container & Stage 1~7) | `IT/PAB/PAB-005/#PAB-005.robot` | 1 | 已复核（1/1 通过） |
| PAB-006 | PAB \| GNMI Result (Container & Stage 1~7) | `IT/PAB/PAB-006/#PAB-006.robot` | 1 | 已复核（1/1 通过） |
| PAB-007 | PAB \| GNMI Result (Container & Stage 1~7) | `IT/PAB/PAB-007/#PAB-007.robot` | 1 | 已复核（1/1 通过） |
| PAB-008 | PAB \| GNMI Result (Container & Stage 1~7) | `IT/PAB/PAB-008/#PAB-008.robot` | 1 | 已复核（1/1 通过） |
| PAB-009 | PAB \| GNMI Result (Container & Stage 1~7) | `IT/PAB/PAB-009/#PAB-009.robot` | 1 | 已复核（1/1 通过） |
| PAB-010 | PAB \| GRPC Configuration, Status & Control | `IT/PAB/PAB-010/#PAB-010.robot` | 2 | 已复核（2/2 通过） |
| PAB-011 | PAB \| GRPC Configuration, Status & Control | `IT/PAB/PAB-011/#PAB-011.robot` | 2 | 已复核（2/2 通过；修了两个真问题） |
| PAB-012 | PAB \| GRPC Configuration, Status & Control | `IT/PAB/PAB-012/#PAB-012.robot` | 2 | 已复核（2/2 通过；恢复搬进了 Suite Teardown） |
| PAB-013 | PAB \| GRPC Configuration, Status & Control | `IT/PAB/PAB-013/#PAB-013.robot` | 3 | 已复核（3/3 通过；改了脚本） |
| PAB-014 | PAB \| GRPC Configuration, Status & Control | `IT/PAB/PAB-014/#PAB-014.robot` | 3 | 已复核（3/3 通过；去掉两处状态依赖的断言） |
| PAB-015 | PAB \| GRPC Configuration, Status & Control | `IT/PAB/PAB-015/#PAB-015.robot` | 3 | 已复核（3/3 通过，单跑） |
| PAB-016 | PAB \| FreeRun Boot-up | `IT/PAB/PAB-016/#PAB-016.robot` | 2 | 已复核（2/2 通过；跑在「恢复出厂 + 重启」之后的 DUT 上） |

### ALIGNMENT（15 项，13 项有脚本）

| ID | 模块 | 脚本 | 用例 | 状态 |
| --- | --- | --- | --- | --- |
| ALN-001 | Alignment \| Sercomm CLI Calibration | `IT/ALIGNMENT/ALN-001/#ALN-001.robot` | 3 | 已复核（3/3 通过；断言原来太松，是假通过，已收紧） |
| ALN-002 | Alignment \| FDX & Non-FDX Alignment | `IT/ALIGNMENT/ALN-002/#ALN-002.robot` | 14 | 2026-12-08 按模板补上 preconditions（factory reset + 等 PAB）；ds-profile 改成模板 Procedure 的 110000000~1216000000 / 31.8~45.0；dryrun 14/14，待实机复测 |
| ALN-003 | Alignment \| FDX & Non-FDX Alignment | `IT/ALIGNMENT/ALN-003/#ALN-003.robot` | 14 | 2026-12-08 补上「等 PAB」precondition；ds-profile 改成模板 Procedure 的 110000000~1216000000 / 31.8~45.0；dryrun 14/14，待实机复测 |
| ALN-004 | Alignment \| FDX & Non-FDX Alignment | `IT/ALIGNMENT/ALN-004/#ALN-004.robot` | 18 | 2026-12-08 整轮 16/16 通过（`result/aln004_20261208_111136`）；之后按模板补上 preconditions（2 条）并把 ds-profile 改成 Procedure 的 110000000~1216000000 / 32.0~53.0，dryrun 18/18，待实机复测 |
| ALN-007 | Alignment \| Legacy US Calibration Error Factory Compensation | `IT/ALIGNMENT/ALN-007/#ALN-007.robot` | 6 | 全项跳过：标定后需人工测量 RLSP，脚本尚不支持暂停等待；历史前 4 项实机通过 |
| ALN-008 | Alignment \| CLISH Calibration Modes | `IT/ALIGNMENT/ALN-008/#ALN-008.robot` | 4 | **已复核（.233 上 4/4 通过；断言原来太松，已收紧）** |
| ALN-009 | Alignment \| GNMI Alignment (DS1 / DS2 / DS3 / US) | `IT/ALIGNMENT/ALN-009/#ALN-009.robot` | 1 | 已复核（.233 上 1/1 通过；失败分支未实测） |
| ALN-010 | Alignment \| GNMI Alignment (DS1 / DS2 / DS3 / US) | `IT/ALIGNMENT/ALN-010/#ALN-010.robot` | 1 | 已复核（.233 上 1/1 通过；失败分支未实测） |
| ALN-011 | Alignment \| GNMI Alignment (DS1 / DS2 / DS3 / US) | `IT/ALIGNMENT/ALN-011/#ALN-011.robot` | 1 | 已复核（.233 上 1/1 通过；失败分支未实测） |
| ALN-012 | Alignment \| GNMI Alignment (DS1 / DS2 / DS3 / US) | `IT/ALIGNMENT/ALN-012/#ALN-012.robot` | 1 | 已复核（.233 上 1/1 通过；失败分支未实测） |
| ALN-013 | Alignment \| GNMI Alignment (DS1 / DS2 / DS3 / US) | `IT/ALIGNMENT/ALN-013/#ALN-013.robot` | 2 | 已复核（.233 上 2/2 通过；16 条 GET） |
| ALN-014 | Alignment \| GRPC Calibration Service | `IT/ALIGNMENT/ALN-014/#ALN-014.robot` | 4 | 已复核（.233 当前脚本完整运行 4/4 通过；人工调整和失败分支未实测） |
| ALN-015 | Alignment \| Calibration Control Flags | `IT/ALIGNMENT/ALN-015/#ALN-015.robot` | 4 | 已复核（按用户确认的 sc_cli 命令与 SET/GET 范围，.233 上 4/4 通过） |
| ALN-005 | Alignment \| FDX & Non-FDX Alignment | `IT/ALIGNMENT/ALN-005/#ALN-005.robot` | 19 | 2026-12-08 补上 preconditions（factory reset + 等 PAB）；ds-profile 改成 Procedure 的 110000000~1096000000 / 36.0~46.4；上轮 -2 挂在 south commit 180 s 超时（配置其实生效），dryrun 19/19，待实机复测 |
| ALN-006 | Alignment \| FDX & Non-FDX Alignment | `IT/ALIGNMENT/ALN-006/#ALN-006.robot` | 19 | 2026-12-08 补上 preconditions（factory reset + 等 PAB）；ds-profile 改成 Procedure 的 110000000~1096000000 / 31.8~46.4；dryrun 19/19，待实机复测 |

### ASC（39 项，36 项有脚本）

| ID | 模块 | 脚本 | 用例 | 状态 |
| --- | --- | --- | --- | --- |
| ASC-001 | ASC \| CLI Configuration | `IT/ASC/ASC-001/#ASC-001.robot` | 1 | 已复核；.233 实机 1/1 通过，300 s 轮次、重启保持和恢复已验证 |
| ASC-002 | ASC \| CLI Configuration | `IT/ASC/ASC-002/#ASC-002.robot` | 1 | 已复核；cm0 IPv6 DUT 实机 1/1 通过，AGC 读回、NP US 调整、重启持久性和工厂默认旗标已验证 |
| ASC-003 | ASC \| CLI Configuration | `IT/ASC/ASC-003/#ASC-003.robot` | 2 | 包含 AGC 四步流程及 ASC Disable 控制环检查；当前流程未实测 |
| ASC-004 | ASC \| OperationMode | `IT/ASC/ASC-004/#ASC-004.robot` | 1 | 测试内容已实现；北口信号控制 API 未实现，按预期保留 `robot:skip`；未实测 |
| ASC-005 | ASC \| OperationMode | `IT/ASC/ASC-005/#ASC-005.robot` | 1 | 按表格检查北口信号改变后 ATT0 数值变化；接口未实现，按预期 `robot:skip`；未实测 |
| ASC-006 | ASC \| OperationMode | `IT/ASC/ASC-006/#ASC-006.robot` | 2 | 全自动用例已复核；覆盖 Disable→FreeRun 与 Monitor→Disable→FreeRun，失败时恢复 FreeRun；仅做本地验证，未实测 DUT |
| ASC-007 | ASC \| Config/Target Data save | `IT/ASC/ASC-007/#ASC-007.robot` | 1 | 已复核；.233 实机 1/1 通过，配置持久化、服务重启及恢复已验证 |
| ASC-008 | ASC \| Config/Target Data save | `IT/ASC/ASC-008/#ASC-008.robot` | 1 | 已复核；.233 实机 1/1 通过，完成自动标定并核对快照重启持久化 |
| ASC-009 | ASC \| Config/Target Data save | `IT/ASC/ASC-009/#ASC-009.robot` | 1 | 已复核；.233 实机 1/1 通过，核对快照转储字段及频谱 bin 数 |
| ASC-010 | ASC \| Config/Target Data clear | `IT/ASC/ASC-010/#ASC-010.robot` | 1 | 按表格实现全自动标定、快照清除及检查；仅本地验证，未实测 DUT |
| ASC-011 | ASC \| Config/Target Data clear | `IT/ASC/ASC-011/#ASC-011.robot` | 1 | 未开始 |
| ASC-015 | ASC \| Algorithm flowchart | `IT/ASC/ASC-015/#ASC-015.robot` | 1 | 检查 SP DS 调整、原始正常衰减值和新增遥测；台架接口未实现，`robot:skip`；未实测 |
| ASC-016 | ASC \| Algorithm flowchart | `IT/ASC/ASC-016/#ASC-016.robot` | 1 | 按用户确认仅检查 eCM 在线分支；北口和 eCM 控制接口未实现，`robot:skip`；未实测 |
| ASC-017 | ASC \| Interval | `IT/ASC/ASC-017/#ASC-017.robot` | 1 | 已实现 120/300 s 定时日志间隔检查及恢复；仅短周期设备观察和本地模拟，完整脚本待实测 |
| ASC-018 | ASC \| Interval | `IT/ASC/ASC-018/#ASC-018.robot` | 1 | 已实现 600/900 s 定时日志间隔检查及恢复；仅短周期设备观察和本地模拟，完整脚本待实测 |
| ASC-019 | ASC \| Interval | `IT/ASC/ASC-019/#ASC-019.robot` | 1 | 已实现 900 s 对齐、未提交衰减及提交检查；北口接口未实现，`robot:skip`；仅短周期设备观察和本地模拟 |
| ASC-020 | ASC \| Interval | `IT/ASC/ASC-020/#ASC-020.robot` | 1 | 增加连续两次周期 ±5 s 检查；旧版实机通过，新版仅短周期设备观察和本地模拟 |
| ASC-021 | ASC \| Temperature compensation | `IT/ASC/ASC-021/#ASC-021.robot` | 1 | 已实现 eCM tracking 开关控制温补日志的检查；依据表格历史日志，仅本地模拟，待实机验证 |
| ASC-023 | ASC \| Telemetry | `IT/ASC/ASC-023/#ASC-023.robot` | 1 | 按用户要求跳过；去重规则不明确，gNMI 和新记录检查未实现 |
| ASC-026 | ASC \| Clipping Monitor | `IT/ASC/ASC-026/#ASC-026.robot` | 1 | 检查新增 clipping 日志及遥测；台架接口未实现，跳过且未实测 |
| ASC-027 | ASC \| Clipping Monitor | `IT/ASC/ASC-027/#ASC-027.robot` | 1 | 检查两次 guardrail 告警字段；台架接口未实现，跳过且未实测 |
| ASC-028 | ASC \| Control & Status | `IT/ASC/ASC-028/#ASC-028.robot` | 1 | 已复核；.233 实机 1/1 通过，停止、恢复和禁用时拒绝均已验证 |
| ASC-029 | ASC \| Control & Status | `IT/ASC/ASC-029/#ASC-029.robot` | 2 | 模式切换分支自动化；latch 分支按用户要求跳过，北口接口待接入；新版未实测 |
| ASC-030 | ASC \| Control & Status | `IT/ASC/ASC-030/#ASC-030.robot` | 1 | 已实现；.233 实测失败：轮次计数 1 → 1，不符合模板累加要求 |
| ASC-031 | ASC \| Gating | `IT/ASC/ASC-031/#ASC-031.robot` | 2 | 已编写 MGC 抢占、间隔观察及恢复；拒绝 Notice 单独跳过，未实测 |
| ASC-032 | ASC \| Gating | `IT/ASC/ASC-032/#ASC-032.robot` | 2 | 已编写 PAB pending/完成时状态检查；指定 Notice 单独跳过，未实测 |
| ASC-033 | ASC \| Gating | `IT/ASC/ASC-033/#ASC-033.robot` | 2 | 已编写 flag、快照清除和 AUTO 标定恢复；无 store 的 CRIT 分支单独跳过，未实测 |
| ASC-034 | ASC \| Robustness | `IT/ASC/ASC-034/#ASC-034.robot` | 1 | 已编写三次重启及配置、快照、RF 衰减持久化检查；未实测 |
| ASC-035 | ASC \| Robustness | `IT/ASC/ASC-035/#ASC-035.robot` | 1 | 已编写损坏配置的关闭重写检查及失败备份恢复；本地模拟，未实测 |
| ASC-036 | ASC \| Robustness | `IT/ASC/ASC-036/#ASC-036.robot` | 1 | 按用户要求跳过，自动断电上电接口不可用 |
| ASC-037 | ASC \| Robustness | `IT/ASC/ASC-037/#ASC-037.robot` | 1 | 已编写快照丢失日志及 AUTO 标定恢复；本地检查，未实测 |
| ASC-038 | ASC \| GRPC Configuration Service | `IT/ASC/ASC-038/#ASC-038.robot` | 1 | 已复核；.233 实机 1/1 通过，gRPC 和 CLI 的全部配置字段及恢复已核对 |
| ASC-039 | ASC \| AGC with FDX Enablement (Workaround) | `IT/ASC/ASC-039/#ASC-039.robot` | 3 | 未开始 |
| ASC-012 | ASC \| Algorithm flowchart | `IT/ASC/ASC-012/#ASC-012.robot` | 1 | 已实现瞬态轮次、步长和对应遥测检查；北口接口未实现，保留 `robot:skip`；仅本地模拟，未实测 DUT |
| ASC-013 | ASC \| Algorithm flowchart | `IT/ASC/ASC-013/#ASC-013.robot` | 1 | 检查越界调整、RF 变化、边界及恢复；接口未实现，`robot:skip`；未实测 |
| ASC-014 | ASC \| Algorithm flowchart | `IT/ASC/ASC-014/#ASC-014.robot` | 1 | 检查低功率日志、RF 标定值及 ON_HOLD；按用户确认恢复时检查 TRACKING；接口未实现，`robot:skip`；未实测 |
| ASC-022 | ASC \| Temperature compensation | `IT/ASC/ASC-022/` | — | 按用户要求跳过，保留本地空目录；Git 不跟踪空目录 |
| ASC-024 | ASC \| Simulation | — | — | 按用户要求跳过；SP DS replay 报告预期与历史日志冲突 |
| ASC-025 | ASC \| Simulation | `IT/ASC/ASC-025/#ASC-025.robot` | 1 | 录制及回放流程待台架接口和实机验证；跳过；AUTO 标定会改变标定状态 |

### ASC-002 — 初步核对与实机验证（2026-11-24）

**测试项目的目的**：通过 `sc_cli` 启用 Legacy AGC 和 eCM power tracking，
读回配置，并验证下一轮 NP US 调整和重启后的持久性。

**模板步骤**：PAB 和 calibration 完成后，先运行 `sc_log_cli -z 20 -l 7`；
再用 `sc_cli set_agc_config 3 1` 启用 Legacy、用 `sc_cli set_agc_config 8 1`
启用 eCM tracking，`get_agc_config` 比对；重启并读回；最后做 Factory reset
并再次读回。Expected Output 明确描述了 Step 3 的读回与 NP US 下一轮调整，
以及 Step 4 的重启持久性，**没有给出 Step 5 Factory reset 的判定**。

**编号已由当前 DUT 的只读输出确认**：User Guide 10.10 的 13 项 ID 表把 3
定义为 `SP_PSETMAX_MARGIN`，8 定义为 `NP_INPUT_ADJUST_COUNT`；但当前设备上
运行无参数的 `sc_cli set_agc_config` 只显示用法，没有写值，列出 18 项：
3=`LEGACY_FLAG`、4=`FDX_FLAG`、8=`TRACK_ECM_POWER_FLAG`。因此模板的 3/8
在这台 SW 00.04.006 设备上分别对应预期的 Legacy / eCM tracking；旧脚本
“index 4”的描述有误，命令中的参数则正确。

**实机只读结果（cm0 IPv6；序列号 SCMLSA26200016）**：

| 命令 | 结果 | 用时 |
| --- | --- | --- |
| `sc_cli get_agc_config` | Legacy=true；FDX=false；NP input adjust count=3；Track eCM power=false | 0.231 s |
| `sc_cli get_asc_config` | FreeRun；inputInterval=120；inputPowerTransientThreshold=0.5 | 0.226 s |
| `sc_amphal_cli get_ecm_status` | Operational | 0.229 s |
| `sc_cli get_adu_status` | `state=1 name=TRACKING` | 0.221 s |
| `sc_cli set_agc_config`（无参数，仅帮助） | `Invalid number of inputs 0` 后列出当前设备 18 项 ID；未写值 | 未单独计时 |

**初始生成源的问题，现已修复**：原两用例没有正确恢复真实旗标值，也没有断言
写入结果；恢复用例固定写 0，Legacy 描述错写为 index 4，且模板中的重启与
Factory reset 未实现、suite 没有 `BENCH` tag。现由生成源改为一个完整、独立的
bench 用例：检查前置条件，设置并读回 index 3/8，以 journal cursor 验证新一轮
NP US legacy ATT 调整，普通重启后核对持久性；无论中途断言是否失败，写入后
都会在 `FINALLY` 执行 factory reset，核对工厂默认旗标并恢复测试前日志等级。
源文件为 `IT/_generator/sheet_asc.py`，生成输出为
`IT/ASC/ASC-002/#ASC-002.robot`，未直接编辑生成文件。

**恢复出厂路径**：用户确认目标是预置 factory 配置，不保留测试前的用户配置；
并授权在序列号 `SCMLSA26200016` 的 DUT 上执行完整 ASC-002。用户指出当前源码
中的 `restore factory config` 调用 calib reset，各模块分别从下列默认文件恢复：
calib reset，各模块分别从下列默认文件恢复：

| 配置 | 当前源码指定的默认文件 | 此 DUT 只读检查 |
| --- | --- | --- |
| AGC / ASC | `/card0/amp/agc_data.json.default` | 存在 |
| AMP（含管理 IP） | `/card0/amp/ampapp_data.json.default` | 存在 |
| RF board | `/mnt/sc_nonvol/rfboard_data.json.default` | 存在 |

`/mnt/sc_nonvol/agc_data.json` 当前也存在。DUT 的
`/usr/bin/reset.sh` 会向本机 gNMI 发送 `RESET_FACTORY`。用户特别说明 RF
board reset 保留部分原字段，不是全量覆盖。先前查询缺失的
`/mnt/sc_factory/*.json.factory` 文件并不是用户指出的当前源码恢复源；此前据此
判定 reset 无法恢复配置的结论不适用于用户描述的实现，已更正。DUT 固件行为
不能仅凭默认文件存在推定；本次实际 reset 后以 DUT 读回作为判定。

**实机测试前置状态**：PAB `Completed=Yes`，calibration-required flag=false，
eCM operational；NP US FSM enabled、Idle。原日志等级为 INFO。AGC 起始旗标为
Legacy=true、eCM tracking=false；默认 JSON 的两个目标旗标均为 false。

**实机结果**：`result/asc002_20261124_run1/`，RobotCode 结果 **1 test, 1
passed, 0 failed**，耗时 10 分 32 秒。

1. `sc_cli set_agc_config 3 1` 与 `8 1` 均成功；CLI 读回 Legacy=true、
   Track eCM power=true。
2. 设置后 journal 出现新的
   `[NpUs][Adjust] legacy ATT adjustment complete`，实际调整为
   `total=2.00 (requested 2.00)`。
3. 普通 `reset` 后 boot ID 改变，两个旗标仍为 true。DUT 在重启窗口内有数次
   SSH/gNMI 尚未就绪的重试，最终重连和持久性检查通过。
4. `restore factory config` 再次重启；其后 CLI 读回 Legacy=false、
   Track eCM power=false，与 `/card0/amp/agc_data.json.default` 及活动
   `/mnt/sc_nonvol/agc_data.json` 的两个字段一致。测试恢复了原 INFO 日志等级。
5. 最终只读核对：同一 IPv6 可用，eCM operational；PAB 为
   FREERUN/DONE，calibration-required flag=true，NP US FSM disabled/Idle。
   这些为恢复出厂后的实测状态；本项只验证了 AGC 两个默认旗标，不据此推断
   AMP 或 RF board 的其他字段全部恢复。

本次结果在连接日志中发现过 SSH 配置对象含凭据的问题；已将本次结果文件中的
凭据值脱敏，并在 `ViperSSH` / `ViperGnmi` 连接日志中加入 password redaction，
新增单测覆盖两个入口。若本次会话的运行记录可能被非授权人员访问，建议轮换该
连接凭据；凭据未写入源码或脱敏后的结果文件。

### ASC-003 — AGC reset 与 ASC Disable（2026-11-24）

**测试项目的目的**：验证活动 AGC 配置文件删除后的恢复、FDX flag 的修改和普通
重启持久性，以及执行 AGC reset 后恢复工厂默认值；同时验证 ASC Disable 能停止
控制环并阻止新的 AGC 调整。模板因编号错乱将两个内容块都标为 ASC-003，当前按
用户确认将它们作为同一 suite 的两个独立用例。

**当前脚本流程（仅本地修改，未实机执行）**：生成器输出 2 个独立用例。AGC 用例
先执行整机 `restore factory config` 并等待重启；随后删除
`/mnt/sc_nonvol/agc_data.json`，执行 `sync; sleep 5; reboot`，验证文件及默认
FDX flag 自动恢复；再通过 `debug sc_cli` 执行 get/set/get，检查活动 JSON，
重启后复核持久性；最后执行 `debug sc_cli reset_agc_config`，按模板断言活动文件
立即不存在，再重启并核对文件恢复及 FDX 工厂默认值。PAB/校准前置流程在整机恢复
出厂后、删除活动文件前完成，之后不在验证重启前插入可能重建文件或改变状态的
前置操作。默认 flag 从 `/card0/amp/agc_data.json.default` 读取。若中间持久性断言
失败，流程仍继续执行 reset 和最终默认值检查。ASC Disable 用例先确保 PAB/calibration
就绪且处于 FreeRun，记录 FSM 轮次和 RF `last_set`，然后禁用 ASC；检查停止日志、
FSM 状态、AGC start 被拒绝、轮次不再增加且 RF 未变化，最后恢复 FreeRun。前置流程
按用户要求主动确保 PAB、calibration-required flag 和校准状态；自动校准会改变台架状态。

**旧版流程首轮实机结果**：`result/asc003_233/`，当时的 2 项用例 **1 passed / 1 failed**，
总耗时 19 分 27 秒。前置自动校准耗时约 2 分 57 秒。

1. 删除活动文件并重启后，默认 FDX 为 false；设置 `sc_cli set_agc_config 4 1`
   后 CLI 与活动 JSON 都读到 true。
2. 随后的普通重启中，PAB/calibration 前置流程完成，但
   `sc_cli get_agc_config` 在 120 秒内仍读到 `Fdx enable: false`，因此 FDX 持久性
   检查失败。该次失败发生在活动 JSON 的重启后核验之前，不能据此断定 JSON 是否
   保持 true。
3. 失败清理执行 `sc_cli reset_agc_config`，并核对活动 JSON 与 CLI 回到默认
   `fdx_flag=false`；ASC Disable 用例通过，最后恢复 FreeRun。
4. 为让失败后的测试继续跑完 reset/default 步骤，启动了单项补跑；会话在删除
   活动 AGC 文件并发起重启后中断。之后只读 `show version` 确认 DUT 为
   `SCMLSA26200016`、HW `06.05`、SW `00.04.006` 且已启动，但该补跑后的 AGC
   文件/旗标状态没有核实，也没有完成剩余步骤。

**结论**：旧版实测中 ASC Disable 内容块通过；AGC 内容块发现 FDX flag 普通重启后
未能从 CLI 读回 true，且 reset 后再次重启的检查尚未完成。当前 AGC 流程已按用户
最新步骤修订，尚未实测；整体仍不能标记为通过。按用户要求，后续只做本地生成、
静态分析和 dry-run，整体实机验证留到后续测试。已有 DUT 记录指出
`reset_agc_config` 后文件曾被截断而非删除；当前脚本仍按模板的“reset 后文件不
存在”预期断言，并继续执行重启及默认值检查，以便明确暴露固件与模板之间的差异。

### ASC-007 — ASC saves agc_data.json in nonvol（2026-11-23）

按模板设置 FreeRun、inputInterval 300、inputPowerTransientThreshold 0.2、
AGC ATT/EQ 阈值 0.5、rfboard 通知间隔 3600；核对文件、重启 sc-asc、
核对 PID 变化及重启后文件和 CLI 读回，并检查本次启动后的错误日志。
最终 `result/asc007_233_final_20261123/` 为 **1/1 通过**，PID 6191 → 7275，
启动后无 ERR 日志。

首次运行因 `systemctl show` 打开分页器而卡住，未执行服务重启；手工恢复
inputInterval 120、ATT 阈值 0.3 并核对文件。第二次重启及读回成功，但恢复时
AGC CLI 尚未异步刷新，导致失败；稍后独立核实 CLI 和文件均已恢复。已禁用
分页器，在恢复前重连并等待 CLI 和文件读回，最终重测通过。
测试后独立确认服务 active、NP DS enabled/Idle；模式 FreeRun、interval 120、
power threshold 0.5、ATT/EQ 0.3、通知间隔 86400，CLI 与文件一致。

### ASC-008 — ASC saves asc_calib_snapshot.json in nonvol（2026-11-23）

完整自动标定，验证四阶段顺序及成功；比较快照文件和 `show` 的 TCP、pilot、
13 项 RF 状态及五类频谱 bin 数，确认重启前后文件哈希一致，并再次比较
`show`。`result/asc008_233_retry_20261123/` 实机 **1/1 通过**；重启后
服务 active、FreeRun、NP DS enabled。

首次 `result/asc008_233_20261123/` 标定成功但在重启前失败：当前频谱为
Genesis、FDX 未启用，`fdx_path_gain_cal` 为 0 bins。设备源码允许无 FDX
频段时为空，脚本因此改为 FDX 未启用时允许零 bin、但仍核对文件与 CLI 一致；
FDX 启用时必须非空。该改动也应用于 ASC-009 的快照比较，本地模拟覆盖两种
状态；完整 FDX 状态的实机回归仍待执行。两次实测均重新标定，未恢复出厂。

### ASC-017～020 — Interval 日志观察与脚本

经用户授权在 `SCMLSA26200016`、`00.04.006` 上短暂修改配置：

- `inputInterval=10` 的 `ArmNpDsTimer` 日志相邻约 10 s；
  `outputInterval=30` 的 `ArmSpDsTimer` 日志相邻约 30 s。
- RF notify 设为 30 s 时，首次日志显示离启动时间对齐的下一边界仅 1 s；
  后续边界依次为 uptime 81420、81450、81480、81510 s。
  三个到期日志均为 `RF commit (commit period ended): nothing adjusted since the last commit`，
  因而没有观察到待提交调整的实际提交；原 notify 配置已恢复。
- 遥测 interval 设为 30 s 并重启一次 `sc-asc` 后，INFO 日志 uptime
  83057.392、83087.414、83117.435，周期约 30 s。恢复配置后等待了已排程的短周期。
- 最终核对 FreeRun、input 120、output 600、RF notify 86400、telemetry 86400、
  日志级别 INFO、服务 active；遥测 CLI 和持久配置一致。

用户确认周期容差为 ±5 s。017/018 读取 syslog 中的新日志，以 uptime
比较完整周期；较早的重新 armed 不当作正常周期，等待新的完整周期。日志
轮转或截断明确失败。019 的首次等待依照启动时间对齐，不假设完整 900 s；
北口接口未实现，仍标记 `robot:skip`；有调整时的提交日志格式尚未实测。
020 检查两个周期写入的时间和文件
mtime，再检查关闭写入。运行 020 会重启服务两次，应避免短时间重复运行。
020 要求开始前服务为 active；若测试期间重启使服务进入 failed，清除失败
状态并尝试启动，再恢复配置；此恢复路径目前仅本地模拟。
以上设备观察不是完整脚本实测；017/018 的表格周期和 019 的 RF 提交仍待实机验证。

### ASC-021 — Legacy US 温补流程控制

依据表格历史日志：tracking=false 时，NP DS 温补摘要前出现
`DEBUG CalculateFdxLegacyAtt - TempComp S16`；tracking=true 时温补摘要仍出现，
但该计算日志不出现。设备只读状态为 FreeRun、inputInterval 120、
tracking=false、日志 INFO，未为此项生成新设备日志。

脚本要求 FreeRun 和 TRACKING，依次设置 tracking=false/true 并读回；每个
阶段在新 syslog 观察窗口至少等待一个 inputInterval，再以两条 NP DS 温补
摘要界定完整轮次，检查计算日志出现或缺失。首次摘要之前的日志视为切换
过渡，不用于判断；测试后恢复原 tracking 和日志级别。开启 tracking 可能
调整上行 ATT3/ATT6，仅恢复开关不能保证撤销 RF 调整。完整脚本尚未实机运行。

### ASC-020 — Telemetry persist interval 旧版实测（2026-11-23）

设置间隔 60 s，重启服务并验证周期写入、再重启验证关闭时写入及日志，最后
恢复原值。`result/asc020_233_retry_20261123/` 实机 **1/1 通过**；
文件 mtime 分别为启动后 366 s、周期写入 427 s、关闭写入 432 s。
独立核对 CLI 与配置文件中的间隔均恢复为 86400 s，服务 active、NP DS enabled。
恢复后已排程的 60 s 周期可能再触发一次；设备源码在下次周期写入后按当前
配置重新设置定时器。

首次 `result/asc020_233_20261123/` 已验证周期及关闭写入，但恢复时服务的
10 分钟内最多启动三次限制被触发，服务进入 failed。已手动执行 systemd
reset-failed 并启动服务，核对配置恢复；脚本随后减少一次不必要的服务重启。
这是恢复服务，不是恢复出厂。

### ASC-028 — set_agc_control start/stop（2026-11-23）

等待 NP DS 运行后停止控制循环，检查四个 FSM 均 disabled/Idle，并持续观察
一个 NP DS 输入间隔加 5 秒；随后启动并验证四个 FSM 恢复、NP DS 重新运行。
设置 Disable 后验证 stop/start 都返回 failed，最后恢复原运行模式。
`result/asc028_233_20261123/` 实机 **1/1 通过**；独立核对服务 active、
FreeRun、inputInterval 120，四个 FSM 均 enabled/Idle。

### ASC-038 — ASC Configuration gRPC（2026-11-23）

保存全部 11 个字段，使用模板的完整配置执行 gRPC SET，分别通过 gRPC GET
和 CLI 核对每个字段；在 `FINALLY` 中通过 gRPC 恢复全部原始字段并再次核对。
`result/asc038_233_20261123/` 实机 **1/1 通过**。独立 CLI 核对原配置已恢复，
服务 active，NP DS enabled/Idle。本地模拟覆盖 gRPC 字段缺失、gRPC 和 CLI
读回不一致。

### ASC-030 — FSM status query（2026-11-23）

`result/asc030_233_20261123/` 实机 **失败**：NP DS 从 Idle 进入
PilotSample 并回到 Idle 后，`loop_count` 为 **1 → 1**，没有满足模板的
轮次累加要求。四个 FSM 的 enabled/disabled 状态及字段检查均通过，模式已
恢复 FreeRun，服务 active、NP DS enabled。

源码 `ScFsmManager.h` 的 `Start()` 每次清零计数，与模板“loop_count
accumululates”存在差异；当前按模板保留失败断言，未修改设备固件或将失败
计作通过。

### ASC-029 — ADU status（2026-11-23）

实现 Disable/Monitor 下 OFF、FreeRun 下 TRACKING、外部北口信号下降触发
ON_HOLD 及恢复后 TRACKING 的核对，并在退出时恢复信号和原模式。复用北口
信号接口，暂按 ASC-013 的相对标定基准 -6 dB；接口未接入，整项标记跳过，
仅做本地 dry-run，信号幅度与断言均未实机验证。

### ASC-029、031～037 — 自动流程更新（2026-11-25）

029 拆出 OFF/TRACKING 自动分支；latch 分支及 036 断电用例按用户要求跳过。
031 用 RF board 写入取得 MGC 控制，观察一个输入间隔，恢复衰减并等待 MGC
超时；不能替换为 `set_msc_controller`，手册注明该命令无效。032 重跑 PAB，
检查 pending 时循环关闭、完成后恢复。033 置标定标志、验证快照清除后执行
AUTO 标定；失败时不强行清标志。034 三次重启并核对配置、快照和 RF 衰减。
035 构造无效 JSON 并检查服务关闭时重写；失败时保留唯一备份并尝试停服务恢复。
037 核对无快照日志并重新标定；标定开始后失败时保留备份，避免盲目覆盖新状态。

033 无 store 的 CRIT 分支、031 的拒绝 Notice、032 的 PAB pending Notice 尚未
实现可靠判定，见 `unfinished_tests/README.md`。032 PAB 及 033/037 标定可能
改变设备 RF 和标定状态，不能声称恢复原值；本轮没有连接或操作设备。

### ASC-009 — ASC dump the saved snapshot（2026-11-23）

在 `.233` 完整自动标定恢复后测试；校准四阶段均为 ALIGNED，校准标志为 false，
NP DS 控制循环启用。ASC-009 读取 `show`，将快照转储到唯一临时文件，并核对四项
TCP、pilot 表、13 项 RF 状态和五类频谱的 bin 数；无快照或字段不符即失败。
用 `jq -M` 在设备上解析并只返回摘要，避免传输约 3.3 MB 的完整文件；测试在
`FINALLY` 中删除自己创建的临时文件。
提取共享比较逻辑后，`result/asc009_233_genesis_20261123/` 在当前 Genesis
配置下再次 **1/1 通过**；FDX 开启状态的回归尚待可用台架。

首次运行 `result/asc009_233_20261123/` 因 `jq` 的终端颜色导致 JSON 解析失败；
禁用颜色后 `result/asc009_233_retry_20261123/` **1/1 通过**。本地模拟覆盖
正常数据、错误 bin 数、缺失 RF 字段及错误 pilot，并检查失败时临时文件清理。

### ASC-001 — ASC config sc_cli configuration（2026-11-23）

在 `.233` 自动标定恢复后测试；校准四阶段 ALIGNED，校准标志 false，ASC NP DS
启用。首次运行 `result/asc001_233_20261123/` 发现 NP DS 的 `loop_count` 每轮
重置，不能按累计值判断新轮次，已改为观察 FSM 运行及空闲状态。

第二次 `result/asc001_233_retry_20261123/` 在 300 秒定时器检查后重启；
旧的重连等待在关机前就返回，随后连接中断，自动恢复失败。设备上线后已用
独立命令恢复并核对 FreeRun、inputInterval=120、阈值=0.5、第三 pilot=1095000000
和日志级别 INFO；校准标志 false、NP DS enabled=true。已改为等待 boot ID
变化及服务就绪，恢复前也重试连接；本地模拟覆盖旧 boot ID 不能当作重启。
没有执行恢复出厂。

第三次 `result/asc001_233_bootid_20261123/` **1/1 通过**：检查了 pilot 改变、
300 秒定时轮次、真实重启后的四个字段保持及原配置恢复。测试后独立核对
FreeRun、inputInterval=120、阈值=0.5、第三 pilot=1095000000、日志级别 INFO，
校准标志 false，NP DS enabled=true。

### ASC-004 / ASC-005 — ASC FreeRun / Monitor（2026-11-24）

ASC-004 的 `IT ASC EXTERNAL - Set North Port Input Delta` 和
`IT ASC EXTERNAL - Restore North Port Signal` 是预留给未来北口输入控制 API 的接口，
当前实现明确失败；用例按预期带 `robot:skip`，因此不会执行测试体。其余测试逻辑已
实现：检查校准快照、PAB 前置条件、FreeRun、启动日志（原模式为 Disable 时）、
FSM/ADU 状态、NP DS 轮次及 RF 衰减变化，并在退出时恢复信号和原 operation mode。
等外部 API 接入并验证后，再去掉 `robot:skip`。ASC-005 按表格设置 Monitor、
记录 ATT0 数值、改变北口输入，等待一个 inputInterval 后确认数值变化；不额外检查日志、
`last_set` 或 `config`。它同样保留 `robot:skip`。
ASC-004 目前只做本地分析和 dry-run；**没有执行人工信号变化，也没有实机验证**。

### ASC-013 — NP DS FirstOutRange（2026-11-23）

复用北口信号控制接口，以相对标定基准 -6 dB 制造模板所需的输入变化；
检查本次日志中的 OutRange 处理和边界调整、ADU 的 ON_HOLD 与信号恢复后的
TRACKING，并恢复原模式和日志级别。接口未实现，整项标记跳过；仅本地 dry-run，
未在设备或外部仪表验证。

### CUST_FACING（61 项，61 项有脚本）

| ID | 模块 | 脚本 | 用例 | 状态 |
| --- | --- | --- | --- | --- |
| CF-001 | Sanity Check | `IT/CUST_FACING/CF-001/#CF-001.robot` | 2 | **2026-12-07 实测 1/1 通过**（`run_20261207_130311_CUST_FACING`：sanity `Total: 15; Run: 15; Passed: 15; Failed: 0`）。之前：2026-12-04 改用内置的 5 个修正脚本；retest4 的 0/1 是另一台板子（00.04.707，`/rf-components` 18 个顶层键）。**2026-12-08 开头加恢复出厂（`[CF-001-1]`，sanity 顺延为 `[CF-001-2]`），dryrun 过，未上实机** |
| CF-002 | System & Basic Configuration | `IT/CUST_FACING/CF-002/#CF-002.robot` | 4 | 实测 4/4 通过（`run_20261130_165756`；修复 admin 账号 + cliwrapper HAL 进入） |
| CF-003 | System & Basic Configuration | `IT/CUST_FACING/CF-003/#CF-003.robot` | 2 | **2026-12-07 按用户口径改判定，实测 2/2 通过**（`cf003_20261207_154809`）：这一项只比 version——RF board 一组（`rfboard_data.json` / `.default` / `sc_amp_cfg.json` 的 RFB_DFT 段，三者都是 8）、AMP 应用一组（`ampapp_data.json` / `ampapp_data.json.default`，两者都是 7）；字段名比对（原来的 CF-003-2、CF-003-3）删掉，`_field_names()` 一并删除。之前 3 个用例：1/3（`run_20261207_130311_CUST_FACING`，`.default` 缺 `comcast`、运行配置缺 `step_down_size_db`）、2/3（`run_20261130_164119`） |
| CF-004 | System & Basic Configuration | `IT/CUST_FACING/CF-004/#CF-004.robot` | 1 | 2026-12-09 复核重写后实测 1/1 通过（恢复出厂后检查 s2p_files/s2pm5d 存在 + 重启，teardown 还原备份） |
| CF-005 | System & Basic Configuration | `IT/CUST_FACING/CF-005/#CF-005.robot` | 1 | **2026-12-10 按用户口径重写后实测 1/1 通过**（套件自己重启 + 检查 syslog 备份存在/非空/本次开机；DUT 的 ls 不支持 `--time-style`，走 `stat -c %Y` fallback） |
| CF-006 | System & Basic Configuration | `IT/CUST_FACING/CF-006/#CF-006.robot` | 4 | **2026-12-10 按命令语义重写 EC PNM 结果文件检查后实测通过**（`cliwrapper_client -c '/ec_pnm_stats 6 0'` → brcmhal 生成 `/tmp/ec_pnm_stats_output_sb0_type6.dat.hex`，直接断言该文件存在 + 内容为 hex 数值；之前 4/4 通过 `run_20261130_171738`） |
| CF-007 | Comcast CLI | `IT/CUST_FACING/CF-007/#CF-007.robot` | 2 | 实测 2/2 通过（`run_20261130_171759`；show version / details 六字段） |
| CF-008 | Comcast CLI | `IT/CUST_FACING/CF-008/#CF-008.robot` | 1 | **2026-12-10 按用户口径删除 step-down replace / OOB add-remove 段后实测 1/1 通过**（`run_20261210_cf008_new`；只保留基础配置 → commit → amphal/nonvol 验证；north 不恢复，供 CF-009 对齐） |
| CF-009 | Comcast CLI | `IT/CUST_FACING/CF-009/#CF-009.robot` | 1 | **2026-12-10 同 CF-008 口径重写后实测 1/1 通过**（删除 step-down replace / OOB add-remove 段；north 配 mirror 供 AMP 比对 → south 基础配置 → commit → amphal/nonvol 验证） |
| CF-010 | Comcast CLI | `IT/CUST_FACING/CF-010/#CF-010.robot` | 1 | 实测 1/1 通过（`run_20261130_175828`；us-profile north RLSP 读-改-恢复） |
| CF-011 | Comcast CLI | `IT/CUST_FACING/CF-011/#CF-011.robot` | 1 | 实测 1/1 通过（`run_20261130_180310`；us-profile south RLSP 读-改-恢复） |
| CF-012 | Comcast CLI | `IT/CUST_FACING/CF-012/#CF-012.robot` | 1 | 实测 1/1 通过（`run_20261130_180335`；频谱配置 + HAL/文件核对 + 恢复） |
| CF-013 | Comcast CLI | `IT/CUST_FACING/CF-013/#CF-013.robot` | 2 | 实测 2/2 通过（`run_20261130_180534`；加/删 freq-exclusion） |
| CF-014 | Comcast CLI | `IT/CUST_FACING/CF-014/#CF-014.robot` | 1 | 已重写并复测通过（2026-12-02 `run_20261202_131522_CF015_retest`，1/1）：语义改为「重启后 clish/文件/HAL 三接口一致」，不再读/比重启前（User Guide 3.5：配置写 non-vol、重启才生效）；旧版 before/after 比对把 12-02 的 HAL 收敛（3.0→3.03515625，加载残留 non-vol 值）误报为失败——已确认为误报并更新 CF_FAILURE_DETAILS |
| CF-015 | Comcast CLI | `IT/CUST_FACING/CF-015/#CF-015.robot` | 4 | **2026-12-07 改还原逻辑后实测 3/4**（`cf015_20261207_161411`）：CF-015-3 仍红——固件拒绝 `north-afe-atten` / `ds-output-atten`（00.04.008 / 00.04.009 一样；**用户确认这是固件的现实问题，脚本不改**）；CF-015-4 通过——主体全过（九项 SET、clish 读回、重启后文件里六个值都对），还原改成：逐项独立（一个失败不跳过其它）+ 两位小数的原值用 gNMI 写回 + 最后统一核对九个分量。这次就走了这条路：clish 拒绝 `us-fdx-atten 14.12`，gNMI 写回 14.12，跑完九个分量都在原值。前一版（`cf015_20261207_155056`）3/4：CF-015-4 红在 FINALLY 的还原（clish 拒绝 14.12 → 断言抛错 → 后面的还原没执行）。00.04.008 上是 2/4（`run_20261207_130311_CUST_FACING`：重启后文件里 `us_legacy_att_before_lna_attenuation_db` 8.0、`us_fdx_out_att_attenuation_db` 31.5）。之前 3/4（`run_20261130_cf016b`） |
| CF-016 | Sercomm CLI | `IT/CUST_FACING/CF-016/#CF-016.robot` | 5 | 实测 5/5 通过（`run_20261130_cf017d`；CF-016-5 修复：flag 校验目标改为 ampapp_data.json——源码确认 set 路由到 sc-nonvol，落盘即时无需重启；JXP tilt 仍在 rfboard_data.json 核对） |
| CF-017 | Sercomm CLI | `IT/CUST_FACING/CF-017/#CF-017.robot` | 11 | 实测 11/11 通过（`run_20261130_cf018`；次选命令全过：board 控制/频率/raw 写 3 项/adjust/EEPROM/温度/2 flag/calib_reset 读表写回/json 核对） |
| CF-018 | Sercomm CLI | `IT/CUST_FACING/CF-018/#CF-018.robot` | 1 | 实测 1/1 通过（`run_20261130_cf019`；set 回显 + 读回数值比对 + 恢复） |
| CF-019 | Sercomm CLI | `IT/CUST_FACING/CF-019/#CF-019.robot` | 1 | 实测 1/1 通过（`run_20261130_cf020`；set 静默、读回为唯一证据） |
| CF-020 | Sercomm CLI | `IT/CUST_FACING/CF-020/#CF-020.robot` | 1 | **2026-12-10 补上模板的 DHCP 切换步骤后实测 1/1 通过**（`result/cf020_dhcp`；mgmtip dhcp → 断言 Mode=dhcp + eth0 拿到 DHCP 地址 → static 用当前地址往返 → FINALLY 恢复带网关；套件 SSH 走 cm0 的 IPv6，mgmtip 只改 eth0 IPv4，切换不断连） |
| CF-021 | Sercomm CLI | `IT/CUST_FACING/CF-021/#CF-021.robot` | 2 | 实测 2/2 通过（`run_20261130_cf022`；清 calib flag 看 FSM enabled，日志等级/模式/flag 全恢复） |
| CF-022 | Sercomm CLI | `IT/CUST_FACING/CF-022/#CF-022.robot` | 2 | **2026-12-07 按用户口径改完，实测 2/2 通过**（`cf022_20261207_164142`）：① 升级前的版本不再检查——原用例 2（读版本并要求 DUT 已在本次发布上）删掉，开局版本只在升级用例里记日志；升级后的版本照常检查（必须是 00.04.009、不能是 00.04.008）。② `upgradefw` 之后先等管理路径回来（这次 1 s），再带重试读 boot id（最多 5 次，失败时库会重建会话），这次一次就读到；`reset` 后 boot id 变了、升级后版本核对通过。00.04.008 上是 1/3（`run_20261207_130311_CUST_FACING`：用例 2 开局是上一版；用例 3 刷写成功但 ROOT 会话读 boot id 15 s 超时，在重启前中断）。之前 3/3（`run_20261130_cf023e`）。**2026-12-08 升级后不再和 old fw 对比（删掉 `Should Not Contain` 和 `old_image`），`IMAGE_NAME` 改成比完整镜像名；同时移植了 708 分支的写入校验（TRY/EXCEPT + `IT COMMON - Wait For Software Upgrade Status`）；dryrun 过，未上实机** |
| CF-023 | DS Output Spectrum Before and After FW Upgrade | `IT/CUST_FACING/CF-023/#CF-023.robot` | 3 | **2026-12-07 实测 2/3、1 跳过**（`run_20261207_130311_CUST_FACING`；CF-023-1 抓到 00.04.008 的参考频谱；CF-023-2 跳过——那时镜像还没重启生效；**CF-023-3 的通过不算数**：比的是今天的 00.04.008 抓频和 12-04 留下的 00.04.707 抓频）。现在 DUT 在 00.04.009 上，再跑一次才是真正的升级前后比较。之前 3/3（`run_20261130_cf024d`/`cf024e`） |
| CF-024 | DS Output Spectrum Before and After FW Upgrade | `IT/CUST_FACING/CF-024/#CF-024.robot` | 3 | **2026-12-07 实测 2/3、1 跳过**（`run_20261207_130311_CUST_FACING`；CF-024-1 跳过——DS Tracker 应用还在板上；CF-024-2 抓的是板上在跑的 00.04.008；CF-024-3 同样用了 12-04 的旧抓频作参照，通过不算数）。之前 3/3（`run_20261130_cf025`） |
| CF-025 | LED Tests | `IT/CUST_FACING/CF-025/#CF-025.robot` | 1 | **2026-12-07 按用户要求改成没人按按钮就 skip，实测 SKIP**（`ics_20261207_165431`）：衰减表里没有任何一项带差值 → `Skip`（提示按按钮是台架步骤）；表里带差值时照常断言 8.00 dB（±0.05）。00.04.008 上是 0/1（`run_20261207_130311_CUST_FACING`：没有人按 ICS 按钮）。之前标记为跳过（需人工按键与目视观察） |
| CF-026 | LED Tests | `IT/CUST_FACING/CF-026/#CF-026.robot` | 1 | **2026-12-07 按用户要求改成没人按按钮就 skip，实测 SKIP**（`ics_20261207_165431`）：同 CF-025，差值 16.00 dB。00.04.008 上是 0/1（`run_20261207_130311_CUST_FACING`）。之前标记为跳过（需人工按键与目视观察） |
| CF-027 | LED Tests | `IT/CUST_FACING/CF-027/#CF-027.robot` | 1 | 跳过（LED/ICS 需人工按键与目视观察，不实测） |
| CF-028 | LED Tests | `IT/CUST_FACING/CF-028/#CF-028.robot` | 1 | 跳过（LED 状态人工观察，不实测） |
| CF-029 | LED Tests | `IT/CUST_FACING/CF-029/#CF-029.robot` | 1 | 跳过（LED 状态人工观察，不实测） |
| CF-030 | LED Tests | `IT/CUST_FACING/CF-030/#CF-030.robot` | 1 | 跳过（LED 状态人工观察，不实测） |
| CF-031 | LED Tests | `IT/CUST_FACING/CF-031/#CF-031.robot` | 1 | 跳过（LED 状态人工观察，不实测） |
| CF-032 | LED Tests | `IT/CUST_FACING/CF-032/#CF-032.robot` | 1 | 跳过（LED 状态机人工观察，不实测） |
| CF-033 | GNMI Tests | `IT/CUST_FACING/CF-033/#CF-033.robot` | 1 | 实测 1/1 通过（`run_20261130_cf034`；gNMI capabilities：版本/模型/编码/JSON） |
| CF-034 | GNMI Tests | `IT/CUST_FACING/CF-034/#CF-034.robot` | 1 | 实测 1/1 通过（`run_20261130_cf035`；gNMI 全树 walk） |
| CF-035 | GNMI Tests | `IT/CUST_FACING/CF-035/#CF-035.robot` | 2 | 实测 2/2 通过（`run_20261202_132453_CF036_retest`）；CF-035-2 原按预期红（`run_20261130_cf036`）实为**套件命令 bug**：`IT COMMON - Gnmi Set And Return` 只写一次 `--update`，8 个 path 被 gnmic 静默丢弃 → 设备侧 1 个 update → `Invalid input param`；包装层已修（每 path 配 `--update`），用例补了 FINALLY 恢复原始 location；复测 SET 被接受、读回 9 字段全对、恢复生效 |
| CF-036 | GNMI Tests | `IT/CUST_FACING/CF-036/#CF-036.robot` | 2 | 实测 2/2 通过（`run_20261202_133050_CF037_retest`）；CF-036-2 原按预期红（`run_20261130_cf037`）实为**套件命令 bug**（同 CF-035：单 `--update` 后裸 path 被 gnmic 丢弃）；包装层已修 + 用例补 FINALLY 恢复（ds-profile 回到 Profile-3、模板新增 oob 被 delete）；复测 SET 接受、读回全对、恢复生效 |
| CF-037 | GNMI Tests | `IT/CUST_FACING/CF-037/#CF-037.robot` | 2 | 实测 2/2 通过（`run_20261130_cf038b`；开头加恢复出厂——CF-008/009 遗留 profile 名不一致导致首次失败，恢复出厂后双端口 ds-profile 比对通过） |
| CF-038 | GNMI Tests | `IT/CUST_FACING/CF-038/#CF-038.robot` | 1 | 实测 1/1 通过（`run_20261130_cf039b`；gNMI SET north rlsp；jq 输出 ANSI 色码问题已修：`jq -r`→`jq -Mr`） |
| CF-039 | GNMI Tests | `IT/CUST_FACING/CF-039/#CF-039.robot` | 1 | 实测 1/1 通过（`run_20261130_cf040`；gNMI SET south rlsp） |
| CF-040 | GNMI Tests | `IT/CUST_FACING/CF-040/#CF-040.robot` | 1 | 实测 1/1 通过（`run_20261202_133108_CF041_retest`）；原按预期红（`run_20261130_cf041b`）实为**套件命令 bug**（同 CF-035）；包装层已修 + 用例补 FINALLY 恢复（subband 回 DS_ONLY、模板新增 exclusion 被 delete）；复测 SET 接受、读回全对、恢复生效；初始 GET 断言已修：frequency-exclusions 空时被省略 |
| CF-041 | GNMI Tests | `IT/CUST_FACING/CF-041/#CF-041.robot` | 3 | 实测 3/3 通过（`run_20261130_cf042c`；按模板修正：去掉参考机硬编码范围——模板无范围要求、只要求三处一致；改"值必须是实数" + 修正 attenuation-db 键提取） |
| CF-042 | GNMI Tests | `IT/CUST_FACING/CF-042/#CF-042.robot` | 2 | 实测 2/2 通过（`run_20261130_cf043d`；SET 值改为 GET 原值 +1/+2/+3——大值会切断 RF 链路致设备无响应/eCM offline（实测复现两次）；RF 板核对改容差） |
| CF-043 | GNMI Tests | `IT/CUST_FACING/CF-043/#CF-043.robot` | 1 | 实测 1/1 通过（`run_20261130_cf044`；gNMI 读 SP_DS_ATT，非易失/rfboard_data.json、易失/sc_rfboard_cli 交叉核对） |
| CF-044 | GNMI Tests | `IT/CUST_FACING/CF-044/#CF-044.robot` | 3 | 已修复并复测 3/3 通过（`run_20261202_142545_CF045_retest`）；原 0/3 按预期红（`run_20261130_cf045`）因套件用模板带 index 路径、本固件 `ds-output-eq-db` 是叶子——按台架确认改用叶子路径 SET（19.0/11.0 生效）；两处固件行为已适配：volatile 叶子读回的是 config（volatile 改由 CLI 校验）、rfboard_data.json 落盘慢（文件校验前先 reboot）；teardown 恢复 11.7 |
| CF-045 | GNMI Tests | `IT/CUST_FACING/CF-045/#CF-045.robot` | 3 | 实测 3/3 通过（`run_20261130_cf046b`；gNMI SET 三个 PA bias；rfboard_data.json 落盘等待 60s→180s） |
| CF-046 | GNMI Tests | `IT/CUST_FACING/CF-046/#CF-046.robot` | 3 | **2026-12-07 实测 2/3**（`run_20261207_130311_CUST_FACING`；CF-046-3：gNMI SET 之后 `rfboard_data.json` 里 `us_legacy_att_before_lna_attenuation_db` 没有变成写进去的值——00.04.008 上不落盘，007ER5 上是过的）。之前 3/3（`run_20261202_151044_CF047_retest`） |
| CF-047 | GNMI Tests | `IT/CUST_FACING/CF-047/#CF-047.robot` | 3 | 实测 3/3 通过（`run_20261130_cf048`；SET us-fdx-equalization-db 11→9.5，gNMI/CLI/文件三处一致，teardown 恢复 11） |
| CF-048 | GNMI Tests | `IT/CUST_FACING/CF-048/#CF-048.robot` | 3 | 实测 3/3 通过（`run_20261130_cf049`；SET us-fdx-attenuation-db 31.5→18.5 三处一致，teardown 恢复 31.5；大跳变未挂设备——CF-042 挂死为 index 节点特有） |
| CF-049 | GNMI Tests | `IT/CUST_FACING/CF-049/#CF-049.robot` | 2 | 实测 2/2 通过（`run_20261130_cf050`；north-port-switch-path UPSTREAM→DOWNSTREAM SET 均成功读回 + CLI 核对；旧参考记录 SET 被拒已在 007ER5 修复） |
| CF-050 | GNMI Tests | `IT/CUST_FACING/CF-050/#CF-050.robot` | 4 | **2026-12-07 实测 3/4**（`run_20261207_130311_CUST_FACING`：`UPDATE_NOW` 升级到 00.04.009 并重启成功、`is-active: true`；CF-050-3 只有 `UPDATE_ROLL_BACK` 被拒（`internal set failed: Unsupported updateType`），另外四个类型接受并反映；**2026-12-07 用户确认：保持模板期望、脚本不改，这一条作为固件偏差记录**——模板要求 9.18.2 的六个 update-type 都被接受并反映，脚本就是照模板整包发的，服务器原话是 `Unsupported updateType`；007ER5 / 00.04.008 / 00.04.009 三版都如此）。之前标记为跳过 |
| CF-051 | GNMI Tests | `IT/CUST_FACING/CF-051/#CF-051.robot` | 1 | 实测 1/1 通过（`run_20261130_cf052`；RESET_HARD 硬重启 + uptime 证明，~4-5 分钟恢复） |
| CF-052 | GNMI Tests | `IT/CUST_FACING/CF-052/#CF-052.robot` | 11 | 实测 11/11 通过（`run_20261130_cf053b` 修复 4 个 list FOR 循环后；2026-12-02 剔除 wbfft-capture 用例——代码证据：YANG/gNMI schema 无 wbfft 模块，WBFFT 是 gNOI RPC（9338）归 CF-053 gRPC 管，User Guide 9.x 该 gNMI 表为未实现模型） |
| CF-053 | GRPC Tests | `IT/CUST_FACING/CF-053/#CF-053.robot` | 1 | 实测 1/1 通过（`run_20261130_cf054` 的第 1 条；WBFFT capture 在 007ER5 成功——ER3 的限制已修复并更新参考） |
| CF-054 | GRPC Tests | `IT/CUST_FACING/CF-054/#CF-054.robot` | 3 | 实测 3/3 通过（`run_20261130_cf054` 的第 2~4 条；GetPreAlignmentStatus/SetInitialConfiguration/StartCalibration 在 007ER5 均成功——ER3 的三处限制已修复并更新参考；SetInitialConfiguration 改写 ds/us-profile，已手动恢复出厂） |
| CF-055 | GRPC Tests | `IT/CUST_FACING/CF-055/#CF-055.robot` | 2 | 实测 2/2 通过（`run_20261130_cf055`；DAC power mode GET/SET ENABLED/DISABLED，恢复原值） |
| CF-056 | DS Tracker (Ch13) | `IT/CUST_FACING/CF-056/#CF-056.robot` | 4 | **2026-12-07 按用户思路改成短周期，实测 4/4 通过**（`cf056_20261207_172016`）：用例 2 把 `period_in_seconds` 设成 **30 s**（模板写 3600 s），用例 3/4 轮询到五个 stage 都 true / syslog 里出现五个 stage 的遥测为止（超时 300 s），**teardown 把周期恢复成模板的 3600 s**（已核对）。依据：tracker 每个配置的周期才出一轮结果——3600 s 时启动 15 分钟五个 stage 全 false、数据计数全 0、遥测 0 条；30 s 时约 86 s 后五个 stage 全 true、`quiet-data-count` 197、syslog 里 5 条遥测（板上受控试验，结束后已恢复 3600 s）。00.04.008 上是 2/4（`run_20261207_130311_CUST_FACING`：tracker 刚起来几分钟，周期没到）。之前 2/4（`run_20261202_160535_CF056_retest`） |
| CF-057 | SSH (Ch14) | `IT/CUST_FACING/CF-057/#CF-057.robot` | 1 | 实测 1/1 通过（`run_20261130_cf057c`；banner 全流程；修复：banner 无提示符模式改用输出尾部/文本回显做 prompt，避免库重建会话丢失输入模式） |
| CF-058 | SSH (Ch14) | `IT/CUST_FACING/CF-058/#CF-058.robot` | 2 | 实测 2/2 通过（`run_20261130_cf058`；认证设置+idle timeout 设置/还原；禁用被固件拒绝的路径断言） |
| CF-059 | SSH (Ch14) | `IT/CUST_FACING/CF-059/#CF-059.robot` | 4 | 实测 4/4 通过（`run_20261130_cf059c`；用户/密钥全生命周期；修复 key strip + 当前用户动态取） |
| CF-060 | SSH (Ch14) | `IT/CUST_FACING/CF-060/#CF-060.robot` | 2 | 实测 2/2 通过（`run_20261130_cf060`；eCM OPERATIONAL/ping/ssh 要求密码；HttpPoD 密码是台架步骤） |
| CF-061 | MSC (sc_msc_cli) | `IT/CUST_FACING/CF-061/#CF-061.robot` | 4 | 实测 4/4 通过（`run_20261130_cf061c`；9 命令；controller setter 007ER5 已实现且只能上调优先级——被拒分支断言；state setter no-op；MGC timeout 断言修冒号） |


## 逐项记录

### PAB-001 — PAB | Sercomm CLI

**2026-12-09 优化：3 条用例合并为 1 条**（实机 1/1 通过，约 55 s）

用户 review 时提出：用例 1（预设配置）和用例 2（触发 FreeRun 检查状态）合并成
一个；合并后又把用例 3（eCM 验证）也并入。最终 `[PAB-001-1]` 一条完整流程：

1. `sc_cli get_pab_config` 留底 → `set_pab_config 2 2.74 36.00 60 60 -21.78 6.00`
   → 断言 Success → 读回逐字段比对 7 个值
2. `pab_control stop` → `pab_control free_run` → 等管理路径恢复（600 s）
3. 轮询 `get_pab_status` 直到 `FREERUN / Completed=Yes / IDLE`（300 s）
   → 断言 6 个终态字段（含 `eCM online=Yes`）

删掉的冗余：原用例 3 在合并后又重复轮询 `eCM online=Yes`（180 s）——终态断言
已经检查过这个字段，是重复的，已删。Documentation 同步更新为 4 步。

**目的与内容**

验证 PAB（Pre-Alignment Balance，LE 放大器上电后的预均衡流程）的配置写入与读取
是否一致，以及 FreeRun 流程跑完后状态机是否停在期望的终态。
模板期望三条：① `set_pab_config` 被接受，`get_pab_config` 读回新值；
② `get_pab_status` 读出 `Enabled=Yes / Completed=Yes / eCM online=Yes /
Running Mode=FREERUN / Running Status=DONE / Current Stage=IDLE`；
③ 从 linux shell 读 eCM 状态为 `Operational`。
参考 User Guide 6.1 / 6.2。

**测试步骤**（脚本里的三条用例）

1. **PAB-001-1 预设 PAB 配置**
   - `sc_cli get_pab_config` 先读一次（留底）
   - `sc_cli set_pab_config 2 2.74 36.00 60 60 -21.78 6.00`
     （User Guide 6.1 推荐的 rx_adc_lna_mode=2 即 FREE_RUNNING、target TCP=36.00 dBmV）
   - 断言输出含 `Success`
   - 再 `sc_cli get_pab_config`，逐字段比对 7 个值
2. **PAB-001-2 触发 FreeRun 并检查状态**
   - `sc_cli pab_control stop` → `sc_cli pab_control free_run`
   - 轮询 `sc_cli get_pab_status`，直到 `Running Mode=FREERUN`、`Completed=Yes`、
     `Current Stage=IDLE` 三个字段同时成立（超时 300 s，间隔 10 s）
   - 再断言 `Enabled=Yes / Completed=Yes / eCM online=Yes / Running Mode=FREERUN /
     Running Status=DONE / Current Stage=IDLE`
3. **PAB-001-3 确认 eCM 在线**
   - 轮询 `sc_amphal_cli get_ecm_status` 直到输出含 `eCM status = Operational`
     （超时 180 s，间隔 10 s）

**脚本怎么写的**

- 文件：`IT/PAB/PAB-001/#PAB-001.robot`（这个 suite 是手写的，是全套 IT 的样板；
  其余条目由 `IT/_generator/sheet_*.py` 生成）
- 通道：`sc_cli` / `sc_amphal_cli` 走 **ROOT** SSH 会话（eAMP 的 linux shell，root），
  而不是模板里的 clish `debug` 视图——同一个二进制，但 root shell 不用每条命令先进
  出 `debug`，命令也更短
- 断言全部用公共关键字，失败时打印整段命令输出：
  - `IT COMMON - Run Linux Command And Return` — 发命令、剥掉回显与提示符、返回正文
  - `IT COMMON - Cli Field Should Equal` — 按标签取值并比对（不匹配时打印全文）
  - `IT COMMON - Wait For Dut Cli Fields` — 轮询直到多个标签同时到达期望值
  - `IT COMMON - Wait For Dut Command Contains` — 轮询直到输出包含某段文字
- 轮询而不是单次读：PAB 一轮约 40 s，且刚触发 free_run 时 `Running Status` 还是
  `DONE` 而阶段已是 `STAGE1`，所以等的是整个终态（模式/完成/阶段），不是状态字段本身
- 与模板的一处差异：eCM 状态用轮询而不是读一次。eCM 上电后会经历 range start，
  上一次全量跑时它就卡在 `RangeStart` 上导致这条失败

**User Guide 对照**（`3_camp/okf-bundle` = SERCOMM LE User Guide V24.1，
第 6 章 Pre-Alignment Procedure）

- 6.1 给出的推荐配置与脚本用的参数完全一致：
  `sc_cli set_pab_config 2 2.74 36.00 60 60 -21.78 6.00`，
  并说明 `rx_adc_lna_mode` 设成 Free Run 是推荐做法（2 = FREE_RUNNING）✓
- 6.1 的参数表只列了 5 个参数（mode / gain / target_tcp / online_interval /
  retry_interval），没有写 `RPD power threshold`(-21.78) 和
  `outlier threshold`(6.00)，但命令里带了这两个值、DUT 也读得出来、
  模板的期望输出里也有 → 脚本按 7 个字段断言 ✓
- 6.2 说明 PAB 默认就是 FreeRun，eCM 上线前会一直跑（PAB-016 的依据）✓
- User Guide 里**没有** `sc_cli pab_control` 和 `sc_cli pab_enable` 这两个命令，
  它们来自模板的 PAB-001 步骤和实测
- 一处实测修正：脚本原先多插了一步 `sc_cli pab_enable enable`，
  当时判断是「stop 之后 PAB 是 disabled，free_run 起不来」。
  实测证明这是错的——DUT 上 `pab_control stop` 之后状态仍是 `Enabled : Yes`，
  紧接着 `pab_control free_run` 就能起新的一轮。
  该步骤已从脚本里删掉，脚本现在与模板的 stop → free_run 完全一致。
  验证方法：从静止状态（`DONE/IDLE`）做 stop → free_run，10 s 一次轮询，
  一轮正常走完 `STAGE1 → STAGE2 → STAGE5 → STAGE6 → STAGE7 → DONE/IDLE`（约 60 s）；
  从半路打断（`STAGE2` 时 stop）再做 free_run，同样一轮走完，不受影响


**实测结果**

两次实跑，都在 `172.21.48.230` 上：

```
10:02 第一次（脚本里还有 pab_enable enable 那一步）
  PAB-001-1  Preset the PAB configuration .............. PASS
  PAB-001-2  Trigger PAB FreeRun and check the status ... PASS
  PAB-001-3  Verify the eCM is operational ............. PASS
  3 tests, 3 passed, 0 failed        （整个 suite 用时 57 s）

10:12 第二次（删掉 pab_enable enable 之后）
  PAB-001-1  Preset the PAB configuration .............. PASS
  PAB-001-2  Trigger PAB FreeRun and check the status ... PASS
  PAB-001-3  Verify the eCM is operational ............. FAIL
  3 tests, 2 passed, 1 failed
  失败原因：Command "sc_amphal_cli get_ecm_status" did not contain
            "eCM status = Operational" within 180s

10:33 第三次（当前脚本，eCM 恢复 Operational 之后）
  PAB-001-1  Preset the PAB configuration .............. PASS
  PAB-001-2  Trigger PAB FreeRun and check the status ... PASS
  PAB-001-3  Verify the eCM is operational ............. PASS
  3 tests, 3 passed, 0 failed
```

- PAB-001-1：`set_pab_config` 回 `Success: PAB configuration updated.`，
  读回 `rx adc lna mode : 2 (FREE_RUNNING)`、`rx adc lna gain : 2.74 dBmV`、
  `target tcp : 36.00 dBmV`、`online/retry interval : 60 sec`、
  `RPD power threshold : -21.78 dBmV`、`outlier threshold : 6.00`，7 个字段全中
- PAB-001-2：轮询序列证实等的是**新的一轮**，不是上一轮留下的旧状态——
  `free_run` 后先读到 `Completed=No, Loop count=0, Current Stage=STAGE1`
  （不满足条件，继续等），再 `Loop count=1, CONTINUE_DELAY, STAGE2 → STAGE5 →
  STAGE6 → STAGE7`，终态 `Completed=Yes, Running Mode=FREERUN,
  Running Status=DONE, Current Stage=IDLE, eCM online=Yes`
- PAB-001-3：第一次跑一次就读到 `eCM status = Operational`；
  第二次跑 180 s 里始终不是 Operational，事后查是 **DUT 的 eCM 掉回了 `RangeStart`**：
  10:02 是 Operational，10:12 已经变成 RangeStart，10:21:27~10:24:54 每 10 s 查了
  18 次都是 `RangeStart`，**10:28:21 又自己变回 Operational**。
  所以 eCM 不是卡死，是**在 RangeStart 和 Operational 之间来回切**，
  这一段至少 RangeStart 了 13 分钟。
  同时 PAB 自己的状态里 `eCM online : Yes` 一直是 Yes ——
  **PAB 的「eCM online」不等于 eCM 已经 ranging 完**，
  所以这两条期望不能互相代替，这是脚本要分开断言的原因
- 排除掉的猜测：**PAB 一轮不会把 eCM 打进 RangeStart**。
  两次对照：10:29:36 起每 6 s 采一次 eCM 状态、同时跑完整一轮 PAB
  （`STAGE1→STAGE2→STAGE4→STAGE5→STAGE6→STAGE7→IDLE`，到 10:31:43）；
  以及 10:34:48~10:38:43 每 5 s 采一次、跨过第三次跑的那一轮 PAB
  （这一轮结束在 10:35:16，之后又采了 3 分半钟）。两次 eCM 全程都是 Operational。
  所以 PAB-001-2 与 eCM 状态是两件独立的事
- **eCM 状态是怎么来的**（DUT 的 journal 里能看到状态机）：
  ```
  amphal:     received kRpcEventCmOperStateRangeStart event
  ampRfiMgr:  eCM status updated:0
  ampLedMgr:  state: Cm_RangeStart / description: Start Ranging
  sc_msc:     eCM operational pending - waiting 60 seconds for stability
  ampRfiMgr:  eCM status updated:1
  ampLedMgr:  received ECM_OPERATIONAL
  sc_msc:     eCM is stable operational (after 60 seconds)
  ```
  `sc_amphal_cli get_ecm_status` 报的就是 `eCM status updated:0/1` 这个值，
  所以它是 AMP 对 eCM 的上报，不是脚本自己推的。
  额外的坑：**AMP 立刻报 Operational，但 MSC 还要再等 60 s 才认它稳定**
  （`waiting 60 seconds for stability` → `stable operational (after 60 seconds)`），
  要「eCM 稳定可用」得按 MSC 那条算，不是按 amphal 那条
  PAB 的 stage 7 也是自己轮询 eCM：
  `Waiting 10000 ms to check eCM status...` → `eCM is operational during poll window`
  → `eCM is operational. Stopping PAB.`
- 没能独立佐证的部分：这台机器到 CM 的 `192.168.100.1:23` 不通，
  DUT 上也没有到 `192.168.100.0/24` 的路由（只有 `172.21.48.0/24` 和
  `172.31.255.0/24`），所以 eCM 状态只有 AMP 自己报的这一个来源，
  是什么让 eCM 重新 ranging 的还没查清（看起来是 eCM 自己发起的，AMP 只是收到事件）

**本次复核发现的偏差**

- 模板记录的日志里，刚 `free_run` 之后是 `Running Status: IDLE`，
  实机是 `Running Status: DONE`（阶段同样在 `STAGE1`）。
  终态一致，只是中间态的 `Running Status` 字段值不同。
  脚本等的是「模式/完成/阶段」这一组终态字段，所以不受影响。
- 脚本原先多插的 `sc_cli pab_enable enable` 是多余的，已删（见上面的 User Guide 对照）
- PAB-001-3 **取决于测试台状态**：eCM 在 RangeStart 时它必失败，
  eCM 是 Operational 时它必过。**决定：维持现状，如实失败**
  （时间线：10:02 ~ 11:00 之间是 Operational，11:19 又变回 RangeStart，
  这段时间内跑的 PAB-001-3 就失败。失败信息里现在直接带着实机的答案：
  `... within 180s. The last answer was:\n\neCM status = RangeStart`）
  不改超时、不判 SKIP——eCM 不在线是台子的事，报告里如实写出来。
  等待时间：`timeout=180`、每 `interval=10` 采一次，即最多 180 s、约 18 次采样。
  180 s 明显不够覆盖实测的 eCM RangeStart 时长（至少 13 分钟），
  但既然决定如实失败，就不动它
- 为了让「如实失败」真的可读，把公共关键字
  `IT COMMON - Wait For Dut Command Contains` 的失败信息改成带上最后一次的输出：
  ```
  Command "sc_amphal_cli get_ecm_status" did not contain "eCM status = Operational"
  within 180s. The last answer was:
  eCM status = RangeStart
  ```
  （关键字被 7 个 suite 用着，PAB-001-3 / ALN-002 / ALN-003 / ALN-004 / ALN-007 /
  ASC-035 / ASC-037 都受益。失败与通过的判定条件没有变）
- 顺带记一条：AMP 报 Operational 的那一刻，MSC 还要再等 60 s 才认它「稳定」。
  后面凡是等 eCM「可用了」的用例，要按 MSC 那 60 s 算余量


### PAB-010 — PAB | GRPC Configuration, Status & Control

**目的与内容**

用 gRPC（grpcurl）读 PAB 的配置，确认回答里有 `pabConfig` 这个对象，
而且它带着那 6 个字段：rxAdcLnaGain、pabTargetTcp、checkEcmOnlineInterval、
pabRetryInterval、rpdPwrdThreshold、outlierThreshold。
再拿 CLI 的 `sc_cli get_pab_config` 交叉核对一遍，确认**两个通道说的是同一件事**。
参考 User Guide 12.1.4.1。

**测试步骤**（脚本里的两条用例）

1. **PAB-010-1 gRPC 读配置**
   - `grpcurl -plaintext -import-path /etc/amp/proto/ -proto pab_config.proto
     -d '{}' 127.0.0.1:9338 gnoi.pab_config.v1.PabConfig/GetPabConfiguration`
   - 断言 `success.status = SUCCESS`
   - 断言 `pabConfig` 里 6 个字段的值
2. **PAB-010-2 和 CLI 交叉核对**
   - 再调一次 gRPC，再读一次 `sc_cli get_pab_config`
   - 逐个字段比对两个答案（数值比较）

**脚本怎么写的**

- 文件：`IT/PAB/PAB-010/#PAB-010.robot`（生成，`IT/_generator/sheet_pab.py`）
- 通道：grpcurl 跑在 **DUT 上**、打 DUT 自己的回环 gRPC 口 `127.0.0.1:9338`
  （`IT COMMON - Grpcurl And Return Json`）。因为 gRPC 服务不支持 server
  reflection，命令里必须带 `-import-path /etc/amp/proto/ -proto pab_config.proto`
- 走 **ROOT 会话**而不是 exec 通道：grpcurl 的 payload 是带双引号的 JSON，
  clish 会把命令包进 `sh -c "..."`，引号会被截断（见 `IT_CONVENTIONS.md`）
- 断言用公共关键字：`Grpc Should Succeed`（查 success.status）、
  `Grpc Get Field`（取一层字段）、`Grpc Number Should Equal`
  （**按数值**比，因为 gRPC 里 "36" 和 "36.0" 是同一个值但不是同一个字符串）
- 嵌套字段用 `${{['pabConfig', 'rxAdcLnaGain']}}` 这种写法传给关键字

**User Guide 对照**（第 12 章 gRPC，12.1.4.1）

- 章节号对得上：12.1.4.1 = GetPabConfiguration、12.1.4.2 = SetPabConfiguration、
  12.1.4.3 = GetPabStatus、12.1.4.4 = SetPabCommand（START / STOP / RESTART）
- 指南给的是命令，**「Expected Response」那一段在 PDF→markdown 的抽取里是空的**，
  所以回答的字段和值是以模板的参考日志为准的
- 指南的 SetPabConfiguration 例子里 `rpdPwrdThreshold` 是 **-27.78**，
  而模板的参考日志里 DUT 上是 **-21.78**（PAB-001 预设的值）——见下面的偏差

**实测结果**

`2026-11-19`，在 `172.21.48.230` 上实跑：

```
PAB-010-1  GET the PAB configuration over gRPC ............. PASS
PAB-010-2  Cross check the gRPC configuration with the CLI ... PASS
2 tests, 2 passed, 0 failed
```

实机回答（两个通道逐字段一致）：

```
grpcurl GetPabConfiguration                    sc_cli get_pab_config
  rxAdcLnaGain          : 2.74                    rx adc lna gain      : 2.74 dBmV
  pabTargetTcp          : 36                      target tcp           : 36.00 dBmV
  checkEcmOnlineInterval: 60                      online interval      : 60 sec
  pabRetryInterval      : 60                      retry interval       : 60 sec
  rpdPwrdThreshold      : -21.78                  RPD power threshold  : -21.78 dBmV
  outlierThreshold      : 6                       outlier threshold    : 6.00
```

和模板 PAB-010 的参考日志逐值一致。

**本次复核发现的偏差 / 要注意的地方**

- **CLI 有 7 个字段，gRPC 只有 6 个**：多出来的是 `rx adc lna mode`
  （2 = FREE_RUNNING），gRPC 的 `pabConfig` 里没有这个字段。
  所以交叉核对覆盖的是 6 个字段，lna mode 只有 CLI 那一侧能看（PAB-001 查过）
- **PAB-010-1 断言的是绝对值（rpdPwrdThreshold = -21.78），这是 PAB-001 预设的值**，
  出厂默认是 -27.78（User Guide 的 SetPabConfiguration 例子、
  模板 PAB-012/PAB-016 的日志都是 -27.78）。
  也就是说这条用例**依赖 PAB-001 先跑过**。
  按模板的编号顺序跑是成立的，而且 PAB-012 跑完会把原值恢复回去
  （PAB-012-3），所以整个 campaign 里这个依赖是稳的。
  模板对 PAB-010 的期望输出只要求「回答里有这 6 个字段」，
  绝对值是我们加严的——这一点记在这里，免得以后单独重跑 PAB-010 时看不懂


### PAB-011 — PAB | GRPC Configuration, Status & Control

**目的与内容**

用 gRPC（grpcurl）读 PAB 的状态，确认回答里有 `pabStatus` 这个对象，
而且它带着那 7 个字段：enabled、isCompleted、loopCount、ecmOnline、
runningMode、currentStage、runningStatus。
再拿 CLI 的 `sc_cli get_pab_status` 交叉核对，确认**两个通道说的是同一个状态**。
参考 User Guide 12.1.4.3。

**测试步骤**（脚本里的两条用例）

1. **PAB-011-1 gRPC 读状态**
   - 等到 PAB 跑完一轮（`pabStatus.isCompleted = true`），这是模板参考日志
     里的那个状态
   - 断言 `success.status = SUCCESS`
   - 断言 `pabStatus` 里那 7 个字段都在
2. **PAB-011-2 和 CLI 交叉核对**
   - 再调一次 gRPC，再读一次 `sc_cli get_pab_status`
   - 比对模式、阶段、运行状态三个枚举

**脚本怎么写的**

- 文件：`IT/PAB/PAB-011/#PAB-011.robot`（生成，`IT/_generator/sheet_pab.py`）
- 通道和 PAB-010 一样：grpcurl 跑在 DUT 上，打回环口 `127.0.0.1:9338`，走 ROOT 会话
- 等状态用新加的公共关键字
  `IT COMMON - Wait For Grpc Nested Field Value`（轮询一个 gRPC 调用，
  直到回答里某个嵌套字段到达期望值，失败信息里带最后一次的回答）
- 两个通道的枚举比对用新加的
  `IT COMMON - Grpc Enum Should Match Cli`（见下面的偏差 1）

**User Guide 对照**（12.1.4.3）

- 章节号对得上；指南这一节同样只有命令，**「Expected Response」在抽取里是空的**，
  字段和值以模板的参考日志为准
- 模板参考日志：`enabled: true, isCompleted: true, loopCount: 1, ecmOnline: true,
  runningMode: "ALIGN_PAB_MODE_FREERUN", currentStage: "ALIGN_PAB_STAGE_IDLE",
  runningStatus: "ALIGN_PAB_STATUS_DONE"` —— 实机在 PAB 跑完一轮后**逐字段一致**

**实测结果**

`2026-11-19`，在 `172.21.48.230` 上实跑：

```
PAB-011-1  GET the PAB status over gRPC ............... PASS
PAB-011-2  Cross check the gRPC status with the CLI .... PASS
2 tests, 2 passed, 0 failed
```

**本次复核发现两个问题，都修了**

1. **枚举比对在 PAB 跑起来的时候是错的（真 bug）**
   gRPC 给的是枚举全名，CLI 给的是短名，中间差一个下划线：
   ```
   gRPC: ALIGN_PAB_STAGE_2      CLI: STAGE2
   ```
   原来的写法是 `Should End With`，`"ALIGN_PAB_STAGE_2".endswith("STAGE2")` 是 **False**
   ——所以**交叉核对只在 PAB 空闲时才对**，PAB 一跑到一半就误报不匹配。
   模式（`ALIGN_PAB_MODE_FREERUN` vs `FREERUN`）和运行状态
   （`ALIGN_PAB_STATUS_CONTINUE_DELAY` vs `CONTINUE_DELAY`）不受影响，只有带数字的阶段中招。
   修法：新的 `IT COMMON - Grpc Enum Should Match Cli` 把两边都去掉下划线再比
2. **gRPC 的回答在 PAB 没跑完时没有 `isCompleted` 这个字段（DUT 行为）**
   protobuf 不把「值为 false 的布尔」写进回答，所以 PAB 正在跑的时候
   `isCompleted` 整个字段都不在：
   ```
   mid-round: {'enabled': True, 'loopCount': 1, 'ecmOnline': True,
               'runningMode': 'ALIGN_PAB_MODE_FREERUN',
               'currentStage': 'ALIGN_PAB_STAGE_2',
               'runningStatus': 'ALIGN_PAB_STATUS_CONTINUE_DELAY'}   ← 没有 isCompleted
   ```
   原来的脚本断言这个字段**存在**，于是 PAB 一跑到一半就失败。
   修法：先等 PAB 跑完一轮（`isCompleted = true`，也就是模板参考日志里的那个状态），
   再检查那 7 个字段

   **两个问题都是在「PAB 正在跑」的时候才暴露的**，
   所以修完之后特意做了一次验证：先 `sc_cli pab_control free_run` 触发一轮，
   紧接着跑 PAB-011（此刻 DUT 报 `Completed: No, Current Stage: STAGE1`）：
   ```
   PAB-011-1 ... PASS      （轮询 8 次，看着 PAB 走 STAGE2→STAGE5→STAGE6→STAGE7，
                             11:43:05 isCompleted 变 true，才检查那 7 个字段）
   PAB-011-2 ... PASS      （两边都是 IDLE / DONE）
   2 tests, 2 passed, 0 failed
   ```
   修之前同样情况下是 PAB-011-1 FAIL（`Field "isCompleted" not found`），
   PAB-011-2 也会因为阶段名不匹配而失败


### PAB-012 — PAB | GRPC Configuration, Status & Control

**目的与内容**

用 gRPC（grpcurl）**写** PAB 的配置，确认 SET 成功，再用 GET 把值读回来确认真的写进去了，
再拿 CLI 的 `sc_cli get_pab_config` 交叉核对。
模板期望：① grpcurl 命令跑成功；② SET / GET / `sc_cli get_pab_config`
三处的值一致。参考 User Guide 12.1.4.2。

**测试步骤**（两条用例，和模板一样是两步）

1. **PAB-012-1 SET**
   - 先 GET 一次，把**当前**的配置存下来（teardown 要用它恢复）
   - SET 新配置 `{"pabConfig": {"rxAdcLnaGain": 2.74, "pabTargetTcp": 36.0,
     "checkEcmOnlineInterval": 60, "pabRetryInterval": 60,
     "rpdPwrdThreshold": -27.78, "outlierThreshold": 6.0}}`
   - 断言 `success.status = SUCCESS`
2. **PAB-012-2 GET 回来核对**
   - GET 一次，6 个字段逐个比对（数值比较）
   - 再用 `sc_cli get_pab_config` 交叉核对 4 个字段
3. **（不是用例）Suite Teardown 把原值放回去**
   - teardown 里 SET 回存下来的原配置，再 GET 一次确认 `rpdPwrdThreshold` 回来了

**脚本怎么写的**

- 文件：`IT/PAB/PAB-012/#PAB-012.robot`（生成，`IT/_generator/sheet_pab.py`）
- 通道同 PAB-010：grpcurl 在 DUT 上、打回环口 `127.0.0.1:9338`，走 ROOT 会话
  （payload 是带双引号的 JSON，走 exec 通道会被 clish 的 `sh -c "..."` 截断）
- 当前配置放在 **suite 作用域**的 `${original}`（`VAR ... scope=SUITE`），
  恢复用的 payload 在 PAB-012-1 里算好存进 `${restore_payload}`（也是 suite 作用域），
  teardown 拿得到
- 恢复用新的公共关键字 `IT COMMON - Restore Grpc Configuration`：
  SET 回 payload → GET 回来 → 和 payload 里的值比。
  payload 是空的就跳过（没 SET 过没什么可恢复的）
- **生成器现在支持每个 suite 自己的 teardown**：`S(...)` 多了一个 `teardown=` 参数，
  写进去的正文会被放进那个 suite 的 `Suite Teardown` 关键字里
  （`IT/_generator/writer.py`）。目前只有 PAB-012 用

**User Guide 对照**（12.1.4.2）

- **脚本用的 payload 和指南的例子一字不差**：
  `rxAdcLnaGain 2.74, pabTargetTcp 36.0, checkEcmOnlineInterval 60,
  pabRetryInterval 60, rpdPwrdThreshold -27.78, outlierThreshold 6.0`
- 也和模板 PAB-012 的参考日志一致
- 指南这一节的「Expected Response」在抽取里同样是空的

**实测结果**

`2026-11-19`，在 `172.21.48.230` 上实跑：

```
PAB-012-1  SET the PAB configuration over gRPC ...................... PASS
PAB-012-2  GET the configuration back and check the new values ....... PASS
2 tests, 2 passed, 0 failed
```

实机：

```
SET 前 GET 出来：  rpdPwrdThreshold: -21.78
SET 的回答：       success.status = SUCCESS
                   message = "SetPabConfiguration completed successfully"
GET 回来：        rxAdcLnaGain 2.74, pabTargetTcp 36, checkEcmOnlineInterval 60,
                   pabRetryInterval 60, rpdPwrdThreshold -27.78, outlierThreshold 6
teardown 恢复：    SET 回 {"pabConfig": {..., "rpdPwrdThreshold": -21.78, ...}}
                   跑完之后 sc_cli get_pab_config → -21.78 ✓
```

**把恢复搬进 teardown 之后，验证过它真的更稳**：
把 PAB-012-2 的期望值故意改错，让它失败：

```
PAB-012-1 ... PASS
PAB-012-2 ... FAIL   （故意改错的）
跑完之后 DUT 上的配置：-21.78   ← teardown 照样恢复了
```

teardown 在 RF 里**用例失败也会跑**，只有进程被 kill 才不会
（那是任何做法都救不了的）。

**本次复核发现的偏差**

- **DUT 不会自己把配置恢复回去**：手工 SET 成 -27.78 之后，
  空转 3.5 分钟、再跑完整一轮 PAB，配置一直是 -27.78。
  也就是说 gRPC SET 出来的值会一直留着，
  **teardown 里那句恢复是唯一把它放回原值的东西**
- **恢复的是「跑这条用例之前的值」**，不是某个写死的值。
  所以整个 campaign 的基线是「上一次 PAB-001 设的那个值」；
  如果中途有人手工改了配置，teardown 会把它原样保留下来
  （这是恢复该有的行为，但要知道基线是可以被改的）

### PAB-013 — PAB | GRPC Configuration, Status & Control（Trigger PAB Control : START）

**目的与内容**

用 gRPC 触发 PAB 的 FreeRun 流程（`SetPabCommand` + `currentCommand: START`），
确认命令被接受，并且 **PAB 真的起了一轮新的均衡**。
模板期望：① `SetPabCommand` 回 `success.status = SUCCESS`；
② 命令前状态是 `Running Status: DONE / Current Stage: IDLE`，
命令后变成 `Running Status: CONTINUE_DELAY / Current Stage: STAGE1`。
参考 User Guide 12.1.4.4（Start）。

**测试步骤**（脚本里的三条用例）

1. **PAB-013-1 发 START**
   - **先发 STOP 把 PAB 强制停掉**，等模式真的变成 `STOP`
     （DUT 在下一个阶段边界才应用 STOP，所以要等）
   - 再发 `SetPabCommand` + `{"pabCommand": {"currentCommand": "START"}}`
   - 断言 `success.status = SUCCESS`
2. **PAB-013-2 检查命令之后的状态**
   - 等到阶段离开 IDLE（说明一轮真的开始了）
   - gRPC：`runningMode` = `ALIGN_PAB_MODE_FREERUN`、`currentStage` 不是 `ALIGN_PAB_STAGE_IDLE`
   - CLI：`Running Mode` = `FREERUN`、`Current Stage` 不是 `IDLE`、`Completed` = `No`
3. **PAB-013-3 等这一轮结束**
   - 等 `Running Status = CONTINUE_DELAY`（模板期望的「命令之后」状态）
   - 再等 `Running Mode=FREERUN / Completed=Yes / Current Stage=IDLE`
   - 断言 `Running Status = DONE`

**脚本怎么写的**

- 文件：`IT/PAB/PAB-013/#PAB-013.robot`（生成，`IT/_generator/sheet_pab.py`；
  PAB-013/014/015 是同一段生成器套出来的，命令分别是 START / STOP / RESTART）
- 通道同 PAB-010：grpcurl 在 DUT 上、打回环口 `127.0.0.1:9338`，走 ROOT 会话
- 新的公共关键字 `IT COMMON - Wait For Dut Cli Field Different`
  （轮询到某个字段**不再是**某个值——「阶段不再是 IDLE」这种「状态发生了」的场景）
- 等状态、断言都用公共关键字：`Wait For Dut Cli Field`、`Wait For Dut Cli Fields`、
  `Get Cli Field`、`Grpc Get Field`、`Grpc Should Succeed`

**User Guide 对照**（12.1.4.4 Start）

- 指南的 payload 和脚本一致：`{"pabCommand": {"currentCommand": "START"}}` ✓
- 章节号对得上（12.1.4.4 下面还有 Stop 和 Restart，正是 PAB-014 / PAB-015）

**实测结果**

`2026-11-19`，在 `172.21.48.230` 上实跑：

```
PAB-013-1  Send the START command over gRPC ..................... PASS
PAB-013-2  Check the PAB status after the START command ........ PASS
PAB-013-3  Wait for the PAB round to be over .................... PASS
3 tests, 3 passed, 0 failed
```

实机（START 之后 0.3 s 读到的那一份，正好是模板要的那一份）：

```
gRPC:  runningMode: ALIGN_PAB_MODE_FREERUN, currentStage: ALIGN_PAB_STAGE_1
CLI:   Completed : No | Running Mode : FREERUN | Current Stage : STAGE1
下一拍: Running Status : DONE（阶段 1 的时候）→ 之后 CONTINUE_DELAY
```

**最后定下来的顺序：先 STOP 再 START**

原来的写法是「等 PAB 自然静止（`Completed=Yes / DONE / IDLE`，最多 120 s）再发 START」。
改成**先发 STOP 强制停掉，等模式变成 STOP，再发 START**，理由有两条（都是实测出来的）：

1. **START 落在正在跑的一轮上不会重启那一轮**：
   ```
   一轮跑到 STAGE3 时发 START → 命令回 SUCCESS
   → Loop count 还是 1，阶段从 STAGE3 接着走到 STAGE6，那一轮并没有重来
   ```
   所以「等自然静止」这个前提是必要的，而 STOP 能**主动**把状态摆平，
   不依赖「上一轮会自己跑完」（PAB 在 eCM 没上线时会一轮一轮重试，等不到就超时）
2. **STOP 不是立刻生效的**：它在**下一个阶段边界**才应用
   （一轮跑到一半时发 STOP，状态里的 `Running Mode` 还会是 FREERUN 好几秒）。
   所以 STOP 和 START 之间必须等模式真的变成 `STOP`，
   否则 START 还是落在旧的那一轮上

顺带确认了一件事：**STOP 把模式置成 STOP 之后，START 会把它切回 FREERUN 并起新一轮**
（实测：`STOP → Running Mode: STOP / IDLE / Completed: Yes`，
`START → Running Mode: FREERUN / Completed: No / STAGE2`）。
所以 PAB-013-2 里「模式 = FREERUN」这条断言现在是有意义的
（不再是「本来就是 FREERUN」这种查不出变化的断言）。

**本次复核发现的问题（脚本改了）**

1. **原来的 PAB-013-2 证明不了任何事**。它只查了 `Running Mode`，
   而 PAB 本来就在 FREERUN 模式（出厂默认，User Guide 6.2），
   **命令前后这个值都一样**。所以原来那条用例，
   START 命令有没有真的起作用它都过。
   现在改成查「一轮真的开始了」：阶段离开 IDLE、`Completed=No`，
   两个通道都查
2. **命令之前必须等 PAB 静止**。DUT 在 eCM 没上线时会自己一轮一轮地重跑
   （retry_interval = 60 s），命令发出去的时候 PAB 很可能正在跑。
   实测：**在一轮跑到一半的时候发 START，命令回 SUCCESS，
   但那一轮并不会重来**（Loop count 还是 1，阶段从 STAGE3 接着走到 STAGE6）。
   所以要证明「START 起了一轮新的」，前提是发命令时 PAB 是静止的
3. **模板期望的「命令之后 = CONTINUE_DELAY + STAGE1」，这台 DUT 给不出来**。
   实测（2 s 一采）：
   ```
   轮次刚开始   Completed: No | Running Status: DONE      | Current Stage: STAGE1
   2 s 之后     Completed: No | Running Status: CONTINUE_DELAY | Current Stage: STAGE2
   ...
   轮次结束     Completed: Yes| Running Status: DONE      | Current Stage: IDLE
   ```
   也就是：**阶段 1 的 running status 还是 DONE**，CONTINUE_DELAY 是从阶段 2 才有的；
   而且 STAGE1 只存在约 2 s，钉不住它。
   脚本改成：查「阶段不是 IDLE」（轮次在跑）+ 另外等到 CONTINUE_DELAY 出现过
   （模板那个状态），这样两个都覆盖到，又不会 flaky
4. 中间还踩了两个自己的坑：
   - `Wait For Dut Cli Field` 返回的是**整段输出**不是字段值，
     我一开始直接拿它跟 "CONTINUE_DELAY" 比 → 失败
   - 「等 PAB 静止」的条件一开始带了 `Running Mode=FREERUN`，
     结果 PAB-015（RESTART）跟着 PAB-014（STOP）跑，
     PAB 停在 STOP 模式，那个条件永远不成立 → 300 s 超时。
     改成只看 `Completed=Yes / Running Status=DONE / Current Stage=IDLE`


### PAB-014 — PAB | GRPC Configuration, Status & Control（Trigger PAB Control : STOP）

**目的与内容**

用 gRPC 停掉**正在跑**的 PAB 均衡流程（`SetPabCommand` + `currentCommand: STOP`），
确认命令被接受、**那一轮被打断**、流程走到静止。
参考 User Guide 12.1.4.4（Stop）。

**测试步骤**（脚本里的三条用例）

1. **PAB-014-1 先起一轮，再发 STOP**
   - `SetPabCommand` + `{"pabCommand": {"currentCommand": "START"}}` 先起一轮
   - 等到阶段离开 IDLE（确认它**真的在跑**）
   - `SetPabCommand` + `{"pabCommand": {"currentCommand": "STOP"}}`
   - 断言 `success.status = SUCCESS`
2. **PAB-014-2 检查命令之后的状态**
   - 等模式变成 `STOP`（DUT 在下一个阶段边界才应用 STOP，所以要等）
   - CLI：`Running Mode` = `STOP`、`Current Stage` = `IDLE`
   - gRPC：`runningMode` = `ALIGN_PAB_MODE_STOP`、`currentStage` = `ALIGN_PAB_STAGE_IDLE`
3. **PAB-014-3 检查那一轮确实被打断**
   - `Current Stage` = `IDLE`、`Running Status` = `DONE`、
     **`Completed` = `No`**（被 STOP 打断的那一轮不算完成）

**脚本怎么写的**

- 文件：`IT/PAB/PAB-014/#PAB-014.robot`（生成，`IT/_generator/sheet_pab.py`；
  和 PAB-013/015 共用一段模板，按命令分三种分支）
- 通道同 PAB-013：grpcurl 在 DUT 上、打回环口 `127.0.0.1:9338`，走 ROOT 会话

**User Guide 对照**（12.1.4.4 Stop）

- 指南的 payload 和脚本一致：`{"pabCommand": {"currentCommand": "STOP"}}` ✓
- 模板对这条的**编号期望只有一条**：「SetPabCommand returns success.status = SUCCESS」，
  参考日志里 CLI 显示 `Running Mode : STOP / Running Status : DONE / Current Stage : IDLE`
  ——脚本查的就是这三样 ✓

**本次复核发现的问题（脚本改了）**

1. **原来的 PAB-014 是在 PAB 静止的时候发 STOP**，
   那样测的是「把一个已经停着的 PAB 再停一次」，**不是 STOP 的意义所在**。
   改成：**先 START 起一轮 → 等它真的在跑 → 再 STOP**。
   这样测的才是「把正在跑的 PAB 停下来」
2. **因为前提变了，原来那条「状态依赖」的断言反而变成确定的了**。
   实测：**一轮被 STOP 打断时，`Completed` 停在 `No`**（那一轮不算完成）：
   ```
   打断前:  Completed: No | Loop count: 1 | Running Mode: FREERUN | Running Status: CONTINUE_DELAY | Current Stage: STAGE4
   发 STOP: → success.status = SUCCESS
   打断后:  Completed: No | Loop count: 1 | Running Mode: STOP   | Running Status: DONE      | Current Stage: IDLE
   ```
   既然这一轮是这条用例自己起的，`Completed` = `No` 就是**固定的**，
   而且它正好是「那一轮被打断了」的证据 —— 所以改成断言它，
   而不是像之前那样把它去掉
3. **连带的：PAB-015 的前提条件要放宽**。
   PAB-014 走完，PAB 停在 `STOP / DONE / IDLE` 但 `Completed = No`（那一轮被打断了），
   而 PAB-015 原来要等 `Completed=Yes` 的「静止」——那个条件永远不成立，
   实测 PAB-015 直接 120 s 超时失败。
   改成只等 `Running Status=DONE / Current Stage=IDLE`（「流程没在做事」）
   实测也确认了 **RESTART 在这个状态下能用**：
   ```
   STOP / Completed: No → RESTART → success → FREERUN / CONTINUE_DELAY / STAGE2
   ```

**实测结果**

`2026-11-19`，在 `172.21.48.230` 上实跑（PAB-014 和 PAB-015 一起跑）：

```
PAB-014-1  Send the STOP command over gRPC .................. PASS
PAB-014-2  Check the PAB status after the STOP command ..... PASS
PAB-014-3  Check that the PAB is at rest .................... PASS
PAB-015-1  Send the RESTART command over gRPC ............... PASS
PAB-015-2  Check the PAB status after the RESTART command ... PASS
PAB-015-3  Wait for the PAB round to be over ................ PASS
6 tests, 6 passed, 0 failed
```

PAB-014-1 的实际时间线：

```
14:20:57.206  SetPabCommand START  → "SetPabCommand completed successfully"
14:20:57.592  Current Stage : STAGE1        ← 确认它在跑
14:20:57.721  SetPabCommand STOP   → "SetPabCommand completed successfully"
14:20:59.053  CLI : Completed: No | Running Mode: STOP | Running Status: DONE | Current Stage: IDLE
14:20:59.224  gRPC: runningMode: ALIGN_PAB_MODE_STOP, currentStage: ALIGN_PAB_STAGE_IDLE
```

### PAB-015 — PAB | GRPC Configuration, Status & Control（Trigger PAB Control : RESTART）

**目的与内容**

用 gRPC 让 PAB 重新开始一轮均衡（`SetPabCommand` + `currentCommand: RESTART`），
确认命令被接受、并且新的一轮真的起来了。
模板期望：「SetPabCommand returns success.status = SUCCESS」，
命令前 `Running Status: DONE / Current Stage: IDLE`，
命令后 `Running Status: CONTINUE_DELAY / Current Stage: STAGE1`
（User Guide 12.1.4.4 Restart）。

**测试步骤**（脚本里的三条用例）

1. **PAB-015-1 发 RESTART**
   - 等 PAB 静止（`Running Status=DONE / Current Stage=IDLE`，超时 120 s）
   - `SetPabCommand` + `{"pabCommand": {"currentCommand": "RESTART"}}`
   - 断言 `success.status = SUCCESS`
2. **PAB-015-2 检查命令之后的状态**
   - 等阶段离开 IDLE（新的一轮起来了）→ CLI：`Running Mode`=FREERUN、
     `Current Stage` 不是 IDLE、`Completed`=No；gRPC：`runningMode`=
     `ALIGN_PAB_MODE_FREERUN`、`currentStage` 不是 `ALIGN_PAB_STAGE_IDLE`
3. **PAB-015-3 等这一轮结束**
   - 等 `CONTINUE_DELAY` 出现过 → 等 `FREERUN / Completed=Yes / IDLE` → `DONE`

**脚本怎么写的**

- 文件：`IT/PAB/PAB-015/#PAB-015.robot`（生成，`IT/_generator/sheet_pab.py`；
  和 PAB-013/014 共用同一段模板，RESTART 是第三个分支）
- 通道同 PAB-013/014：grpcurl 在 DUT 上、打回环口 `127.0.0.1:9338`，走 ROOT 会话
- 「等 PAB 静止」的条件里**没有 `Completed`**：
  一轮被 STOP 打断过的那一轮不算完成（`Completed=No`），
  加上这个条件的话，单独跑 PAB-015 就会 120 s 超时（这个坑踩过一次）

**User Guide 对照**（12.1.4.4 Restart）

- 指南的 payload 和脚本一致：`{"pabCommand": {"currentCommand": "RESTART"}}` ✓

**实测结果**

`2026-11-19`，在 `172.21.48.230` 上**单跑**：

```
PAB-015-1  Send the RESTART command over gRPC ............... PASS   0.5 s
PAB-015-2  Check the PAB status after the RESTART command ... PASS   0.4 s
PAB-015-3  Wait for the PAB round to be over ................ PASS  52.9 s
3 tests, 3 passed, 0 failed
```

（跑之前 PAB 是 `Completed: Yes / DONE / IDLE` 的静止态 → 前提条件直接满足；
52.9 s 全是 DUT 自己跑一轮的时间。）

**一个实测出来的结论（PAB-013/014/015 通用）**

三个控制命令落在**正在跑的一轮**上，行为是不一样的：

| 命令 | 落在正在跑的一轮上 |
| --- | --- |
| **START** | **命令回 SUCCESS，但没有效果**——那一轮接着跑完，不会重来 |
| **RESTART** | **有效果**——那一轮被拉回 stage 1 重跑 |
| **STOP** | **有效果**——那一轮被打断，回到 IDLE（`Completed` 停在 `No`） |

实测证据（START）：
```
发 START 之前:  ... Current Stage : STAGE3
发 START:       → success.status = SUCCESS
之后:           STAGE3 → STAGE5 → STAGE5 → STAGE6 ...   一直往前走，那一轮没有重来
```
实测证据（RESTART）：
```
发 RESTART 之前:  ... Current Stage : STAGE3
发 RESTART:       → success.status = SUCCESS
之后:             STAGE3 → STAGE2（= 回到 stage 1，阶段 1 只存在约 2 s，被采样间隔漏掉）→ STAGE4 → STAGE5 → STAGE6 → STAGE7
```

**Loop count 两种情况下都没变**（还是 1），
所以「那一轮被重启了」的标志不是 loop count，是**阶段往回退**。

**这条结论决定了三个用例的前提各不相同**：

| 用例 | 前提 | 为什么 |
| --- | --- | --- |
| PAB-013 (START) | 先 STOP，等模式变 STOP | START 落在运行中的一轮上是空操作，不先 STOP 的话断言证明不了任何事 |
| PAB-014 (STOP) | 先 START，等它在跑 | STOP 的意义就是停正在跑的 |
| PAB-015 (RESTART) | 等 PAB 静止 | 模板写的就是从静止态发 RESTART；RESTART 在运行中的 PAB 上也有效果 |



### PAB-016 — PAB | FreeRun Boot-up

**目的与内容**

验证**恢复出厂配置并重启之后**，PAB 会自己起来跑（不需要人工配置）：
开机自检之后 PAB 自动进入 FREERUN 模式，一直跑到 eCM 上线为止。
参考 User Guide 6.2（默认就是 FreeRun，eCM 上线前一直跑）和 10.3（恢复出厂配置）。

**测试步骤**（脚本里的两条用例）

1. **PAB-016-1 检查开机后的状态**
   - `sc_cli get_pab_status` → `Enabled` = Yes、`Running Mode` = FREERUN
   - 等 eCM 上线：`sc_amphal_cli get_ecm_status` 直到含 `eCM status = Operational`
     （超时 180 s，间隔 10 s）
2. **PAB-016-2 检查开机后的配置**
   - `sc_cli get_pab_config` → 配置必须是**出厂默认值**：
     `rx adc lna mode` = 3 (FIXED_GAIN)、gain = 2.74 dBmV、target tcp = 36.00 dBmV、
     online/retry interval = 60 sec、RPD power threshold = -27.78 dBmV、
     outlier threshold = 6.00

**脚本怎么写的**

- 文件：`IT/PAB/PAB-016/#PAB-016.robot`（生成，`IT/_generator/sheet_pab.py`）
- **「恢复出厂配置 + 重启」这一步不在脚本里**：它会把配置清掉再重启 DUT，
  是台子上的动作。按这个项目的约定（和 CF-020 等同一条），
  这一步是**写明的前置条件**，脚本自动做剩下能做的部分。
  已在 `IT/README.md` 的「The items that are not automated」里补上这条

**User Guide 对照**

- 10.3：`FDX-AMP>$ restore factory config` ✓（前置条件那一步）
- 6.2：「By default, PAB is set to FreeRun mode. In this mode, PAB starts
  automatically after LE bring-up is complete and continues until the eCM comes
  online.」—— 脚本查的两件事就是这句的两半 ✓
- 6.1 的参数表给出的**默认值**：`lna_gain mode` = **3**（2: FREE_RUNNING /
  3: FIXED_GAIN）、lna_gain 2.74db、target_tcp 36dbmV、Online_interval 60s、
  retry_interval 60s ✓
- 模板 PAB-016 的参考日志（恢复出厂之后）：
  ```
  PAB Status:
    Enabled : Yes | Completed : Yes | Loop count : 1 | eCM online : Yes
    Running Mode : FREERUN | Running Status : DONE | Current Stage : IDLE
  PAB Configuration:
    rx adc lna mode      : 3 (FIXED_GAIN)
    rx adc lna gain      : 2.74 dBmV
    target tcp           : 36.00 dBmV
    online interval      : 60 sec
    retry interval       : 60 sec
    RPD power threshold  : -27.78 dBmV
    outlier threshold    : 6.00
  ```

**本次复核发现的偏差（断言改了）**

- **原来的 PAB-016-2 断言 `rx adc lna mode` = 2 (FREE_RUNNING)，这是错的**。
  恢复出厂之后的值是 **3 (FIXED_GAIN)**——模板的参考日志和 User Guide 6.1
  的默认值表都是 3。
  而它之所以一直「过」，是因为**前面 PAB-001 把配置改成了 mode 2**
  （PAB-001 预设的就是 FreeRunning 的 LNA 模式）。
  也就是说这条用例在 campaign 里是个**假通过**：
  真正恢复了出厂配置的 DUT 上它反而会挂。
  现在改成按模板的参考日志逐个断言 7 个出厂默认值

**实测结果**

第一次跑（`2026-11-19`，`172.21.48.230`）：**2 条都失败，而且都是如实失败**

```
PAB-016-1 ... FAIL
   Command "sc_amphal_cli get_ecm_status" did not contain "eCM status = Operational"
   within 180s. The last answer was:
   eCM status = RangeStart
PAB-016-2 ... FAIL
   2 (FREE_RUNNING) != 3 (FIXED_GAIN)
```

- 第 1 条失败是那个已知的台子状态（eCM 在 RangeStart）
- 第 2 条失败是**前置条件没做**：这台 DUT 上 PAB-001 已经把配置改成 mode 2 了，
  它不是「恢复出厂 + 重启」的状态

**第二次跑：把前置条件真做了，2/2 通过**

先在台子上把前置条件走通（`restore factory config` → 等它自己重启回来 →
`mgmtip static ip 172.21.48.230 net-mask 255.255.255.0 gateway 172.21.48.254`
→ 再 `reset` 重启一次），然后才跑脚本：

```
PAB-016-1 ... PASS
PAB-016-2 ... PASS
2 tests, 2 passed, 0 failed
```

跑的时候 DUT 上的状态，和模板 PAB-016 的参考日志一模一样：

```
Enabled        : Yes        Running Mode : FREERUN
Completed      : Yes        eCM online   : Yes
eCM status = Operational
```

- 第 1 条现在能过，是因为**恢复出厂 + 重启之后 eCM 真的上线了**
  （之前那个 `RangeStart` 是这台 DUT 没重启留下的状态，重启一次就没了）
- 第 2 条现在能过，是因为配置真的回到出厂值了：
  `3 (FIXED_GAIN)` / 2.74 dBmV / 36.00 dBmV / 60 sec / 60 sec /
  -27.78 dBmV / 6.00 —— 7 个默认值逐个对上

**顺带量到的台子行为**（详见上面「恢复出厂与管理 IP」）

- `restore factory config` **自己会重启 DUT**（15 s 内 SSH 断，40 s 后回来），
  所以「恢复出厂 → 设 IP → 检查文件 → 重启」这个顺序在实机上做不到
- `mgmtip static ...` 之后配置文件**立刻就被改**（同一秒写 4 次，原子写），
  不用等 60 s
- 这台 DUT 恢复出厂之后管理 IP 还是 `172.21.48.230`（出厂数据是台子烤进去的，
  镜像里的默认值是 `192.168.2.103`），所以恢复出厂之后 Robot 照样连得上

**对整个 campaign 的影响**

PAB-016 只能在**恢复出厂配置并重启之后、别的用例还没动过配置之前**跑。
按编号顺序跑（先 PAB-001 后 PAB-016）是跑不出正确结果的——
PAB-001 一跑，配置就不是出厂的了。
所以 PAB-016 要么单独安排在一台刚恢复出厂的 DUT 上（或者 campaign 的最前面），
要么就带着这个已知失败交付、把前置条件写清楚。


### PAB-004 ~ PAB-009 — PAB | GNMI Result (Container & Stage 1~7)

**目的与内容**

和 PAB-003 同一件事，每个 suite 只检查一个阶段：PAB-004 查 stage-2、
005 查 stage-3、006 查 stage-4、007 查 stage-5、008 查 stage-6、009 查 stage-7。
每个都先确保 PAB 跑完一轮，再确认该 stage 存在且自己报告成功
（status=OK）。参考 User Guide 9.16.1。

**测试步骤**（每个 suite 一条用例，形状完全一样）

1. `sc_cli get_pab_status`，断言 `Completed: Yes`、`eCM online: Yes`、
   `Running Mode: FREERUN`
2. 没完成就按 PAB-001 的流程恢复 FreeRun，最多 3 次，超过即 fail
3. `gnmic ... get --path pab-result` 读整个容器
4. 容器里有对应的 stage
5. 该 stage 的 `status` 是 `OK`

**脚本怎么写的**

六个 suite 都是 `IT/_generator/sheet_pab.py` 的 `_stage_suite()` 套出来的，
同一个模板，只有 stage 变量不同：

| suite | stage |
| --- | --- |
| PAB-004 | stage-2 |
| PAB-005 | stage-3 |
| PAB-006 | stage-4 |
| PAB-007 | stage-5 |
| PAB-008 | stage-6 |
| PAB-009 | stage-7 |

流程和 PAB-002 完全一样（同一个确保完成 + 重试循环），差别只在最后检查
单个 stage 存在 + status=OK，不查 7 个。**叶子完整性检查已去掉**（用户要求
003~009 与 002 同构）；模板的叶子清单仍存档在 `STAGE_LEAVES` 供对照。

**实测结果**

`2026-12-09` 复核重写后，尾端 PAB-009 在台架实跑（首端 PAB-003 见下一节；
中间的 suite 与它们同模板、只差 stage 变量，dryrun 全部 PASS）：

```
PAB-009-1  Check the PAB status and GET the stage-7 result .... PASS
1 test, 1 passed, 0 failed
```

PAB-009 21 步、几秒跑完（PAB 已完成，重试循环第一步即 BREAK）。

**本次复核发现的偏差**：没有。


### PAB-002 — PAB | GNMI Result (Container & Stage 1~7)

**目的与内容**

先确保 PAB 已经跑完一轮，再一次 gNMI GET 把整个 `pab-result` 容器读出来，
确认里面装的是 PAB 跑完之后的**完整结果**（stage-1 到 stage-7 七个阶段
各自都报告 OK），供上层 API 一次拿到整个 payload 自己解析，不用分七次读。
参考 User Guide 9.16.1。

**测试步骤**（脚本里的一条用例）

1. **PAB-002-1 先确保 PAB 跑完一轮，再读整个容器**
   - `sc_cli get_pab_status`，断言 `Completed: Yes`、`eCM online: Yes`、
     `Running Mode: FREERUN` 三个字段
   - 没完成就按 PAB-001 的流程恢复 FreeRun（`pab_control stop` →
     `pab_control free_run` → 等管理路径恢复 → 等终态字段），**最多 3 次**，
     3 次仍不完成即 fail
   - `gnmic ... get --path pab-result` 读整个容器
   - 容器里有 `stage-1` … `stage-7` 七个
   - 每个 stage 的 `status` 都是 `OK`

**脚本怎么写的**

- 文件：`IT/PAB/PAB-002/#PAB-002.robot`（由 `IT/_generator/sheet_pab.py` 生成）
- 通道：`IT COMMON - Run Linux Command And Return`（sc_cli，ROOT 会话）+
  `IT COMMON - Gnmi Get And Return`（gnmic 在 DUT 上跑，打回环口
  `127.0.0.1:9339`）
- 重试循环是 `FOR ${attempt} IN RANGE 3` + 完成即 `BREAK`，循环体就是
  PAB-001 的 stop / free_run / 等管理路径 / 等终态四步
- 容器断言：`IT COMMON - Gnmi Leaf Should Exist ${container} ${stage}`
  （stage 名在不在）+ `Get Dict Field ... status` → `Should Be Equal OK`
- **叶子完整性检查不在此项做**（PAB-002~009 统一只查 stage 存在和
  status=OK；模板的 58 个叶子清单仍存档在 `STAGE_LEAVES` 供对照）
- **前置条件**：容器里装的是上一次 PAB 跑出来的结果；脚本自己不跑 PAB，
  只在未完成时按 PAB-001 的流程把它调回 FreeRun 重跑

**实测结果**

`2026-12-09` 复核重写后在台架实跑：

```
PAB-002-1  Check the PAB status and GET the whole result container .... PASS
1 test, 1 passed, 0 failed
```

PAB 已完成状态下 45 步、约 20 秒跑完（重试循环第一步即 BREAK）。

**本次复核发现的偏差**：没有。


### PAB-003 — PAB | GNMI Result (Container & Stage 1~7)

**目的与内容**

和 PAB-002 同一件事，只检查**单个 stage**（这里是 stage-1）：
先确保 PAB 跑完一轮，再读整个 `pab-result` 容器，确认 stage-1 存在且
它自己报告成功（status=OK）。参考 User Guide 9.16.1。

**测试步骤**（脚本里的一条用例）

1. **PAB-003-1 先确保 PAB 跑完一轮，再检查 stage-1**
   - `sc_cli get_pab_status`，断言 `Completed: Yes`、`eCM online: Yes`、
     `Running Mode: FREERUN`
   - 没完成就按 PAB-001 的流程恢复 FreeRun，最多 3 次，超过即 fail
   - `gnmic ... get --path pab-result` 读整个容器
   - 容器里有 `stage-1`
   - stage-1 的 `status` 是 `OK`

**脚本怎么写的**

- 文件：`IT/PAB/PAB-003/#PAB-003.robot`
  （由 `IT/_generator/sheet_pab.py` 的 `_stage_suite()` 生成，
  PAB-003…PAB-009 都是同一个模板套出来的，只是 stage 变量不同）
- 通道和 PAB-002 一样：`IT COMMON - Run Linux Command And Return`（sc_cli，
  ROOT 会话）+ `IT COMMON - Gnmi Get And Return`（gnmic 在 DUT 上跑，
  打回环口 `127.0.0.1:9339`）
- 流程与 PAB-002 完全相同（同一个确保完成 + 重试循环），差别只在最后
  检查 `stage-1` 一个叶子 + 它的 status，不查 7 个
- **叶子完整性检查已去掉**（原来 stage-1 的 12 个叶子「一个不少」的检查
  按用户要求移除，003~009 与 002 同构；模板叶子清单仍存档在
  `STAGE_LEAVES` 供对照）

**实测结果**

`2026-12-09` 复核重写后在台架实跑：

```
PAB-003-1  Check the PAB status and GET the stage-1 result .... PASS
1 test, 1 passed, 0 failed
```

21 步、几秒跑完（PAB 已完成，重试循环第一步即 BREAK）。

实机答案（stage-1，记录备查）：

```json
"pab-result/stage-1": {
  "message": "Stage 1 completed successfully",
  "np-ds-att-after-lna": 14, "np-ds-att-before-lna": 20, "np-ds-att-between-lna": 13,
  "np-ds-inverse-eq": 0, "np-ds-vceq": 1.16, "rx-adc-lna-gain-db": 2.74,
  "status": "OK",
  "us-fdx-in-att": 31.5, "us-fdx-out-att": 31.5,
  "us-legacy-att-after-lna": 31.5, "us-legacy-att-before-lna": 8
}
```

**本次复核发现的偏差**：没有。


## ALIGNMENT

### ALN-001 — ALIGNMENT | Sercomm CLI Calibration

**目的与内容**

用 Sercomm CLI 跑 **NAFE（North AFE）开环校准**，三个目标各跑一遍：
`NAFE_BO1`（第一块 NAFE）、`NAFE_BO2`（第二块）、`ALLNAFE`（两块一起），
每一条都要**不带错误地完成**。

NAFE 校准量的是北侧 AFE 的回退（backoff），属于**开环**校准：
不需要信号源、不需要人工动台子，DUT 自己测自己。
所以这一条**不是** BENCH 项（模板没标，User Guide 也没要求物理动作）。

参考 User Guide 3.5（命令表）和 7.2.2（校准流程的第 4 步）。

**测试步骤**（脚本里的三条用例，每条一个目标）

1. **ALN-001-1 校准第一块 NAFE**
   - `sc_cli calib_nafe NAFE_BO1`
   - 检查输出以 `calib_nafe success` 结尾，且输出里没有 `failed`
2. **ALN-001-2 校准第二块 NAFE**
   - `sc_cli calib_nafe NAFE_BO2`
   - 同上的检查
3. **ALN-001-3 两块一起校准**
   - `sc_cli calib_nafe ALLNAFE`
   - 同上的检查

**脚本怎么写的**

- 文件：`IT/ALIGNMENT/ALN-001/#ALN-001.robot`（生成，`IT/_generator/sheet_alignment.py`）
- 命令走 **ROOT 会话**（linux shell）里的 `sc_cli`，和模板里的
  `debug sc_cli calib_nafe ...` 是同一个可执行文件（clish 的 `debug` 视图
  最终也是调 `/usr/bin/sc_cli`）
- 超时 120 s（实测一条不到 1 s，模板参考日志里三次加起来约 19 s）

**User Guide 对照**

- 3.5 的命令表：`debug sc_cli calib_nafe ALLNAFE` → "Start NAFE alignment" ✓
- 7.2.2 第 4 步的完整写法是
  ```
  debug sc_rfboard_cli set_ignore_np_ds_calib_adj 1
  debug sc_cli calib_nafe ALLNAFE
  debug sc_rfboard_cli set_ignore_np_ds_calib_adj 0
  ```
  ——**模板这一条只要中间那步**，所以脚本不碰 `ignore_np_ds_calib_adj`
- 7.2.2 第 6 步：「Reboot is required to apply the NAFE calibration result.」
  → 校准结果要**下次重启**才生效，模板这一条不管重启
- 7.2.2 第 7 步：NAFE 校准之后要**再跑一次完整校准**
  → 见下面「跑完这台 DUT 变成什么样」

**实机答案（`172.21.48.230`，2026-11-19）**

`sc_cli calib_nafe` 的用法（实机打的）：

```
Usage: calib_nafe [NAFE_BO1|NAFE_BO2|ALLNAFE]
```

成功时的输出（NAFE_BO1，节选）：

```
resultMsg:{
transport_header { sequence_number: 6718  milliseconds_since_epoch: 6689734
  source_id: "NafeBackoff1 Op564121867"  correlation_tag: 2 }
result { success: true }
open_loop_calibration_event {
  stage: NafeBackoffStage1
  status: Completed
  event_description: "End of successful nafe_backoff_1 calibration stage 201"
  results { soc_temperature_celsius: 43.875
            nafe_backoff_open_loop_calibration_results_stage1 { } }
}
}
calib_nafe success
```

`ALLNAFE` 的输出里有**两段** resultMsg（NafeBackoff1 + NafeBackoff2），
最后同样是 `calib_nafe success`。

**本次复核发现的偏差（断言改了）**

- 原来断言是 `Should Contain    ${out}    success`——**太松，是假通过**：
  失败时 protobuf 打印里是 `success: false`，里面照样有 "success" 这个词，
  断言照样过。失败时 sc_cli 自己打的是
  `calib NAFE_BO1 failed (<rc>)` / `calib NAFE_BO2 failed (<rc>)`。
  现在改成两条：**必须出现 `calib_nafe success`**，
  **并且输出里不能有 `failed`**（依据：`sc_cli_api.c` 的 `sc_cli_api_calib_nafe`）
- 超时从 300 s 收到 120 s

**跑完这台 DUT 变成什么样（副作用）**

- `/tmp/calib/calib_nafeBackoff1_results.txt`、`calib_nafeBackoff2_results.txt`
  被写入（校准结果，JSON）
- `/tmp/nafe_calibrate_flag` 被 touch（NAFE_BO2 和 ALLNAFE 会）
  → 这个标记由**下一次完整校准的 POST_DS4** 阶段消费：
  它会把 US_LEGACY_ATT 的状态从板子上恢复回来，然后删掉标记
  （`ScCalibrationThread.cpp` 的 `ExecutePostDs4`）。
  也就是 User Guide 7.2.2 第 7 步说的「NAFE 校准之后要再跑一次完整校准」
- 校准结果要**下次重启**才生效（User Guide 7.2.2 第 6 步）
- 注意：`calib_req_config_flag` 现在是 `true`（ASC 的门闸），这一条不管它

**实测结果**

```
ALN-001-1  Calibrate the NAFE block 1 ....... PASS
ALN-001-2  Calibrate the NAFE block 2 ....... PASS
ALN-001-3  Calibrate both NAFE blocks ...... PASS
3 tests, 3 passed, 0 failed
```


### ALN-002 — ALIGNMENT | FDX & Non-FDX Alignment（Non-FDX: Down / Down / Down）

**目的与内容**

把 DUT 配成 **Non-FDX（下行/下行/下行）** 的形态，然后走一遍完整的
**Non-FDX 对齐流程**：ds-profile → legacy RLSP → spectrum allocation →
configuration-state → **重启** → PAB FreeRun（预对齐）→ 校准前的开关 →
`start-ds1` → `start-ds2` → `start-ds3` → `start-us` → 收尾。

参考 User Guide 5.1（不同 lineup 的配置）、7.1（校准前的设置）、
7.2.1（Non-FDX 的四个 stage）。

**测试步骤**（脚本里的 12 条用例）

1. **ALN-002-1 / -2 配 ds-profile（north / south）**
   `configure ds-profile <port>` → `name profile-3`、`start-freq 120000000`、
   `start-power 31.8`、`end-freq 1002000000`、`end-power 45.0`、
   `step-down 0 start-freq 1002000000`、`step-down 0 size-db 0.0` →
   `show configuration` → `commit` → `show configuration` → `exit`
2. **ALN-002-3 legacy RLSP**：`set_legacy_rlsp north|south 8`，再读回来
3. **ALN-002-4 spectrum allocation**：`configure spectrum` → ds 108~1218 MHz、
   us-legacy 5~85 MHz、us-extended 108~684 MHz、subband 0/1/2 ds → commit
4. **ALN-002-5 configuration-state**：`configuration-state MID_SPLIT`，
   再用 gNMI 读 `configuration-status` 和 `configuration-status/spectrum-state`
5. **ALN-002-6 重启 DUT**：clish 的 `reset`，然后等它回来
6. **ALN-002-7 重启后再读一次 spectrum-state**（模板的期望 5 写的是
   "after reboot"）
7. **ALN-002-8 PAB FreeRun**：`set_pab_config 2 2.74 36.00 60 60 -21.78 6.00` →
   `get_pab_config` → `pab_control stop` → `pab_control free_run` →
   等到 `Running Mode=FREERUN / Completed=Yes / Current Stage=IDLE` →
   `sc_amphal_cli get_ecm_status` = Operational
8. **ALN-002-9 校准前的开关**：`set_ignore_np_ds_calib_adj 0`、
   `set_auto_adj_legacy_vatt 1`、`set_station_mode with_cable_sim`
9. **ALN-002-10 对齐**：`configure alignment` → `start-ds1` → `start-ds2` →
   `start-ds3` → `start-us` → `show alignment-status` → `show alignment-action`
10. **ALN-002-11 JXP 倾角和 US DAC**：读 `get_legacy_up_jxp_tilt` →
    在 HAL 里跑 `/leap/np_dac_power_mode_set 0 0`（关掉 US DAC）→
    `set_attenuation 5 31.5`
11. **ALN-002-12 校准门闸**：`set_calib_req_config_flag false`

**脚本怎么写的**

- 文件：`IT/ALIGNMENT/ALN-002/#ALN-002.robot`（生成，
  `IT/_generator/sheet_alignment.py`），12 条用例
- 这一条是 **BENCH 项**：它把 DUT 改成一个完整的 Non-FDX 配置并且重启它
- 对齐的四个 stage 各给 **300 s**：实测 `start-ds1` 要 **19.7 s**
  （模板参考日志里也是 EQ IN 0.00 dB，说明台子的线缆模拟器已经在正确的衰减上，
  不需要人工动）
- 重启那一步：**`reset` 的回答可能被 SSH 断线吃掉**，所以命令用
  `Run Keyword And Ignore Error` 发出去不算失败，真正的判据是后面
  「等 DUT 回来」

**新增的公共设施（重启之后要用的）**

- `ViperSSH.Wait For Connection` / `ViperGnmi.Wait For Connection`：
  重启把会话打断，而 **paramiko 的 transport 察觉不到**（它还"活着"），
  下一条命令就在死掉的 channel 上跑，报的是 `exit status -1` 而不是连接错误。
  这两个 keyword 关掉重开，并且**带重试**：DUT 的 sshd 先接受 TCP 再能说 SSH，
  头几次会被对端重置
- `IT COMMON - Wait For Dut To Come Back`：三个会话（FDX / ROOT / gNMI）依次
  重建，然后**在 DUT 上跑一个 until 循环**，等 DUT 自己的 gNMI 服务器回答为止
  （AMP 的服务比 SSH 服务起来得晚）
- `IT COMMON - Run Hal Command And Return`：进 HAL、跑命令、Ctrl-D 回来
  （见下面的「HAL 那一段」）
- 实测：重启到能连上，**157 s**（有一次量到 10 分钟，所以超时给到 900 s）

**User Guide 对照**

- 7.2.1 的四个 step 就是 `start-ds1` / `start-ds2` / `start-ds3` / `start-us` ✓
- 7.1：校准前 `set_ignore_np_ds_calib_adj 0`、`set_auto_adj_legacy_vatt 1` ✓
- 7.1：station mode 有 Normal 和 **with_cable_sim** 两种，实验室用线缆模拟器
  时用后者 ✓（模板也写了 `set_station_mode with_cable_sim`）
- 7.2.1 Step 5：`get_legacy_up_jxp_tilt` ✓
- 7.2.1 Step 6：`hal>/leap/np_dac_power_mode_set 0 0` 和
  `set_attenuation 5 31.5` —— **两步都做了**（一开始以为前半步做不了，
  是我判断错了，详见下面「HAL 那一段」）✓

**本次复核发现的偏差（改了四处）**

1. **原来的脚本根本没有重启**：模板的流程里 `reset` 在配置之后、PAB 之前，
   期望 5 还写着 "after reboot"。原脚本在设完 configuration-state 之后就
   直接去读 gNMI 了——那读的是**重启前**的状态。现在加了重启用例，
   并且在重启后再读一次 spectrum-state
2. **`Should Contain ${status} ALIGNED` 是假通过**：`UNALIGNED` 里就含着
   `ALIGNED` 这个词！DUT 一开始五个 stage 全是 `UNALIGNED`，这条断言照样过。
   现在逐个 stage 断言 `DS1:ALIGNED` / `DS2:ALIGNED` / `DS3:ALIGNED` /
   `US:ALIGNED`
3. **对齐 stage 的超时 15 s 不够**：实测 `start-ds1` 要 19.7 s，第一个版本
   就是因为 15 s 超时而**看起来失败**——但 DUT 那边其实已经 `DS1:ALIGNED` 了。
   现在给 300 s
4. 生成器里的 `\n` 写进了 Robot 文件，把一条用例拆成了两行，多出四个
   假用例（`${status}` not found）。改成同一行

**HAL 那一段（User Guide 7.2.1 Step 6 的前半步）**

一开始我写的是「这一步做不了」——**那个结论是错的**，原因不在 DUT，
在我用的探针工具。

- User Guide 上的写法是 `debug hal` → 出现 `hal>` 提示符 → 敲
  `/leap/np_dac_power_mode_set 0 0` → **Ctrl-D 退出**
- 实机：`debug hal` 之后 DUT 打印
  `Trying to connect... / Connected. / Press Ctrl-D to exit`，
  **然后就没有提示符了**。要**再敲一次回车**，`hal>` 才出来
  （这个回车就是提示符的钥匙，**不是**命令的一部分）
- 敲完命令它回 `Successfully set NP-DAC power mode`，Ctrl-D 之后回到
  `FDX-AMP>$`
- 我之前用 **tether** 去探，tether 的提示符正则只有 `[$#] $`，认不出
  `hal>`，而且超时时它会往通道里塞一个 `^C` —— 所以看起来像「挂住了」。
  **Robot 这边的 SSH 库本来就有 HAL 这一层**
  （`ViperSSH.LEVELS["HAL"]`，提示符 `hal> `，进去 `debug hal\n`，
  出来 `\x04`），而且 `_send_raw()` 里已经写了「等不到提示符就补一个换行」
  的逻辑（注释里就写着 `"debug hal"` 是这样的 shell）
- 所以新增了一个公共关键字
  `IT COMMON - Run Hal Command And Return`：进 HAL → 跑命令 →
  用 Ctrl-D 回来 → 顺手把回车这个动作也做了

实机输出（`ALN-002-11` 的日志）：

```
/leap/np_dac_power_mode_set 0 0hal> /leap/np_dac_power_mode_set 0 0

Successfully set NP-DAC power mode

hal>
```

**顺带查清楚的一件事**：HAL 在 DUT 上并不是 eAMP 的程序，它是 Broadcom
的 CLI，AMP 通过 `/tmp/brcmhal.sock` 跟它说话。AMP 自己有一条一模一样的
路径（`palAmpPrivateAPI.c` 的 `palSetFdxUsDac()` 用
`cliwrapper_client -s /tmp/brcmhal.sock -c '...' -t 2000`），
但那个函数**在整个源码里没有被调用过**——所以 AMP 自己平时不会动这个 DAC。
脚本走的是 User Guide 的交互那条路。

**一次 DUT 自己重启了（不是脚本干的）**

09:29:47 跑完 HAL 之后 20 s 左右，DUT 从网络上消失了（ping 不通、ARP 表里
没有、22/9339/9338 都不通），09:30:47 回来。`/log/oops/oops.log` 说
`There was no panic in earlier run`，所以**不是 kernel panic**，
是一次干净的复位。

起因大概是我自己用 tether 探的时候留下的烂摊子：tether 的 `debug hal`
会话超时以后被塞了 `^C`，那个 HAL 客户端还挂在 socket 上，
后来又被我硬生生 kill 掉。第二次再跑同一个 HAL 用例（09:34:56）就**没有**
重启了，第三次（整条 ALN-002）也没有。
**结论：Robot 里的 HAL 流程本身是稳的，但用 tether 去手工驱动 `hal>`
会话会把这个 DUT 搞挂，别再这么探了。**

**实机答案（`172.21.48.230`，2026-11-19）**

对齐跑完之后：

```
DS1:ALIGNED
DS2:ALIGNED
DS3:ALIGNED
US:ALIGNED
NET:UNALIGNED          <- NET 对齐是别的条目
```

和模板参考日志的 `show alignment-status: DS1/DS2/DS3/US ALIGNED, NET UNALIGNED`
**一模一样**。

`start-ds1` 的实机输出：

```
Started DS1 alignment, please wait.
Operator action:
Please change the Analog Plugin (EQ IN) on the RF Board to increase slope by "0.00" dB
Completed DS1 alignment
```

**实测结果**

```
ALN-002-1  Configure the north port ds-profile ..... PASS
ALN-002-2  Configure the south port ds-profile ..... PASS
ALN-002-3  Set the legacy RLSP of both ports ........ PASS
ALN-002-4  Configure the spectrum allocation ....... PASS
ALN-002-5  Set the configuration state to MID_SPLIT  PASS
ALN-002-6  Reboot the DUT and wait for it to come .. PASS
ALN-002-7  Check the spectrum state after the reboot  PASS
ALN-002-8  Run the PAB FreeRun round ............... PASS
ALN-002-9  Allow the calibration to adjust the ..... PASS
ALN-002-10 Run the alignment stages ds1, ds2, ds3, us  PASS
ALN-002-11 Adjust the JXP tilt and the US DAC ....... PASS
ALN-002-12 Clear the calibration required flag ..... PASS
12 tests, 12 passed, 0 failed
```

**换 DUT：2026-11-20 从 .230 换到 .226**

.230 被别人占用了，开发改用 .226。台子上的环境变量也一起改了
（`~/.bashrc`：`TETHER_DEVICE_HOST` 和 `VIPER_DEVICE_IP` 都指向 .226）。
两台不是同一台机器：

| | .230（之前） | .226（现在） |
| --- | --- | --- |
| 序列号 | SCMLSA2619005A | SCMLSC25240006 |
| HW | 06.05 | **04.0** |
| SW | 00.04.006（正式版） | **00.04.006ER3**（ER 版） |
| MAC | a4:01:de:93:02:95 | 78:b3:9f:5c:a0:ef |

IT 模板是照着**正式版 00.04.006 + HW 06.05** 写的，所以在 .226 上的结果是
「参考」，不能当成正式版的结果。两台的路由一样（都没有到 CM 的
192.168.100.0/24），CM 同样不通。

**在 .226 上又抓到的两个坑**

1. **spectrum 的 `commit` 15 s 不够**：改了频段之后 commit 要真的把新的
   allocation 下到硬件上，clish 要等它做完才回提示符。实测 **21 s**。
   之前 15 s 超时 → 提示符没回来 → 下一条 `configuration-state MID_SPLIT`
   被塞进了**还在 spectrum 视图里**的会话 → 「Syntax error: Unknown
   command」→ 两条用例一起挂。现在 commit 给 **120 s**
   （不改频段时 commit 只要 8 s，所以 120 s 是给「真在改」的情况用的）
2. **eCM 上线要等**：eCM 不是一步到位的，它要走一串状态
   `RangeStart → StartDsAcquisition → StartUsAcquisition → RangeStart →
   Operational`。实测（.230，09:37:22 重启 → 09:42:43 Operational）：
   **重启之后 5m21s**，其中 PAB 结束（09:41:00）之后 4m43s；
   .226 上（10:02:18 重启 → 10:05:47 Operational）**3m29s**。
   原来等 180 s 不够（.226 上那条挂了），现在等 **600 s**。
   注意：**这跟 PAB-016 里那个「13 分钟」是两件事**——
   13 分钟是 .230 上 eCM 自己掉回 `RangeStart` 又自己回来的那次
   （见 PAB-016 那一节），那种情况等再久也不保证，按 PAB-016 的决定
   **如实失败**，不粉饰
3. **重启那条用例原来是假通过**（.226 第一轮跑出来才发现）：
   ALN-002-6 只做「发 `reset`（不看回答）+ 等 DUT 回来」，
   而当时 `reset` 被塞进了**还没退出的 spectrum 视图** →
   「Syntax error: Unknown command」→ **DUT 根本没重启**
   （`uptime` 当时还是「up 8 days」），但用例照样报 PASS。
   现在重启前后各读一次 `/proc/uptime`（开机以来的秒数），
   断言**之后必须比之前小**，否则算失败

**实测结果（两台机器）**

```
.230  12 tests, 12 passed, 0 failed      （带 HAL 那一步）
.226  12 tests, 12 passed, 0 failed      （带 HAL 那一步，commit 和 eCM 的超时修好之后）
.226  12 tests, 12 passed, 0 failed      （再加上「重启真的发生了」这条断言）
```

重启那条断言的实测值（.226，10:22）：

```
重启前 /proc/uptime = 1154.94 s
reset -> gNMI reset-control -> 重启
回来后 /proc/uptime = 105.35 s      （uptime 命令也说 "up 1 min"）
```

**跑完这台 DUT 变成什么样**


- DUT 现在是 **Non-FDX（Down/Down/Down）** 的配置：
  ds-profile profile-3 120~1002 MHz、spectrum 108~1218 MHz、
  us-extended 108~684 MHz、configuration-state = MID_SPLIT
- 四个 stage 都 ALIGNED，NET 还是 UNALIGNED
- `calib_req_config_flag` 被清成 `false`（ASC 的门闸开了）
- `station mode` = with_cable_sim
- US FDX out attenuation = 31.5 dB
- **US DAC 被关掉了**（`np_dac_power_mode_set 0 0`），这是 User Guide
  7.2.1 Step 6 要的：FDX 的 US 通路会干扰校准
- PAB 的配置被这一条改成了 mode 2 / target 36.00 / RPD -21.78
  （出厂值是 mode 3 / -27.78）


### ALN-003 ~ ALN-006 — 四个 lineup 的对齐流程（一次写完，没有全跑）

这一轮是按用户的决定做的：**03~06 的内容跟 02 差不多，代码写对就行，
不用都跑**（跑一轮要十几分钟：两次重启 + PAB + 四个 stage）。

**先查了 03~06 跟 02 到底差在哪**（模板的 row 5~9 + User Guide 5.2~5.5）：

| | ALN-002 | ALN-003 | ALN-004 | ALN-005 | ALN-006 |
| --- | --- | --- | --- | --- | --- |
| lineup | Non-FDX DDD | Non-FDX Legacy Mid-Split | Full FDX | Partial FDX 无 dummy DS | Partial FDX 有 dummy DS |
| ds-profile | profile-3 120~1002 MHz 31.8/45.0 | 同 ALN-002 | **profile-4 108~1218 MHz 32.0/53.0** | **profile-3 384~1098 MHz 36.0/46.4** | **profile-3 108~1098 MHz 31.8/46.4** |
| us-profile rlsp | 无 | 无 | **有（8.0）** | **有** | **有** |
| spectrum | us-ext 108~684, subband ds | **us-ext 0/0 + 删掉 3 个 subband + 预设 `Legacy_MidSplit_DS_1.2GHz`** | us-ext 108~684, **subband bidi** | us-ext 108~396, **subband us + freq-exclusion 383~396 MHz** | us-ext 108~396, **subband bidi + 同一个 freq-exclusion** |
| configuration-state | MID_SPLIT | MID_SPLIT | **FDX_FINE** | FDX_FINE | FDX_FINE |
| np_soc_target_tcp | 无 | 无 | **29** | **29** | **29** |
| 重启 | 1 次 | 1 次 | **2 次** | **2 次** | **2 次** |
| PAB 参数 | 2 / 36.00 / -21.78 | 同左 | **3 / 29 / -27.78** | 2 / 36.00 / -21.78 | 同左 |
| eCM 检查 | AMP 的 `sc_amphal_cli` | 同左 | **SNMP 问 CM（要 12）+ CM 控制台（人工）** | AMP 的 | AMP 的 |
| 校准 | `configure alignment` 的 start-ds1..us | 同左 | **AUTO 校准 + NAFE + 第二次手动** | **全手动 + NAFE + 第二次手动** | 同 ALN-005 |
| interference ratio | 无 | 无 | 0.0078125 | **3** | **3** |

**结论：03 跟 02 几乎一样；04/05/06 是另一条流程**（FDX 校准：`configure
calibration` → `start-calibration`，不是 `configure alignment`）。

**这一轮在代码里改掉 / 新写的东西**

1. **ALN-003 少了重启**——模板的 row 里 configuration-state 后面有
   `# Reboot`，原脚本没有。补上（`ALN-003-6`），后面也补了「重启后再读
   一次 spectrum-state」
2. **ALN-003 的 spectrum 少了 `us-extended-start-freq 0` /
   `us-extended-end-freq 0`**——模板和 User Guide 5.2 都有，补上
3. **ALN-004 少了两次重启**——模板 step 4（配完 spectrum + FDX_FINE +
   target TCP 之后）和 step 10（NAFE 输出 + target TCP 36 之后）各一次，
   原脚本都没有。补上
4. **ALN-004 少了 CM 的 SNMP 检查**——模板 step 7 要
   `snmpget -v2c -c public <CM> 1.3.6.1.2.1.10.127.1.2.2.1.1.2` 回答
   `INTEGER: 12`。**实机验证过**：DUT 上有 `/usr/bin/snmpget`，CM 的地址是
   `172.31.255.45`（DUT 的 priv0 网段），实测回 `INTEGER: 12` ✓
   （CM 控制台的 `show status` 是人工步骤，写在用例说明里了）
5. **ALN-005 / ALN-006 之前根本没有脚本**（表里写的是「跳过」），
   这一轮按模板写出来了，各 17 条用例
6. **AUTO 校准的断言太松**：原来只查 `STAGE_DS1` 出现在输出里。
   现在查四个 stage 的 `Progress:` 行、`Result: SUCCESS`，以及
   `show calibration-status` 里逐个 stage 的 `Status: ALIGNED`
   （**`STAGE_DS1, Status: ALIGNED` 这种写法才不会被 `NOT_ALIGNED` 骗到**）
7. **手动校准补了每个 stage 的 `Result: SUCCESS`**——模板的参考记录里
   第二次 pass 第一次跑是四个 stage 全 FAILED，原来的断言根本看不出来
8. **手动校准的端口状态用了模板的过滤**：`sc_cli get_north_port_status 0`
   的输出有 **32 kB**（1024 个预均衡系数），脚本里加了 `| grep tcp`，
   只留 `rx_adc_input_power_dbmv_tcp` 那一行
9. **抽了 5 个公共 helper**：`_us_profile_rlsp_case`、
   `_np_soc_target_tcp_case`、`_nafe_case`、`_manual_calibration_case`、
   `_cm_operational_case`，另外 `_spectrum_case` 加了可选的
   freq-exclusion
10. **新变量 `${CM_SNMP_ADDRESS}`**（CM 的地址，默认 172.31.255.45），
    在 `variables/dut_variables.robot` 和 `variables/sample/` 里都有

**实机验证过的命令**（不是照着模板抄的，是在 .226 上跑过的）

| 命令 | 实机回答 |
| --- | --- |
| `subband remove 0` | successfully deleted index 0 in local configuration |
| `subband 0 us` / `bidi` / `ds` | "subband-mode" is set from ds to us / bidi / ds |
| `add freq-exclusion 383000000 396000000 PASS_OTHER EXCLUDED` | successfully added frequency exclusion in local configuration |
| `us-extended-start-freq 0` | "us-extended-begin-hz" is set from 108000000 Hz to 0 Hz |
| `debug sc_cli set_spectrum_allocation Legacy_MidSplit_DS_1.2GHz` | 之后 `sc_cli get_spectrum_allocation` = Legacy_MidSplit_DS_1.2GHz，us-ext 0/0，subband 0 个 |
| `configure us-profile north` → `rlsp 8.0` | rlsp is set from 8.10 to 8.00 dBmV in local configuration |
| `configuration-state FDX_FINE` | Spectrum state set to: FDX_FINE |
| `sc_cli set_np_soc_target_tcp 29` | palSetNorthAfeInputTargetTcp success (value=29.000000 dBmV) |
| `sc_cli get_interference_ratio_based` | success (value=3.000000 db) |
| `sc_cli get_north_port_status 0 \| grep tcp` | rx_adc_input_power_dbmv_tcp = 33.116487 |
| `snmpget -v2c -c public 172.31.255.45 1.3.6.1.2.1.10.127.1.2.2.1.1.2` | SNMPv2-SMI::transmission.127.1.2.2.1.1.2 = INTEGER: 12 |
| `show calibration-status` | [0] Stage: STAGE_DS1, Status: ALIGNED（四行） |

**没有跑的**：`start-calibration`（AUTO 和 manual）本身。它的命令行语法
是从 clish 的定义文件确认的（`calibration.xml`：
`start-calibration [mode] [start_stage]`，mode = auto/semi-auto/manual，
stage = ds1/ds2/ds3/us1），输出格式也是从 `calibration.sh` 确认的
（每个 stage 一行 `Progress: STAGE_xxx`，最后 `Result: SUCCESS`）。
真跑一轮要几十分钟，而且台子上没有信号源，跑也是 FAIL。

**模板本身有个坑**：ALN-005 / ALN-006 的 row 在第二次 pass 的中间就断了
（`debug sc_cli get_north_port_status 0 \` 之后就没了），后面的
「清校准标志」在另一格里。第二次 pass 是照着第一次 pass 和 ALN-004 的
第二次 pass 重建的，用例说明里写了这一点。

**校验**：`robotcode analyze code` 151 files / 0 errors / 17 warnings / 27 hints
（跟之前一样的基线）；`robot --dryrun` 四个 suite 62 tests / 62 passed。


### ALN-003 — ALIGNMENT | FDX & Non-FDX Alignment（Non-FDX: Legacy Mid-Split）

**目的与内容**

跟 ALN-002 是同一条流程（ds-profile → RLSP → spectrum → configuration-state →
重启 → PAB FreeRun → 校准前的开关 → 四个 stage → JXP/US DAC → 清标志），
**只有 spectrum 那一步不一样**：Legacy Mid-Split 是 User Guide 5.2 里的
「Genesis mode」可选配置——上行扩展频段是 0/0，而且**没有 subband**。
User Guide 明说这一版有「subband 数量下限」的限制，所以要用预设来配：
`debug sc_cli set_spectrum_allocation Legacy_MidSplit_DS_1.2GHz`。

**测试步骤（12 条用例）**

1-2. north / south 的 ds-profile（profile-3，120~1002 MHz，31.8/45.0）
3. legacy RLSP = 8 dBmV（这一档是 Non-FDX，**没有 us-profile**）
4. **spectrum**：ds 108~1218 MHz、us-legacy 5~85 MHz、**us-extended 0/0** →
   **删掉 3 个 subband** → **删掉频段排除** → 上预设 → commit → 用
   `sc_cli get_spectrum_allocation` 读回来
5. configuration-state MID_SPLIT（gNMI 读两遍）
6. **重启**（模板里有的，原来脚本没有）
7. 重启后再读一次 spectrum-state
8. PAB FreeRun（2 / 36.00 / -21.78）+ eCM
9. 校准前的开关（ignore_np_ds_calib_adj 0、auto_adj_legacy_vatt 1、with_cable_sim）
10. 四个 stage（ds1/ds2/ds3/us）
11. JXP 倾角 + **HAL 里关 US DAC** + set_attenuation 5 31.5
12. 清校准标志

**脚本怎么写的**

`IT/ALIGNMENT/ALN-003/#ALN-003.robot`（生成，12 条用例，BENCH 项）。
除了 spectrum 那条，其余全是 ALN-002 已经跑通的代码。

**这一轮在实机上挖出来的东西（都是 .226 上量的）**

1. **模板的 ALN-003 少了「重启」**——模板 row 里 configuration-state 后面有
   `# Reboot`，原来脚本没有。补上了（ALN-003-6），后面也补了「重启后再读
   一次 spectrum-state」
2. **模板的 ALN-003 少了 `us-extended-start-freq 0` /
   `us-extended-end-freq 0`**——User Guide 5.2 有，脚本没有，补上
3. **频段排除会挡住 commit**（这条是最花时间的）：
   - `subband remove 0/1/2` 之后本地配置里没有 subband 了
   - 如果本地配置里**还有频段排除**，`commit` 回答
     **「failed to apply local configuration」**——AMP 不接受
     「没有 subband 但有排除」的 allocation
   - 把排除删掉之后，同样的配置 commit 回答 **「applied local configuration」** ✓
   - 上预设本身也会把 allocation 直接改掉（`sc_cli get_spectrum_allocation`
     立刻变成 Legacy_MidSplit_DS_1.2GHz，0 个 subband、0 个排除），
     但**存下来的配置**要靠 commit 才写进去——commit 失败的话，重启之后
     DUT 用的还是老的频段配置
   - 模板的期望 4 写的是「commit OK」，台子的记录也是「commit: applied」，
     所以脚本现在**先把频段排除删掉再 commit**
   - 删排除有个坑：**索引不会重排**。删掉 index 0 之后，剩下的那条还叫
     index 1，所以要按原索引 0..N-1 依次删（删 index 0 两次是删不干净的）
   - 新增公共关键字 `IT COMMON - Get Count After Label`：读 clish
     `show configuration` 里「Total frequency exclusions         N」那个 N
4. **断言收紧**：原来只查 `dsBeginHz` / `dsEndHz`，现在查
   `description: Legacy_MidSplit_DS_1.2GHz` + `usExtendedBeginHz: 0`
   （确认上的就是 Legacy Mid-Split，而不只是频段范围对）
5. **补上了 HAL 那一步**（关 US DAC），跟 ALN-002 一样

**实测结果**

```
ALN-003-4  Apply the Legacy Mid-Split spectrum allocation ..... PASS
```

（只跑了这一条：它是这一档里唯一有新命令的用例。日志：
`successfully deleted index 0/1/2` → `Total frequency exclusions 0` →
`applied local configuration` → `description: Legacy_MidSplit_DS_1.2GHz`）

其余 11 条用的都是 ALN-002 已经跑通的代码（ALN-002 整轮 12/12 通过）。

**跑完这台 DUT 变成什么样**

Legacy Mid-Split：ds 108~1218 MHz、us-legacy 5~85 MHz、**us-extended 0/0、
没有 subband、没有频段排除**，configuration-state = MID_SPLIT。

**一个不影响下一条、但要知道的点**

ALN-003 跑完（commit 成功）之后，clish 的 spectrum 视图里**还看得到 3 个
subband**（存下来的配置保留了它们的 mode，只是没有 exclusion、us-extended
是 0/0），实测下一条（ALN-002 的 spectrum 用例）照样能改 subband 的 mode、
commit 也回答「applied local configuration」✓。所以**条目之间不会互相搞坏**。

**没跑整轮的原因**：用户决定 03~06 不用都跑（每轮十几分钟：重启 + PAB +
四个 stage）。ALN-003 只跑了有新命令的那一条。


### ALN-004 — ALIGNMENT | FDX & Non-FDX Alignment（Full FDX）

**目的与内容**

**跟 ALN-002/003 完全不是一条流程**：ALN-002/003 走的是 `configure alignment`
（start-ds1/ds2/ds3/us），ALN-004 走的是 **FDX 校准**
（`configure calibration` → `start-calibration`）。

Full FDX lineup：ds-profile 用 **profile-4**（108~1218 MHz，32.0/53.0）、
**us-profile 的 rlsp 8.0**、spectrum 的三个 subband 都是 **bidi**、
configuration-state 是 **FDX_FINE**、初始 NP target TCP **29 dBmV**、
**重启两次**（配完之后一次、NAFE 之后一次）、**AUTO 校准** + NAFE +
第二次**手动** pass。User Guide 5.3 / 7.2.2。

**测试步骤（16 条用例，对应模板的 14 步）**

| # | 用例 | 模板步骤 |
| --- | --- | --- |
| 1-2 | north / south 的 ds-profile（profile-4，108~1218 MHz，32.0/53.0） | 1 |
| 3 | us-profile 的 rlsp 8.0（north/south）+ legacy rlsp | 2 |
| 4 | spectrum：us-extended 108~684，subband 0/1/2 **bidi** | 3 |
| 5 | configuration-state FDX_FINE（gNMI 读两遍） | 4 |
| 6 | np_soc_target_tcp 29 | 4 |
| 7 | **重启** + 等它回来（带「真的重启了」的断言） | 4 |
| 8 | 重启后再读一次 spectrum-state | 4 |
| 9 | PAB（**mode 3 / 29 / -27.78**）+ FreeRun + eCM | 5、6 |
| 10 | **CM 的 SNMP 检查**（要 INTEGER: 12） | 7 |
| 11 | **AUTO 校准**（四个 stage + Result: SUCCESS + 逐个 ALIGNED） | 8 |
| 12 | NAFE（ignore_np_ds_calib_adj 1 → calib_nafe ALLNAFE → 0） | 9 |
| 13 | interference_ratio_based 0.0078125 + np_soc_target_tcp 36 | 10 |
| 14 | **重启**（NAFE 的结果要重启才生效） | 10 |
| 15 | 第二次 pass：manual ds1/ds2 → AFE TCP - 0.2 → manual ds3/us1 | 11、12、13 |
| 16 | 清校准标志 | 14 |

**这一轮查出来的两个真 bug（都在 ALN-002/003 跑不出来，只有 ALN-004 才碰到）**

1. **PAB 的 LNA mode 名字写死了**。`_pab_case` 里断言
   `rx adc lna mode == "2 (FREE_RUNNING)"`，但 Full FDX 用的是 **mode 3 =
   FIXED_GAIN**（源码 `sc_cli_api.c`：`INVALID, FROZEN, FREE_RUNNING,
   FIXED_GAIN`；实机 `sc_cli get_pab_config` → `3 (FIXED_GAIN)`）。
   原来的断言会让 ALN-004 这一条**直接挂**。现在按 mode 取名字
2. **target TCP 是按字符串比的**。DUT 打印 `29.00 dBmV`，模板写的是
   `29` → 「29.00 dBmV != 29 dBmV」。改成按数字比
   （`IT COMMON - Cli Number Should Equal`），顺便把 lna gain 和
   RPD threshold 也查了

**这一轮补上的东西**

- **两次重启**（模板 step 4 和 step 10）→ 补上
- **CM 的 SNMP 检查**（模板 step 7）：DUT 上有 `/usr/bin/snmpget`，
  CM 的地址是 **172.31.255.45**（DUT 的 priv0 网段），实测回 `INTEGER: 12` ✓。
  CM 控制台的 `show status` 是**人工步骤**，
  写在用例说明里了
- **AUTO 校准的断言收紧**：四个 stage 的 `Progress:` 行 + `Result: SUCCESS`
  + `show calibration-status` 里逐个 `STAGE_DS1, Status: ALIGNED`
- **手动 pass 补了每个 stage 的 `Result: SUCCESS`**：台子的记录里
  「第二次 pass 第一次跑四个 stage 全 FAILED」，原来的断言看不出来
- **us-profile 的 rlsp 补了读回断言**（`rlsp 8.00 dBmV`）

**一个要拍板的矛盾（已定：按模板走 AUTO）**

User Guide 7.2.2 在 Step 1 和 Step 7 都挂着一条注：
「**04.005 版本上 FDX 校准有已知问题，不要用 AUTO，改走 Step 10 的
workaround（手动 ds1/ds2 → 读 AFE TCP → 设 target TCP → 手动 ds3/us1）**」。

而模板的 ALN-004 第 8 步就是 `start-calibration`（AUTO），台子的记录也是
AUTO 跑通了（`STAGE_DS1/DS2/DS3/US1 all ALIGNED`）；
模板的 ALN-005/006 则明写「**Do NOT use the AUTO mode**」。

**决定（2026-11-20，Ian Yin）：ALN-004 按模板走 AUTO，代码不改。**
ALN-005/006 保持全手动。用例说明里记着 UG 的那条注，所以以后看脚本的人
知道这是有意选的，不是漏看。

**第三个 bug：等一个状态的轮询会被一次慢回答打断**

`IT COMMON - Wait For Dut Command Contains` 这类轮询关键字原来用的是
`Run Linux Command And Return`——**一次回答超过 15 s，整轮等待就作废**，
哪怕这轮等待还有 600 s 的预算。实机就是这样挂的：`sc_amphal_cli
get_ecm_status` 在 eCM 正在 ranging 的时候会慢，有一次等了十几秒，
600 s 的等待就断在那里。

改成用新的 `IT COMMON - Run Linux Command And Return Marked Buffer`
（超时也把拿到的 buffer 交出去），**所有轮询关键字都换过去了**
（Command Contains / Cli Field / Cli Fields / Command Match /
File / Json File / 拒绝重试那几条）。

**实测**

```
ALN-004-3   Set the RLSP of the us-profiles and of the legacy ports ..... PASS
ALN-004-9   Run the PAB FreeRun round ................................. PASS
```

**2026-11-20，`.233`（HW 06.05，正式版 00.04.006）上整轮 16/16 通过：**

```
16 tests, 16 passed, 0 failed
```

| # | 用例 | 结果 |
| --- | --- | --- |
| 1-2 | north / south 的 ds-profile（profile-4） | PASS |
| 3 | us-profile 的 rlsp + legacy rlsp | PASS |
| 4 | spectrum（subband bidi） | PASS |
| 5 | configuration-state FDX_FINE | PASS |
| 6 | np_soc_target_tcp 29 | PASS |
| 7 | 重启（带 uptime 前后对比） | PASS |
| 8 | 重启后再读 spectrum-state | PASS |
| 9 | PAB FreeRun（mode 3 / 29 / -27.78） | PASS |
| 10 | CM 的 SNMP（`INTEGER: 12`） | PASS |
| 11 | **AUTO 校准** | PASS |
| 12 | NAFE（ALLNAFE） | PASS |
| 13 | ratio 0.0078125 + target TCP 36 | PASS |
| 14 | 第二次重启 | PASS |
| 15 | **第二次 pass（手动 ds1/ds2 → ds3/us1）** | PASS |
| 16 | 清校准标志 | PASS |

AUTO 校准的实机输出（13:39:11 ~ 13:42:20，整轮 3 分钟）：

```
Progress: STAGE_DS1 - Downstream Calibration Stage 1
Progress: STAGE_DS2 - Downstream Calibration Stage 2
Progress: STAGE_DS3 - Downstream Calibration Stage 3
Progress: STAGE_US1 - Upstream Calibration Stage 1
Result: SUCCESS
  [0] Stage: STAGE_DS1, Status: ALIGNED
  [1] Stage: STAGE_DS2, Status: ALIGNED
  [2] Stage: STAGE_DS3, Status: ALIGNED
  [3] Stage: STAGE_US1, Status: ALIGNED
```

手动第二遍（13:45:06 ~ 13:47:21）：

```
Progress: STAGE_DS1 → Result: SUCCESS
Progress: STAGE_DS2 → Result: SUCCESS
rx_adc_input_power_dbmv_tcp = 35.964143      → target = 35.764143
Progress: STAGE_DS3 → Result: SUCCESS
Progress: STAGE_US1 → Result: SUCCESS
```

（台子的参考记录里 AFE 输入 TCP 是 35.421175 → target 35.22，同一个量级。）

**一个之前判断错的事**：我一直以为「台子上没有信号源，AUTO 校准跑不了」——
**不对**。clish 这条路（`start-calibration`）在台子上能跑完，四个 stage 全
ALIGNED；跑不了的是 gRPC 的 `HwInstallation/StartCalibration`（那条会报
`Alignment failed for stage:1`）。

（早先在 `.226` 上只跑了 ALN-004-3 和 ALN-004-9 两条，那两条也 PASS。）
```

ALN-004-9 跑通的那一轮：PAB（mode 3 / 29 / -27.78）写进去 → FreeRun 一轮
（Completed=Yes / DONE / IDLE）→ eCM 在 **12:01:48** 变成 `Operational`。
三个修复（mode 的名字、按数字比 target TCP、轮询不再被一次慢回答打断）
都验证过了。

（只跑了这两条：ALN-004-11 的 AUTO 校准在台子上没信号源，跑也是 FAIL，
所以没跑。）

**DUT 掉线：三次，两次是自复位，一次是丢包**

| 时间 | 现象 | 结论 |
| --- | --- | --- |
| 09:30 前后 | ping 不通、ARP 里没有、22/9339 不通；09:30:47 回来 | **自复位**（oops.log：不是 panic） |
| 11:31 ~ 11:55 | 同上，这次 24 分钟才回来；期间跑用例直接「Connect to DUT_IT_SSH time out 10」 | **自复位**（回来后 oops.log：不是 panic） |
| 13:05:07 | 监控报消失，15 s 后又通了 | **不是掉线**：uptime 1h10m37s，说明还是 11:55 那次启动的，**没重启**，只是一个 ping 丢了 |

两次自复位的共同点：**都是在动了 DUT 的「运行中配置」之后**
（09:29 是关 US DAC，11:31 是 PAB 换到 mode 3 = FIXED_GAIN / target 29）。

**但不是测试引起的**：11:55 DUT 回来之后，**同一个 PAB（mode 3 / 29 /
-27.78）在 11:57~12:01 又跑了一遍，一模一样，这次 eCM 变成 Operational，
DUT 好好地活着**。所以「PAB mode 3 会搞挂 DUT」这个猜测**不成立**。

结论：这台 DUT 会自己复位，两次都查不到 panic（`There was no panic in
earlier run`），复现不了。**当成台子的环境问题**，脚本这边不粉饰：
- 重启那一步用 `/proc/uptime` 前后对比，**真的重启了才算过**，
  免得「没重启」也报 PASS
- `run_it.sh` 跑之前先 ping DUT，不在就等 5 分钟，还不在就**直接退出**，
  而不是把一整轮打成红

#### 2026-12-08 整轮重测 16/16，两条读命令改成带重试

2026-12-07 的全表 campaign 里 -15/-16 挂在「第二遍校准之后 DUT 静默约 30 s」（详见本文件
开头 2026-12-08 那一节），2026-12-08 单独重跑 **16/16 通过**
（`result/aln004_20261208_111136`，936 s）。同一位置 `show calibration-status` 6.0 s 返回、
四个 stage 全 ALIGNED，`get_calib_req_config_flag` 0.04 s 返回 `flag: false`。

代码上是两条读命令加了 `Wait Until Keyword Succeeds` 重试：

```
${cal_status}=    IT COMMON - Clish View Command With Retry    configure calibration    calibration    show calibration-status
${before}=    Wait Until Keyword Succeeds    3x    10 s    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag
```

`Clish View Command With Retry` 是这轮新加的关键字：视图里的命令超时后会话会被重建到
clish 顶层，重试必须先 `configure <view>` 再发命令，不能只重发。ALN-002/003/005/006 的
「清校准标志」用的是同一个 `_clear_calib_flag_case`，所以一起变了；写操作不重试。
新关键字在台子上探过两次（`/tmp/probe_retry`），视图内调用一次就过、顶层调用时第一次
失败后重试成功。

另外确认了 `resp_timeout` 是**空闲超时**而不是整条命令的时限（`show calibration-status`
6 s 的输出也不会超 2 s 的 timeout），只有设备完全静默才触发——写进 `IT_CONVENTIONS.md` 了。

### ALN-005 / ALN-006 — ALIGNMENT | Partial FDX（无 / 有 Dummy DS Energy）

**目的与内容**

Partial FDX 的两种形态，流程完全一样，差在 lineup 的参数：

| | ALN-005（无 dummy DS energy） | ALN-006（有 dummy DS energy） |
| --- | --- | --- |
| ds-profile | profile-3，**384000000 ~ 1098000000**，**36.0 / 46.4** | profile-3，**108000000 ~ 1098000000**，**31.8 / 46.4** |
| spectrum 的 subband | **us**（只有上行） | **bidi** |
| us-extended | **108000000 ~ 396000000** | **108000000 ~ 396000000** |
| 频段排除 | **383000000 ~ 396000000 PASS_OTHER EXCLUDED** | 同左 |

流程：ds-profile → us-profile rlsp → spectrum → FDX_FINE + target TCP 29 →
重启 → PAB FreeRun（2 / 36.00 / -21.78）+ eCM → 校准前的开关 →
**手动**校准第一遍 → JXP 倾角 → NAFE → ratio **3** + TCP 36 → 重启 →
**手动**校准第二遍 → 清校准标志。

两条共用一个生成函数（`_partial_fdx_suite`），17 条用例/条。
User Guide 5.5（无 dummy）/ 5.4（有 dummy）+ 7.1 + 7.2.2。

**跟 ALN-004 的三处行为差别**

1. **不用 AUTO**：模板明写「Do NOT use the AUTO mode」，走 User Guide 7.2.2
   Step 10 的 workaround（手动 ds1/ds2 → 读 AFE TCP → 设 target TCP →
   手动 ds3/us1）。ALN-004 按模板走 AUTO（已决定，见 ALN-004 那一节）
2. **interference ratio 是 3**（ALN-004 是 0.0078125）
3. **eCM 用 AMP 的 `sc_amphal_cli get_ecm_status` 查**（ALN-004 是 SNMP 问 CM）

**决定（2026-11-20，Ian Yin）：ALN-005 / ALN-006 不整轮跑。**

理由：004/005/006 是同一条 FDX 流程（骨架共用），ALN-005/006 跟别的条目的
差别只是 lineup 的参数，而这些参数都逐条在实机上验过了：

| ALN-005/006 特有的东西 | 在哪验过 |
| --- | --- |
| 整个 FDX 流程（两次重启、PAB、NAFE、ratio、手动 pass、清标志） | ALN-004（它的第二遍就是手动 pass） |
| 「校准前的开关」 | ALN-002（同一个 helper，12/12 过） |
| PAB 2 / 36.00 / -21.78 | ALN-002（12/12 过） |
| `subband 0/1/2 us` + 频段排除 383~396 MHz | ALN-005-4 在实机上跑过两遍，都 PASS（连「删旧排除」那段路也走到了） |
| `set_interference_ratio_based 3` | 实机读回 `3.000000 db` |
| us-profile 的 `rlsp 8.0` | 实机 |

只留一条尾巴：**lineup 的参数本身**（ds-profile 384 MHz / 36.0 dBmV、
spectrum 的 us-extended 108~396 + 排除）在这台正式版机器（.233）上再跑一遍
那两条便宜的用例确认一下。

**这一轮新增的代码（spectrum 那条）**

要**先把 DUT 上已有的频段排除删掉，再加模板的那一条**——因为排除的
**索引不重排**（删掉 index 0 之后剩下那条还叫 index 1），所以按原索引
0..N-1 删。新增公共关键字 `IT COMMON - Get Count After Label`
（读 clish `show configuration` 里「Total frequency exclusions         N」）。

**在 .233（HW 06.05，正式版）上补跑的 lineup 参数**

```
ALN-005-1  Configure the north port ds-profile ..................... PASS
ALN-005-2  Configure the south port ds-profile ..................... PASS
ALN-005-4  Configure the spectrum allocation ....................... PASS
ALN-005-8  Check the spectrum state after the reboot .............. PASS
```

（ds-profile 的 384 MHz / 36.0 dBmV、spectrum 的 us-extended 108~396 +
subband us + 频段排除 383~396，在正式版机器上都认。）

**实测**（ALN-005-4，在 .226 上跑了两遍）：

```
第一遍（DUT 上 0 条排除）
  Total frequency exclusions         0
  add freq-exclusion 383000000 396000000 PASS_OTHER EXCLUDED
  applied local configuration
  → subBand:0/1/2 mode "us"，Total frequency exclusions 1

第二遍（DUT 上已经有 1 条排除，删除那段路走到了）
  Total frequency exclusions         1
  remove freq-exclusion 0
  add freq-exclusion 383000000 396000000 PASS_OTHER EXCLUDED
  applied local configuration
  → Total frequency exclusions 1
```

**模板的一个坑**：ALN-005 / ALN-006 的 row 在第二次 pass 的中间就断了
（`debug sc_cli get_north_port_status 0 \` 之后没了），「清校准标志」在另一
格里。第二次 pass 是**照第一次 pass 和 ALN-004 的第二次 pass 重建**的，
用例说明里写了这一点。

### ALN-007 — ALIGNMENT | Legacy US Calibration Error Factory Compensation

**当前状态（2026-11-23）**：按用户要求，6 条用例均标记跳过；完整流程需要
标定后人工测量 RLSP，而当前脚本不能暂停等待。传入历史示例中的偏差也不会
解除跳过。历史通过记录只表明当时的脚本执行结果，不代表完成本轮仪表验证。

在 `.233` 上跑完。这一项原来是 4 条用例，断言太松，这次重写成 6 条。

**历史结果（跳过前）**：用例 6 需要台子上的人工测量，不给就报失败：

| 跑法 | 结果 |
| --- | --- |
| 不给偏差（`result/aln007_nomanual`） | 5/6，用例 6 报「需要人工测 RLSP」 |
| `--variable ALN007_MANUAL_DEVIATION:-0.5`（`result/aln007_manual`） | **6/6 通过**，offset 写成 14.5（跟 User Guide 的例子一样） |

**这一项在做什么**：User Guide 第 4 章（模板引的是 4 和 10.5）。eCM 上报的发射
功率比实际高约 15 dB，这个偏差要通过 legacy US 标定流程测出来，写进工厂文件
`/mnt/sc_factory/ecm_rfb_offset`，作为以后所有测量的补偿。模板的 5 条期望：

| # | 模板的期望 | 脚本怎么查 |
| --- | --- | --- |
| 1 | 上下限可读，上限能设成 50 dBmV | 用例 1 |
| 2 | eCM 是 Operational，US TXPWR 在 17.25~50 dBmV | 用例 4（从 alignment 日志里取实测值） |
| 3 | `calib_us_legacy` 成功 | 用例 3 |
| 4 | `get_legacy_up_jxp_tilt` 返回合理的 tilt | 用例 3 |
| 5 | offset = 默认 15 + 偏差 | 用例 2 + 用例 6 |

**6 条用例**：

1. `Read the eCM TX power limits` — 读上下限（**不写**，见下面第 1 点）→ 等 eCM
   到 Operational
2. `Set the eCM offset to the default 15` — 读文件里原来的值（teardown 要写回去）
   → 按 User Guide 写成 15 → 读回来核对
3. `Run the legacy US calibration` — 把 JXP tilt 设回 0（手册要求「0 dB
   attenuation JXP」）→ `configure alignment` → `debug sc_cli calib_us_legacy`
   → 查结果文件走的是哪条分支 → 读 JXP tilt
4. `Check the US TXPWR of the eCM` — 从 `journalctl -u sc_alignment` 里取
   `ecmTxPwrF1/F2` 和 `minEcmTxPower/maxEcmTxPower`，比窗口
5. `Measure the RLSP and compute the deviation` — 读南口的 target RLSP 和
   legacy RLSP，把 DUT 自己算出来的偏差打出来（给人工测量的数对一下）
6. `Write the compensated eCM offset` — **没有人工给的偏差就 Fail**；有的话写
   「15 + 偏差」，读回来核对；teardown 把文件写回原来的值

#### 实机结果（.233）

```
get_min_ecm_tx_power success (value=17.250000 dbmV)
get_max_ecm_tx_power success (value=52.750000 dbmV)   ← 出厂值，脚本不写它
eCM status = Operational
cat /mnt/sc_factory/ecm_rfb_offset → 13.5             ← 原值，teardown 写回它
（脚本按手册写成 15 → 读回来 15）
configure alignment → debug sc_cli calib_us_legacy:
    calib_us_legacy success
    Auto adjuest legacy upstream ATT by eCM Tx Power
sc_rfboard_cli get_legacy_up_jxp_tilt → 0（标定前，脚本先写回 0）
                                  → 3（标定后，算法算出来的）
journalctl -u sc_alignment:
    isCmOperational=1  ecmTxPwrF1=32.789700  ecmTxPwrF2=32.789700
    minEcmTxPower=17.250000  maxEcmTxPower=52.750000
sc_cli get_rlsp_all south:
    South Port rlsp: 8.000000 dBmv
    South Port legacy rlsp: 8.000000 dBmv
写回：15 + 0.0 = 15.0，teardown 写回 13.5
```

（`result/aln007_233i` 是最后一遍；前面几遍里 `maxEcmTxPower=50.000000` 是因为
旧版脚本把上限写成了 50，见下面第 1 点，已经写回 52.75。）

给上手工偏差（-0.5 dB）的那一遍：

```
The target RLSP is 8.0 dBmV and the RLSP of the calibration is 8.0 dBmV,
    the deviation of the DUT is 0.0 dB
The eCM offset goes from 15.0 to 14.5, the default 15.0 plus the deviation -0.5
（teardown 写回 13.5）
```

#### 五个跟模板/手册对不上的地方

1. **上限不改，保持出厂值**：这个上限不是代码里的常数，是 nonvol
   （`/alignment/max_ecm_tx_power_v2`），出厂写的是 **52.75**（代码里唯一的
   硬编码是给老 RF 板 hw<8.6 的兜底 `PPR4_DEFAULT_MAX_ECM_TX_POWER=32.25`，
   这台机器不走那条）。按「出厂值不动」的原则，**脚本不写这个上限**，只读、
   记日志，标定真正用的窗口从 alignment 日志里读回来。顺带一提：User Guide
   说「上限要在跑标定前调高」，但实机出厂值 52.75 比 50 高，设成 50 其实是
   调**低**；eCM 的 32.79 dBmV 在 (17.25, 52.75) 里也成立，所以这条上限不是
   eCM 算法的必要条件
2. **offset 按手册先设成 15，再写 15 + 偏差**：User Guide 第 4 章 Note 2 说
   「先把 `ecm_rfb_offset` 设成 15」（BCM 的 eCM 控制表报高约 15 dB，算法从
   eCM 报的功率里减掉这个 offset），Step 7 说「写 15 + 偏差」。所以脚本：
   **用例 2 先把文件写成 15**（原来的值 13.5 记下来，teardown 写回去），
   **用例 6 写 15 + 偏差**。文件里原来的 13.5 是这台机器以前补偿过的结果
   （模板备注也写了「pre-existing offset on this unit, not the default 15」）。
   注意 AMP 代码里这个文件的**缺省值是 -1.5**
   （`ScAscUtility::kDefaultEcmRfbOffsetDb`，sc-alignment 的
   `ReadEcmRfbOffset()` 用的也是 -1.5），那是「文件读不出来时」的兜底值，
   不是手册说的 15
3. **期望 2（US TXPWR 17.25~50）在手册里没有命令**，User Guide 那里还标着
   「(Need update)」。实机上有两处可以拿：
   - 标定结果文件走的是 **eCM 分支**（`Auto adjuest legacy upstream ATT by eCM
     Tx Power`）还是 **old method 回退分支**——只有 eCM 分支才说明 eCM 的功率
     在窗口里（`ScCalibrationThread.cpp` 的 `useEcmMethod` 条件）
   - alignment 日志里直接印着 `ecmTxPwrF1/F2` 和它用的 `min/max`
   脚本两条都用上：查结果文件的分支 + 比日志里的窗口
4. **RLSP 的测量是台子上的手工活**：手册第 4 章 Step 5 要在 US 跑满 100%
   利用率时用表测 SP_US_TP 的 RLSP。实机上 DUT 自己存着这两个数
   （`sc_cli get_rlsp_all south`：profile 的 RLSP = 目标值，legacy RLSP = 标定
   测到的值），这台机器上两个都是 8.0 → DUT 自己算的偏差是 **0.0**。
   但偏差为 0 的话，写回去的就是 15（跟默认值一样），**补偿等于没验**。
   所以按决定：**偏差必须人工给**——
   `--variable ALN007_MANUAL_DEVIATION:<偏差 dB>`，不给就用例 6 就 Fail，
   报「需要人工测 RLSP」。用例 5 仍然把 DUT 自己的两个 RLSP 和算出来的偏差
   打出来，给人工测量的数对一下
5. **补偿值可能过不了重启**（在 `.230` 上看到的，`.233` 没验证）：
   `.230` 重启过一次（内核 uptime 从 30 多分钟变成 189 s），**重启后约 3 分钟**
   （文件 mtime）有人把 `/mnt/sc_factory/ecm_rfb_offset` 写成了
   **`-1.5000000000`**，也就是 AMP 的缺省值。写这个值的程序没在源码树里找到
   （源码里只有三个 reader：sc-alignment、sc-agc、sc-asc）。`.233` 这一轮
   没重启（uptime 89 分钟），文件里的 13.5 一直都在，所以**这一项的补偿
   必须写在最后一次重启之后**，而且要确认写进去的值还在

#### 改紧的四处断言

| 原来 | 现在 | 为什么 |
| --- | --- | --- |
| `Should Contain ${calib} success` | `calib_us_legacy success` **且** 结果文件里有 `by eCM Tx Power` **且** 没有 `old method` | 原来的 `success` 会把 `calib_us_legacy failed, -1` 也算成通过；`old method` 是回退分支，说明 eCM 没在工作 |
| `Should Contain ${out} 15` | 读成数字，按手册写成 15，写完读回来核对是不是 15；原来的值记下来，teardown 写回去 | 原来是「读出来含 15」就算过，其实没做任何事 |
| `Should Contain ${jxp} get_legacy_up_jxp_tilt =` | 取数值，落在 0~6 dB（算法表 `gJxpDb` 的范围） | 原来只看有没有这行字 |
| （没有）| 新增：eCM 的 TXPWR 落在 min/max 窗口内 | 对应期望 2 |

6. **JXP tilt 要先归零**：标定会把算出来的 tilt 写到 RF 板
   （`libsc_rfboard_set_legacy_up_jxp_tilt`），所以第二次跑这一项时板上的
   tilt 已经是上一次的结果（这台机器上 3 或 4），eCM 路线就会去补偿一个并不
   存在的 JXP 衰减。User Guide 第 4 章 Step 3 要求的是「0 dB attenuation
   JXP」，所以脚本在标定前用 `sc_rfboard_cli set_legacy_up_jxp_tilt 0` 把它写回
   0，这一项才可以重复跑

#### 这一轮修的两个公共设施的坑

1. **`IT COMMON - Get Inline Field` 会跨行**：它原来用 `([^ ]+)` 取值，空格以外
   的都算，所以行尾的值会把**下一行**也吃进来（`get_legacy_up_jxp_tilt = 3`
   后面那行也被吃了）。现在先把换行换成空格再取值
2. **Robot 会吃掉不认识的转义**：cell 里的 `\s` 变成 `s`（资源文件开头就写了
   这条规矩）。所以正则一律用字符类（`[0-9]+`、`[.]`），不用 `\s`、`\.`

### ALN-008 — ALIGNMENT | CLISH Calibration Modes

在 `.233` 上跑完，**4/4 通过**（`result/aln008_233b`）。这一项原来是 3 条用例，
断言太松（只看 `show calibration-status` 里有没有那几个阶段名），这次重写成 4 条。

**这一项在做什么**：User Guide 第 4 章——clish 的标定命令有三种模式
（`start-calibration [auto|semi-auto|manual] [ds1|ds2|ds3|us1]`），外加
`show calibration-status`。模板的 4 条期望：

| # | 模板的期望 | 脚本怎么查 |
| --- | --- | --- |
| 1 | auto 把 DS1/DS2/DS3/US1 四个阶段跑到完 | 用例 1（四条 progress 行 + 顺序 + SUCCESS） |
| 2 | semi-auto <stage> 自己把剩下的阶段跑完 | 用例 2（四条 progress 行 + 顺序 + SUCCESS） |
| 3 | manual <stage> 只跑给的那个阶段 | 用例 3（每个阶段：自己的 progress 行在，别的不在） |
| 4 | calibration-status 和实际结果一致 | 用例 4（四个阶段 ALIGNED + 没有标定在跑） |

**命令其实是个 gRPC 的壳**：clish 的 `start-calibration` 走的是
`/usr/bin/calibration.sh`，它用 grpcurl 调 DUT 自己的 gRPC
`gnoi.calibration.v1.Calibration/StartCalibration`，再把回答翻译成：

```
 Progress: STAGE_DS1 - Downstream Calibration Stage 1
 Progress: STAGE_DS2 - Downstream Calibration Stage 2
 Progress: STAGE_DS3 - Downstream Calibration Stage 3
 Progress: STAGE_US1 - Upstream Calibration Stage 1
 Result: SUCCESS
 Message: Calibration completed successfully
```

失败的时候是 `Result: FAILURE` + `Message: Alignment failed for stage: N`。

**4 条用例**：auto / semi-auto ds1 / manual 四个阶段连着跑 / calibration-status。

#### 实机结果（.233）

| 命令 | 结果 | 用时 |
| --- | --- | --- |
| `start-calibration auto` | 四个阶段按顺序跑完，SUCCESS | 约 2 分钟 |
| `start-calibration semi-auto ds1` | 四个阶段按顺序跑完，SUCCESS | 约 2 分钟 |
| `start-calibration manual ds1` | 只有 STAGE_DS1，SUCCESS | 约 22 秒 |
| `start-calibration manual ds2/ds3/us1` | **只有自己那个阶段**，SUCCESS | 各 1 秒 / 46 秒 |
| `show calibration-status` | 四个阶段都 ALIGNED，Calibrating false | 1 秒 |

#### 三个跟模板/手册对不上的地方

1. **manual 模式必须连着跑**：单独跑一个不是 ds1 的阶段会失败——
   `Result: FAILURE / Message: Alignment failed for stage: 2`，而且**是在
   `show calibration-status` 显示四个阶段都 ALIGNED 的情况下**失败。实测：
   - auto 跑完 → `manual ds2` → **失败**（连着两次都是）
   - `manual ds1` → `manual ds2` → **成功**，再 `manual ds2` → 还是成功
   也就是说：**manual 模式是一个链**，ds1 → ds2 → ds3 → us1 挨着跑才行，
   中间隔了别的标定（auto / semi-auto）就不行了。这跟 User Guide 10.13.2 /
   10.13.3 的 WARNING（「阶段是顺序依赖的，前面阶段没成功完成就不要从后面的
   阶段开始」）方向一致，但手册说的是「完成」而不是「刚才在 manual 模式里
   跑过」，所以**要么是实现比手册严，要么是手册漏了这条**。
   模板的 procedure 写的正是 `manual ds1 / ds2 / ds3 / us1` 挨着跑，跟实机对得上。
2. **失败消息里的阶段编号跟别处不一样**：`Alignment failed for stage: N` 里的
   N 是标定服务自己的编号（**US1=0, DS1=1, DS2=2, DS3=3**），而 alignment
   日志里是 DS1=1, DS2=2, DS3=3, **US1=5**。脚本按标定服务的编号断言。
3. **失败的时候 alignment 日志里能看到它是怎么失败的**：阶段刚开始 0.2~0.7 秒
   就收到 `Received calibration abort: stage=N`，而成功的时候阶段跑完会有
   `Received calibration result: result_type=N`。所以失败时阶段**根本没跑完**。

#### 改紧的断言

| 原来 | 现在 |
| --- | --- |
| `Should Contain ${status} STAGE_DS1`（只看状态里有阶段名） | 直接查命令的输出：四个阶段的 progress 行都在、**顺序也对**、Result 是 SUCCESS |
| （没有）| manual 模式：断言**只有**自己那个阶段的 progress 行，别的一行都没有（这是期望 3 的核心） |
| （没有）| manual 的每个阶段都断言 Result 是 SUCCESS；失败时把「它放弃的是哪个阶段」写进失败消息 |
| `Should Contain ${status} STAGE_US1` | `Stage: STAGE_US1, Status: ALIGNED`（整行）+ `Calibrating false` |

#### 这一轮加的三个公共 keyword

- `IT COMMON - Get Text After Label` —— 读「标签 + 空格（可选冒号）+ 值」的形式
  （`Calibrating                 false`、`Result: SUCCESS`）
- `IT COMMON - Progress Line Order` —— 检查几个 progress 行的先后顺序
- `IT COMMON - Check Calibration Result` —— 检查标定命令的结果行；失败时把
  「它放弃的是哪个阶段」写进失败消息

### 这一轮改的两个公共设施（DUT 会掐断 SSH 会话）

`.233` 上跑 ALN-004 的时候，**SSH 会话在用例中途被 DUT 掐断**（EOF），
库能重连，但**正在跑的那条命令**就挂了（报「Timeout reached while waiting
for prompt」）。查下来的机制：

1. **DUT 的时钟会跳**：重启后从 1970-01-01 开始，之后跳到真实时间。
   而 `amp_admin` 的密码修改时间是个真实日期，**时钟落后于它时 PAM 会拒绝
   登录**：`pam_unix(sshd:account): account amp_admin has password changed in
   future` → 登录报 `Authentication failed`，持续一两分钟，时钟追上就好。
   同一段时间里也会出现 `Connection reset by peer`（sshd 先接受 TCP 再重置）
2. **AMP 没有崩**：所有 AMP 服务 `NRestarts=0`，DUT 也没重启（uptime 一直在
   走）。掉的是 SSH 会话，不是 AMP 进程。

改了两处（`lib/Viper/ViperSSH.py`、`lib/Viper/ViperGnmi.py`）：

1. **connect 重试 ~2 分钟**（6 次 × 20 s）：以前一次失败就整条 suite 挂在
   setup 上（`Parent suite setup failed`）。覆盖 PAM 拒绝登录的那一两分钟
2. **命令重试一次**：会话在命令执行途中被掐断时，重建会话并把那条命令再发
   一次（人也是这么干的）。**`reset` 不重发**——重发会重启两次

ALN-005-4 在这两处改之前连挂三次（第一次是 setup 连不上，后面两次是会话
被掐断），改完之后 4/4 通过。

### ALN-009 — ALIGNMENT | gNMI DS1 Alignment

**目的与模板**：通过 gNMI SET 触发 DS1，订阅
`amp-alignment[alignment-type=ALIGN_DOWNSTREAM_STAGE_1]/alignment-status`，
成功时依次收到 `ALIGN_STATUS_IN_PROGRESS` 和 `ALIGN_STATUS_ALIGNED`；
模板还要求失败时报告 `ALIGN_STATUS_FAILURE`。

**实机测试（2026-11-23，.233，HW 06.05 / SW 00.04.006）**：

1. 测试前五个 stage 均无 IN_PROGRESS；DS1、DS2、DS3、US 均为 ALIGNED，
   NETWORK 为 UNALIGNED。
2. 先订阅并收到 `sync-response: true`，SET DS1 的响应包含目标路径和
   `operation: UPDATE`。
3. 订阅收到 IN_PROGRESS，再收到 ALIGNED，两次通知相隔约 16 秒。
4. DS1 触发后 DS2、DS3、US 变为 UNALIGNED，并未自动完成。用户决定不做
   额外自动标定，测试结束时保留此状态。与旧的自动串行记录不同，原因未确认。

**脚本和结果**：`IT/_generator/sheet_alignment.py` 生成 ALN-009，新增
`ViperGnmi` 的 ON_CHANGE 订阅、同步和读取功能。用例断言同步、SET 响应的
operation 和路径、订阅状态顺序；FAILURE 不会被当作通过。失败状态本次没有
人为制造，模板的失败场景尚未实测。订阅在 teardown 关闭，实机检查没有遗留
订阅进程。

`.233` 上 Robot **1/1 通过**，证据在
`result/aln009_233_20261123/`。本地单元测试 3/3 通过；全树 dry run 通过，
静态分析仍为 151 文件、0 errors、17 warnings、27 hints（与基线一致）。
DUT 自身时间是 1970 年，订阅时间仅用于计算间隔，不代表实际日期。

### ALN-009 ~ ALN-013 — gNMI Alignment 批次复核

**目的与步骤**：009~012 分别对 DS1、DS2、DS3、US 启动同步后的
ON_CHANGE 订阅、SET 对应 stage，验证 SET 响应路径和 UPDATE，再验证
IN_PROGRESS 后最终 ALIGNED。后续 stage 在 SET 前检查前序 stage 已
ALIGNED；失败状态不能作为通过。013 GET 根容器及五个 stage 的容器、
状态和更新时间，共 16 条路径；检查五种类型恰好各一项、状态枚举、
容器与叶值一致、非空时间为 ISO 时间，ALIGNED 不允许空时间。

**2026-11-23 .233 实机结果**（最终批次
`result/aln009_013_233_20261123b`，6/6 通过）：

| 项 | SET 后订阅结果 | IN_PROGRESS 到 ALIGNED | Robot 用例总耗时 |
| --- | --- | --- | --- |
| ALN-009 DS1 | IN_PROGRESS → ALIGNED | 约 15.9 s | 19.1 s |
| ALN-010 DS2 | IN_PROGRESS → ALIGNED | 约 5.9 s | 9.2 s |
| ALN-011 DS3 | 多次 IN_PROGRESS → ALIGNED | 约 46.2 s | 50.6 s |
| ALN-012 US | IN_PROGRESS → ALIGNED | 约 46.6 s | 51.0 s |
| ALN-013 | 16 条 GET 全部通过；NETWORK 时间为空 | — | 0.8 s + 9.4 s |

首次批次 `result/aln009_013_233_20261123` 中，009/010 通过，011
收到第二条 IN_PROGRESS 时旧断言错误地当成终态并失败；启用的
`--exitonfailure` 阻止了后续 SET。修正后允许重复 IN_PROGRESS，并使用
总计 300 秒的截止时间等待 ALIGNED；FAILURE 和其他状态立即失败。
本地模拟测试覆盖了重复 IN_PROGRESS 和 FAILURE；**没有在设备上制造失败**。

**测试后的设备状态**：DS1、DS2、DS3、US 均为 ALIGNED，NETWORK 为
UNALIGNED；测试依次执行了实际标定，标定数据可能已变化。设备时间仍为
1970 年，表中的阶段间隔来自通知时间差。全树 dry run 325/325，通过；相关本地自动测试 8/8 通过，覆盖重复状态、
失败状态、类型重复和非法时间；静态分析仍为 151 文件、0 errors、
17 warnings、27 hints。

### ALN-014 — gRPC Calibration Service

**目的与步骤**：通过 `Calibration.StartCalibration` 分别执行 AUTO、
SEMI_AUTO（从 DS1）和 MANUAL（仅 DS1），验证流中的阶段顺序及最终
SUCCESS；SEMI_AUTO 若返回有效的人工调整，则验证调整对应当前阶段并
停止后续自动校准。`GetCalibrationStatus` 校验 success、四个阶段的状态
和返回的人工调整数据。该项会实际标定并可能改变标定数据。

**2026-11-23 .233（UNIFIED_LE，00.04.006）实机**：

| 模式 | 结果 | 用时 |
| --- | --- | --- |
| AUTO | DS1 → DS2 → DS3 → US1，SUCCESS | 118.9 s |
| SEMI_AUTO DS1 | DS1 → DS2 → DS3 → US1，SUCCESS；没有人工调整 | 115.9 s |
| MANUAL DS1 | 仅 DS1，SUCCESS | 16.6 s |
| GetCalibrationStatus | SUCCESS，四个阶段及状态有效 | 0.2 s |

首次运行 `result/aln014_233_20261123_141043/` 中 AUTO、SEMI_AUTO 和
状态通过，但保护条件错误地把 `default=False` 作为非空字符串，导致
MANUAL 被跳过。修正并添加真假两种保护条件测试后，仅补跑 MANUAL 和
状态，均通过：`result/aln014_manual_233_20261123_141547/`。因此是
**四项分两次通过**，不是一次完整运行 4/4。

之后加强了保护条件：AUTO 或 SEMI_AUTO 尚未成功完成、发生异常或需要
人工调整时，不会继续启动后续校准。最终脚本的保护逻辑通过本地模拟
测试，未再重复 AUTO/SEMI_AUTO 的实机写入。人工调整分支和失败分支未在
设备上制造；其流解析、失败拒绝和后续校准保护已用本地模拟测试。
日志可能包含设备登录信息，分享前需脱敏。

**当前脚本完整实机复测**：`result/aln014_233_full_20261123_142331/`
4/4 通过；AUTO 116.3 s、SEMI_AUTO 118.3 s、MANUAL DS1 16.4 s、
状态查询 0.2 s。SEMI_AUTO 完整运行并成功，未触发人工调整。失败和
人工调整分支仍未实机覆盖。

**测试后的设备状态**：独立查询显示 DS1 ALIGNED，DS2、DS3、US1
UNALIGNED；MANUAL DS1 导致后续阶段失效，可能改变了标定数据。没有
额外执行标定恢复。全树 dry run 327/327；本地相关单元测试 19/19；
RobotCode 151 文件、0 errors、17 warnings、27 hints。

### ALN-015 — Calibration Control Flags

**目的与步骤**：核对四个 RF board 标志、station mode、NAFE ratio 和
single-mode gain delta 的 set/get。模板预期提到 gain delta 对 legacy RLSP
精度的影响，但操作步骤没有给出验证方法或判定标准；按用户要求本套件只
验证 set/get，不验证该影响。逐项保存原值、写入和读回，失败时也在
FINALLY 中恢复并核对；这些全局设置测试期间不应并发标定或由其他人修改。

**2026-11-23 .233（UNIFIED_LE，00.04.006）实机**：
`result/aln015_233_20261123_135618/` 中 4 通过、2 跳过，Robot 将
含跳过用例的 suite 显示为 PASS，**不等于模板全部通过**。

| 操作 | 测试与恢复结果 | 耗时 |
| --- | --- | --- |
| RF board 四个标志 | 四项写 1 并读回；ignore NP DS 额外写 0；逐项恢复成功 | 2.76 s |
| station mode | with_cable_sim、normal 均读回，恢复原值 normal | 0.88 s |
| NAFE ratio | 写 3 并读回，恢复精确值 0.0078125 | 0.91 s |
| gain delta（`sc_cli` 替代命令） | 写 1 并读回，恢复精确值 2.5247283426016978 | 0.89 s |
| gain delta（模板的 `sc_rfboard_cli`） | 命令不在 usage 中，跳过，未执行 SET | 0.13 s |
| gain delta 对 legacy RLSP 精度的影响 | 原运行中占位用例跳过；现按用户要求删除，未验证 | — |

模板的 RF board 命令检查后来补充了对 set/get 均不在 usage 的断言，
只读复测为 SKIP，结果在 `result/aln015_command_233_20261123_135719/`。
原运行的第 6 个占位用例后来删除；随后按用户决定去掉模板 RF board
命令的检查，gain delta 改以 `sc_cli` set/get 为测试范围。
模板及 User Guide 10.12 使用 `sc_rfboard_cli`，实际版本支持的替代命令
是 `sc_cli`，不能以替代命令通过代替模板命令通过。

测试前后独立核对四个标志分别为 1、0、0、0，station mode 为 normal，
两个浮点数与上表一致；nonvol 文件中 ratio、gain delta 和 station mode
也已确认恢复。CLI 浮点 GET 仅显示六位小数，因此脚本用设备的
`libsc_nonvol_get_number` 读取运行态双精度原值并精确核对恢复；依赖 DUT
的 Python 和 `/usr/lib/libsc_cfg.so.1`。异常时恢复失败会导致测试失败，
但进程被强制终止或连接中断无法保证恢复，应人工复核。

本地相关单元测试 11/11 通过，包括 SET 失败后恢复和恢复失败的模拟；
全树 dry run 328/328，RobotCode 151 文件、0 errors、17 warnings、
27 hints。测试结果日志可能包含设备登录信息，分享前需脱敏。

**先前 5 用例脚本实机复测**：`result/aln015_233_full_20261123_142819/`
为 4 通过、1 跳过；跳过的是模板指定但设备不支持的 RF board gain
delta 命令。测试前后独立核对四个标志为 1、0、0、0，station mode 为
normal，ratio 为 0.0078125，gain delta 为 2.5508488016673958，均恢复
至 ALN-015 测试前的值。该 gain delta 与之前实测记录的
2.5247283426016978 不同；本次是在 ALN-014 实际标定之后读取的，
ALN-015 的恢复以其测试前值为准。等待 nonvol 写入后也核对了文件中的
ratio、gain delta 和 station mode；`jq` 显示的 gain delta 尾数四舍五入
为 2.550848801667396，与运行态值是同一个 IEEE-754 双精度数。

**按用户决定改用 sc_cli 后的实机复测**：当前脚本删除了 RF board
gain delta 命令检查，使用 `sc_cli set_single_mode_gain_delta` 和
`sc_cli get_single_mode_gain_delta`。`result/aln015_sc_cli_233_20261123_143818/`
4/4 通过、无跳过；四个标志、station mode、ratio 和 gain delta
经独立查询均恢复到测试前值，nonvol 文件中的 station mode、ratio 和
gain delta 也已核对。全树 dry run 326/326，RobotCode
151 文件、0 errors、17 warnings、27 hints。测试范围为 SET/GET，
不包含 legacy RLSP 精度测量。

### ALIGNMENT 全量实机运行和脚本复核（2026-11-23）

用户确认 `.233` 可重启并重新配置，台架条件就绪；ALN-007 的人工
RLSP 测量和用例 6 按用户要求不执行。本轮其余 **100 个用例最终均被
Robot 报为通过**，但不能称为 101/101 全部通过；进一步检查命令日志
发现其中存在假通过，详见下方。

| 结果目录 | 范围和结果 |
| --- | --- |
| `result/alignment_001_006_233_20261123_144518/` | 001～004 共 43/43、005 前 15 项通过；005-16 执行约 13 s 后收到中断信号，输出误报等待 prompt 超时；exit-on-failure 阻止后续写入，006 的 17 项被标为失败但并未执行 |
| `result/alignment_005_resume_006_233_20261123_152924/` | 005 的 16～17 项 2/2 通过；006 全部 17/17 通过 |
| `result/alignment_007_no_manual_233_20261123_154427/` | 007 前 5 项 5/5 通过；第 6 项未选择、未执行 |
| `result/alignment_008_015_233_20261123_154506/` | 008～015 共 18/18 通过 |

测试后独立查询：DS1 ALIGNED、DS2/DS3/US1 UNALIGNED，eCM Operational，
工厂 offset 恢复为 13.5；lineup 和校准数据按测试流程已被更改，没有
额外执行标定恢复。日志可能含设备登录信息，分享前需脱敏。

**当时复核的问题**（修复状态见后续记录）：

1. `_ds_profile_case` 用 DS end frequency 作为 step-down start frequency。
   004 模板要求 1002000000，脚本写 1218000000；005/006 模板要求
   1002000000，脚本写 1098000000。用例也未核对 step-down 值。
2. 007 的原始 offset 正则不包含负号，`-1.5` 会被读成 `1.5` 并在 teardown
   写回；teardown 虽读取但不断言恢复值。本次原值是正数 13.5，已核对恢复。
3. 002～006 的 DS profile 和 spectrum 测试只断言少数频率/文本，未核对
   profile 功率、扩展上行范围及各 subband 模式等关键配置，可能假通过。
4. 002/003 的各阶段启动命令输出未断言，仅检查最终状态；旧状态已
   ALIGNED 时即使命令失败也可能通过。004～006 的 legacy RLSP SET 也
   未检查返回或读回。
5. 004～006 的 NAFE 用例将 ignore NP DS 标志置 1 后，若校准或断言失败，
   不会执行后续置 0 的步骤，可能把设备留在错误状态。

**进一步核对实机命令日志**：004-4、005-4、006-4 的三条 subband 设置
均返回 `path not found`、`failed to set`，各次 `commit` 均返回
`failed to apply local configuration`，之后 `show configuration` 的
本地配置均显示 `Total subbands 0`。但测试只检查少量频率字符串，三项
均被 Robot 标为 PASS，不能视为配置成功。003 的日志此前显示删除了三个
subband，004 开始时相应条目不存在；需要进一步确认正确的创建和提交
流程，不能仅凭本地配置推断设备最终运行态。

004～006 的 north 和 south profile 日志中，提交后的 step-index 0
频率与脚本所设值一致，但与模板的 1002000000 不一致。004～006 的
NAFE 日志均显示 `calib_nafe success`，并读回 ignore 标志为 0；上述
NAFE 恢复问题是失败路径风险，不是本轮发生的失败。

### ALIGNMENT 复核问题修复（2026-11-23）

- 002～006 的南北 DS profile 使用模板的 step-down 1002000000 Hz，
  并核对名称、起止频率、起止功率、step-down 频率和大小及 commit。
- 002/004～006 的 spectrum 核对六个频率、三个 subband、所需的
  exclusion 字段及 commit 返回；003 的 spectrum 增加 commit 断言。
  004～006 的 FDX 和 legacy RLSP 均核对 commit/SET 和两个端口读回。
  配置失败时同一 suite 的后续依赖步骤跳过，避免在错误 lineup 上标定。
- 007 原始 offset 改为保留完整字符串、校验有限数，并在 suite teardown
  写回后校验；本地模拟覆盖负数和恢复失败。NAFE 的 ignore 标志增加
  `FINALLY` 恢复及读回检查。002/003 的各 alignment 启动命令增加
  完成结果检查。
- 修复后 `.robot` 从生成器重新生成；本地单元测试 25/25，全树 dry run
  326/326，RobotCode 151 文件、0 errors、17 warnings、27 hints。

**Spectrum 台架前置条件及修复**：此前只读查询 `.233` 的运行态是
`Legacy_MidSplit_DS_1.2GHz`，扩展上行 0/0、subband 数量 0，而非之前
误述的 ALN-006 spectrum。003 本身会删除三个 subband；手册不推荐
`subband add`。用户明确选择允许使用该命令；手动探测三次添加后本地
配置显示索引 0/1/2，探测未 commit。002/004～006 脚本现会按缺少的
数量添加，添加前检查已有索引、拒绝超过三个且不删除多余条目；设置
后在 commit 前及之后检查各字段，任何失败都会阻止后续依赖步骤。

**修复后定向实机验证**：

- `result/alignment_profile_rlsp_fix_233_20261123/`：004～006 的南北
  profile 和 RLSP 共 9/9 通过；包含 step-down 1002000000 Hz、功率、
  profile 频率及两个端口 legacy RLSP 的读回检查。测试改变了 profile
  和 RLSP，最后保留 006 的 profile；未重启或执行标定。
- `result/alignment_spectrum_guard_233_20261123/`：只运行 004-4，按预期
  报 FAIL（当前 subband 数量为 0）；实际只读了 `show configuration`，
  已退出 spectrum view，未发送设置或 commit。随后独立查询运行态仍为
  `Legacy_MidSplit_DS_1.2GHz`，subband 数量 0。这是前置条件检查的
  预期失败，不是 spectrum 配置成功；该记录产生于用户批准添加之前。
- `result/alignment_spectrum_add_233_20261123/`：004-4、005-4、006-4
  依次 3/3 通过。004 从 0 条开始实际添加三条 `bidi`，三个测试的
  SET、commit 以及 commit 前后的本地字段检查均通过。测试后独立查询
  运行态为 006 的 108～396 MHz 扩展上行、3 个 subband
  `[1,1,1]`、383～396 MHz 排除（DS PASS_OTHER / US EXCLUDED）。
  此次没有重启或运行标定；需要完整重跑才能判定整个 ALIGNMENT。

### ALN-007 标定日志关联修复（2026-11-23）

007-3 在启动 legacy US 标定前记录 journald cursor，成功后立即读取该
cursor 之后的 `sc_alignment` JSON 日志，要求恰好一条 `ExecutePostUs1`
的 eCM 数据记录，并保存给 007-4。007-4 断言 `isCmOperational=1`，
再检查同一条记录的功率窗口；缺少、重复或无法解析日志、标定失败、
没有执行 007-3 等均不能通过。运行时仍要求台架上没有并发标定。

首次定向实机运行 `result/aln007_journal_fix_233_20261123/` 中，设备
在交互终端为 JSON 加了颜色，007-3 正确报错，007-4 被 exit-on-failure
阻止；offset 已恢复。加入 `SYSTEMD_COLORS=0` 后，
`result/aln007_journal_fix_retry_233_20261123/` 的 007-1～4 **4/4
通过**。本次记录 `isCmOperational=1`，两路 TX power 均为
29.9794 dBmV，窗口为 17.25～52.75 dBmV。实测后独立核对 offset
13.5、eCM Operational、JXP tilt 3（测试前也是 3）；实际标定可能改变
其他标定数据。没有执行需要人工偏差的 007-6。

本地 26/26 通过，覆盖旧日志、非 Operational、多条日志、无效 cursor、
日志读取和标定失败；全树 dry run 326/326，RobotCode 151 文件、
0 errors、17 warnings、27 hints。


## CUST_FACING

### CF-001 — Sanity Check：内置修正脚本，从 /data/Sanity_test 运行（2026-12-04）

**为什么改**：固件 `/usr/bin/amp-gnmi-check.sh` 里的检查在当前固件上是错的——脚本把 gNMI 树的
叶子数写死了，与 DUT 的实际回答不符（`CF_FAILURE_DETAILS.md`：north-port-monitor-status
期望 5、DUT 7；rf-components 期望 14、DUT 16）。修正脚本是
`/home/ian/2_work/AMP/sanity_test/` 里的 4 个文件，测试方式是把它们放到板子
`/data/Sanity_test/` 再执行 `./amp-gnmi-check_fix.sh`。

**改了什么**：

| 位置 | 内容 |
| --- | --- |
| `resource/Sanity_test/`（新增） | 修正脚本：`amp-gnmi-check_fix.sh`、`test-alignment_fix.sh`、`test-port-status_fix.sh` 与 `AMP/sanity_test` 逐字节相同（rf-components 是用户 16:01 给的修正版）；`test-ds-us-profiles_fix.sh` 是 2026-12-04 新写的，见下 |
| `lib/Viper/ViperSSH.py` | 新增 `Write File` / `Write Local File`：内容以 base64 放在 here-document 里，经 ROOT 会话写到 DUT 上的临时名；读回 base64 与发出的逐字符一致后才 `chmod` + `mv` 到目标名，不一致就删临时文件并失败，目标文件保持原样。`_read_until` 加了可选的 marker：多行脚本每执行完一行都会出一次提示符，不能拿第一个提示符结束读取，结束条件是「输出里出现 `IT_END_<数字>`（数字来自 `$RANDOM`，命令回显里只会有 `$RANDOM`，不会有数字）且末尾是提示符」。`_cmd_recv` 加了 `send_all`（用 `sendall`，`send` 会丢掉窗口放不下的部分）。回读只取纯 base64 的行，并先去掉终端加在输出前的转义序列 |
| `resource/Common/IT_Common.resource` | 新增 `IT COMMON - Write Sanity Fix Script On Dut`：把 `resource/Sanity_test/<name>` 写到 `/data/Sanity_test/<name>`，mode 755 |
| `IT/_generator/sheet_cust_facing.py`（CF-001 spec） | 用例步骤改为：等 alignment 结束 → `mkdir -p /data/Sanity_test` → 逐个写 5 个脚本 → `cd /data/Sanity_test && ./amp-gnmi-check_fix.sh` → 校验汇总。新增断言 `Total = 15`（入口 source 8 个文件，少一个就少跑检查而不报错）；tags 加 `WRITE` |

**`test-ds-us-profiles_fix.sh`（2026-12-04 新写）**：照着板上 `/usr/bin/test-ds-us-profiles.sh`
（`cat` 出来读过的）改的，入口脚本相应改了一行
（`source "$script_dir/test-ds-us-profiles.sh"` →
`source "$script_dir_fix/test-ds-us-profiles_fix.sh"`）。固件那版的问题和这里的改法：

| 固件那版 | 这里 |
| --- | --- |
| 形状规则 `(length == 1) and (.[0] \| length == 2)`，把 `step` 算进顶层键 | 只检查 `ds-port-configuration`（两个端口、各 6 个字段），不数顶层键：这版固件上 `/ds-profile/step[step-index=*]` 和 `/ds-profile/oob[oob-index=*]` 都是 `NotFound`，容器里只有 `ds-port-configuration` |
| 单独 GET `//ds-profile/step[step-index=0]`，SET 里固定带 step 的两条 | 树里有几项 step / oob 就原样写回几项（SET 仍是一次原子请求，带上容器里所有路径）；没有就只发端口的 5 条 |
| 回读用 jq 里 `==` 比浮点（`47.400001525878906 == 47.4` → false） | 用 awk 带 0.001 容差比 |
| `$($cmd_str)` 会分词并做通配（路径里有 `[` `]`） | 直接 `"${cmd[@]}"`，`--timeout` 和 `5s` 分成两个元素 |
| 失败时在 restore 之前 `return 1`，板上留着改过的值 | SET 没被确认、回读不符、成功，三条路都先把原值写回再判 |

离线用一个假 `gnmic`（get / set 读写一份 JSON 状态、float 按 float32 存）跑过：没有 step/oob、
有 step、有 step+oob 三种树两种检查都通过且状态还原；SET 被拒、SET 被确认但没生效两种情况
都失败且状态还原；`ds-port-configuration` 只有北口时形状规则失败。

5 个脚本的 sha256：

| 文件 | sha256 |
| --- | --- |
| `amp-gnmi-check_fix.sh` | `86375060c40b9d0a5e93d69ea7126cf1c4730fe95bb8d5bd94c6f829a58dcd6c`（2026-12-04 改了一行 source） |
| `test-alignment_fix.sh` | `befa9222545bc32e5e757082b5db7d18a8b7f80650cee13974f950ff1395f27e` |
| `test-ds-us-profiles_fix.sh` | `522d3c30caecdff245e03a4882950fd5a84773dd279fd5d7bc0e5e1f9276c15d`（2026-12-04 新写） |
| `test-port-status_fix.sh` | `6fadf4a58578f9b2d5bbf0666f034db23cd23a218e4e0195a2d1202eee649185` |
| `test-rf-components_fix.sh` | `d83a4e4dd365444f7828614b73673eef5925dfb1eb1a348f7155ed9674afbe6e`（2026-12-04 16:01 用户提供的修正版：按 CAMP-2540 之后的树写，17 个顶层叶子，衰减走 `ds-output-port-atten[port=<PORT>]/attenuation-db`） |

**离线验证**（本轮没有连 DUT：本次会话里 tether 没有配置目标，报
`--once requires a target`；台架上当时还有别的用例在跑
`result/run_20261204_144808_CF016_retest`）：

- `robot --dryrun` 全树 323 tests / 300 passed / 0 failed / 23 skipped，与改前一致；
- `robotcode analyze code` 143 files / 0 errors / 23 warnings / 31 hints，与改前一致；
- 写文件的逻辑在本地用一个真实 bash + 真实 PTY 顶替 DUT 的 ROOT 会话跑通（`TERM=dumb`/0×0、
  `TERM=xterm`/24×80、`TERM=vt100`/40×132 三种终端各 125 次写入、共 375 次，0 次失败）：
  4 个脚本逐字节一致且 mode 755；10 KB 二进制（没有结尾换行，含 `\r\n`、引号、`$`、反引号）
  一致；空文件一致；传输被截断、板上没有 `base64`、目标目录不存在三种情况都按预期失败，
  不留临时文件，原有文件不被覆盖。

**实机结果**（DUT `2001:50:7:34:d06c:6155:b4ff:cac5`，SW `00.04.008-20261203112406`）：

| 运行 | 汇总 | 用时 | 说明 |
| --- | --- | --- | --- |
| `run_20261204_113507_CUST_FACING`（改之前） | 11 过 4 失败 | 124 s | 固件 `/usr/bin/amp-gnmi-check.sh` |
| `run_20261204_152414_CF001_retest` | 13 过 2 失败 | 162 s | 第一版修正脚本 |
| `run_20261204_160206_CF001_retest2` | 14 过 1 失败 | 164 s | 用户 16:01 给的 `test-rf-components_fix.sh` 修正版 |
| `run_20261204_165040_CF001_retest3` | 14 过 1 失败 | 169 s | 新写的 `test-ds-us-profiles_fix.sh`：DS / US 两项通过，失败项换成了 `test_SoftwareUpgradeStatus_Get` |
| `run_20261204_172851_CF001_retest4` | 14 过 1 失败 | 235 s | 手动重启之后跑的，但**跑在另一台板子上**（见下）：失败项是 `test_RF_Components_GetSetGet`，这台的 `/rf-components` 有 18 个顶层键 |

- 套件这一侧按预期工作：`mkdir -p /data/Sanity_test` → 5 个脚本逐个写入（日志里每个都是
  `IT_WRITE_RC=0` / `IT_MOVE_RC=0`，即回读与发出的内容逐字符一致后才 `mv` 到位）→
  `cd /data/Sanity_test && ./amp-gnmi-check_fix.sh`。板子上有 `base64`，写入只依赖它这一点已确认。
- 第一版修正脚本把 `NorthPortMonitorStatus` 和 `SpectrumAllocation` 变成了通过（后者树上是
  7 个顶层叶子；11:35 那轮有 `frequency-exclusions`，是 8 个），`RF_Components` 仍然失败：
  脚本按 16 个顶层叶子 + `ds-output-attenuation-db` 写的，这版固件是 17 个叶子 +
  `ds-output-port-atten[port=AMP_PORT_MAIN]/attenuation-db`（User Guide 9 也是这个路径）。
- 用户给的 rf-components 修正版把 `RF_Components` 变成了通过（`PORT: AMP_PORT_MAIN`、
  `EXISTING: 6.5`、`NEW: 7.5`、`UPDATED: 7.5`、`COMPARE: true`、`RESTORE: … -> 6.5 (status=0)`）。
- 新写的 ds/us 修正版把 `DownStreamProfile` 和 `UpStreamProfile` 变成了通过
  （`EXTRA UPDATES: 0`、`EXISTING: … max=45`、`NEW: 46.0`、`COMPARE: updated=46 expected=46.0 -> true`、
  `RESTORE JQ: true`；US 是 `EXISTING: 6`、`NEW: 7.0`、`COMPARE: updated=7 expected=7.0 -> true`）。
  跑完只读核对过板上状态：ds-profile 北口 max 45 / min 36.79999923706055、us-profile 北口
  rlsp 6、rf-components 衰减 6.5，都回到原值。
- retest3 剩下的 1 项失败与修正脚本无关：`test_SoftwareUpgradeStatus_Get` 来自固件
  `/usr/bin/test-upgrade.sh`，规则是 `(length == 2) or (length == 1 and .[0]."is-active" == true)`，
  而板上当时只有 `Viper_LE-CAMP-00.04.008-20261203112406-PROD.img` 一份镜像，
  `is-active: false`、`is-next-active: false`、`status: VALID`（16:54 只读复核仍是这样）。
  16:02 那轮同一份镜像还是 `is-active: true`，中间是另一个会话 16:28–16:49 跑的
  `run_20261204_162839_CF051_retest`（它一直在轮询和驱动 software-upgrade-status：
  16:34:39 `UPDATE_PUSH_ONLY` 之后每次读到的 `is-active` 都是 false，`UPDATE_ACTIVATE` 只把它
  标成 `is-next-active`，`UPDATE_DEACTIVATE` 又清掉，`UPDATE_ROLL_BACK` 被拒
  `internal set failed: Unsupported updateType`；CF-050 的 teardown 不还原）。
- **17:25 手动重启**（一次性套件 `/tmp/manual_reboot.robot`，用项目自己的
  `IT COMMON - Reboot The Dut And Wait For It`）：boot id
  `9931d594-…` → `cf3398ac-…`，uptime 1521 s → 175 s，重启后那份 00.04.008 变成
  `is-active: true`，升级状态恢复正常。一次性套件没有放进仓库。
- **retest4 跑在了另一台板子上**：重启后的读数（17:28:51）还是老那台
  （MAC `a4:01:de:2f:4b:3f`、SN `SCMLSA2603003A`、00.04.008），而 CF-001 开始后（17:29:04 起）
  同一个台架地址后面换成了另一台：MAC `98:2c:c6:6c:87:8b`、SN `SCMLSC2636001B`、
  `SW_VERSION=00.04.707`（镜像 `00.04.707ER1-20261203082333` 不 active、
  `00.04.707-20261203094447` active）。所以 retest4 不能证明老那台重启后 CF-001 的结果。
- 这台新板子上 14 过 1 失败，失败的是 `test_RF_Components_GetSetGet`：这里的 `/rf-components`
  有 **18** 个顶层键，比 00.04.008 多了标量 `ds-output-attenuation-db`（7.5），同时也有
  `ds-output-port-atten`；rf-components 修正脚本写死 17 个键，所以 `JQ: false`。
  其余检查（alignment、DS / US profile、port-status、spectrum、upgrade-status）在这台都通过。

**待定**：
1. CF-001 要对着哪台板子跑：老那台（`SCMLSA2603003A` / 00.04.008，重启后升级状态已恢复）还是
   新换上来的这台（`SCMLSC2636001B` / 00.04.707）。
2. rf-components 修正脚本要不要两种树都认（17 个键没有标量 / 18 个键有标量），get-set-get 统一走
   `ds-output-port-atten[port=<PORT>]/attenuation-db`（两版都有）。

### CF-001 ~ CF-006 — CUST_FACING | Sanity Check 与 System & Basic Configuration（2026-11-26）

**测试项目的目的**：这一组是模板 CUST_FACING 表里的六项。CF-001 是出厂自检
脚本 `/usr/bin/amp-gnmi-check.sh`；CF-002 是用默认账号登录并检查三层 shell 的
提示符（Comcast CLI / Linux shell / Broadcom AMPHAL，以及三个 Broadcom CLI
wrapper）；CF-003 是固件升级之后配置文件的迁移；CF-004 是恢复出厂之后
`sc_nonvol` 里剩下什么、DUT 能不能完成 init；CF-005 是开机三分钟后 syslog
备份有没有出现；CF-006 是出厂文件、非易失文件和 Broadcom EC PNM 统计。

**这一轮的依据**：模板每一行的 LOG FILE 列里存着台架上跑过的真实会话录屏，
`IT/README.md` 指向的旧结果目录里也有 2026-11-18 的真实命令记录，所以这一轮
不再猜输出格式，断言里的文字全部照着录屏和日志写：

- 自检脚本的汇总行是 `Total: 15; Run: 15; Passed: 15; Failed: 0`，每条检查
  单独一行 `[PASS] - <name>` / `[FAIL] - <name>`（模板 CF-001 的录屏是
  `Passed: 15; Failed: 0`）；
- clish 提示符是 `[<MAC>]FDX-AMP>$ `，MAC 每台机器不同（台架上见过
  `78:b3:9f:5c:a0:ef`、`a4:01:de:93:02:95`、`02:10:18:75:48:6a`），所以按
  结尾匹配；Linux shell 是 `bash-3.2#`，AMPHAL 是 `hal>`，三个 wrapper 分别是
  `brcmsystem>` / `hal>` / `brcmupgrade>`；
- 配置文件的版本号在 `header` 里面（`"header": {"hal_version": ..., "version": 9}`），
  **不是顶层字段**；
- EC PNM 的回答是单独一行 `SUCCESS`，后面跟一行 `=======`；
- `sc_cli factory_default` 会让 DUT 自己重启（模板 CF-004 的录屏里是
  `Rebooting.` 然后重启），`restore factory config` 同样会自己重启。

**这一轮改了什么（逐项）**：

| 项 | 原来 | 现在 |
| --- | --- | --- |
| CF-001 | `Should Not Be Equal ${out} ${EMPTY}`（对值什么也没说）；`Should Contain ${out} Failed: 0`（只找这个词，不是模板要的「all test pass」）；脚本的明细行和汇总数字没有互相核对 | 解析汇总行的四个数字并按数值比较：`Failed = 0`、`Run = Total`、`Passed = Total`；另外断言没有 `[FAIL]` 行、`[PASS]` 行数等于 `Total`（脚本的明细与汇总必须一致）；保留「等到没有 alignment 在跑」的前置（脚本读 alignment 状态），超时 300 s；脚本本身给 600 s（录屏里 15 条检查用了 234 s） |
| CF-002 | 只查 `FDX-AMP>$`（没查 MAC 前缀，也没查默认账号）；Linux shell 用 ROOT 会话跑 `uname -a`，**没有执行模板的 `debug shell`**；HAL 用 `Run Clish Command And Return Buffer debug hal prompt=hal>`——这个公共 keyword 不做空行 nudge，所以 `hal>` 根本不会出现（2026-11-18 的台架日志里 `debug hal` 之后只有 banner，没有 `hal>`），断言必然失败；三个 wrapper 只 `ls -l` 查了 socket 在不在，**一个都没有进去过** | 四个用例：用例 1 先断言 `${SSH_DUT_IT}` 的用户名是 `amp_admin`（模板的默认账号），再查 clish 提示符的形状（以 `[` 开头、以 `FDX-AMP>$` 结尾，MAC 不写死）；用例 2 在 clish 上真的执行 `debug shell`，断言 `bash-3.2#`，再 `exit` 回到 clish；用例 3 `debug hal` 后断言 banner 三行 + 断言 clish 提示符**已经不在**，再用空行 nudge 让 `hal>` 出来，最后 `\x04` 退出并断言 `Exiting ...` 和 clish 提示符回来；用例 4 三个 wrapper 各用 one-shot 形式 `cliwrapper_client -c '' -s <sock> -t 2000` 进入一次，断言 banner 和各自的提示符 |
| CF-003 | 版本比较用 `json.get('version')`（顶层），而版本在 `header` 里 → 两边都是 `None`，`Should Be Equal None None` **恒过**（假通过）；ampapp 用例算出了 `${current_version}` 却**没有任何断言**用它；模板要的「data fields」完全没有断言；模板的参照物 `/card0/amp/sc_amp_cfg.json` 的 RFB_DFT 段脚本里根本没读 | 三个用例：RF board 的版本（live / `.default` / RFB_DFT 三者相等）、RF board 的字段（live 与 `.default` 都要带 RFB_DFT 的字段）、AMP 的版本与字段（live 与 `/card0/amp/ampapp_data.json.default` 比）；版本从 `header.version` 取，取不到就报「这个文件没有版本号」；字段用一条不带任何转义的正则从 JSON 文本里收集所有层级的字段名，比较「参照物有的字段目标文件必须有」（值不比：跑着的配置里是台架的实时值）；参照物没有 RFB_DFT 段时用例失败，并把该文件实际的段名打进日志。**2026-12-07 按用户口径改掉**：这一项只比 version（RF board 三份一组、AMP 两份一组，共两个用例），字段名比对和 `_field_names()` 删除 |
| CF-004 | 只跑 `sc_cli factory_default` 然后 `ls`；断言是 `Should Contain s2p_files` / `Should Contain s2pm5d` / `Should Not Contain ampapp_data.json` / `Should Not Contain rfboard_data.json`——**后两条与台架事实相反**（模板自己的录屏里恢复出厂重启之后 nonvol 里还有 ampapp_data.json、rfboard_data.json、sc_amp_cfg.json、cfgm5d、sc_logd.conf、ssh/、users/ 等一堆文件），必然失败；没有证明 DUT 真的重启过，也没有证明 init 完成了；**擦掉的配置没有恢复** | **2026-12-09 按用户口径重写（单用例）**：先把 `/mnt/sc_nonvol` 备份到 `/mnt/sc_factory/cf004_backup`（跨重启不丢），跑 `sc_cli factory_default`（本固件命令不重启、只 reload，所以用 `Run Keyword And Ignore Error` 防别的固件直接重启断会话）；**紧跟命令**列 `/mnt/sc_nonvol`，断言 `s2p_files` 与 `s2pm5d` 都在（用户确认：检查"存在"，不是"只剩这两个"——实测 factory_default 后目录有 27 项，init/服务会重写配置文件，模板的「只剩两个」与实机不符，其余条目打进日志）；再等 rfboard 默认配置生效、自己重启 DUT，用 `show version` 证明 init 完成；**teardown** 里等 DUT 回来、把备份写回 `/mnt/sc_nonvol` 并删掉备份目录、再重启让配置回运行系统 |
| CF-005 | `Should Not Be Equal ${size} 0`：size 是字符串，`"0"` 和 `0` 是两个不同的值，所以这条**恒过**（假通过）；没有证明这个备份是本次开机产生的；台架前提（恢复出厂 + 重启）没有写进用例 | **2026-12-10 按用户口径重写**：套件自己 `Reboot The Dut And Wait For It`（不再依赖台架前提，去掉 `bench=True`），重启后读开机时间（`date +%s` 减 uptime），等 `/mnt/sc_nonvol/syslog_backup.tar.1.gz`（300 s，覆盖模板说的三分钟），断言文件非空（按数值比）；再读文件 mtime（`ls --time-style=+%s`，**DUT 的 BusyBox ls 不支持该选项**，实测走 `stat -c %Y` fallback 成功），断言 mtime 不早于开机时间 → 这个备份确实是本次重启产生的 |
| CF-006 | 出厂文件是一条 `ls -l` 五个文件加 `Should Not Contain No such file`（只说「至少缺一个」，说不出缺哪个）；1.8G 的三个文件只 Log，没有断言；nonvol 文件同样是一条 `ls -l` 加一句 `No such file`；EC PNM **一条断言都没有**，只 Log 了输出 | 用例 1：五个 1.2G 必选文件**逐个**检查（存在 + 大小 > 0）；1.8G 的三个文件按「这台机器支不支持 1.8G」决定是否必检，判据取自 DUT 自己的 s2p 文件名里有没有 `1p8G`；用例 2：四个 nonvol 配置文件逐个检查（存在 + 非空），`s2p_files` 是目录，单独用 `ls -l` 检查（`Wait For File On Dut` 的正则只认普通文件）；用例 3：EC PNM 命令断言回答里有**一整行** `SUCCESS`（按整行比，避免把错误消息里的 success 当成通过）；用例 4：用 marker 文件比较，证明命令确实在 DUT 上留下了结果文件。**2026-12-10 按命令语义重写用例 4**：brcmhal 收到 `/ec_pnm_stats 6 0`（type=6、subband=0）后在 `/tmp/` 生成 `ec_pnm_stats_output_sb<subband>_type<type>.dat.hex`（`libsc_amphal_api.cpp` 的命名规则），实测文件为 `/tmp/ec_pnm_stats_output_sb0_type6.dat.hex`（6735 字节，内容 `StatType:6 / NumBins:956 / StartFreq:107949050 / 0xe8e1 / 0xe906 / ...` 每行一个 hex 数值）；改为直接 `Wait For File On Dut` 断言该文件存在 + 非空 + 首行 `StatType:6` + 其余数据行都是 `0x` 前缀的十六进制数（不再用 marker 找"任何新文件"） |

**清掉的死代码**：模块里的 `_file_case()` 辅助函数从一开始就没有被任何用例调用
（CF-006 当时是把文件检查内联写死的），这一轮把它删掉，文件检查统一走
`_file_is_there()` / `_version_of()` / `_field_names()` 三个真正被用到的辅助函数。

**发现的、和模板/手册/实机对不上的地方（都写在套件里，没有绕过去）**：

1. **CF-004 的「only s2p_files and s2pm5d」与实机不符**。模板自己的录屏里，
   `sc_cli factory_default && sync && reboot -f` 之后 `/mnt/sc_nonvol` 里还有
   agc_data.json、ampapp_data.json、rfboard_data.json、sc_amp_cfg.json、
   cfgm5d、sc_logd.conf、ssh/、users/ 等几十项——init 会把配置文件重新写回来。
   套件断言模板点名的那两项（`s2p_files`、`s2pm5d`）都在，并把「目录里还有
   什么」原样打进日志，同时在 [Documentation] 里写明这处差异。
2. **CF-002 的 AMPHAL 提示符**：手册说进去就是 `hal>`，2026-11-18 台架日志里
   `debug hal` 之后只有 banner（`Trying to connect... / Connected. /
   Press Ctrl-D to exit`），没有 `hal>`；`IT_DUT_REFERENCE.md` 说要空行 nudge
   之后提示符才出来。套件照这个事实写：读 buffer（不等待提示符）→ 断言 banner
   → 断言 clish 提示符已经不在 → 空行 nudge → 断言 `hal>` → `\x04` 退出。
3. **三个 wrapper 的交互式进入没法用现有公共 keyword 自动化**：公共 keyword
   都是在「会话正停在提示符上」的前提下写的，没有一个能往一个不在提示符上的
   会话里写数据（交互式 wrapper 会一直等输入）。套件改用 one-shot 形式
   （`cliwrapper_client -c '' -s <sock> -t 2000`），它自己会连、会打印提示符、
   会退出；模板要求的「Ctrl+D 退出每个 wrapper」由 HAL 那个用例覆盖
   （`debug hal` → `\x04` → `Exiting ...`）。
4. **`IT_DUT_REFERENCE.md` 里「`/card0/...` 不存在」这一行与实测矛盾**：模板
   录屏里 `/card0/amp/ampapp_data.json.default` 存在（4496 字节），
   `IT_PROGRESS.md` 的 ASC-002 一节也确认它在。CF-003 要用
   `/card0/amp/sc_amp_cfg.json` 的 RFB_DFT 段当参照物，所以这一行需要更正。
5. **EC PNM 的结果文件在哪没有人记录**：User Guide 10.1 说「从 shell log 里能
   看到文件保存在哪」，但模板录屏、`IT_DUT_REFERENCE.md` 都没有记下文件名。
   套件在 `/tmp`、`/root`、`/var/tmp` 里用 marker 文件比较去找，找不到就失败并
   报出找过哪些目录——**这是本组最需要上台架确认的一条**。
6. **CF-001 的自检脚本在台架单元上本来就报 4~5 条 FAIL**（2026-11-18 的日志：
   `Failed: 5` / `Failed: 4`，失败的是 `test_AmpAlignment_Full`、
   `test_DownStreamProfile_GetSetGet`、`test_NorthPortMonitorStatus_Get`、
   `test_RF_Components_GetSetGet`、`test_SpectrumAllocation_Get`），跟
   `IT_DUT_REFERENCE.md` 里「这个固件没有的东西」对得上。套件照模板断言
   「全过」，所以**这一项在当前台架单元上会红**，失败信息里列出是哪几条。

**这一轮没有做的**：

- 没有连 DUT：只做了文档复核、dry run 和静态检查，没有跑过一次真实会话，
  上面凡是写「实测」的依据都来自模板 LOG FILE 列的录屏和 2026-11-18 的旧结果
  日志（固件 00.04.006 / 00.04.006ER3）。
- 没有改 `IT/README.md`：CF-004、CF-005 继续带 `BENCH`（理由不变），CF-003
  是只读的、没有 `BENCH`，但它的前提是「DUT 刚升级过固件」，这一点写在用例的
  [Documentation] 里；`IT/README.md` 的「台架前置」表里是否要把 CF-003 加进去，
  请协调者定。
- 没有往 `resource/Common/IT_Common.resource` 里加 keyword：本组没有需要新
  keyword 的地方。**但如果要做一个真正的「逐路径」字段比较（现在比的是字段名
  集合，不是路径），需要一个新 keyword**，例如
  `IT COMMON - Dict Should Carry Fields Of`，请协调者决定要不要加。

**结果**：`IT/CUST_FACING/CF-001`、`CF-002`、`CF-003`、`CF-004`、`CF-005`、
`CF-006` 六个套件重新生成（源文件 `IT/_generator/sheet_cust_facing.py`，生成
输出 `IT/CUST_FACING/<ID>/#<ID>.robot`，没有手改生成文件），共 15 个用例；
`robot --dryrun` 15/15 通过；`robotcode analyze code` 本组 6 个文件
**0 error / 0 warning / 0 hint**（全树 158 files、0 errors、26 warnings、
27 hints，其中 9 条 warning 来自别组的 `CF-017`，13 条来自 `IT_Env.resource`，
4 条来自 `IT_Common.resource`，都不是本组）。

### CF-007 ~ CF-015 — CUST_FACING | Comcast CLI（2026-11-26）

**测试项目的目的**：这一组是模板 CUST_FACING 表里的 "Comcast CLI" 九项，
即客户用的 clish 命令树：`show version`（3.1）、north/south 的 ds-profile
（3.2）、north/south 的 us-profile（3.3）、spectrum 与 frequency-exclusion
（3.4）、reboot（3.5）和 rf-components（3.6）。除 CF-007 和 CF-014 外，每一项
都是「先配置 DUT，再在两个地方查结果」：HAL（`cliwrapper_client -s
/tmp/brcmhal.sock -c north|south|spectrum`）和 nonvol
（`/mnt/sc_nonvol/ampapp_data.json`）。

**这一轮的依据**：模板每一行的 LOG FILE 列里存着台架上跑过的真实会话录屏，
里面有 clish 的**逐字输出**、HAL 的 JSON 和 `ampapp_data.json` 的片段。所以这一轮
不再猜命令的措辞：断言里的字段名、命令的返回值和数值全部照着那份录屏写。
例如 ds-profile 的 `show configuration` 的真实格式是

```
 name                           Profile-3
 start-power                    31.80           dBmV
 Total step                     1
 step-index:0 size-db           3.20            dBmV
 step-index:0 start-freq        1002000002      Hz
 Total oob                      0
```

spectrum 视图是 `ds-start-freq` / `Total subbands` / `subBand:0 mode "ds"` /
`Total frequency exclusions` / `Freq-Exclusion:0 start-hz` 这一套键，
`show rf-components` 是 `ds-output-eq-db 11.70 dB` 与
`ds-output-port-atten main 2.00 dB` 两种列宽。断言用
`IT COMMON - Get Clish Field` / `Clish Number Should Equal`（字段与 2 个以上空
格对齐的行）读字段，用 `IT COMMON - Get Dict Field` 读 HAL 与 JSON 的嵌套结构。

**这一轮改了什么（逐项）**：

| 项 | 原来 | 现在 |
| --- | --- | --- |
| CF-007 | `show version` 只查 6 个字段名；`show version details` 只断言 `Should Not Be Equal ${out} ${EMPTY}` | 两个用例都查字段值：6 个字段非空、软件版本号有版本格式、组件个数是数字；details 用例另外数 `Component Name` / `Model Number` / `Serial Number` 的条数并与 `Number Of Components` 对齐，并查 `Applications:` / `Libraries:` |
| CF-008 | 只做了一半的流程（没有 step-down remove/add、没有 OOB），断言只是 `Should Contain`，JSON 只查了「文件里有 north_port_configuration 这个键」 | **2026-12-10 按用户口径改为**：模板的 step-down replace（remove 0 / add）与 OOB add/remove 段**不做**，只保留基础配置（name/频率/功率/step-down 0 → commit），然后 HAL 与 `ampapp_data.json` 里逐个比对 PSD 描述符（description / 起止频率 / 起止功率 / step_down_descriptors[0] = 设置值 1001000001/3.0 / oob_descriptors 为空）；north profile 保持配置不恢复（CF-009 读它做双端口对齐） |
| CF-009 | 同上，而且**南口的 commit 在台架上本来就是失败的** | **2026-12-10 同 CF-008 口径**：模板的 step-down replace / OOB add-remove 段**不做**；先把北口带到模板状态（AMP 写南口 profile 时会跟北口比较，north 用 mirror 不设 name），再配南口基础值（name/频率/功率/step-down → commit），HAL/JSON 查 `south_port_configuration` 的 **transmit** PSD 描述符（step[0] = 设置值 1001000001/3.0、oob 为空）；双口保持配置不恢复 |
| CF-010 / CF-011 | 只查了 clish 里出现过 `8.10` / `8.20` 这几个字符 | 断言 `rlsp is set from ... to ...`、`commit` 返回 `applied local configuration`、`show configuration` 里 rlsp 的**数值**；HAL 的 `target_receive_power_dbmv_per_6_4_mhz` 与 `ampapp_data.json` 里同一端口的同一字段都比；最后把 rlsp 写回原值并 commit |
| CF-012 | 只查了 `dsBeginHz` / `dsEndHz` 两个字符串 | 六个频率范围、三个 subband 的模式（`"ds"`）、`Total subbands`、`subband add bidi` / `subband remove 3` 的返回值、`commit` 的返回值都查；HAL 与 JSON 的六个频率、三个 `DownstreamOnly`、频段排除条数都查；结束时把频率、subband 数量与模式写回原值 |
| CF-013 | 只查了 clish 输出里有没有 `150000000` / `200000000` 两个字符 | 先删掉 DUT 上已有的频段排除（索引不重排，要按原索引 0..N-1 删），加模板的那一条并 commit，查 clish（`Freq-Exclusion:0 start-hz/end-hz/ds-fe-type/us-fe-type`）、HAL 与 JSON（`PassOtherDownstream` / `UpstreamInterference`）；第二条用例删掉它并 commit，确认三处都没有了；最后把 DUT 原有的排除加回来 |
| CF-014 | **根本没有重启**：只是把 `ampapp_data.json` 读了两遍，比了一个 `version` 字段 | 用 clish 的 `reset` 重启，用 boot ID 变化证明真的重启过，然后**只读三处（clish 5 视图 + JSON 三段 + HAL 三块），断言三接口互相一致**（2026-12-02 重写）：文件==HAL 用新增的 `IT COMMON - Dicts Should Match Numerically`（文件与 HAL 浮点序列化精度不同，31.8 vs 31.799999237060547，按字段四舍五入 2 位）；clish 的 ds-profile name/起止频率/起止功率、us-profile rlsp、spectrum 六频率+subband/排除数 == 文件对应字段。**不读重启前**——HAL 在启动时才加载 non-vol（User Guide 3.5 commit 说明），重启前不一致是预期行为 |
| CF-015 | 只 `Should Not Be Empty`，没有真正 set 任何一个值 | 四个用例：clish 列出全部 rf-component；`sc_rfboard_cli get_pa_current/get_attenuation/get_var_tilt` 列出 8 个衰减器、3 个 PA、5 个均衡器；第三个用例 set 模板里被固件拒绝的两个分量（north-afe-atten、ds-output-atten），断言的是**模板的期望**（回答里不能带 `Failed to get the active configuration of ...`），所以在本版固件上这一条是红的；第四个用例 set 其余九个分量，逐个断言返回值与 `show rf-components` 的读回值，并核对 `rfboard_data.json` 的六个字段；两个用例都在 `FINALLY` 里把 RF board 的值写回 |

**发现的、和模板对不上的地方（都在套件里写明，没有绕过去）**：

1. **写南口 ds-profile 时 AMP 会跟北口比较**。模板 LOG FILE 里 CF-009 的前两次
   `commit` 都失败：`failed RfiUtil::compareDsProfile: try configuring NorthPort
   DsProfile first`，第三次（step-down 和 OOB 都跟北口一致之后）才
   `applied local configuration`。所以 CF-009 的用例必须先把北口带到同样的
   频率/功率/step-down/OOB，北口那几次 commit 是必要的准备动作，不是多余步骤。
2. **`north-afe-atten` 和 `ds-output-atten` 这两个 set 在固件上被拒绝**，回答是
   `Failed to get the active configuration of north-afe-attenuation-db` /
   `... ds-output-attenuation-db`。模板的 Expected Output 写的是「Successfully
   show and set all CLISH-supported rf-components」，所以期望是这两个 set 成功。
   按「不改变期望以制造通过」这条规矩，套件断言的是**模板的期望**：回答里不能带
   那句拒绝的话。结论是**这一条用例在本版固件上是红的**——这正是要留给台架的信号，
   不是把它写成绿的。为了不让这一条把其余九个分量一起带走，九个分量拆成自己的
   用例（第九条），那条是绿的。拒绝的事实写在 suite 的 [Documentation]、用例的
   [Documentation] 和这里，固件上是否真的拒绝这两个 set 仍是待实机确认的问题。
3. **volatile 字段的读回显示的是非 volatile 的值**：模板录屏里设完
   `ds-output-eq-volatile 9.9` 之后，`show rf-components` 的
   `ds-output-eq-volatile-db` 仍然是 `10.10`。套件按实机行为断言（并在代码里
   注明原因）。
4. **频段排除的索引不重排**（ALN-003/ALN-005 已经记过）：模板的
   `remove freq-exclusion 0` 只有在列表本来是空的时候才删掉刚加的那一条，所以
   CF-013 先清空再删。
5. **subband 少于 3 条时 `subband <n> <mode>` 会失败**（ALN 那边的记录：
   `path not found` / `failed to set`）。CF-012 先把三条 subband 补齐再设模式，
   并且拒绝在 DUT 的 subband 多于 3 条时删除任何一条。

**状态**（2026-11-30 实测）：CF-008~013 全部通过、CF-014 如实失败、CF-015 3/4，
逐项结果与运行目录见 `ALN_TEST_LOG.md` 的 CF 表。实测确认了下面几条：

- **CF-015 的两个 set 实机确实被拒**（原开放问题 7 关闭）：`north-afe-atten 10.5` /
  `ds-output-atten 10.5` 的回答都是 `Failed to get the active configuration of
  north-afe-attenuation-db / ds-output-attenuation-db`，与模板录屏逐字一致。
  根因在固件侧：CAMP-2540 把 YANG 的 `north-afe-attenuation-db` 等节点从 leaf
  改成带 index 的 list，amp-cli 的 `rfboard.sh` 仍用不带 index 的旧路径
  `gnmic get`（`IT_DUT_REFERENCE.md` 记的 `missing "index" key in map[]` 就是它），
  所以不是脚本问题——模板自己也判 PARTIAL PASS，User Guide 3.6 说明 Comcast CLI
  未完全支持 RF board。
- **CF-015-4 的恢复值格式是脚本问题，已修**（原开放问题 5 的一部分）：`show
  rf-components` 把衰减值打印成两位小数（`2.00`），而 ATTVALUE30/ATTVALUE 的
  PTYPE 只接受一位小数（且只能是 0/5），把 `2.00` 原样回填被 clish 拒绝
  （`Syntax error: Illegal parameter`）。修复：恢复前 `str(float(...))` 规范化
  （`2.00`→`2.0`、`8.00`→`8.0`、`31.50`→`31.5`；EQ/FLOAT 系如 `11.70`/`528.00`
  不受影响）。修复后 CF-015-4 通过；9 个分量已清回出厂值
  （`result/cf016_cleanup_run` 是清理记录）。
- **CF-014 重启持久性**（原开放问题 4 关闭）：2026-12-02 与台架确认语义——模板标题
  虽写 "identical to before the reboot"，但 User Guide 3.5 的 commit 说明
  （"saved in non-vol memory, please reboot to apply changes"）表明配置写
  non-vol、重启才生效，所以**只比重启后三接口一致，不读重启前**。旧版 before/after
  比对在 12-02 误报：north HAL `downstream_plus_interference_to_downstream_ratio_db`
  重启前 3.0 → 重启后 3.03515625（文件早已是 3.03515625，HAL 启动才加载）——这是
  残留 non-vol 值收敛，非配置丢失；与 11-30 的 `disable_dac` 同类。生成器已重写为
  `_config_cross_check()`（文件==HAL 数值比对 + clish 字段==文件），新增
  `IT COMMON - Dicts Should Match Numerically` 处理文件/HAL 浮点精度差异。
- **volatile 读回**（原开放问题 8 关闭）：实测设 10.5 后读回一致，CF-015-4 的
  volatile 读回断言通过。

**开放问题**：

1. **南口 profile 的比较到底比哪些字段**：CF-009 实测确认「频率、功率、step-down、
   OOB 一致即可提交，名字可以不同」；south 带 OOB 的 commit 固件会拒（与数据
   对齐无关，模板录屏同款），所以 CF-009 对 south 的 oob-add commit 容忍失败。
2. **OOB 列表必须为空**：CF-008/CF-009 的用例开头有一条前置断言（`Total oob`
   必须是 0）。实测两端口出厂都是 0；如果别的主机留下 OOB 条目，用例会以一条
   说清楚的断言失败，而不是默默删错条目。
3. **step-down 条目数大于 1 时的恢复**：仍没实测过。
4. **CF-015 的 RF board 恢复延迟**：PA 电流、衰减器这类硬件写入的生效有延迟
   （181702 那次 pa-bias 读回 528 就是它），cf016b 通过；读回仍可能偶发不稳。
5. **`show version details` 的组件条数**：依赖固件给每个组件都打印一行名字
   （CF-007 已实测通过）。

### CF-016 ~ CF-022 — CUST_FACING | Sercomm CLI（sc_rfboard_cli / sc_cli / mgmtip / 固件升级）（2026-11-26）

本组 7 项（CF-016 ~ CF-022）是模板 CUST_FACING 表里的 "Sercomm CLI" 七项：
`sc_rfboard_cli` 的必选命令（CF-016）和次选命令（CF-017）、`sc_cli` 的 north
AFE target TCP（CF-018）与 backoff（CF-019）、clish 的管理 IP（CF-020）、
ASC 的 AGC 开关（CF-021）和固件升级（CF-022）。只改生成源
`IT/_generator/sheet_cust_facing3.py`，重新生成
`IT/CUST_FACING/CF-016 … CF-022`，未直接编辑生成文件。

**实测状态**（2026-11-30）：CF-016 已实测 **5/5 通过**（`run_20261130_cf017d`）。
CF-016-5 早期失败是**检查错文件**：`set_auto_adj_legacy_vatt` /
`set_ignore_np_ds_calib_adj` 的 set 路由到 sc-nonvol 的 **ampapp_data.json**
（`sercomm.auto_adj_legacy_vatt` / `sercomm.ignore_brcm_np_ds_calib_adj`），
不写 rfboard_data.json（那两个键是出厂/校准快照）。源码确认后已把校验目标改为
ampapp_data.json：**落盘即时、无需重启**，60s 短轮询保留作保险；JXP tilt
（`legacy_upstream_jxp_tilt_db`）仍在 rfboard_data.json 核对。旁证：
`ampapp_data.json.default` 里 ignore 默认 `false`，`sc_amp_cfg.json`（RFB_DFT）
里默认 `true`——两份默认模板本身不一致，权威副本在 ampapp_data.json。

**这一轮的依据**：模板每一行的 LOG FILE 列里存着台架上跑过的真实会话录屏，
所以断言里的措辞和数值全部照着录屏写，不用猜：

- RF 板读回的确切格式（录屏 + `IT_DUT_REFERENCE.md`）：

```
  2 => SP_DS_ATT (actual value 9.00 dB) [volatile = 9.00 dB, last_set = 9.00 dB,
  config = 9.00 dB, default = 2.00 dB] [minimum = 0.00 dB, maximum = 31.50 dB]
  2 => SP_DS_1.2G_VEQ (actual value 12.70 dB, raw 1884) [...]
  2 => DS_DRIVER_BIAS (actual value 488.00 mA, raw 3580) [volatile = 490.00 mA,
  config = 490.00 mA, default = 498.50 mA] [minimum = 141.50 mA, maximum = 530.00 mA]
```

  即：**set 命令写进去的是 `config`；`actual value` 是硬件实际值，被 DAC 量化
  压低**（PA 电流 490 mA 写进去、读回来 488.00 mA）。所以「set 的值被读回」
  要比 `config`，`actual value` 只能查它是不是落在 get 命令自己报的
  `[minimum, maximum]` 区间里。
- 三个 flag 的 getter 打印**两行**：`get_xxx = 1` 和 `get_xxx...success`；
  setter 打印 `set_xxx = 1` 和 `set_xxx...success`（值在第一行）。
- `get_np_monitor_input` 答 `Input is north port downstream` / `... upstream`。
- `adjust_np_ds_atts 1.5 35 0` 答 `adjust_np_ds_atts...success`；它的
  `_result` 里有 `ATT Change Total Need          1.50 dB` 和
  `Actual ATT Change              1.50`。
- `eeprom_partition_read 1 /tmp/eeprom_p1.bin` 答
  `eeprom_partition_read...success`，文件 2396 字节；分区表里有
  `EEPROM Partition Table:` / `RFB_DATA` / `S2P_DATA` / `MD5:`。
- `get_rfboard_temperature all` 答四行
  `CHANNEL LOCAL| 55.375 degC (valid=valid, timestamp_ms=...)`。
- `mgmtip show` 答 `Mode    : static` / `Address : …` / `Netmask : …` /
  `Gateway : …`；`mgmtip static ip …` 答
  `Management port set to static 172.21.48.220/255.255.255.0 gw 172.21.48.254`，
  不带网关时答 `… (no gateway)`；`mgmtip dhcp` 答
  `Management port switched to DHCP`。
- `sc_cli get_np_soc_target_tcp` 答
  `palGetNorthAfeInputTargetTcp success (value=33.099998 dBmV)`，set 答
  `palSetNorthAfeInputTargetTcp success (value=36.000000 dBmV)`。
- `sc_cli get_north_afe_back_off` 答 `afe: 3.000000`，而
  **`sc_cli set_north_afe_back_off 16.5` 什么都不打印**（录屏里命令后面直接是
  提示符），所以这一项只能靠读回来判断。
- `sc_cli set_asc_config operationMode 0` 什么都不打印；
  `sc_cli set_agc_control start` 在 ASC 关着时答 `set_agc_control failed (1)`。
- `sc_cli get_calib_req_config_flag` 答 `flag: true`。
- `upgradefw <server> <image>` 答
  `Started downloading... / File Download completed / Writing to flash... /
  Successfully upgraded the image`；升级后 `cat /sc_versions.txt` 里有
  `SW_VERSION=00.04.006` / `IMAGE_NAME=Viper_LE-CAMP-00.04.006-20261112074613`。
- `rfboard_data.json` 的键名来自录屏里那条 grep：`sp_ds_att_attenuation_db`、
  `sp_ds_1p2g_veq_tilt_db`、`ds_driver_bias_ma`、`legacy_upstream_jxp_tilt_db`、
  以及嵌套在子对象里的 `auto_adj_legacy_vatt`、`ignore_brcm_np_ds_calib_adj`。
- **录屏自己记了一条关键事实：`rfboard_data.json` 写盘有约 60 s 的 debounce**
  （录屏里明写「设置后立即查, 仍是旧值」「>=60 s 后 debounce 落盘」）。所以
  文件里的值不能在 set 之后立刻查，脚本要等。

**逐项改动**

| 项 | 原来 | 现在 |
| --- | --- | --- |
| CF-016 | 4 个用例。`set_attenuation 2 8.0` 之后只断言 `Should Contain ${after} SP_DS_ATT`（**只查组件名，不查值**），而且**改完不恢复**（台架单元的 SP_DS_ATT 被留在 8.0 dB）；`set_var_tilt 2 11.7`、`set_pa_current 1 498.5` 同样只查名字；JXP tilt 和两个 flag 只查 `get_xxx =` 这个**前缀**（`= 1` 会被 `= 10` 命中）；`set_np_monitor_input` 切到 `us` 之后**只 Log 没有断言**，而且恢复时硬写 `ds`（不是恢复原值）；模板要的「Additional validation with rfboard_data.json」**完全没做** | 5 个用例，每个 set 都走「读原值 → set → 读回并**按数值比对** → **等文件落盘后查 rfboard_data.json** → 把原值写回去并核对」。衰减/均衡比 `config`（±0.01 dB）和 `actual value`（±0.02 dB，容一个 DAC 量化步）；PA 电流的 `actual` 是量化值，改成「不等于 undefine 且落在 get 命令报的 [minimum, maximum] 里」，`config` 比 490 mA；文件里的三个键（`sp_ds_att_attenuation_db` / `sp_ds_1p2g_veq_tilt_db` / `ds_driver_bias_ma`）按**值**查，不是查键名；两个 flag 取**原值的反面**去写（写回同一个值证明不了 set 生效），读回用 `Get Cli Field` 取值后按字符串比 `0`/`1`（不再是子串）；`auto_adj_legacy_vatt` / `ignore_brcm_np_ds_calib_adj` 是嵌套键，用 `json.dumps` 出来的文件文本比对 `"key": false/true`；JXP tilt 读出来并与文件里的 `legacy_upstream_jxp_tilt_db` 对上；monitor input 恢复成**读到的那个**路径（downstream↔upstream 互切），不硬写 |
| CF-017 | 5 个用例。`board_state` 只查 `RF board state: ACTIVE`（没查 get_board_control 的六项）；温度只查四个 `CHANNEL x` **名字**，不查有没有温度值；EEPROM 只查 `RFB_DATA` 一个名字，文件大小用 `Should Not Be Equal ${size} 0`（字符串与数字比，**恒过**）；两个 ignore flag 用 `Should Contain ${x} = 1`（`= 10` 也会命中）而且**恢复时写死 0**；`adjust_np_ds_atts` 只查结果里有 `NP_DS_ATT_BEFORE_LNA` / `NP_DS_ATT_AFTER_LNA` 两个名字（**不查调整量**，也不查 `NP_DS_ATT_BETWEEN_LNAS`）；三个 raw 写、board control、RF frequency **一个都没做**；`calib_reset YES` **完全没跑** | 11 个用例，补齐模板列出的每一条命令：board control（六个开关名 + set/get/恢复原值）；RF frequency（读、set 1.2、读回 1.2G、恢复原频率）；三个 raw 写（**raw 原样读回**是强断言，`actual` 为 undefine 时只打日志——录屏里 300/123/456 三个 raw 读回来都是 undefine，因为 raw 落在 get 命令报的区间外）；`adjust_np_ds_atts` 断言结果里有三个衰减名，并断言 `ATT Change Total Need` = 1.50 dB（有 `Actual ATT Change` 时两者必须一致），之后把三个 NP DS 衰减写回；EEPROM（分区表的表头/两个分区名/MD5 行 + 先删旧文件再 dump + 文件大小按数值 > 0）；温度（四个通道名 + `degC` 出现 4 次）；两个 ignore flag（取值比较 + 恢复原值）；`calib_reset YES`（断言 `calib_reset...success`，并在**之前**把三张表 8+5+3 个 config 值读下来、之后逐项写回并逐项核对）；最后按模板的 grep 查 `rfboard_data.json` 里的三个键 |
| CF-018 | 1 个用例。set 的输出**没有断言**，读回用 `Cli Inline Number Should Equal` 比 36（这一步是对的），恢复原值也对 | 1 个用例。补上 set 的断言（`palSetNorthAfeInputTargetTcp success`）并**核对 set 回显的 value 是不是 36**；读回与恢复仍是按数值比（原值 33.099998 写回去，读回要落在 ±0.001 内） |
| CF-019 | 1 个用例。读、set 16.5、读回比 16.5、恢复原值——**逻辑本来是对的**，只是 set 的输出没有记录，也没有人说明它为什么不打印 | 1 个用例，逻辑不变；补上 set 的输出进日志，并在 suite 文档里写明「set 命令什么都不打印，读回是唯一的证据」，免得以后有人以为漏了断言 |
| CF-020 | 1 个用例，只有 `mgmtip show` 和 `Should Not Be Equal ${out} ${EMPTY}`——**这条断言什么都不证明**（输出非空说明不了任何事）；模板的 dhcp / static 三步全部留给台架，单元的地址也就没人管 | **2026-12-10 重写为 1 个用例**：`mgmtip show` 的四字段（Mode/Address/Netmask/Gateway）取出，Mode 限死 static 或 dhcp，地址/掩码按 IPv4 逐段校验；**模板的 dhcp 步实测**（`mgmtip dhcp` → 断言 Mode=dhcp + eth0 拿到 DHCP 地址 172.21.48.77——DHCP 模式 store 里不存地址，地址从接口读）；static 步用单元当前地址往返，每写一次等 DUT 回来（`mgmtip static` 重启 sc_eth0），读回核对地址/掩码/网关，再写一次不带网关的确认网关没了，**FINALLY 里把带网关的写回**。关键：套件 SSH 走 cm0 的 IPv6（`2001:50:7:34:...`），mgmtip 只改 eth0 IPv4，**切换 DHCP 不断连**，dhcp 步不再留给台架 |
| CF-021 | 2 个用例。enable 用例里 `get_agc_config`、四个 FSM 状态读出来**只 Log，一句断言都没有**；`sc_log_cli -z 20 -l 7` 设完不验；calib flag 读出来也不验、清掉之后**不恢复**；operationMode 设成 1 之后只查 `operationMode = FreeRun`（没查 FSM 是否真的 enabled）；disable 用例断言 `Should Not Contain ${start} Success`（**只查没有 success**，输出里若同时有 success 和 failed 就会误判），而且**没有把 operationMode 和日志等级改回去**；模板要的 AGC 日志观察完全没有 | 2 个用例。enable 用例：读并验证原日志等级（`Z_ScAgc`）、读 AGC 配置（查 `Legacy enable` / `Fdx enable` / `NP input adjust count` 三个字段名）、设成 DEBUG 后**验证**等级是 DEBUG、`operationMode` 设成 1 后读回校验；**calib flag 为 true 时清掉并读回校验 false**（ASC 被这个 flag 挡着，不清掉 FSM 永远是 `enabled = false`），**清掉的那步在 FINALLY 里恢复**；用 `Wait For Dut Cli Field` 等四个 FSM 报 `enabled = true`（各 180 s）；用 journal 读 `sc-asc` 单元的新日志，等到 `NP DS loop timer armed`（ASC-001/017 用的同一个标记）出现，证明 AGC 的循环真的在跑。disable 用例：`operationMode 0` 后读回校验是 `Disable`，`set_agc_control start` **断言输出里有 `set_agc_control failed`**（模板的期望本身就是「应该失败」，这是照模板写，不是把失败钉成通过）；FINALLY 里把 operationMode 和日志等级改回原值。suite teardown 再兜一次（日志等级 / operationMode / calib flag 三个都用 suite 变量带着，中途失败也能恢复） |
| CF-022 | 1 个用例。读 `/sc_versions.txt` 和 `show version`，只断言 clish 输出里有 `Software Version`——**两条版本没有互相核对**，模板要的「Successful firmware upgrade between two versions」没有证据；固件在服务器上、升级本身、模板的 Broadcom 备选路径全都没有 | 4 个用例。用例 1 用公共关键字 `IT COMMON - Firmware Image Should Be On Server` 查升级镜像在不在服务器上（DUT 自己从那里 HTTP 拉）；用例 2 把 `/sc_versions.txt` 的 `SW_VERSION` / `IMAGE_NAME` 和 clish 的 `show version` 对上，并要求版本是**在测版本** `${FW_IMAGE_NEW}` 的版本、且**不是**前一版 `${FW_IMAGE_OLD}` 的版本（这才是「between two versions」的证据）；用例 3 查三个 Broadcom CLI 的 socket 在不在（模板的备选路径的前提）；用例 4 按模板进 `brcmupgrade` CLI 并断言**它的提示符 `brcmupgrade>` 出现了** |

**与模板 / 实机不一致的地方（都写在 suite 文档里，没有把偏差改成通过）**

1. **CF-017 的三个 raw 写**：录屏里 raw 300 / 123 / 456 读回来都是
   `actual value undefine`，因为 raw 落在 get 命令自己报的
   `[minimum, maximum]` 之外（模板的 Expected Output 里也写了这一点）。
   脚本断言的是**模板的期望**：raw 原样读回；`actual` 要么是 undefine（并打
   日志说明 raw 超界），要么落在 get 命令报的区间里。脚本没有把「undefine」
   当成失败，也没有把它当成通过。
2. **CF-017 的 `calib_reset YES`**：User Guide 3.6 只写 “Reset to calibration
   default”，没说是回到标定值还是回到出厂默认值。脚本在 reset 之前把三张表
   的 config 值全读下来、之后逐项写回并核对，两种解释下 DUT 都回到原状；
   但如果 calib_reset 还会动 EEPROM 或标定存储，脚本救不回来（见开放问题 1）。
3. **CF-021 的 AGC 日志**：模板让 `tail -F /dev/shm/syslog | grep sc_agc`，
   但 `sc_agc.service` 是老固件的服务名（00.04.006 的服务是 `sc-asc`），
   所以脚本改读 journal 的 `sc-asc` 单元（日志区仍是 `Z_ScAgc`），标记用
   `NP DS loop timer armed`。grep 的目标从服务名换成了消息标记，差异记在这里。
4. **CF-022 的 Broadcom 升级路径**：`IT_DUT_REFERENCE.md` 的「本固件没有的
   东西」一节写明，三个 Broadcom wrapper 只打印
   `Trying to connect... Connected. Press Ctrl-D to exit`，提示符
   `hal>` / `brcmsystem>` / `brcmupgrade>` **只有再敲一个空行才出现**
   （`IT/README.md` 记的更狠：「根本不打印提示符」）。脚本按**模板的期望**
   断言提示符必须出现（用例 CF-022-4），所以在这个镜像上这条用例是**红的**，
   差异写在这里，没有把「不出现提示符」反过来当成期望。
5. **CF-020 的 dhcp 步**：模板的 `mgmtip dhcp` 原本留给台架（写完单元就离开
   管理网，脚本够不着它）。2026-12-10 实测发现套件的 SSH 走 **cm0 的 IPv6**
   （`2001:50:7:34:...`），`mgmtip` / `scPortBringup.sh` 只动 **eth0 的 IPv4**
   ——切换 DHCP 不断连，于是 dhcp 步补进套件：`mgmtip dhcp` → 断言
   `Mode=dhcp` + eth0 从 DHCP 拿到地址（172.21.48.77），随后 static 步用
   单元当前地址写回。若以后管理 SSH 改走 eth0 的 IPv4，这一步会断连，
   需要恢复台架动作（或另接管理通道）。
6. **AGC 配置项编号**：User Guide 10.10 是 13 项（`6 = LEGACY_FLAG`、
   `8 = NP_INPUT_ADJUST_COUNT`、`11 = TRACK_ECM_POWER_FLAG`），本 DUT 是 18 项
   （`3 = LEGACY_FLAG`、`4 = FDX_FLAG`、`8 = TRACK_ECM_POWER_FLAG`）。本组
   只用 `set_asc_config operationMode`，不碰 AGC 的编号表，所以不受影响；
   但 CF-021 里 `get_agc_config` 的字段名（`Legacy enable` / `Fdx enable` /
   `NP input adjust count`）取自 18 项这一版。

**共用改动**

- tag：第一个是接口（`CLI` / `FILE`），然后 `WRITE` / `BENCH`，**不带表名
  `CUST_FACING`**（按协调者这一轮的要求，与 PAB / ASC / ALIGNMENT 表的写法
  一致；其余 CUST_FACING 组由协调者统一规范）。
- 每个用例声明自己的日志文件；`eeprom_partition_read`、`adjust_np_ds_atts`、
  `calib_reset`、EEPROM dump 的 timeout 给到 120 s，等文件的等待 180 s，
  等 DUT 回来 300 s。
- 共享资源里没有能解析 RF 板表格（`=> COMPONENT (actual value …)`）的公共
  关键字，所以本轮在 suite 内用 `Evaluate`（纯字符串切分，不写正则，符合
  `IT_CONVENTIONS.md` 的「不写正则」的要求）取 `config` / `actual value` /
  `raw` / `minimum` / `maximum`。长期看这值得抽成公共关键字
  （例如 `IT COMMON - Rf Board Component Value`），由协调者决定是否加。

**开放问题**

1. `sc_rfboard_cli calib_reset YES` 到底改了什么：User Guide 3.6 只写
   “Reset to calibration default”。录屏里 CF-017 跑完 calib_reset 之后
   `rfboard_data.json` 的 `sp_ds_att_attenuation_db` 是 2（正好等于 get 出来的
   `default = 2.00 dB`），看着像回到出厂默认。脚本用「读出来 → 写回去」保证
   RF 板的 config 值不变，但若 calib_reset 还会重写 EEPROM 或标定存储，
   脚本救不回来。**需要在台架上确认；若它确实动标定，CF-017 也要挂 `BENCH`。**
2. `adjust_np_ds_atts 1.5 35 0` 后两个参数（35 / 0）没有任何文档；
   脚本只按第一个参数断言「要调整的量 = 1.50 dB」。
3. `set_np_monitor_input` 的第三个取值 `us_leg`：录屏里它打印用法（非法），
   模板的步骤里没有，脚本不跑它。
4. CF-020 的两条 `mgmtip static` 会重启 `sc_eth0`、SSH 会话会断，脚本靠
   `IT COMMON - Wait For Dut To Come Back` 重连并等 gNMI 起来。掉线后的重连
   时序没有在台架上验过；DHCP 那一步的台架做法也还没写下来。
5. CF-022：`${FW_IMAGE_NEW}` 目前是占位（`variables/fw_variables.robot` 里
   写了它在服务器上是 404），所以在升级镜像真的放上服务器之前，CF-022-1 与
   CF-022-2 必然是红的。**2026-12-07 更新**：镜像已在服务器上；按用户口径，
   升级前的版本不再检查（原用例 2 删除，开局版本只在升级用例里记日志），升级后的
   版本照常检查；`upgradefw` 之后先等管理路径回来、再带重试读 boot id（原来红在
   ROOT 会话 15 s 等不到提示符）。套件现在 2 个用例，`cf022_20261207_164142` 2/2。
6. CF-021 的 FSM `enabled = true` 依赖 DUT 已经标定过：没标定的单元上
   `set_calib_req_config_flag false` 之后 FSM 仍然是 disabled，这条会等满
   180 s 再失败。台架单元是标定过的，但这一条没有实测。

**验证**

- `robot --dryrun`：本组 7 个 suite 共 **26 个用例，26 passed，0 failed**。
- `robotcode analyze code`：**Files 158、Errors 0、Warnings 17、Infos 0、
  Hints 27**（与基线一致；文件数比基线多 1 是并行的 ASC 组提交带来的新
  suite，不是本组带来的）。
- 本组没有实机运行：没有连过 DUT，没有 ssh / tether，没有动 `variables/`。

### CF-023 ~ CF-032 — CUST_FACING | DS Output Spectrum 与 LED Tests（2026-11-25）

本组 10 项（CF-023 ~ CF-032）按模板逐条复核，只改生成源
`IT/_generator/sheet_cust_facing4.py`，重新生成
`IT/CUST_FACING/CF-023 … CF-032`，未直接编辑生成文件。本轮不实测。

**模板要求与 DUT 实情**

- CF-023 / CF-024 要求在固件升级（降级）前后各做一次 WBFFT 抓频，比较两次
  抓频的四个指标（total power、noise floor、linear tilt、flatness）并按阈值
  给出 PASS/FAIL。固件升级本身是台架动作（`IT/README.md` 已列为 BENCH）。
  本版固件（00.04.006ER3）的 gNMI 树里**没有任何 wbfft 数据**
  （`GET /wbfft-capture` 答 `NotFound`，`wbfft-capture-v1` 只出现在
  capabilities 里），所以抓频只能用模板给的 CLI
  `sc_cli wbfft_capture … > /mnt/nonvol_active/…txt`，它写出一个 dump 文件。
  模板证据列记录该 dump 为 24238 行 / 约 300 KB。
- CF-025 ~ CF-027 的 ICS 按钮是物理按钮（User Guide 1.4：每次按 1 秒）。
  User Guide 1.4 的 ICS 状态表在 okf 转换中丢失，`IT_DUT_REFERENCE.md`
  也没有 ICS 状态；DUT 不上报 LED 状态，`sc_led` 只能覆盖 LED。
- CF-028 ~ CF-031 是 `sc_led` 手工覆盖（SYS OK、CM、ICS_8、ICS_16）。
  模板 Expected Output 只给了两条命令、没有输出文本，说明 `sc_led` 成功时
  是静默的；LED 亮灭与颜色只能人工看。
- CF-032 是功能 LED 状态机（12V_PWR / SOC_PWR / SYSTEM / CM，User Guide
  1.3），同样只能人工看；User Guide 9.8 的 `system-status` 树里没有电压叶，
  12 V 阈值（10.2 V / 10.3 V）无法从 gNMI 读到。

**逐项改动**

| ID | 项 | 用例 | 复核改动 |
| --- | --- | --- | --- |
| CF-023 | 升级前后 DS 输出频谱 | 3 | 拆成"参考固件抓频 / 升级后抓频 / 比较"三个用例；每次抓频把当时的固件版本（`/sc_versions.txt` 的 `IMAGE_NAME`）写进同名 `.version` 文件；断言抓频文件真的存在、字节数 > 0、行数 > 1000（不是错误信息）；比较用例断言两次抓频**来自两个不同固件版本**且**bin 数相同**，并把模板的四个阈值（total ±1.0 dB、noise floor ±2.0 dB、slope ±0.02 dB/MHz、flatness ±3.0 dB）打进日志 |
| CF-024 | 降级后 DS 输出频谱 | 3 | 新增"降级前置检查"用例：DS Tracker 应用必须已被删除（User Guide 11 / DZ300-1654），还在则 `Skip` 并给出要执行的命令；抓频用例校验固件已回到参考固件（比对 CF-023 留下的版本戳）；比较用例断言两次抓频**来自同一个参考固件**且 bin 数相同 |
| CF-025 | ICS 按钮一次（8 dB） | 1 | 原来只断言输出里出现 `US_FDX_OUT_ATT`（只查字段名，三个用例断言完全一样，坏了也测不出来）。现在读 RF 板衰减表 `sc_rfboard_cli get_attenuation 0`，解析每一项的 volatile / config 值，断言**有一项的差值正好是 8.00 dB**（±0.05 dB），并把每项差值打进日志 |
| CF-026 | ICS 按钮两次（16 dB） | 1 | 同上，差值改为 16.00 dB |
| CF-027 | ICS 按钮三次（关闭） | 1 | 同上，断言表里**没有**任何一项带 8 dB 或 16 dB 的差值 |
| CF-028 ~ CF-031 | `sc_led` 覆盖四个 LED | 各 1 | 原来只跑两条命令、打日志，**一个断言都没有**，而且把 LED 留在 off 状态。新增：命令必须被 CLI 接受（答案里不得出现 error / invalid / unknown / not found / usage / failed）；用 `TRY … FINALLY` 把 LED 恢复成功能状态机驱动的状态（SYS OK、CM 恢复为绿色常亮，ICS_8 / ICS_16 恢复为灭） |
| CF-032 | 功能 LED 状态机 | 1 | 原来只 GET `system-status` 再断言"非空"（对值没有任何约束）。现在断言调制解调器状态：`sc_cli get_snmp_cm_status` 的值精确等于 `OPERATIONAL`（用 `Get Text After Label` 取值，避免 `eCM is NOT OPERATIONAL` 误判），并用 gNMI `amp-identification/software-version` 与 `/sc_versions.txt` 的版本互相印证，证明 gNMI 连接可用；HAL 侧 `get_ecm_status` 的 `RangeStart` 差异按项目惯例记录在文档与日志里 |

**共用改动**

- 每个用例的第一个 tag 补上表名 `CUST_FACING`（原来漏了，与 ASC/PAB 表的
  规则不一致），随后是接口（CLI / FILE / GNMI）、`WRITE`、`BENCH`。
- 所有用例都声明自己的日志文件；WBFFT 抓频命令的 timeout 给到 300 s。

**未自动化 / 只能人工观察的部分（已在 suite 文档里写明）**

- CF-025 ~ CF-027 的按钮按压、ICS LED 的亮灭与颜色、40 min / 20 min 的模式
  超时；
- CF-028 ~ CF-031 的 LED 实际亮灭与颜色；
- CF-032 的 12V_PWR / SOC_PWR / SYSTEM 三个 LED、闪烁速率（500 ms / 100 ms）
  与 RFI_MGR 初始化时序；
- CF-023 / CF-024 的四个指标与阈值判定：dump 文件的格式没有文档，指标定义
  属于模板证据列里那个台架脚本，脚本不在仓库里，脚本里自行猜测解析 dump
  会得到一个"没有意义"的 PASS/FAIL，所以脚本只做能确定的事（抓频是否成功、
  两次抓频是否来自两个固件版本、bin 数是否一致），指标与偏差交给台架脚本。

**开放问题**

1. WBFFT dump 的格式与四个指标（total power / noise floor / linear tilt /
   flatness）的定义没有文档，模板只给了结果。要把 CF-023 / CF-024 的步骤
   4、5 也自动化，需要一个公共关键字（例如
   `IT COMMON - Wbfft Capture Metrics`）来解析 dump；关键字要由协调者加到
   `resource/Common/IT_Common.resource`，本轮没有加。
2. ICS 模式到底改哪一项衰减（DS 输出口、US FDX 输入口还是 NP DS 链），
   User Guide 1.4 的表格丢失，DUT 也没有 ICS 状态可读。现在的断言不指定
   具体项，只要求"有且只有一项出现 8/16 dB 的差"，因此对项名不敏感，但
   "ICS 是否就是 RF 板的 volatile 衰减"这个前提仍需在台架上确认。
3. `sc_led` 有没有读回状态、恢复成"功能状态机驱动"用的是什么参数
   （`on`/`off`/`auto`），DUT 上没有验证；现在按 `on`（SYS OK、CM）和
   `off`（ICS_8、ICS_16）恢复，如果 CM 正在 ranging，CM LED 不会被恢复成
   原来的琥珀色闪烁。
4. 模板内部不一致：CF-030 / CF-031 的命令写 `-c orange`，而期望文字写
   "color RED"；脚本按命令里的 orange 执行，差异记录在此。
5. CF-024 的降级前置（删 DS Tracker 应用）由台架执行，脚本只做检查并在应用
   还在时 `Skip`；本版固件上本就没有部署 dstracker。

**验证**

- `robot --dryrun`：本组 10 个 suite 共 **14 个用例，14 passed，0 failed**。
- `robotcode analyze code`：Files 157、Errors 0、Warnings 17、Infos 0、
  Hints 27（与基线一致；树里多出的 1 个 hint 来自 CF-050，是并行的 ASC 组
  改动，不是本组的）。
- 本组没有实机运行：没有连过 DUT，没有 ssh / tether，没有动 `variables/`。

### CF-033 ~ CF-043 — CUST_FACING | GNMI Tests（2026-11-26）

**目的与内容**

CUST_FACING 表的 "GNMI Tests" 段（CF-033 ~ CF-043，11 项），逐项复核 DUT 的
gNMI 数据模型：capabilities、整棵数据树 walk、amp-identification、ds-profile
（north/south）、us-profile 的 rlsp（north/south）、spectrum-allocation、
rf-components（整棵树、五个没有独立表格的组件、SET north-afe-atten、
SP_DS_ATT 的两条 ds-output 衰减路径）。

生成源：`IT/_generator/sheet_cust_facing5.py`；生成输出：
`IT/CUST_FACING/CF-0xx/#CF-0xx.robot`（未直接编辑生成文件）。本轮按约定
**不连设备**，只做文档复核、断言收紧、本地 dry-run 与静态分析。

**期望的写法**：期望永远是模板的期望。固件给不出这个期望时，用例是红的，
偏差写在这一节和用例的 Documentation 里，**不改期望去换一个绿**。

**复核前脚本的问题（都已修）**

| 项 | 原脚本 | 问题 | 现在 |
| --- | --- | --- | --- |
| CF-033 | 三条 `Should Contain` | 与实机输出对得上，但 encodings 没有落到具体编码 | 按实机答案固定四个标记：`gNMI version` / `supported models` / `supported encodings` / `JSON` |
| CF-034 | 只查 `amp-identification`、`pab-result`、`system-status` 三个名字 | 三个名字证明不了"整棵树" | 按 User Guide 与 `IT_DUT_REFERENCE.md` 查 **13 个容器**，缺哪个在失败信息里一次列全；日志不再把整棵树打进 Robot log，只记长度 |
| CF-035 | SET 只断言 `Should Contain ${set} UPDATE`；9 个字段只比了 3 个（description / 纬度度数 / 经度方向） | 字段比得太少，读回没有和写入值比 | GET 断言容器的 10 个叶子 + 序列号/厂商/vendor-id + 每个 component 的 serial-number + device-location 的 9 个字段；SET 按模板期望成功（答案带 UPDATE、不带错误文本），读回逐个字段与写入值比（Location / NORTH 37 47 30 / WEST 122 25 10），再校验在位字段的取值范围与枚举 |
| CF-036 | SET 只有 12 条 update（**漏了 3 条 oob**） | 少写了 3 个路径 | 补齐 15 条（north/south 各 5 + step 2 + oob 3）；SET 按模板期望成功；读回整棵 `/ds-profile`，两个端口的五个字段逐个与写入值比、且南北必须相同；ampapp_data.json 用模板里的 jq 路径检查 |
| CF-037 | 只比 data-set-name | 没有比另外四个字段 | 五个字段逐个比对（指南 9.3 要求南北端口配置一致）；ampapp_data.json 用模板里的 jq 路径检查 |
| CF-038 / CF-039 | 读回只 `Log`，没有和写入值比；不恢复 | 写完不还原，rlsp 是台子的配置 | 读回与写入值按**数字**比对（10）；再查 ampapp_data.json 的 `target_receive_power_dbmv_per_6_4_mhz`；teardown 里把原值写回 |
| CF-040 | SET 只断言成功；13 个字段只比了 2 个 | 字段比得很少 | 先查 spectrum-allocation 的 8 个叶子；SET 按模板期望成功（13 条 update 都在）；读回与写入值逐个比（6 个频率、3 个 subband mode、4 个 frequency exclusion 字段）；ampapp_data.json 必须有一个 spectrum 的键 |
| CF-041 | 整棵树只查 3 个名字；五个"未覆盖"组件只 Log；CLISH 只查"非空" | 树没查全；五个组件的值一个都没验；CLISH 与 gNMI 没有交叉比对 | 树按指南 9.2.1 的 **14 个节点**逐个查；五个组件逐个读并用指南的取值范围校验；us-fdx-input-attenuation-db 按端口读（模板的路径在这台机器上是 NotFound，被拒答案记进日志）；CLISH `show rf-components` 按模板交叉表的 12 个名字逐个查 |
| CF-042 | 读回只 `Log`；rfboard_data.json 只查 `atten` 字样 | 写完不比对；不恢复 | 三个衰减逐个 SET、逐个读回与写入值（19/20/21）按数字比对；再与 `sc_rfboard_cli get_attenuation 0` 的 config 值交叉核对；teardown 里把原值写回 |
| CF-043 | 两个 GET 只 `Log`；CLI 只查 `SP_DS_ATT` 字样 | 值一个都没比 | 非易失值与 rfboard_data.json 的 `sp_ds_att_attenuation_db` 比（容差 0.01 dB）；易失值与 `sc_rfboard_cli get_attenuation 2` 的 volatile 值比（容差 0.05 dB） |

**脚本怎么写的**

- 模块里原来的 `_gnmi_get_case` / `_gnmi_set_case` 两个 helper **没有任何用例在用**
  （死代码），而且它们的断言（`Should Not Be Equal ${value} ${EMPTY}`）比模板
  要求的弱。换成真正被用上的 body helper：`_gnmi_container_body()`（读容器并查
  它的叶子）、`_gnmi_set_body()`（SET 并断言答案带 UPDATE、不带错误文本）和
  `_gnmi_leaf_body()`（读一个叶子并按模板的比较方式比值）；每个用例在自己的一格
  里再补自己那一行要的断言。
- gNMI 的路径和值：路径带 selector（`[port=AMP_PORT_NORTH]`）时答案可能是
  `{"AMP_PORT_NORTH": {...}}`，也可能直接是端口节点，用
  `Evaluate $value.get('AMP_PORT_NORTH', $value) if isinstance($value, dict) else $value`
  两种形状都能读（`lib/Viper/GnmiPath.py` 的查找规则见 `IT_DUT_REFERENCE.md`）。
- 组件清单用**平行列表**（paths / components / lows / highs）而不是嵌套列表：
  Robot 的 list 单元格里放不下嵌套 list，`FOR` 也不是并行迭代。
- RF board 的值用 `IT COMMON - Get Inline Values` 取 `config = ` / `volatile = `
  字段——台子上的输出格式（`actual value` / `volatile` / `last_set` / `config` /
  `default`）和指南里的格式（`current` / `config` / `default`）都有 `config`，
  这个关键字两种格式都读得出。
- 写 DUT 的三个套件（CF-038、CF-039、CF-042）在 `teardown` 里把写之前的值
  写回去（suite scope 变量带过去），所以台子的配置不留在测试态。

**本次复核发现的偏差**

1. **本固件拒绝三个 SET，期望仍然是模板的期望**：`SET /amp-identification/device-location/...`、
   `SET /ds-profile/.../data-set-name`、`SET /spectrum-allocation/...` 都被拒，
   错误文本是 `internal set failed: Invalid input param`（`IT_DUT_REFERENCE.md`
   最后一节；gnmic 仍然退出 0，所以错误文本是唯一的证据）。模板的 Result 栏
   记的是 LE 测试组那次运行 "(accepted)"。按"不改变期望以制造通过"的规矩，
   **CF-035-2 / CF-036-2 / CF-040-1 断言 SET 成功**（答案带 UPDATE、不带错误
   文本），读回与写入值逐个比对；在这台镜像上这三个用例会是**红的**，偏差写在
   用例的 Documentation 和本节里。台架上跑一次就能定这个偏差。
2. **`GET /rf-components`**：`IT_DUT_REFERENCE.md` 记的是整棵树渲染不出来
   （`missing "index" key in map[]`，树里有 list 节点），而 LE 那次的 Result 栏
   里树是打出来了（69 行）。脚本按模板的期望断言（树里要有指南 9.2.1 表的节点），
   缺哪一个一次列全。
3. **`GET /rf-components/us-fdx-input-attenuation-db` → NotFound**：这个叶子是
   按端口分的 map，得带端口问（`[port=AMP_PORT_MAIN]`）。脚本按带端口的路径读
   并断言值和取值范围，模板那条不带端口的被拒答案记进日志。
4. **`GET /ds-profile/ds-port-configuration` / `GET /us-profile/us-port-configuration`
   → NotFound**：容器要从 `/ds-profile`、`/us-profile` 读；带 key selector 的
   实例路径可用，脚本用它读南北端口（CF-036 的读回用整棵 `/ds-profile`）。
5. **tags**：`IT_CONVENTIONS.md` 写的是第一个 tag 是 sheet 名，但全树生成套件
   都没有（都是 area → WRITE → …）。本组沿用树里的既有写法。

**待确认 / 开放问题**

1. 三个被拒的 SET 需要一次台架跑来定：固件如果接受，CF-035/036/040 就是绿的；
   如果仍拒绝，这三个用例保持红，就是本固件与模板的偏差，需要在
   `IT_PROGRESS.md` 里记为已知偏差或另开条目。
2. `GET /rf-components` 整棵树到底能不能渲染（偏差 2）。
3. CF-037 比的是**台子当前**南北端口的配置：指南要求两端口一致，但把它改成
   一致的 CF-036 那个 SET 在本固件上是拒绝的，所以这条断言测的是台架现状。
4. CLISH `show rf-components` 的输出格式没有文档，脚本用的是模板交叉表里的
   12 个名字；rfboard_data.json 里各衰减的键名也没文档，脚本只用了模板/CF-043
   明确给出的 `sp_ds_att_attenuation_db`。
5. 服务端的 gNMI 版本（LE 那次是 0.10.0）没有写死，只固定了 `gNMI version`
   这个标记，免得固件升级就误报。
6. RF board CLI 的 `config` 值与非易失 gNMI 路径、易失 gNMI 路径与 `volatile`
   值的对应关系是按 `IT_DUT_REFERENCE.md` 里台子上的实际输出推的，需要台子确认。
7. CF-040 的三个 subband mode 和四个 frequency exclusion 字段走的是叶子路径
   （`/spectrum-allocation/subband-modes[subband-index=0]/subband-mode` 等），
   因为 list 节点在 JSON 里的键名没有文档。

**实测结果**

无。本轮按约定不连设备、不跑台架，只做了本地验证：

- 11 个套件的 dry-run：**16 tests, 16 passed, 0 failed**；
- `robotcode analyze code` 只跑本组：**Files: 11, Errors: 0, Warnings: 0,
  Infos: 0, Hints: 0**；
- `robotcode analyze code` 全树：**Files: 158, Errors: 0, Warnings: 26,
  Infos: 0, Hints: 27**。文件数比复核前的 157 多 1，是 ASC 组那次提交带来的；
  告警数从 17 变成 26，是另一组正在改的 `IT/CUST_FACING/CF-017/#CF-017.robot`
  带来的 9 条 `VariableNotFound`（该文件不在本组，本组自己的文件是 0 告警）。
  本组没有新增文件，也没有引入新的告警。

### CF-044 ~ CF-052 — CUST_FACING | GNMI Tests（2026-11-25）

本组是 CUST_FACING 表里 GNMI Tests 区的后半段（CF-044~CF-052，9 项）。
这一轮只做文档复核（User Guide 9 章 + 模板 + `IT_DUT_REFERENCE.md`），
**没有上 DUT 实跑**，脚本从生成源 `IT/_generator/sheet_cust_facing6.py`
重新生成，用例数从 17 增加到 34。

| ID | 模板要求 | 脚本用例 | 状态 |
| --- | --- | --- | --- |
| CF-044 | SET rf-components SP_DS_1.2G_VEQ 并读回 | 3 | 已复核（文档复核，未实测） |
| CF-045 | SET 三个 PA bias（DS_HYBRID / US_FINAL / DS_DRIVER）并读回 | 3 | 已复核（文档复核，未实测） |
| CF-046 | SET US_LEGACY_ATT_BEFORE_LNA 并读回 | 3 | 已复核（文档复核，未实测） |
| CF-047 | SET US_FDX_OUT_VCEQ 并读回 | 3 | 已复核（文档复核，未实测） |
| CF-048 | SET US_FDX_OUT_ATT 并读回 | 3 | 已复核（文档复核，未实测） |
| CF-049 | GET/SET np_monitor_input（north-port-switch-path） | 2 | 已复核（文档复核，未实测） |
| CF-050 | 用 gNMI 的 software-upgrade 触发固件升级 | 4 | 已复核（文档复核，未实测，BENCH） |
| CF-051 | 用 gNMI 硬复位设备 | 1 | 已复核（文档复核，未实测，BENCH） |
| CF-052 | 没有专门用例的 gNMI 容器（字段语义） | 12 | 已复核（文档复核，未实测） |

**复核前脚本里的问题**

1. **读回没有和写入的值比较**。原来的用例 SET 之后只把 GET 的值 `Log`
   出来，模板期望 2「After SET, can use GET command to verify」没有断言；
   期望 1「Both GNMI SET and GET command succeed」也只是 `Should Contain
   ${set} UPDATE`，钉不住是哪个路径被更新。
2. **CLI 和非易失文件只查了「在场」**。原来只有 `Should Contain ${cli}
   SP_DS_1.2G_VEQ` 和 `Should Contain ${json} sp_ds_1p2g_veq_tilt_db`，
   期望 3「Data change should be consistent with CLISH show rf-components
   and rfboard_data.json, and sc_rfboard_cli」没有比较值。
3. **改了 DUT 没有改回去**。这些是共享台子的工厂值，CF-044~CF-049 原来
   一个都没恢复。
4. **CF-052 只查了路径存在**（`Should Not Be Equal ${value} ${EMPTY}`），
   正是「只查在场」的问题；而且模板 Procedure 里的
   `get --path ec-measurement[measurement-type=*][subband-id=*]` **根本没有
   被读到**，是覆盖漏洞。
5. **CF-050 的 SET 只发了 update-type 一个路径**。模板 Procedure 和
   User Guide 9.18.2 都是把 mac-address / file-name / server-address /
   update-type 四个路径放在同一个请求里。
6. **CF-050 写出去的值前面多了一个空格**。`Catenate` 的默认分隔符是一个
   空格，于是更新串是 `:::string::: UPDATE_PUSH_ONLY`。旧工程 2026-11-18
   的台架日志里就是这种写法，而它被拒绝的答案是
   `internal set failed: SetRequest not valid` —— 这个「拒绝」有可能只是
   值前面那个空格造成的。
7. **CF-051 根本没有发复位**，只读了一次 system-status。
8. 标签没有按约定以 sheet 名开头。

**改了什么**

- **CF-044~CF-048**：拆成三条用例。① SET + 读回：先 GET 记下**改动前的
  值**（存到 suite 作用域，供 teardown 恢复），再逐条 SET（一条 SET 一个
  路径，见下），断言回答里有 `UPDATE` **并且有该路径**，然后用
  `IT COMMON - Wait For Gnmi Leaf Value` 把读回的值和写入的值比较
  （回答可能滞后，所以用等待而不是读一次）；② 用 `sc_rfboard_cli`
  （`get_var_tilt 2/3`、`get_pa_current 1/2/3`、`get_attenuation 3/5/6`）
  读同一个组件，比较它那一行的 `config`（CF-044 还比 `volatile`）和写入
  的值；③ 读 `/mnt/sc_nonvol/rfboard_data.json` 里的对应键，和写入的值比较
  （模板这里用的是 `jq`；脚本改用公共关键字
  `IT COMMON - Wait For Dut Json File` 读同一个文件的同一个键，它还会等
  文件不是写了一半的状态。文件是延迟落盘的，所以外面再轮询 60 s）。
- **恢复**：每个 suite 的 `Suite Teardown` 把改动前的值用 gNMI SET 写回去，
  再读一次确认回到原值。恢复步骤用 `Run Keyword And Continue On Failure`
  包住，用例失败也不会挡住恢复。
- **CF-049**：GET 原值 → SET `NP_SWITCH_UPSTREAM` → 读回比较 → SET
  `NP_SWITCH_DOWNSTREAM` → 读回比较；再用
  `sc_rfboard_cli get_np_monitor_input` 核对下游；teardown 把原值写回。
- **CF-050**：GET software-upgrade 四个字段（file-name / mac-address /
  server-address / update-type）；SET 用**四个路径整包**发出，MAC 从
  `amp-identification/device-mac-address` 读（模板要求用 show version 的
  MAC），镜像和服务器用工程的 `${FW_IMAGE_NEW}` / `${FW_SERVER}`；断言回答
  里有 UPDATE 和四个路径；UPDATE_NOW 之后等设备回来（1800 s，模板参考
  日志说约 17 min）再读回 update-type；其余五个 update type 逐个 SET +
  读回；最后查 `software-upgrade-status[file-name=*]` 的五个叶子。
  **`Catenate` 改成 `SEPARATOR=`**，值前面不再有空格。
- **CF-051**：读 `/proc/uptime` → 发 `RESET_HARD`（命令带双引号，走 ROOT
  会话）→ 等设备回来（1200 s）→ 再读 uptime，断言比之前小。**复位会把
  会话带走**，所以命令用 `TRY/EXCEPT` 包住，会话死掉是预期结果，真正的
  判据是 uptime。
- **CF-052**：从 2 条用例扩到 12 条。① 逐个容器 GET，用 User Guide 表里
  的叶子清单检查存在（`IT COMMON - Gnmi Leaves Should Exist`），system-status
  下的 crash-status / system-reboot-info 也单独查；②~④ north-port-status /
  south-port-status / north-port-monitor-status：逐个叶子断言**含义**
  （布尔 / dB / 计数 / SHA256 十六进制串 / LNA 模式名）；⑤ system-status：
  crash-data-available 是布尔、last-reboot-reason 是文本、reason-code 是
  计数；⑥ fallback-status：fallback-happened 是布尔、description 是非空
  文本；⑦ ds-monitor-data：四个计数是计数、current-loop-state-status 是
  `DS_TRACKER_*`、每个 stage 有四个叶子；⑧ segment-allocation：两个计数是
  计数、segment 数和 segment-count 相符、每段和每条信道的频率区间是真实
  区间；⑨ extended-upstream-spectrum-status：每个 subband 有 subband-id /
  ec-status（`EC_CONV_*`）/ ec-toggle-count / ec-parameters；⑩
  ec-measurement：每条测量的 type 在七个枚举里、subband-id 在 0~2、
  起始频率是数、data 是文本；⑪ spectrum-state 在四个状态里；⑫
  wbfft-capture 树（本固件没有，如实报出来）。
- 标签改成约定格式：第一个是 sheet 名 `CUST_FACING`，然后是区域
  （GNMI / CLI / FILE），写 DUT 的用例加 `WRITE`，CF-050、CF-051 保留
  `BENCH`。
- 每个用例有自己的日志文件，升级和复位的等待时间给得比普通命令长。

**User Guide 对照**

- 9.2.1 / 9.2.2 的 rf-components 表：路径、值的范围和组件编号都照抄，
  例如 `pa-bias[port=AMP_PORT_MAIN]/current-ma`、`north-us-pa-bias`、
  `south-ds-pa-bias`、`us-fdx-equalization-db`、`us-fdx-attenuation-db`、
  `legacy-us-input-atten[port=AMP_PORT_MAIN][index=0|1]`。
  9.2.1 里 index 0 是 LNA 前的衰减、index 1 是 LNA 后的衰减，CF-046 的
  CLI 核对按这个对应关系做。
- 9.17 的 system-status、9.8/9.9 的 configuration-status、9.12~9.15 的
  ec-measurement / extended-upstream-spectrum-status / fallback-status /
  segment-allocation 的叶子清单，逐条抄进脚本。
- 9.18.2 的 update type 枚举（UPDATE_NOW / UPDATE_PUSH_ONLY /
  UPDATE_ROLL_BACK / UPDATE_STAGE_ONLY / UPDATE_ACTIVATE /
  UPDATE_DEACTIVATE）六个都覆盖。

**本固件与模板/User Guide 的偏差（脚本如实暴露，不绕开）**

- `GET /rf-components/...` 在本固件上是坏的：gNMI 服务器回
  `internal set failed: ... missing "index" key in map[]`（树里有 list 节点
  就渲染不出来）。**CF-044~CF-049 的读回比较在当前固件上会被服务器拒绝**，
  失败信息里带的是 DUT 的原话。
- `SET /rf-components/north-port-switch-path` 回
  `failed RfiPalCfg::setNorthPortSwitch`（CF-049）。
- `SET /software-upgrade/update-type` 回 `SetRequest not valid`（CF-050）。
  注意：老工程 2026-11-18 的台架日志里那次被拒的请求，值前面带了一个空格
  （`:::string::: UPDATE_PUSH_ONLY`），而模板参考日志里**四路径整包**的请求
  是被接受的（并真的升级重启了）。现在脚本按整包 + 无空格发。
- 硬复位会把设备带走：SSH 会话随之死掉，设备约 4 分钟后回来（CF-051）。
- `GET /wbfft-capture` 回 `NotFound`（树根本不存在，只有 capabilities 里
  宣传了 `wbfft-capture-v1`），CF-052 的最后一条用例会因此失败并说明原因。
- `ec-measurement` 的起始频率叶子在 DUT 上叫
  `measurement-start_frequency-hz`（下划线），User Guide 写的是
  `measurement-start-frequency-hz`（连字符）。脚本按 DUT 的写法断言并在
  文档里注明。
- User Guide 给的 PA bias 范围和实机对不上：实机
  `US_FINAL_PA_BIAS`/`DS_DRIVER_BIAS` 是 498.5 mA，而表里写的是
  `[301.5..480]` / `[250..460]`。所以脚本**不**断言 User Guide 的范围，
  只断言「写入什么就读回什么」。

**旧工程台架日志里用到的证据（2026-11-18，固件 01.02.008）**

- SET 被接受时的回答格式：
  `{"results": [{"operation": "UPDATE", "path": "rf-components/..."}]}` ——
  脚本据此断言 `UPDATE` 和路径（模板参考日志里写的是 `"op"`，实机是
  `"operation"`，所以只断言 `UPDATE`）。
- 一条 SET 里放多个更新串时，**只有第一个生效**（回答里只有一个 result，
  后面再发就报 `can not use a parent that is not a container or list`）。
  因此 CF-044~CF-046 改成一条路径一条 SET。
- `sc_rfboard_cli` 那一行的格式：
  `[volatile = 369.00 mA, config = 369.00 mA, default = 528.00 mA]`，
  SET 成 369 之后 `config` 就是 369.00 —— 脚本比的就是 `config`。
- `rfboard_data.json` 的键名（脚本读的）：
  `sp_ds_1p2g_veq_tilt_db`、`ds_hybrid_pa_bias_ma`、`us_final_pa_bias_ma`、
  `ds_driver_bias_ma`、`us_legacy_att_before_lna_attenuation_db`、
  `us_legacy_att_after_lna_attenuation_db`、`us_fdx_out_vceq_tilt_db`、
  `us_fdx_out_att_attenuation_db`。
- 那次日志里 `north-us-pa-bias` 和 `south-ds-pa-bias` **写进去没生效**
  （读回还是 498.5）。CF-045 的读回比较会把这种情况报成失败，这是模板
  期望 4 要的结果。

**没有 DUT 就确认不了的部分（开放问题）**

1. 本固件（00.04.006ER3）上 `GET /rf-components/...` 到底能不能用？
   `IT_DUT_REFERENCE.md` 说不能，但老日志（01.02.008）里有时能读到
   （返回过 19、9.5、369）。若能读，CF-044~CF-049 可以直接过；不能读就是
   上面的偏差。
2. 本固件上 `SET /rf-components/...` 的叶子（除了 switch path）能不能真的
   写进单元？参考里只记了 switch path 被拒。
3. CLI 的 `config` 字段是不是对应 gNMI 的非易失路径、`volatile` 对应易失
   路径？pa-bias 的证据支持这个理解，但 CF-044 的 EQ 组件有两条路径，
   如果易失的那次 SET 也覆盖了 `config`，CF-044 的 `config` 断言要改。
4. `rfboard_data.json` 落盘的延迟有多久？脚本轮询 60 s；如果固件的 debounce
   更长，要加长。
5. `SET /software-upgrade/update-type` 在本固件上被拒，是因为只发了
   update-type，还是因为四个路径整包也拒？模板参考日志说整包在
   00.04.006ER3 上被接受并真的升级了。
6. 升级用的 file-name 要不要带 `/HTTP/` 前缀？模板 Procedure 里带，
   User Guide 9.18.2 和模板参考日志里不带；脚本用不带的那一种。
7. `LNA_MODE_*`、`DS_TRACKER_*`、`EC_CONV_*` 这几个枚举的完整取值没有文档，
   脚本只断言前缀。
8. ds-monitor 的 stage 数按 User Guide 是 5 个（老日志里也是 5 个）。

**验证**

- 全组 dry run：34 项全过。
- 全树 dry run：339 项，324 passed / 15 skipped / 0 failed。
- RobotCode analyze：157 文件、0 errors、17 warnings、0 infos、27 hints
  （与基线一致）。
- 没有新增公共关键字，用的都是 `IT_Common.resource` 里已有的。

### CF-053 ~ CF-061 — CUST_FACING | GRPC Tests / DS Tracker (Ch13) / SSH (Ch14) / MSC (sc_msc_cli)（2026-11-26）

这一轮复核的是 CUST_FACING sheet 最后的 9 项：CF-053（gRPC wbfft capture）、
CF-054（gRPC 硬件安装三步）、CF-055（gRPC US FDX DAC）、CF-056（DS Tracker）、
CF-057~CF-060（SSH，User Guide 14）、CF-061（`sc_msc_cli`）。生成器是
`IT/_generator/sheet_cust_facing7.py`，脚本在 `IT/CUST_FACING/CF-05x/`、
`CF-06x/`。CF-053 和 CF-054 在旧模板里是同一个 id（CF-054）下的两个 row，
2026-12-07 按新模板拆成两个套件。

**这一轮只做了文档复核，没有上机**：本轮的要求是「基本能力已经测过，这一轮
只管调用」。所以下面每一条「DUT 回答什么」都来自 `IT_DUT_REFERENCE.md`
和模板 xlsx 里那一列**实测记录**（`Viper_LE-CAMP-00.04.006_IT_20261111.md`
的第 8 列，记着当初跑这条时终端上真实打出来的字），没有一条是这次现量的。

| ID | area | 用例 | 这一轮的重点 |
| --- | --- | --- | --- |
| CF-053 | GRPC Tests | 1 | WBFFT capture；本镜像没有 wbfft 数据，capture 如实失败 |
| CF-054 | GRPC Tests | 3 | 硬件安装三步；本镜像 SetInitialConfiguration 被 HAL 拒绝，StartCalibration 因没有信号源在 stage 1 失败 |
| CF-055 | GRPC Tests | 2 | DAC power mode 的 GET/SET，mode 读完再还原 |
| CF-056 | DS Tracker (Ch13) | 4 | 模板全流程（升级→配置→进程→monitor→syslog）；实机复测 2/4——升级/SET/进程/loop 通过，stages 4-5 与 syslog 为时序待定 |
| CF-057 | SSH (Ch14) | 1 | banner：除了新会话，再加一层「文件里确实写进去了」 |
| CF-058 | SSH (Ch14) | 2 | 认证设置 + idle timeout；**BENCH**，设置全部还原 |
| CF-059 | SSH (Ch14) | 4 | 用户表（32 个，满的）、客户端 key、主机 key、当前用户的 key、live sessions |
| CF-060 | SSH (Ch14) | 2 | eCM：密码生成是台子步骤，脚本只做 DUT 能回答的部分 |
| CF-061 | MSC (sc_msc_cli) | 4 | 9 条命令；set_msc_state / set_msc_controller 没有实现，值不会变 |

合计 **22 条用例**（原来 16 条）。

---

#### CF-053 — gRPC：WBFFT capture（1 条）

旧模板里这一项和硬件安装同属 CF-054（同一个 id 下的两个 row），2026-12-07
按新模板拆成 CF-053（wbfft capture）和 CF-054（硬件安装三步）。用例本身没有改。

**改了什么**

1. **WBFFT capture 原来只有一句 `Log`**，模板的期望（要看到
   `wbfftCaptureResults` / `wbfftCaptureNumber` / `wbfftConfigurationTime`）
   一个都没断言。现在改成：拿 answer 里带 `wbfftCaptureResults` 的那一份，
   逐个字段查存在，再查 `binResults` 非空、`wbfftCaptureNumber` 是数字、
   `wbfftConfigurationTime` 里有 `localTimestamp`。
2. **capture 的失败被写成了人话**：这一版固件**根本没有 wbfft 数据**
   （gNMI 的 `GET /wbfft-capture` 是 `NotFound`，树里一个 wbfft 叶子都没有，
   `wbfft-capture-v1` 只出现在 capabilities 里），所以 gRPC 这一路大概率回
   `{ "failure": { "status": "FAILURE", "message": "failed RfiHalCfg:startWbfftMeasurement" } }`。
   脚本先看 answer 里有没有 `failure`，有就直接 `Fail`，失败信息写
   「The wbfft capture is not available on this image, the DUT answered: ...」。
   **没有把「拿不到数据」写成通过。**

**偏差**

- 本镜像没有 wbfft 数据 → CF-053-1 如实失败。
- 这是**镜像的限制**，不是脚本的 bug；脚本把 DUT 的原话带在失败信息里。

---

#### CF-054 — gRPC：硬件安装三步（3 条）

模板的三步：GetPreAlignmentStatus / SetInitialConfiguration / StartCalibration。

**改了什么**

1. **GetPreAlignmentStatus 原来只 `Log` 了 TCP**，`Should Be True
   ${registration}` 也只查了一个布尔。模板的期望是「和 get_pab_status
   以及两个 north port 的 gNMI 读数一致」，所以现在改成三条**一致性**断言：
   - `ecmRegistration`（gRPC）== `eCM online`（`sc_cli get_pab_status`）
   - `northPortInputTcp`（gRPC）≈ `north-port-status/rx-adc-input-power-dbmv-tcp`（gNMI）
   - `northPortMonitorDsInputTcp`（gRPC）≈ `north-port-monitor-status/rx-adc-input-power-dbmv-tcp`（gNMI）
   两个功率的容差取 **1 dBmV**：三次读数不在同一瞬间（实测 gRPC 35.678987
   vs CLI 35.643831，差 0.035），1 dBmV 足够松、又不会把「读了另一个点」
   这种错误放过去。
   原来的 `sc_cli get_north_port_status 0` 删掉了——它打 1024 个预均衡
   系数（`IT_DUT_REFERENCE.md` 明确说别把它整个放进断言信息里），而且
   模板要比的是 gNMI 的两个读数，不是 CLI。
2. **SetInitialConfiguration 原来只有 `Grpc Should Succeed`**。这一版固件
   的 HAL 拒收端口配置（`Failed to set NorthPortConfiguration to HAL` /
   `... SouthPortConfiguration ...`），所以脚本先看 `failure`，有就
   `Fail`（写明被拒），没有才走 `Grpc Should Succeed`。
   另外这条**会改 lineup**（payload 里 extended upstream 是 684 MHz，台子上
   现在是 396 MHz），所以调用前后各读一次 `sc_cli get_spectrum_allocation`，
   变了就用 `sc_cli set_spectrum_allocation <description>` 放回去；suite
   teardown 里还有第二道保险。
3. **StartCalibration 原来是自己拼的 `Evaluate`**（取 `progress.status`、
   看有没有 `failure`）。现在：报的 stage 要是
   `CALIBRATION_STAGE_DS1→DS2→DS3→US1` 的**前缀**（台子上没有信号源，
   流会在 stage 1 就失败，所以只能查前缀，不能查全序），然后按模板去
   clish 读 `configure calibration` → `show calibration-status`（这一步
   原来完全没有，是模板里的一句话），最后流必须以 success 收尾。

**偏差**

- `SetInitialConfiguration` 被 HAL 拒 → CF-054-2 如实失败。
- `StartCalibration` 没有信号源 → 流报 `Alignment failed for stage:1`
  → CF-054-3 如实失败（`IT_DUT_REFERENCE.md` 里就是这条）。
- 两条都是**镜像的限制**，不是脚本的 bug；脚本把 DUT 的原话带在失败信息里。

---

#### CF-055 — gRPC US FDX DAC power mode（2 条）

模板三条期望：GET 读出当前 mode；SET ENABLED/DISABLED 被接受且之后的 GET
返回新 mode；US FDX 路径随之变化。

**改了什么**

- GET 原来只 `Log`。现在先 `Grpc Should Succeed`，再从 answer 里取 mode
  （顶层 `mode`，或者 `success` 里的 `mode`——有的服务会包一层），断言它是
  **ENABLED 或 DISABLED**（用 `endswith` 判断，`DISABLED` 不会误判成
  `ENABLED`）。
- SET 原来只有两次 `Log`。现在：每个 SET 都查 answer 里**没有** `failure`
  对象（被拒的 call 带 `failure`，不带 `success` 的服务也能查出来），SET
  之后各 GET 一次并断言 mode 变成 ENABLED / DISABLED。
- mode 是 **volatile** 的，脚本在 `TRY/FINALLY` 里把**原来的 mode 放回去**
  （原来完全没还原）。

**没做的**

- 模板第 3 条「US FDX 路径随之变化（DAC enabled/disabled）」没有断言：
  真正切 DAC 的是 HAL 的 `/leap/np_dac_power_mode_set 0 0`，而
  `IT_DUT_REFERENCE.md` 里只有这个 **setter**，没有 getter；AMP 自己
  （`palSetFdxUsDac()`）根本从来不调它。所以「路径行为」目前只能用
  volatile 的 gRPC 值来间接看。**待确认：HAL 有没有读 power mode 的命令。**

---

#### CF-056 — DS Tracker（3 条）

模板五条期望：UpgradeDpm / SetDpmConfiguration 返 SUCCESS；两个进程在跑；
`ds-monitor-data` 里 `current-loop-state-status = DS_TRACKER_RUNNING_ENABLED`
且 5 个 stage 全 true；syslog 里每周期有 "Cached DS telemetry stage:0..4"；
重启后冷启动等 1800 s。

**事实**：这一版镜像**没有部署 DS Tracker**——gRPC 那一路答
"Dstracker is not ready."，gNMI 树里也没有 `ds-monitor-data`。

**改了什么**

- **SetDpmConfiguration** 原来 `Grpc Should Succeed` + 查 `enabled` 一个字段。
  现在先看 `failure`，有就 `Fail`（写明「The DS Tracker is not deployed on
  this image」），没有才往下走；成功的话把**整份配置**逐字段比回去：
  `periodInSeconds 3600`、`numberOfWbfftCaptures 200`、
  `numberOfAggregation 60`、`startFrequencyHz 108000000`、
  `endFrequencyHz 1218000000`、`fftSize 16384`、`samplingRateHz 1647000000`、
  `outputScale 6`、`aggregationPeriodMs 200`、
  `totalMeasurementDurationMs 200`、`adjustmentThresholdRange[0].minValue
  188946946` / `maxValue 381364161`（proto3 会省掉 0 值字段，所以没有断言
  `startupDelaySeconds`）。
- **monitor data** 原来只 `Log`。现在先看 gNMI 的原始回答（用
  `Gnmi Get Raw`，不 judge 退出码，这样失败信息能自己写），不是 JSON 就
  `Fail` 并说明这个镜像没有 `ds-monitor-data`；是的话查
  `current-loop-state-status` 和 5 个 `DS_MONITOR_STAGE_*` 的
  `last-stage-status` 全是 true。
- **进程 + syslog** 原来只有两条 `Log`。现在查 `dstracker-launcher.sh` 和
  `/images/ds-tracker/app/dstracker` 两个进程名，syslog 里查
  `Cached DS telemetry stage:0` … `:4` 五行。

**台子步骤**：模板第 1 步 UpgradeDpm 需要一台 HTTP 服务器 + dstracker
二进制，脚本做不了，写在 suite 的说明里（跟 PAB-016 一个路子）。

**要注意的**：syslog 的遥测是**一个周期写一次**，模板给的周期是 3600 s，
所以刚配好的一段时间里 syslog 里还没有这些行——这条断言要 tracker 已经跑
过至少一个周期才成立。模板的第 5 条（重启后冷启动等 1800 s）没有做，
那要重启 DUT。

---

#### CF-057 — SSH 登录 banner（1 条）

模板两条期望：新会话显示 banner；`configure banner login no` 之后不再显示。

**改了什么**

- 原来的三条文字断言（`Enter TEXT message` / `Login banner configured.` /
  `Login banner cleared.`）跟模板 xlsx 里那一列**实测记录**逐字对得上
  （`Enter TEXT message.  End message with /end on a line by itself ...`、
  `Login banner configured.`、`Login banner cleared.`），所以保留。
- **加了中间那一步**：banner 落在 DUT 的
  `/mnt/sc_nonvol/ssh/.loginBanner`（`IT_DUT_REFERENCE.md` 里有），所以
  配置好之后读一次这个文件，断言里面确实有 banner 文字。这样「配置命令
  被接受」和「banner 真的写进去了」是两层，不会出现「命令没生效但新会话
  恰好也没有 banner」的假通过。删掉 banner 之后同样再读一次文件。
- **整段放进 `TRY/FINALLY`**：不管中间哪一步失败，`FINALLY` 里都会执行
  `configure banner login no`，台子上不会留下一个 banner。原来的写法是
  顺序执行，失败就会把 banner 留在 DUT 上。

---

#### CF-058 — SSH 认证设置 + idle timeout（2 条，BENCH）

模板三条期望：`debug ssh show auths` 反映两个认证设置；关掉密码认证之后
只有公钥能登录；idle-timeout 60 会掐断空闲会话，0 表示不掐。

**原来只有两条 `Log` + 一句 `Should Not Be Equal ${auths} ${EMPTY}`**
（这句什么都证明不了）。

**改了什么**

- **读设置**：现在按标签取值并断言值的形态——
  `Password Authentication`（DUT 打印的是 `Password Authentication : yes`，
  冒号前有空格）和 `Public Key Authentication`（`Public Key Authentication: no`，
  冒号前没有空格，两种分隔符 `Get Cli Field` 都吃）都必须落在 yes/no 里；
  `SSH Idle Timeout` 必须是 `unset` 或者 1~3600 的秒数。
- **改设置**：按模板的顺序走一遍（password-auth → password-auth no →
  public-key-auth → public-key-auth no → idle-timeout 60 → idle-timeout 0），
  每一步之后用 `debug ssh show auths` 读回来，断言**报告出来的值和 DUT
  的行为一致**：
  - DUT 拒绝关掉某个认证方式时（`Error: Cannot disable password
    authentication — no user would be able to login via SSH`）值必须没变；
  - DUT 接受了的话，值必须变成 no。
  这样两种台子状态（有没有用户已经有公钥）都能测，而且测的是「设置生效
  且被报告出来」，不是「文本里有没有某个词」。
- **idle timeout**：写 60 之后 `debug ssh show idle-timeout` 必须读回 60
  （按数字比，不是按字符串比），最后放回原值。
- **还原**：原值在 case 里存成 suite 作用域的变量，case 内的 `FINALLY`
  和 suite 的 teardown 各还原一次。还原的**顺序**有讲究：先把公钥认证
  打开（如果原来开着），再放回密码认证，最后把公钥认证放回原值——因为 DUT
  在「没有任何用户能登录」时拒绝关掉某种认证方式，顺序反了会还原失败。

**没做的**

- 模板第 2 条「关掉密码认证之后只有公钥能登录」和第 3 条「空闲会话 60 s
  后被掐断」**没有自动化**：
  - 现在的 SSH 库只有密码登录，没有用私钥登录的入口；
  - 也没有「开一条会话然后等服务器把它掐掉」这种关键字，而且 suite 自己的
    会话不能被掐（掐了就还原不了设置）。
  → **需要的公共关键字**（请协调者加，本轮没有加）：
  `IT COMMON - Wait For Ssh Session To Close`（开一条会话、等待服务器的
  空闲超时、再确认它真的断了），以及一个用私钥登录的 SSH 入口。
- **BENCH 标签保留**：这一项本来就在 `IT/README.md` 的 BENCH 清单里
  （「the SSH authentication settings can lock the bench out」），脚本现在
  真的会去关密码认证，所以这个标签比原来更重要。

---

#### CF-059 — 用户与 key 管理（4 条）

模板五条期望：用户能加/删（最多 32 个）并在 `debug login show
configured-users-db` 里列出来；客户端公钥能导入/显示/删除，每个用户最多一把；
主机 RSA key 能生成/显示/清回 OpenSSH 默认；能建一个没有密码的用户、能不给
用户名导入公钥（给当前用户）；`show users` 列出所有 live 会话。

**这一项有两个坑，脚本原来两个都没处理**

1. **用户表是满的**：DUT 的表有 **32 个用户**（`test1`~`test30` + `amp_admin`
   之类），新建用户会「没地方放」。
2. **名字前缀会撞**：`test3` 是 `test30` 的前缀，所以查表要用
   `user=test3,`（带逗号）才区分得开。

**改了什么**

- **case 1（用户生命周期）**：先读表、数条目；**表满了就腾一个位置**——
  挑一个名字以 `test` 开头的用户，**记住它的哈希**，删掉它；然后建
  `cf059a`（模板用的是 `test3`，这里换成不会跟台子上别人的账号撞的名字，
  跟 xlsx 里那一列实测记录用的 `cf059a`/`cf059b` 一致），断言
  `User cf059a created successfully`；查表断言 `user=cf059a,` 在里面；
  再用 `hashed-password` 写一个**固定的 SHA-512 哈希**进去，读表断言哈希
  就是写进去的那个（原来这一步只有 `Log`）；最后删掉用户并断言表里没有了。
  腾位置的那个用户在 **suite teardown 里用原来的哈希放回去**。
- **case 2（客户端公钥）**：在 DUT 的 `/tmp` 里 `ssh-keygen` 生成一对
  RSA key（模板就是这么做的），导入给 `cf059a`，断言 `Key added`；
  `show ssh client public-key user cf059a` 要有 `User: cf059a` 和
  `Key type: rsa`；**再导入第二把 key，断言 md5 digest 变了**——这就是
  「每个用户最多一把 key」（第二把覆盖第一把）；`show ssh client
  public-key` 的总表里也要有该用户；然后 `... no` 删掉，断言 `Key
  deleted` 且 `show ssh client public-key user cf059a` 回
  `No public key configured for user`。
- **case 3（主机 key）**：`configure crypto key generate` →
  `show ssh host public-key` 要有 `AMP PUBLIC KEY:` 和 `ssh-rsa` →
  `debug ssh clear hostKeys`（断言 `SSH host keys cleared.`）→
  `show ssh host public-key` 要是 `No RSA host key found.`（User Guide
  14.5.2 就是这么写的）。**这条自带还原**：清完就是出厂状态。
- **case 4（无密码用户 + 当前用户的 key + live sessions）**：
  `configure username cf059b`（不给密码）→ 查表断言它的 `pwdHash` 是空的；
  导入公钥时**不给用户名**（作用于当前用户 amp_admin）——导入前先把 DUT
  上 amp_admin 的原 key 从 `/mnt/sc_nonvol/ssh/authorized_keys/amp_admin`
  读出来，导入后**把原 key 导回去**（原来没有的用户就删掉脚本自己导的那把）；
  最后 `show users` 要有表头 `USER` 和当前会话的 `amp_admin`。

**要确认的**

- 客户端 key 的**长度**：RSA-2048 的公钥约 380 字符，模板 xlsx 里的实测
  记录就是用这么长的行 `configure crypto key import public-key "ssh-rsa
  AAAA..."` 导入成功的（当时是 RSA-4096，约 560 字符），所以长度应该没问题，
  但**没上机验过**。
- `debug login show configured-users-db` 里的**哈希**是不是能原样写回去
  （`configure username <name> hashed-password <hash>`）——xlsx 的实测记录
  里这条命令是通的，但还原一个**别的**用户的哈希没验过。

---

#### CF-060 — SSH 到 eCM（2 条）

模板三条期望：登录成功、出现 `CM>` 提示符；能在 `CM>` 下执行命令；用今天
的日期失败时 2003-01-01 的密码能过。

**事实**：密码是 `HttpPoD.exe` 生成的 8 个字符（Windows 工具，台子步骤），
算法手册里没有，脚本也算不出来。xlsx 的实测记录里登录成功后的提示符是
`CM_Console>`（不是模板写的 `CM>`）。

**改了什么**

- case 1：读 `sc_cli get_snmp_cm_status` 断言 `eCM is OPERATIONAL`，
  再 `ping -c 2 -W 3 ${CM_SNMP_ADDRESS}` 断言 `0% packet loss`。
- case 2：在 DUT 上跑 SOP 里那条 ssh 命令，但加 `-o BatchMode=yes`
  （免得等那个我们生成不出来的密码），断言 eCM 的 ssh server 回
  `Permission denied`——这说明 eCM 在、sshd 在、而且它要密码。
  **真正的登录（`CM_Console>` 提示符、跑 eCM 命令）还是台子步骤。**

---

#### CF-061 — `sc_msc_cli`（4 条）

模板六条期望。`IT_DUT_REFERENCE.md` 和 xlsx 的实测记录给了确切输出：
`MSC state: RUNNING (3)`、`MSC controller: NONE (0)`、
`MSC stats: successful_forwards : 21 / failed_forwards : 0`、
`MGC timeout: 300 seconds`、`Bypass controller decision: disabled`，以及
set 的回话 `MSC state set to: RUNNING` / `MSC controller set to: ASC` /
`MGC timeout set to: 300 seconds.` /
`Bypass controller decision set to: enabled`，
越界的回话 `ERROR: invalid timeout 3700 (valid range: 1-3600 seconds)`。

**改了什么**

- case 1（读）：原来只有五条 `Should Contain <标签>`，只查标签在不在。
  现在：
  - state 的名字必须是 INIT/RUNNING/SUSPEND 之一，**括号里的数字必须跟
    名字对上**（INIT=1 / SUSPEND=2 / RUNNING=3，User Guide 10.14.1）；
  - controller 同理（NONE=0 / PAB=1 / ALN=2 / ASC=3 / MGC=4）；
  - stats 的两个计数必须是数字；
  - MGC timeout 必须是 1~3600 的秒数；
  - bypass 决定必须是 `enabled` 或 `disabled` **两个词之一**——
    这里原来写的是 `Should Contain ... enabled`，而 `disabled` 里就有
    `enabled`，那条断言永远过，是个典型的假断言。
- case 2（set state / set controller）：按模板跑 `set_msc_state 3`、
  `set_msc_controller 3`，断言回话是 `MSC state set to: RUNNING` /
  `MSC controller set to: ASC`；然后读回来，断言**值没有变**（User Guide
  10.14.2 的 WARNING：这两个 setter 在这一版没有实现，命令成功但状态不变）。
  符号名（`set_msc_state RUNNING`）也跑一遍，断言状态还是一个合法的枚举
  ——模板第 2 条说符号名要么被拒要么被当成 0，但**在 setter 没实现的前提
  下这两种情况在值上看不出来**，所以只能查「状态没有变成非法的」。
- case 3（MGC timeout）：读原值 → 设 300 → 读回必须是 **300（按数字比）**
  → 设 1 和 3600（区间两端都要被接受）→ 设 3700，断言回话里有
  `invalid timeout 3700` 和 `valid range: 1-3600 seconds`，并且**读回来的
  值没变** → `FINALLY` 里放回原值。
- case 4（bypass）：设 1 → 读回必须**正好是** `enabled`；设 0 → 读回必须
  正好是 `disabled`；`FINALLY` 里放回原值（`enabled`→1，`disabled`→0）。

**要确认的**

- 模板第 2 条「符号名被拒或被当成 0」在 setter 没实现时**观察不到**，
  现在只查了「状态还是合法枚举」。真要分清，需要 DUT 打印 set 的回话。
- `set_msc_state 3` 之后「状态不变」这条断言，前提是 MSC 不在这两次读数
  之间自己换状态（MSC 的状态是跟着硬件状态走的）。两次读数是挨着的，
  风险很低，但它是**唯一一条依赖台子状态**的断言。

---

#### 这一轮共用到的两个坑

1. **Robot 把一个 cell 按 2 个以上的空格拆成参数**。Python 里把一条长的
   body 拆成两个字符串拼起来时，如果断点落在**表达式**或**断言消息**
   中间，拼出来的那 4 个空格就会把表达式劈成两个参数
   （`Evaluate` 报 "got multiple values for argument 'modules'"，
   `Should Be True` 报 "positional argument after named arguments"）。
   这一版所有跨行的表达式/消息都改成**断点后面不带空格**（拼起来是连续
   的），长命令同理（CF-060 那条 ssh 命令一度被劈成两半，命令少了
   `-o BatchMode=yes ... exit`）。
2. **`IF` 的条件是 Python**：`${count}` 是文本、`$count` 才是对象。
   `IF    ${count} >= 32` 会拿字符串比数字，直接抛异常；正确写法是
   `IF    $count >= 32`。

#### 静态检查

```
.venv/bin/robot --dryrun ... IT/CUST_FACING/CF-053 ... CF-061
22 tests, 22 passed, 0 failed
.venv/bin/robotcode analyze code IT/CUST_FACING/CF-05[3-9] IT/CUST_FACING/CF-06[01]
Files: 9, Errors: 0, Warnings: 0, Infos: 0, Hints: 0
```

全树的数字：`Files: 157, Errors: 0, Warnings: 17, Infos: 0, Hints: 27`
——和基线一样。（写的过程中另一个 agent 正在改 LED 那组
`IT/CUST_FACING/CF-025~CF-027`，中间短暂出现过 23 条 warning，
那 6 条是他们的 `${c}` / `${v}` 未定义，不是本组的文件；本组 9 个文件
自己跑是 0 warning 0 hint。）

全树 dry run：`339 tests, 324 passed, 0 failed, 15 skipped`（那 15 条
skip 是 ASC 那边带 `robot:skip` 的用例）。

#### 还没有答案 / 需要台子或手册的问题

1. **CF-053 的 WBFFT capture**：这一版镜像没有 wbfft 数据，capture 与
   「capture 之后的比对」都无法执行。是不是要在这一轮直接判「跳过」，
   还是让它如实失败？
2. **CF-055 第 3 条期望**（US FDX 路径随 DAC 模式变化）：HAL 只有
   `/leap/np_dac_power_mode_set`（setter），没有 getter，需要确认有没有
   别的读法。
3. **CF-056 的 syslog 断言**：遥测一个周期（模板给的是 3600 s）才写一次，
   这条断言要 tracker 已经跑过一轮；升级 dstracker 二进制和「重启后冷
   启动等 1800 s」都是台子步骤。
4. **CF-058**：认证设置的**还原顺序**、DUT 拒绝关认证方式时的行为，都
   要在准备好的台子上验一次；「空闲 60 s 被掐断」需要一个新关键字
   （`Wait For Ssh Session To Close`）和一个用私钥登录的入口。
5. **CF-059**：客户端公钥的长行导入、`hashed-password` 还原别人的用户、
   腾位置用的用户（`test*` 里挑一个）会不会跟台子上别人的账号冲突，
   都要在台子上确认。
6. **CF-060**：`CM_Console>` 提示符和 eCM 命令要 HttpPoD.exe 的密码，
   是台子步骤；脚本只能证明 eCM 在线、可达、并且要密码。
7. **CF-061**：符号名被拒还是被当成 0，要 DUT 打印 set 的回话才看得见。

#### 一个全局的小问题（不是本组的）

`IT_CONVENTIONS.md` 写的是「第一个 tag 是 sheet 名」，但
`IT/_generator/writer.py` 里 `tags = list(case["tags"]) or [spec["sheet"]]`
——只有**一个 tag 都不给**的时候才会补上 sheet 名，所以树里 157 个 suite
其实都没有 sheet tag。本组一开始按 `IT_CONVENTIONS.md` 写了 `CUST_FACING`
作为第一个 tag（8 个文件都变成了 `CUST_FACING  CLI  WRITE` 这种），跟其它
52 个 CUST_FACING suite 不一致（那时这一组是 8 个文件、全表 60 个 suite）。

**协调者已定：CUST_FACING 全表统一成树里的实际做法——第一个 tag 是区域
（CLI / FILE / GNMI / GRPC），不带 sheet 名。** 本组 8 个文件已经改过来，
与其它 52 个 suite 一致（2026-12-07 拆出 CF-053 之后这一组是 9 个文件、
全表 61 个 suite）。

「文档与代码对不上」这件事本身留给用户定：要么把 `writer.py` 改成总是把
sheet 名放到最前面（那要重新生成 PAB / ALIGNMENT / ASC 三张表），要么把
`IT_CONVENTIONS.md` 里那句话改成「第一个 tag 是区域」。本轮没有动其它三张
表，也没有改 `IT_CONVENTIONS.md`。

---

## 2026-11-27 新固件 00.04.006ER3 上的逐项实机测试（ASC 不测）

这一轮是**跑**出来的，不是复核出来的。固件 `Viper_LE-CAMP-00.04.006ER3-
20261111192638-PROD.img` 刷进 DUT 之后，按用户的口径逐项跑 IT：**ASC 不测**，
CHANGELIST 不存在也不测；每一项单独一次 Robot 运行，记录**每一项的结果和
实测耗时**。

### 怎么跑的

| | |
| --- | --- |
| 逐项跑法 | `tools/run_items.sh`（新写）：一项一次 `robotcode robot` 运行，跑一项记一行到 `result/item_timings_<date>.csv` |
| 耗时口径 | **墙钟耗时**：该项第一个关键字开始 → 最后一个关键字结束，含 suite setup / teardown。单位到秒 |
| 汇总 | `tools/campaign_report.py`（新写）：把 CSV 和 `result/run_*/output.xml` 合起来出 markdown 表（每项一行）+ 每表汇总 + 没通过的清单 + 最慢的 15 项 |
| 实测 | DUT = `2001:50:7:34:c89:8fab:7e51:b970`，序列号 `SCMLSC25240006`，HW 04.0，SW `00.04.006ER3` |

跑法上走过两次弯路，都改了：

1. **一遇到失败就停**——结果 ALIGNMENT 15 项只跑了 6 项。用户问「ALN 一共
   15 项，为什么没有测试完」。改成一项跑完，失败的记下来、继续往下跑，
   最后统一报没通过的清单。
2. **跑整张表**——那样每项的耗时会被前后项的 setup / teardown 搅在一起，
   算不准。改成一项一次运行，耗时才是这一项自己的。

### 这一轮查明的事

这一节是这一轮 campaign 的全部发现，按发现的时间排：

| # | 发现 | 在哪里 |
| --- | --- | --- |
| 1 | 管理通路挂在 eCM 上，等「连上了」不算「能用了」 | 下面第 1 条 |
| 2 | `reset` 是异步的，等「DUT 在吗」会误报 | 下面第 2 条 + 「修复之后的实测」之后那一条 |
| 3 | HAL 的 `rx_adc_backoff_db` 约束把 north 口配置写入全挡了 | 下面第 3 条 |
| 4 | 写 north 口参数会让 AMP 做渐进 EQ 表更新，那 100 秒 DUT 不接连接 | 「这一轮改的公共设施」之后 |
| 5 | `set_attenuation 8 0.00` 会让 DUT 失联约 100 秒 | 同上 |
| 6 | `NP_DS_INVERSE_EQ` 的 config 写不回去（-0.05 dB 高于命令的最大值） | 同上 |
| 7 | ALN-001 依赖 DUT 的状态，必须在恢复出厂之后跑 | 「修复之后的实测」之后那一条 |
| 8 | `sc_cli factory_default` **自己不会重启 DUT**，它只是把出厂配置重新载入运行系统 | 下面第 8 条 |

#### 1. 管理通路挂在 eCM 上：等「连上了」不算「能用了」

DUT 是**通过 eCM 的接口**访问的。eCM 重新 ranging 时（PAB FreeRun、
DUT 重启），管理通路就断了；SSH 的传输层却**不会马上察觉**——socket 还开着，
只是没人回话。于是：

- 命令被写进一个**没人读的通道**，每一条都跑到自己的超时；
- 更糟的是，**下一条命令读到的是上一条的残留**。CF-017 里 CF-017-6
  （`sc_rfboard_cli set_attenuation 8 15.00`，DUT 不回话）之后，
  CF-017-7 读到的是 EEPROM 表、CF-017-9 读到的是温度输出——全是错位的。

用户给的判断是对的：**输入 `sc_cli set_pab_config` / `pab_control stop` /
`pab_control free_run` 之后，先检查连接情况，等连接完成再进行命令输入。**

做法：新增公共 keyword `IT COMMON - Wait For Dut Management Path To Come Back`
（插在 ALN-002~006、ASC-032、PAB-001 的 FreeRun 之后），它**不光等会话建起来，
还要 DUT 真回一句**（`echo PATH_UP`），回不来就重试到超时，并把等待秒数记进
日志——eCM 要多久是这次实测要拿的数字。

#### 2. `reset` 是异步的：「Wait For Dut To Come Back」会误报通过

CF-014 的失败现场（`result/run_20261127_104219_CF-015`）：

```
10:42:39  reset                    ← 复位请求发出去
10:42:40  Wait For Connection PASS ← 0.5 秒就"连上了"
10:42:41  gnmic 命令 → Connection reset by peer
```

复位命令是**异步**的：DUT 还在重启中，SSH 端口就已经接受连接了，所以旧版
等待 keyword 0.5 秒就通过了；紧接着 DUT 真的重启，把会话打断。

**光「连上了」不能证明 DUT 回来了。** 等待 keyword 改成：连上之后**发一条命令
并等到回答**，回不来就重试（`IT COMMON - Wait For Dut To Come Back`）。
CF-014 自己另外用 boot_id 校验「确实重启过」，所以它能扛住这个竞态。

#### 3. HAL 的约束把整个 north 口配置写入挡在门外

ALN-003/004/005/006 **全部**挂在 `failed RfiHalCfg::setNorthPortConfig`。
DUT 的 journal 里是：

```
Constraint not satisfied (message: proto.brcm.proton.amp.NorthPortConfiguration,
                          field: rx_adc_backoff_db, numeric: 16.5..22.5)
```

DUT 当时的 `rx_adc_backoff_db` 是 **3.0**，在 HAL 允许的 16.5..22.5 之外，
于是**每一次 north 口配置写入都被拒**。CF-008/CF-009/CF-012/CF-013 的连带
失败也是这个原因。

恢复出厂（clish 的 `restore factory config`）之后 HAL 回到 16.5，ALN-007~015
**9 项全过**——证明那些红是**脏状态**，不是脚本的问题。

注意 `sc_cli factory_default` **自己不会重启**，要 `sc_cli factory_default &&
sync && reboot -f` 才是完整的恢复出厂；用户后来指定用 clish 的
`restore factory config`。

#### 8. `sc_cli factory_default` 不会重启 DUT（2026-11-30 实测）

CF-004 在 2026-11-30 10:50 跑：`sc_cli factory_default` 之后用例一直等
「重启」，**20 分钟超时失败**。查下来是**命令的语义**不对：

```
10:50:23  sc_cli factory_default      ← 命令一个字都不回
10:50:26  bash-3.2#                   ← 3.4 秒就回来了，DUT 还活着
11:00:49  cat /proc/uptime → 237255   ← uptime 从 236633 一路涨到 237316
```

**uptime 一直在涨 = DUT 根本没重启。** DUT 的 journal 说出了它干了什么：

```
sc_asc:     Calib Reset triggered
sc-nonvol:  ResetConfig - Performing action 'Calib Reset'
sc-nonvol:  Read ScNonVolData data from /card0/amp/ampapp_data.json.default
sc_rfboard: Read RfBoardNonVolData data from /mnt/sc_nonvol/rfboard_data.json.default
```

也就是说 **`sc_cli factory_default` 是「把出厂默认配置重新载入运行系统」**，
不是「恢复出厂并重启」。配置确实被换了（对比备份：
`np_ds_inverse_eq_tilt_db` 从台架的 -0.79 dB 变成出厂的 -0.05 dB，
`station_mode` 从 `single` 变成 `cascading`，`pab_completed_config_flag`
从 true 变成 false），但 **DUT 不重启**。

所以 CF-004 改成：

- 用例 1 先断言「出厂配置真的进了运行系统」——拿
  `/mnt/sc_nonvol/rfboard_data.json` 和 `rfboard_data.json.default` 比
  `np_ds_inverse_eq_tilt_db`（写回是非同步的，所以放在轮询循环里）；
- 然后**自己重启 DUT**（`IT COMMON - Reboot The Dut And Wait For It`），
  再用 `show version` 证明 init 跑完了；
- **teardown 里把备份写回之后也要重启一次**：配置是开机时读的，不重启，
  运行系统里还是出厂值，下一项就跑在脏 DUT 上了。

### 这一轮修的脚本 bug

| 项 | 问题 | 改法 |
| --- | --- | --- |
| CF-019 | 恢复时把**非法**的 backoff（3.0）写回去，于是后面每一次 north 口写入都被 HAL 拒 | 只在旧值合法（16.5 ≤ v ≤ 22.5）时才写回旧值，否则写回 16.5 |
| CF-014 | `Should Match Regexp` 的 `^`/`$` 是**按行**匹配的，值里带换行就永远不匹配 | 先 `.strip()` 再匹配；重启前后的比较也先 strip |
| CF-028~031 | `sc_led` 用 `Run Clish Command And Return` 跑 | 改成 `Run Linux Command And Return`——它在 `/usr/sbin/sc_led`，clish 只会回 `Syntax error: Unknown command` |
| CF-014 | HAL 的 JSON 切片 `$hal[begin+1:end]` 把花括号切掉了，`json.loads` 报 `Extra data` | 切片保留右花括号：`$hal[begin:end + 1]` |
| CF-017-10 | 标定复位之后**用写命令去读回**（`sc_rfboard_cli set_attenuation 0`），DUT 回的是**用法说明**而不是那张表，所以「表有没有还原」这条断言拿到的根本不是表 | 读回改用 **get** 命令（`get_attenuation` / `get_var_tilt` / `get_pa_current`），`_restore_table` 多收一个 get 命令参数 |

另外两个表达式上的坑（Robot 的 `${x}` 是**文本**，`$x` 才是对象）：
`${x_original} in ('0','1')` 恒假（`'0'` 被换成数字 `0`），要用
`$x_original in ('0','1')`；`IF ${count} >= 32` 是拿字符串比数字，要用
`IF $count >= 32`。

### 这一轮改的公共设施

| 位置 | 改了什么 | 为什么 |
| --- | --- | --- |
| `lib/Viper/ViperSSH.py` | `_cmd_recv_with_retry`：命令超时之后**重建会话**（但不重发那条命令） | DUT 掉线后传输层不报错，通道还开着但没人读。不重建的话，一条超时的命令会把它后面**整个套件**的用例全部连累（每条各超时一次） |
| `lib/Viper/ViperSSH.py` | 新增 `_open_session_with_retry`：连接失败**等 DUT 回来**（6 次，每次间隔 10 秒）再放弃 | 设置里的 connect 超时只有 10 秒。DUT 忙着的那 100 秒里，每一条命令都死在 connect 上，一条命令就把后面 6 条用例全部连累 |
| `resource/Common/IT_Common.resource` | `Wait For Dut To Come Back` 改成「重试到 DUT 真能回话」 | 复位是异步的，只等会话建起来会误报通过 |
| `resource/Common/IT_Common.resource` | 新增 `Wait For Dut Management Path To Come Back` | 管理通路挂在 eCM 上，要等 DUT 真能回话（见上面第 1 条） |

**这些改动都会影响别的项的耗时**：等待从「连上就走」变成「等到能回话」，
每一项多花的时间就是 eCM / 重启真正需要的时间——这正是这次要量的数。

#### 写 north 口参数会让 AMP 做一次渐进更新，那段时间 DUT 不接连接

CF-017 在修复后反而更红（4 过 7 挂，之前是 6 过 5 挂），但**原因和之前不是
一个**：命令不再错位了，是 DUT 真的忙起来了。DUT 的 journal 里有：

```
[205.767] INFO SetAttenuation - Setting attenuator 1 (NP_DS_ATT_BETWEEN_LNAS) to 2.05 dB
[206.038] INFO SetVariableTilt - Setting equalizer 2 (SP_DS_1.2G_VEQ) to 456
[206.040] WARN SetVariableTilt - Tilt 999.99 dB above maximum 19.71 dB for equalizer 2 - capping to maximum
[215.737] INFO ChipUsrptr::SetDsNorthLineEqCoeffTable() - Update gradually the DS north line EQ coefficients table
```

写完 north 口的参数之后，AMP 开始**渐进更新**那条线的 EQ 系数表
（"Update gradually"）。这段时间里 DUT 连新的 SSH 连接都不接，于是：

- 写的那条命令超时（`sc_rfboard_cli` 要等 AMP 落定）；
- 后面每一条命令都在 connect 上超时（设置的 connect 超时只有 10 秒），
  **一连 6 条**都是 `Connect to DUT_IT_SSH time out 10`。

**一条命令把 DUT 弄忙，却让后面 6 条用例一起变红**——这是连累，不是那 6 条
用例各自的问题。两条改动：

1. **库层**：连接失败要**等**再重试（`_open_session_with_retry`：3 次，每次
   间隔 10 秒），而不是 10 秒就放弃。
2. **脚本层**：CF-017 里写 RF board 参数的地方（三个 raw 写、调整、标定复位）
   在写完之后加 `IT COMMON - Wait For Dut Management Path To Come Back`，
   并且给这些命令 120~180 秒的超时——写完先确认 DUT 能回话了，再发下一条。

顺带查到两件与本次无关、但值得记下来的事：

- DUT 上有个 cron 每 30 秒跑 `/usr/bin/kill_idle_ssh.sh`，它按
  `/mnt/sc_nonvol/ssh/shell_timeout.conf` 杀掉空闲的 SSH 会话。这个 DUT 上
  该文件是 `0`，也就是**关着的**，所以它不是超时的原因。
- `sc_rfboard_cli set_var_tilt_raw 2 456` 这个命令本身**不慢**：单独跑只要
  0.24 秒。慢的是它之后 AMP 的渐进更新。

#### `set_attenuation 8 0.00` 会让 DUT 失联约 100 秒

CF-017-10（标定复位后把配置写回去）里，写 north 口 LNA 前的衰减（index 8）为
**0.00 dB** 会让 DUT 整整 **100 秒**不接任何连接：

```
[784.074] INFO SetAttenuation - Setting attenuator 8 (NP_DS_ATT_BEFORE_LNA) to 0.00 dB
[785.645] INFO SetAttenuation - Setting attenuator 8 (NP_DS_ATT_BEFORE_LNA) to 0.00 dB   ← 会话断了之后重发了一次
[907.891] INFO SetAttenuation - Setting attenuator 8 (NP_DS_ATT_BEFORE_LNA) to 0.00 dB
```

写**是在 DUT 上做了的**（journal 里有），AMP 忙完之后值也回到了配置值
（`config = 0.00 dB`，读回来也是 0.00 dB）——**唯一丢的是命令的答案**，因为
会话在那 100 秒里断了。

所以**还原写不再因为丢答案就判失败**：脚本改成 `Run Keyword And Ignore Error`，
真正的断言是**后面那次读回**（读回来对不对，才说明写没写进去）。写丢了和写
没生效，读回会分得很清楚。

连接重试也从 3 次加到 6 次（每次间隔 10 秒，覆盖实测的 100 秒失联）。

#### NP_DS_INVERSE_EQ 的配置写不回去：-0.05 dB 高于命令允许的最大值

CF-017-10（标定复位之后把配置写回去）最后剩一条红。查下来是 DUT 自己的限制：

```
复位之前: 5 => NP_DS_INVERSE_EQ (actual value -0.79 dB, raw 193)
                   [volatile = -0.79, last_set = -0.79, config = -0.05, default = -0.05]
                   [minimum = -17.29 dB, maximum = -0.79 dB]
复位之后: 5 => NP_DS_INVERSE_EQ (actual value -0.79 dB, raw 193)
                   [volatile = -0.79, last_set = -0.79, config = -0.79, default = -0.05]
                   [minimum = -17.29 dB, maximum = -0.79 dB]
```

**这个均衡器的出厂默认值 -0.05 dB 比命令允许的最大值 -0.79 dB 还高**，所以
`set_var_tilt 5 -0.05` 回的是 `Success.`，值却不动——每次写都被限幅在最大值上。
也就是说这个 config 值**根本写不回去**。

而 `calib_reset` 干的事是：把板上**实际在跑**的值（-0.79）写进了 config
（原来 config 是 -0.05，可 -0.05 从来就没生效过，板上一直是 -0.79）。

所以脚本改成：

- **断言的是板子实际在跑的值**（actual / volatile）——那才是「表还原了没有」；
  这一项是能还原的。
- **写不回去的 config 值写进日志，不判失败**。模板对 CF-017 的期望是
  「calib_reset 返回成功」+「每个 set 值用 get 命令校验」，这两条都成立；
  「把配置写回去」是脚本自己加的**台架卫生步骤**（共享台子要留着配置），
  不是模板要求，所以 DUT 做不到的那一个分量不该把整项判红。

### 修复之后的实测（2026-11-27 中午）

| 项 | 修复前 | 修复后 |
| --- | --- | --- |
| CF-014 | FAIL，`Wait For Dut To Come Back` 在 `reset` 之后 0.5 秒就"通过"，紧接着的 gnmic 命令 `Connection reset by peer` | **PASS 1/1，343 s（5m43s）**——等待 keyword 改成「重试到 DUT 真能回话」之后，它等到了 DUT 真的重启完 |
| CF-017 | 11 个用例挂 5 个：CF-017-6 超时之后，CF-017-7~10 读到的是**上一条命令的残留**（CF-017-7 收到 EEPROM 表、CF-017-9 收到温度输出） | 中间几次 10/11（eCM 等待 + 连接重试之后，后面的用例不再被连累），最后 **PASS 11/11，380 s（6m20s）** |

CF-017 是这一轮改得最多的地方，前前后后跑了 6 次：

| 次数 | 结果 | 改了什么 |
| --- | --- | --- |
| 1 | 6/11 | （基线）命令错位：后面的用例读到上一条命令的残留 |
| 2 | 4/11 | 库层改成「命令超时之后重建会话」——命令对齐了，但 DUT 忙着，连接全超时 |
| 3 | 10/11 | eCM 等待 + 连接重试；剩 CF-017-10 挂在 `set_attenuation 8 0.00` |
| 4 | 10/11 | 还原写容错（丢答案不算失败）；读回还是用的**写**命令 |
| 5 | 10/11 | 读回改成 **get** 命令；剩 NP_DS_INVERSE_EQ 的 config 写不回去 |
| 6 | **11/11** | 断言板子**实际在跑的值**，写不回去的 config 记日志 |

#### `reset` 是异步的：等「DUT 在吗」会误报

ALN-003 在 campaign 里红了（8/12，昨天是 12/12），而红的**不是** DUT 的问题，
是**等待逻辑的竞态**：

```
[ALN-003-6] Reboot the DUT and wait for it to come back
    Should Be True    the DUT did not reboot, the age of the system went from 436.69s to 438.81s
```

clish 的 `reset` 是**异步**的：它先回一段 gNMI 的 UPDATE 响应
（`"path": "system-control/reset-control/reset"`），**DUT 过一会儿才真的下去**。
而等待 keyword 问的是「DUT 在吗」——DUT 还在（正要下去），于是等待 0.5 秒就
「通过」了，接着 uptime 只走了 **2.1 秒**，断言说没重启；后面 3 个用例
（ALN-003-7~009）全撞在正在关机的 DUT 上。

**「连上了」「能回话了」都不能证明「重启过了」**。证明是 **uptime 变小了**。
所以新加了一个 keyword：

```
IT COMMON - Wait For Dut To Have Rebooted    ${before}    timeout=1200
```

它一直读到 uptime **比复位之前小**为止（DUT 还在 → 继续等；DUT 下去了 →
读不到 → 继续等；DUT 回来了 → uptime 变小 → 成了）。ALN-002~006 和那个
gNMI 复位的用例都改成用它。

#### campaign 跑到一半，变量文件被改了

17:37 有人改了 `variables/dut_variables.robot`（文件的时间戳就是这个）：

```
&{SSH_DUT_IT}    name=DUT_IT_SSH    host=2001:50:7:34:d06c:6155:b4ff:cac5    username=admin
```

**换了一台机**（另一个 MAC、另一个账号）。campaign 的结果因此分成了三段：

| 时间 | 连的是 | 结果 |
| --- | --- | --- |
| 16:03–17:37 | 原机 `c89:8fab:7e51:b970`（amp_admin，00.04.006ER3） | PAB-001~016、ALN-001~015、CF-001~004 |
| 17:37–18:15 | 换的机 `d06c:6155:b4ff:cac5`（admin，**00.04.007ER5**） | CF-005~CF-042 —— 对本次 campaign 无效 |
| 18:15–18:51 | 同一台，失联了 | CF-043~CF-061 每项恰好 101 秒失败（连不上） |

那台机跑的是 **00.04.007ER5**（`BUILD_DATETIME=20261127073840`），不是本次
campaign 的 00.04.006ER3，所以 17:37 之后的结果**对本次 campaign 一律无效**。

变量文件已经指回原来那台（`c89:8fab:7e51:b970` / amp_admin，密码没动），
**CF-004 和 CF-005~CF-061 重跑了一遍**。换的那台在 2026-11-30 也还是不通。

> 换机的那份变量文件留在 `/tmp/dut_variables.user_20261127.robot`（密码没改，
> 只有 host 和 username 不同），要切回去改这两处就行。

#### ALN-002 的 reset 被接受了，DUT 却没有重启

ALN-002 跑了 **35 分 18 秒**才红，原因是：

```
16:14:38.533  reset
16:14:38.684  { ... "path": "system-control/reset-control/reset" ... }   ← 接受了
16:14:38.740  cat /proc/uptime → 279.02
16:19:58.035  cat /proc/uptime → 289.20                                  ← 还在涨
```

**reset 被接受了，gNMI 也回了 UPDATE，但 DUT 就是不下线**，uptime 一路涨。
新的等待 keyword 一直读到 20 分钟，最后报「没重启」。DUT 后来在 17:06 才重启
（那是 ALN-003 的 reset）。

DUT 不总是收下这个 reset，所以**reset 要重发**：新增
`IT COMMON - Reboot The Dut And Wait For It`，它在 DUT 还在线的时候再发一次
（最多 3 次，每次给 60 秒让它下去），然后等 uptime 真的变小。为此在库里加了
一个**快的探活**（`SSH_IT.Is Alive`，5 秒）——现有的连接重试要等 120 秒，太慢，
问不出「DUT 还在不在」。

#### ALN-005 / ALN-006 挂在 clish 的 `commit` 上

```
[ALN-005-2] Send "commit" => FAIL<>Timeout reached while waiting for prompt: FDX-AMP(ds-profile-south)>$
[ALN-006-3] Send "commit" => FAIL<>Timeout reached while waiting for prompt: FDX-AMP(us-profile-south)>$
```

`commit` 把配置写进硬件，AMP 随即做渐进 EQ 表更新，那段时间**提示符不回来**，
而默认超时只有 15 秒。改成 180 秒，commit 之后加
`IT COMMON - Wait For Dut Management Path To Come Back`。

#### ALN-001 依赖 DUT 的状态：它必须在恢复出厂之后跑

第二次重跑 ALIGNMENT（没有先恢复出厂）时 ALN-001 **红了 3/3**，而它在
15:35 那次（紧跟 PAB-016 的恢复出厂）是过的。DUT 的回答是**标定真的失败**了：

```
open_loop_calibration_event {
  stage: NafeBackoffStage1
  status: Failed
  event_description: "End of failed nafe_backoff_1 calibration stage 201"
}
```

也就是说：**ALN-003 的两遍标定跑完之后，DUT 的 NAFE backoff 标定就跑不成了**。
ALN-001 要的是一台刚恢复出厂的 DUT。

所以 campaign 的**顺序是有意义的**：PAB（最后一项 PAB-016 恢复出厂）→
ALIGNMENT → CUST_FACING。中间不能插别的表，也不能跳过 PAB-016。为了这一轮
的一致，campaign 重跑了一遍，**从 PAB 开始**。

#### 验证：ALN-003 用新的等待之后 PASS 12/12

```
ALN-003,ALIGNMENT,FAIL,12,8,4,0,375,6m15s,run_20261127_154458_ALN-003   ← 旧逻辑
ALN-003,ALIGNMENT,PASS,12,12,0,0,431,7m11s,run_20261127_155506_ALN-003  ← 新逻辑
```

新的逻辑多花了 56 秒——那 56 秒就是**之前被漏掉的等待**：旧逻辑在 DUT 还在
（正要下去）的时候就"通过"了，量出来的时间少了这一段。

#### campaign 为此重跑了一遍 ALIGNMENT

ALN-003 在 campaign 里红了之后，campaign **停掉**，把重启的等待改成
「等 uptime 真的变小」，然后 **ALIGNMENT 和 CUST_FACING 重跑**（PAB 不用：
PAB-016 是用 boot_id 判重启的，本来就是对的）。

理由是**耗时也要准**：旧的等待在 DUT 还在（正要下去）的时候就"通过"了，
所以 ALIGNMENT 那几项测出来的时间**少算了真正重启要用的时间**。用新的
等待重跑，这一项的时间才是它真正要的时间。

#### gNMI SET 了 north 口参数之后，那条 SET 自己就会超时

CF-042 昨天挂在两处：

```
[CF-042-1] Run "gnmic ... set --update /rf-components/north-afe-attenuation-db[index=2]/attenuation-db:::float:::21.0"
           => FAIL<>Timeout 35s reached while waiting for the command to finish
[CF-042-2] Send "sc_rfboard_cli get_attenuation 0" => FAIL<>Timeout reached while waiting for prompt: bash-3.2#
```

**SET 自己就超时了**（35 秒）——SET 触发 AMP 的渐进 EQ 表更新，AMP 忙着不
回话，gNMI 服务器也就没有回答。后面那条 `sc_rfboard_cli` 是同一个原因。

所以两处都要改：

1. **SET 的超时要长**：`IT COMMON - Gnmi Set And Return` 的默认超时是 30 秒，
   north 口的 SET 给 **180 秒**；
2. **SET 之后等 DUT 回来**：`IT COMMON - Wait For Dut Management Path To Come Back`。

改的是 `_rf_set_case` 和 `_rf_teardown`（`IT/_generator/sheet_cust_facing6.py`，
CF-044~CF-048）和 CF-042 自己的 body（`IT/_generator/sheet_cust_facing5.py`）。

**这一处是在 campaign 跑到 CUST_FACING 之前改的**：campaign 是从 PAB 重开的，
改的时候 CUST_FACING 一项都还没跑，所以已测的项不受影响，而这一轮仍然是
**一次连续的扫描**——这一点重要，因为 DUT 的状态会影响结果（见上面 ALN-001
那一条）。

### 这一轮 campaign 的结果

（表由 `python3 tools/campaign_report.py --day 20261127` 生成，跑完贴在这里。）

### 恢复出厂是 PAB-016 干的，不需要另外做

`PAB-016`（PAB | FreeRun Boot-up）第一步就是 clish 的 `restore factory config`
（它自己重启 DUT），所以 **PAB 表跑完，DUT 就是恢复出厂的状态**，后面
ALIGNMENT 和 CUST_FACING 全都跑在干净的 DUT 上。前面担心的
`NP_DS_INVERSE_EQ` 的配置漂移正好被这一项冲掉了。

### ⚠ `calib_reset` 会把 DUT 的配置改坏（脚本改不回来）

`calib_reset` 那一轮把 **NP_DS_INVERSE_EQ 的 config 从 -0.05 dB 改成了
-0.79 dB**，而 -0.05 dB **高于命令允许的最大值（-0.79 dB）**，所以它**写不
回去**——脚本试了多少次都没用。下一轮跑 CF-017 时读到的 config 已经是 -0.79
了（还原命令变成了 `set_var_tilt 5 -0.79`）。

也就是说 `calib_reset` 会让这台 DUT 的配置**和出厂不一样**，而脚本改不回来。
**要回到出厂状态得走一次恢复出厂**（clish 的 `restore factory config`，
或者 `sc_cli factory_default && sync && reboot -f`）。

这一轮 campaign 里不用另外做：**PAB-016 第一步就是 `restore factory config`**，
所以 PAB 表跑完 DUT 就是出厂状态了。**但单独跑 CF-017 的话，跑完要用恢复出厂
收一下**，别把改坏的配置留给下一个用例。

CF-014 用的时间 343 秒是**实测量**：DUT 复位之后要经 eCM 重新 ranging 才回得来，
这一段的等待时间就是这一项耗时的主要部分。旧版等待 keyword 只等「会话建起来」
（0.5 秒），所以旧版**测不出**这个时间。
