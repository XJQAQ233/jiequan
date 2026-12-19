# 第二部分测试环境记录

| 项目 | 内容 |
| --- | --- |
| 记录日期 | 2026-12-19 |
| 操作系统 | Windows 11 家庭中文版（中国），版本 10.0.26200 |
| 开发工具 | DevEco Studio 26.0.1.450（安装于 `F:\DevEco\DevEco Studio`） |
| 构建工具 | DevEco 自带 Hvigor（`tools/hvigor/bin/hvigorw.js`）与 Node（`tools/node/node.exe`） |
| SDK | `DEVECO_SDK_HOME=F:\DevEco\DevEco Studio\sdk`，HarmonyOS 26.0.1 / API 26（`default/openharmony`） |
| 设备 | HarmonyOS NEXT Phone 模拟器，通过 `hdc tconn 127.0.0.1:5555` 连接 |
| 调试工具 | hdc（`sdk/default/openharmony/toolchains/hdc.exe`），设备端 `uitest`、`atm`、`snapshot_display` |
| 测试框架 | Hypium（`@ohos/hypium`）+ UiTest（`@kit.TestKit` 的 `Driver`、`Component`、`ON`、`abilityDelegatorRegistry`） |
| 应用包名 / 测试模块 | `com.nuaa.jiequan`；`core_test`（core-ohosTest）、`sdk_test`（sdk-ohosTest）、`demo_tour_test`（demo-tour 测试 HAP） |
| 代码仓库 | `F:\jiequan`，分支 `master`（GitHub `XJQAQ233/jiequan`），测试时最新提交见 `part2-test-record.csv` 备注 |
| 测试执行方式 | 构建：`hvigorw onDeviceTest -p module=<core\|sdk\|demo_tour> -p product=default -p coverage=false --no-daemon`；运行：`hdc install -r <unsigned HAP>` 后 `hdc shell aa test -b com.nuaa.jiequan -m <module>_test -s unittest OpenHarmonyTestRunner -s timeout <ms>` |

## 构建说明

- 三个模块均为未签名 HAP，`onDeviceTest` 最后一步 `GenerateDeviceCoverage` 因未配置签名而失败，属预期；判断编译成功的依据是无 `Error Message` / `COMPILE RESULT:FAIL` 且仅剩该一步失败。
- ArkTS 严格模式，不使用 `any/unknown`、对象展开或第三方测试库；所有 `@kit.*` / `@ohos.*` API 均在 API 26 SDK 上编译验证。

## 测试数据与隔离

- 上下文提供者全部为离线模拟实现（前台、位置、围栏、网络、锁屏、生物认证、时钟），不访问真实 GPS、系统广播或外设；位置为模拟坐标（31.937, 118.793 与取整后的 31.94, 118.79）。
- 时钟使用 `FakeClock` / `DemoClock` 手动推进，时间戳从固定起点 `1700000000000` 或 `DEMO_START_TIME=1767232800000` 开始。
- 独立单元测试的会话与快照仓储使用内存实现；`RepositoryImplTest` 在模拟器应用沙箱创建临时数据库 `part2_repo_test_N.db`（`SecurityLevel.S1`）验证 SQLite 仓储，用例结束关闭并 `deleteRdbStore` 删除，不触碰正式 `jq.db`。
- 审计与告警使用记录型替身 `FakeAuditService` / `FakeAlertService`；裁决引擎使用脚本化的 `FakeDecisionEngine`（sdk 为 `SdkFakeDecisionEngine`）；原生授权在流程测试中使用 `FakeNativePermissionChecker`，界面测试中使用真实系统授权与 `SystemNativePermissionChecker`。
- 演示应用请求 `ohos.permission.LOCATION` 与 `ohos.permission.APPROXIMATELY_LOCATION`，不修改系统权限数据库，不提供绕过入口。

## 权限前置条件（demo_tour_test）

- 每次运行 `demo_tour_test` 前执行 `hdc shell "atm perm -r -b com.nuaa.jiequan"` 复位定位权限（应用需已安装）。原因：界面测试最后在系统对话框选择“不允许”，系统会保持粘性拒绝（`grantStatus=-1, grantFlag=2`），再次运行时系统不再弹出权限对话框。
- 界面测试通过 `driver.triggerKey(1)`（KEYCODE_HOME）切到真实后台，等待系统回收一次性定位授权（实测约 10–15 秒，用例内每 500 ms 轮询 `SystemNativePermissionChecker.isGranted`，上限 40 次），再 `doAbilityForeground` 返回前台继续第二段测试。

## 实际执行结果（2026-12-19）

| 测试套件 | 命令模块 | 用例数 | 通过 | 失败 | 错误 | 忽略 |
| --- | --- | --- | --- | --- | --- | --- |
| core 单元测试 | `core_test` | 90 | 90 | 0 | 0 | 0 |
| sdk 单元测试 | `sdk_test` | 23 | 23 | 0 | 0 | 0 |
| demo-tour 流程与界面测试 | `demo_tour_test` | 7 | 7 | 0 | 0 | 0 |

原始汇总行：

```
OHOS_REPORT_RESULT: stream=Tests run: 90, Failure: 0, Error: 0, Pass: 90, Ignore: 0
OHOS_REPORT_RESULT: stream=Tests run: 23, Failure: 0, Error: 0, Pass: 23, Ignore: 0
OHOS_REPORT_RESULT: stream=Tests run: 7, Failure: 0, Error: 0, Pass: 7, Ignore: 0
```

- 界面测试覆盖：系统权限对话框“本次使用允许”→ `ALLOW / fine / 31.937, 118.793（模拟坐标）` 且会话编号非空；按 Home 键后台等待一次性授权被回收；再次请求选“不允许”→ `DENY / NATIVE_DENIED / 位置：无`，页面仅一个按钮且无“绕过”文案。
- 测试全程离线，无网络请求。
