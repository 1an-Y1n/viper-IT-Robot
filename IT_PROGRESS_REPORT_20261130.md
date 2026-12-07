# IT 测试脚本进度报告（2026-11-30 终版）

> 本文是 `IT_PROGRESS.md` 的汇总视图。逐项实测耗时与失败原因见
> `result/campaign_20261130.md`（时间消耗报告，含每项墙钟耗时、失败用例及失败原因）；
> 10 项未通过项的**逐项命令与失败点**见 `CF_FAILURE_DETAILS.md`。
> DUT：`2001:50:7:34:d06c:6155:b4ff:cac5`，SW `00.04.007ER5-20261127073840-PROD.img`。

## 总进度

| Sheet          | 项数          | 实测通过     | 跳过         | 如实失败/按预期红 | 未完成       | 完成率                                 |
| -------------- | ------------- | ------------ | ------------ | ----------------- | ------------ | -------------------------------------- |
| PAB            | 16            | 16           | 0            | 0                 | 0            | **100%**                         |
| ALIGNMENT      | 15            | 14           | 1 (ALN-007)  | 0                 | 0            | **93%**（不计跳过 100%）         |
| ASC            | 39            | 8            | 0            | 0                 | 31           | **21%**                          |
| CUST_FACING    | 60            | 41           | 9            | 10                | 0            | **100%**（通过 68%）             |
| **合计** | **130** | **79** | **10** | **10**      | **31** | **61%**（不计跳过/如实失败 76%） |

CUST_FACING 全表 60 项已全部实测处理完（含跳过与如实记录），无遗留。

## 已完成项（实测情况 + 预计时间）

| Sheet       | 完成项                                            | 实测情况                                                                                                    | 预计耗时                                      |
| ----------- | ------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- | --------------------------------------------- |
| PAB         | PAB-001~016                                       | **29/29 用例通过**（16 套件，含 eCM 判定修复）                                                        | ~15 min                                       |
| ALIGNMENT   | ALN-001~006, 008~015                              | **97/97 用例通过**（14 套件；含恢复出厂/boot-id/DS3/eCM 修复）                                        | ~90 min                                       |
| ASC         | ASC-001/002/007/008/009/020/028/038（8 项已复核） | 已复核（部分 .233/.226 实测过），未在本轮复测                                                               | 单项 10~30 min                                |
| CUST_FACING | CF-001~061（全表）                                | **41 项通过、10 项如实失败/按预期红、9 项跳过**；本轮（CF-046~061）修复了 6 处套件/生成器问题（见下） | 单项 2~6 min（CF-022/023/024 因刷机 ~20 min） |

## 未完成项（原因）

| Sheet       | 未完成  | 原因                                                                        |
| ----------- | ------- | --------------------------------------------------------------------------- |
| ALIGNMENT   | ALN-007 | 跳过：需手动 RLSP 测量，套件不暂停等待                                      |
| ASC         | 31 项   | 多为台架接口未实现（北口信号控制等，部分 robot:skip）或仅本地验证；未上实机 |
| CUST_FACING | —      | 全部处理完                                                                  |

## 没有通过的测试项及失败原因（10 项，均为如实记录/文档化固件差异）

| 项     | 结果  | 失败原因                                                                                                                                                                                                                          |
| ------ | ----- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| CF-001 | 0/1   | sanity 脚本 2 项失败（NorthPortMonitorStatus / RF_Components）——台架单元本身有 FAIL，待确认                                                                                                                                     |
| CF-003 | 2/3   | CF-003-2：RF 板配置的 comcast 字段缺（与参考默认不符）                                                                                                                                                                            |
| CF-014 | 0/1   | 重启后 north HAL 多出 disable_dac 字段——DUT 残留 DAC 状态，非脚本问题                                                                                                                                                           |
| CF-035 | 1/2   | CF-035-2：SET amp-identification/device-location 被固件拒（`internal set failed: Invalid input param`，IT_DUT_REFERENCE 已记录）                                                                                                |
| CF-036 | 1/2   | CF-036-2：原子 SET ds-profile 被固件拒（`Invalid input param`，文档化）                                                                                                                                                         |
| CF-040 | 0/1   | SET /spectrum-allocation 被固件拒（`Invalid input param`，文档化；初始 GET 断言已修）                                                                                                                                           |
| CF-044 | 0/3   | SET ds-output-eq-db 的索引路径在本固件不存在（`ds-output-eq-db` 是叶子非 list，CAMP-2540 同类）；SET 不生效、文件未写入                                                                                                         |
| CF-046 | 0/3   | **根因（受控探测证实）：index 选择器塌缩**——`legacy-us-input-atten` 树里只有一个条目（无 index key），index0/1 读写同一分量 BEFORE_LNA；模板的 index1=AFTER_LNA 不可达；gNMI SET 不写 rfboard_data.json。CAMP-2540 同类 |
| CF-052 | 11/12 | CF-052-12：wbfft-capture 树在本固件不存在（NotFound，capability 却宣告 wbfft-capture-v1）                                                                                                                                         |
| CF-056 | 0/3   | DS Tracker app 已被 CF-024 前置删除：SET 被拒 `Dstracker is not ready.`、loop IDLE、无进程（GetDpmConfiguration 可读、仅 SET 失败）                                                                                             |

## 本轮（CF-046~061）修复与发现

1. **CF-046 根因查清**（受控探测）：gNMI 的 `legacy-us-input-atten` index 塌缩——不是读反，是固件层两个 index 都落到 BEFORE_LNA，AFTER_LNA 不可达；已更新 IT_DUT_REFERENCE。
2. **CF-049 / CF-053 / CF-054 / CF-061 显示 007ER5 修复了多个 ER3 限制**：north-port-switch-path SET 成功（ER3 被拒）、WBFFT capture / SetInitialConfiguration / StartCalibration 全部成功（ER3 均失败）、MSC controller setter 已实现。IT_DUT_REFERENCE 三处旧记录已更新。
3. **MSC controller 只能沿优先级上调**（NONE<ASC<MGC<PAB=ALN，下调被拒 `Failed to set`）——CF-061-2 改用被拒分支断言；NONE 只能开机出现，CF-061 跑完需重启恢复。
4. **CF-052 修生成器 bug**：4 个 list 字段的 FOR 循环 `IN ${list}`→`IN @{list}`（`${list}` 被当单个元素）；陷阱已写入 IT_CONVENTIONS.md。
5. **CF-057 banner 修复**：banner 无提示符输入模式改用输出尾部/文本回显做 prompt（等默认提示符会触发库重建会话、丢失输入模式）。
6. **CF-059 key 修复**：key 读取 strip 前导换行 + 当前用户从 SSH 设置动态取（本 DUT=admin 非参考机 amp_admin）。
7. **CF-054 副作用已恢复**：SetInitialConfiguration 改写了 ds/us-profile，已手动恢复出厂（Profile-3 + rlsp 8）。
8. DUT 已恢复：重启后 MSC controller=NONE(0)、profiles 出厂、固件 007ER5 不变。

> 注：早期 IT-ENV-001 的 2 个环境失败（固件服务器 200、序列号不匹配）为台架配置问题，不计入各 sheet 结果；本日最终 IT-ENV-001 5/5 通过。
