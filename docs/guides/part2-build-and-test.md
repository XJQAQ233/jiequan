# 第二部分构建与测试指南

本指南适用于 Windows 上的 DevEco Studio 命令行构建（hvigor + hdc），覆盖 `core`、`sdk`、`demo-tour` 三个模块的编译、安装与测试。

## 1. 环境准备

1. 安装 DevEco Studio（本次验证版本 26.0.1.450，安装目录 `F:\DevEco\DevEco Studio`，自带 HarmonyOS SDK API 26）。
2. 启动 Phone 模拟器（本次验证通过 `hdc tconn 127.0.0.1:5555` 连接，具体端口以本地模拟器监听为准）。
3. 确认 hdc 可执行文件位于 `<DevEco 安装目录>\sdk\default\openharmony\toolchains\hdc.exe`。

以下命令均在工程根目录 `jiequan/` 下执行（Git Bash 语法）。

## 2. 构建

设置 SDK 环境变量后调用工程内 Hvigor：

```bash
export DEVECO_SDK_HOME="/f/DevEco/DevEco Studio/sdk"
NODE="/f/DevEco/DevEco Studio/tools/node/node.exe"
HVIGOR="/f/DevEco/DevEco Studio/tools/hvigor/bin/hvigorw.js"

"$NODE" "$HVIGOR" onDeviceTest -p module=core -p product=default -p coverage=false --no-daemon
"$NODE" "$HVIGOR" onDeviceTest -p module=sdk -p product=default -p coverage=false --no-daemon
"$NODE" "$HVIGOR" onDeviceTest -p module=demo_tour -p product=default -p coverage=false --no-daemon
```

说明：

- 构建产物为未签名 HAP，最后一步 `GenerateDeviceCoverage` 会因未配置签名而失败并打印 `BUILD FAILED`，**属预期现象**；只要没有 `Error Message` / `COMPILE RESULT:FAIL` 且日志出现 `Failed :<module>:default@GenerateDeviceCoverage`，即表示编译成功，HAP 已生成。
- 如需只看关键错误，可在命令后追加：
  `2>&1 | awk 'length($0)<500' | grep -E "Error Message|At File|COMPILE RESULT|Failed :.*GenerateDeviceCoverage|BUILD"`
- 产物路径：
  - core 测试：`core/build/default/outputs/ohosTest/core-ohosTest-unsigned.hap`
  - sdk 测试：`sdk/build/default/outputs/ohosTest/sdk-ohosTest-unsigned.hap`
  - 演示应用：`demo-tour/build/default/outputs/default/demo_tour-default-unsigned.hap` 与其测试：`demo-tour/build/default/outputs/ohosTest/demo_tour-ohosTest-unsigned.hap`

## 3. 安装与运行测试

```bash
HDC="/f/DevEco/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe"

# core 单元测试（90 条）
"$HDC" install -r core/build/default/outputs/ohosTest/core-ohosTest-unsigned.hap
"$HDC" shell aa test -b com.nuaa.jiequan -m core_test -s unittest OpenHarmonyTestRunner -s timeout 120000

# sdk 单元测试（23 条）
"$HDC" install -r sdk/build/default/outputs/ohosTest/sdk-ohosTest-unsigned.hap
"$HDC" shell aa test -b com.nuaa.jiequan -m sdk_test -s unittest OpenHarmonyTestRunner -s timeout 120000

# demo-tour 流程测试与界面测试（7 条）：先复位定位权限，再一次性安装应用与测试两个 HAP
"$HDC" shell "atm perm -r -b com.nuaa.jiequan"
"$HDC" install -r demo-tour/build/default/outputs/default/demo_tour-default-unsigned.hap demo-tour/build/default/outputs/ohosTest/demo_tour-ohosTest-unsigned.hap
"$HDC" shell aa test -b com.nuaa.jiequan -m demo_tour_test -s unittest OpenHarmonyTestRunner -s timeout 180000
```

结果查看：输出中 `OHOS_REPORT_RESULT: stream=Tests run: N, Failure: F, Error: E, Pass: P, Ignore: I` 为汇总行。期望：

| 模块 | 测试套件 | 用例数 | 期望结果 |
| --- | --- | --- | --- |
| core | context/event/session/demo/fixtures 共 13 个测试文件 | 90 | run 90 / pass 90 |
| sdk | ProxyClientTest、DecisionCacheTest、RequestAssemblerTest | 23 | run 23 / pass 23 |
| demo-tour | TourFlowTest（6）+ TourPageUiTest（1） | 7 | run 7 / pass 7 |

### demo_tour_test 的前置条件（重要）

- 运行前必须执行 `"$HDC" shell "atm perm -r -b com.nuaa.jiequan"` 把定位权限复位为未申请状态（`grantFlag 0`）。上一次界面测试在系统对话框选择“不允许”后，系统会保持粘性拒绝（`grantFlag 2`），再次运行时对话框不会弹出，用例会在等待“本次使用允许”按钮处失败。复位前应用必须已安装。
- 可用 `"$HDC" shell "atm dump -t -b com.nuaa.jiequan"` 查看当前 `grantStatus` / `grantFlag`。
- 界面测试会按 Home 键切到真实后台并等待系统回收一次性定位授权，约需 10–15 秒，请保持模拟器处于解锁亮屏状态。

## 4. 测试数据与替身

- 独立测试全程离线：上下文由模拟提供者产生，不依赖真实 GPS/外设；会话与快照仓储在独立测试中使用内存实现。
- `RepositoryImplTest` 在模拟器沙箱内创建临时数据库 `part2_repo_test_N.db` 验证 SQLite 仓储，用例结束关闭并删除；不触碰正式 `jq.db`。
- `FakeDecisionEngine`、`FakeAuditService`、`FakeAlertService`、`FakeNativePermissionChecker`、`FakeClock`、`InMemorySessionRepository` 位于 `core/src/ohosTest/ets/test/fixtures/`；sdk 使用 `SdkTestFakes.ets`。

## 5. 常见问题

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| 构建日志只有 `Failed :<module>@GenerateDeviceCoverage` | 未配置签名，属预期 | 直接使用已生成的 unsigned HAP |
| demo_tour_test 等待权限对话框超时 | 上次测试留下粘性拒绝，或未先安装应用 | 先安装两个 HAP，执行 `atm perm -r -b com.nuaa.jiequan` 后重跑 |
| `atm perm -r` 报 `BundleName does not exist` | 应用当前未安装 | 先 `hdc install -r` 安装应用再执行复位 |
| 用例中 `getRdbStore` 报 `Parameter error.Illegal context` | `abilityDelegator.getAppContext()` 返回的包装对象缺少 `stageMode` 属性 | 改用 `context.getApplicationContext()` 作为数据库 Context（测试代码已处理） |
| `relationalStore` 报 `Expected 1 arguments, but got 0` | API 26 已移除无参 `commit()/rollback()` 重载 | 使用 `store.createTransaction()` 返回的事务对象（实现已采用） |
