# 校园导览演示应用指南（demo-tour）

demo-tour 是第二部分的可运行演示应用，用于验证“代理 SDK → 系统原生授权 → 上下文采集 → 裁决 → 能力执行”的完整链路。应用只请求定位权限，页面只展示结果，不提供任何绕过入口；位置数据全部来自模拟定位提供者并明确标注“模拟坐标”。

## 1. 组成

| 文件 | 职责 |
| --- | --- |
| `TourAbility.ets` | 入口 Ability，`onCreate` 装配共享容器 `getSharedTourContainer()`，`onWindowStageCreate` 加载 `pages/TourPage` |
| `pages/TourPage.ets` | 单页界面：一个“请求定位”按钮（id `request_button`）和一个结果区（id `tour_result`） |
| `assembly/TourContainer.ets` | 装配演示核心容器、`DecisionCache`、`ProxyClient`、位置适配器与演示裁决引擎 |
| `service/LocationCapabilityAdapter.ets` | 模拟位置能力：精细 31.937 / 118.793，粗略按两位小数取整 31.94 / 118.79，均带 `simulated: true` |
| `module.json5` / `resources` | 声明 `ohos.permission.APPROXIMATELY_LOCATION`、`ohos.permission.LOCATION` 及界面资源 |

## 2. 构建与安装

```bash
export DEVECO_SDK_HOME="/f/DevEco/DevEco Studio/sdk"
NODE="/f/DevEco/DevEco Studio/tools/node/node.exe"
HVIGOR="/f/DevEco/DevEco Studio/tools/hvigor/bin/hvigorw.js"
HDC="/f/DevEco/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe"

"$NODE" "$HVIGOR" onDeviceTest -p module=demo_tour -p product=default -p coverage=false --no-daemon
# 仅 GenerateDeviceCoverage 失败即编译成功

"$HDC" shell "atm perm -r -b com.nuaa.jiequan"   # 若已安装，先复位定位权限
"$HDC" install -r demo-tour/build/default/outputs/default/demo_tour-default-unsigned.hap
"$HDC" shell aa start -a TourAbility -b com.nuaa.jiequan
```

## 3. 演示流程

1. 启动应用，页面显示提示：“点击‘请求定位’发起受控调用，位置由模拟定位提供者给出”。
2. 点击“请求定位”。首次调用时应用通过 `UIAbilityContext.requestPermissionsFromUser` 拉起系统权限对话框（标题为“允许‘校园导览’访问你的位置？”）。
3. 在系统对话框选择 **“本次使用允许”**（一次性授权）：
   - 系统原生检查为已授权，代理请求裁决引擎，演示策略满足（前台、`nuaa_campus` 围栏、本地时间 08:00–18:00）。
   - 结果区显示：
     ```
     结果：ALLOW
     会话编号：sq_<时间戳>_<随机串>
     原因码：无
     生效精度：fine
     位置：31.937, 118.793（模拟坐标）
     说明：允许访问（校园导览定位）
     ```
   - 会话编号由代理 SDK 在 `createOrRenew` 后生成并回填，形如 `sq_<时间戳>_<随机串>`。
4. 按 Home 键切到后台并保持约 10–15 秒：HarmonyOS 会回收一次性定位授权（可在 `hdc shell "atm dump -t -b com.nuaa.jiequan"` 中看到 `grantStatus` 由 0 变为 -1）。
5. 回到应用，再次点击“请求定位”：
   - 系统重新弹出权限对话框，选择 **“不允许”**。
   - 系统记录粘性拒绝，原生检查返回未授权，代理写审计后直接返回 DENY，不创建会话，也不执行位置能力。
   - 结果区显示：
     ```
     结果：DENY
     会话编号：无
     原因码：NATIVE_DENIED
     生效精度：无
     位置：无
     说明：系统尚未授权该能力，请前往系统设置重新授权
     ```
   - 页面始终只有一个按钮，没有任何“绕过”入口或文案。

### 权限状态复位

选择“不允许”后，系统会保持粘性拒绝（`grantStatus=-1, grantFlag=2`），后续请求不再弹出对话框，界面直接返回 `DENY / NATIVE_DENIED`。若需重新演示允许流程，执行：

```bash
"$HDC" shell "atm perm -r -b com.nuaa.jiequan"
```

（复位时应用需已安装；如在设置中手动授权/撤销权限，效果相同。）

### 说明与边界

- 坐标为模拟坐标，仅用于演示；应用不采集真实 GPS，不落库、不上传任何原始坐标。
- AI 裁决引擎 `TourDemoDecisionEngine` 是演示替身，按校园导览策略返回 ALLOW/DEGRADE/DENY；第一部分正式 `DecisionEngine` 完成后可在 `TourContainer` 中替换注入。
- 页面在 `onPageShow` 等生命周期内不做自动重试，用户每次点击都会重新走原生检查，保证“原生拒绝不可绕过”。

## 4. 自动化测试

`demo_tour_test` 包含两组测试：

- `TourFlowTest`（6 条，逻辑层）：用 `FakeNativePermissionChecker` 与脚本化假引擎验证：原生未授权 → `DENY / NATIVE_DENIED` 且不调用引擎；原生授权 + ALLOW → 返回 fine 模拟坐标且文案标注模拟；DEGRADE → coarse 31.94/118.79；引擎抛错/服务异常 → `SERVICE_UNAVAILABLE`；`TourContainer` 默认装配可重复请求。
- `TourPageUiTest`（1 条，UiTest 界面）：真实拉起 `TourAbility` → 点击“请求定位”→ 系统对话框选“本次使用允许”→ 断言 ALLOW 及无会话编号文案；按 Home 键切真实后台并轮询 `SystemNativePermissionChecker.isGranted` 直到授权被系统回收；回前台再次请求并在系统对话框选“不允许”→ 断言 `DENY / NATIVE_DENIED`、“位置：无”、界面仅 1 个按钮且无“绕过”文案。

运行前请务必执行权限复位（见上文），完整命令见 `docs/guides/part2-build-and-test.md`。界面测试通过 `temp` 截图与 `uitest dumpLayout` 已人工核对（对话框按钮 id 为 `permission_dialog_allow_this_time_only_button` 与 `permission_dialog_deny_button`）。
