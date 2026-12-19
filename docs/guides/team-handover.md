# 界权项目协作交接说明（给第一部分、第三部分）

编写：谢锦清（第二部分：上下文、会话与接入）　日期：2026-12-19
仓库当前状态：`master` 分支，最新提交 `7d15778`，第二部分已完成并通过全部测试（core 90 条、sdk 23 条、demo-tour 7 条）。

---

## 一、怎么从仓库下载代码

### 1. 仓库地址

```
https://github.com/XJQAQ233/jiequan.git
```

仓库是公开的，任何人可以直接下载和浏览；**推送代码需要权限**：请把你们的 GitHub 账号发给谢锦清，由谢锦清在仓库页面 Settings → Collaborators 里邀请你加入（接受邀请后即可 push）。

### 2. 下载（克隆）

电脑上先安装 Git（Git Bash），然后在任意**不含中文的路径**下执行：

```bash
git clone https://github.com/XJQAQ233/jiequan.git
cd jiequan
git checkout master
```

以后每次开始写代码前先同步最新代码：

```bash
git pull --rebase origin master
```

不装 Git 也可以在 GitHub 页面点 Code → Download ZIP，但无法同步和推送，不推荐。

### 3. 用 DevEco Studio 打开

- DevEco Studio → File → Open → 选择 `jiequan` 根目录（就是包含 `build-profile.json5` 的那一层）。
- **工程路径不能含中文**（例如不要放在 `F:\软件工程课程设计\` 下，hvigor 会构建失败）；本机验证可用的路径是 `F:\jiequan`。
- 打开后等待 Sync 完成，即可在模拟器上运行或调试。

### 4. 推送代码（首次配置）

1. 确认已被加为 Collaborator 并接受了邀请。
2. push 时会要求输入 GitHub 账号和密码。GitHub 已不接受账号密码，**密码处填 Personal Access Token**：GitHub 网页 → 右上角头像 → Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token，仓库访问选 `XJQAQ233/jiequan`，权限给 Contents 读写。
3. 或使用 GitHub Desktop / DevEco 自带的 Git 凭据管理完成登录。

---

## 二、仓库里已经有什么

```
jiequan/
├── core/           HAR 模块  @jiequan/core —— 核心库（第二部分已写完，第一、三部分在此继续）
│   ├── Index.ets   core 对外导出入口（新模块要在这里追加 export）
│   └── src/main/ets/
│       ├── api/        跨部分公共契约（5 个文件，见第三节）
│       ├── context/    上下文采集与归一化（第二部分）
│       ├── event/      事件队列、去重、规则、事件总线（第二部分）
│       ├── session/    会话状态机、会话管理、SQLite 仓储（第二部分）
│       ├── demo/       演示数据与演示容器（第二部分）
│       └── bootstrap/  SessionContextModule 装配入口（第二部分）
├── sdk/            HAR 模块  @jiequan/sdk —— 代理 SDK（第二部分，依赖 core）
├── demo-tour/      HAP 模块  demo_tour，包名 com.nuaa.jiequan —— 校园导览演示应用（第二部分）
├── docs/
│   ├── interfaces/part2-context-session-sdk-api.md   第二部分接口说明（第 9 节是待对齐清单，先看这一节）
│   ├── guides/     part2-build-and-test.md、demo-tour-guide.md（构建/测试/演示手册）
│   └── records/    part2 测试记录、缺陷记录、测试环境
├── build-profile.json5           根配置，modules 列表里有 core / sdk / demo_tour
├── oh-package.json5              根依赖（@ohos/hypium）
└── .gitignore
```

**开工前必读（按顺序）**：

1. `docs/interfaces/part2-context-session-sdk-api.md` —— 尤其第 1 节（共享契约）和第 9 节（待对齐事项表，写明了每个契约的现状和对接人）。
2. `core/src/main/ets/api/` 下 5 个契约文件：
   - `CommonTypes.ets`：`ReasonCode`（7 个原因码）、`DecisionResult`、`Precision`、`IClock`、`TriggerType`、`AuditEntry`、`IAuditService`、`AlertSeverity`、`AlertNotice`、`IAlertService`、`IConfigProvider`（14 个配置方法）；
   - `SdkTypes.ets`：`Decision`、`DecisionRequest`、`IDecisionEngine`、`NativePermissionChecker`、`PermissionRequest`、`IProxyClient`；
   - `SessionTypes.ets`：`SessionState`（0–5）、`SessionEvent`（8 个）、`SessionRecord`、`SessionView`、`SessionRepository`；
   - `ContextTypes.ets`：`ContextReading`、`ContextSnapshot`、`SnapshotRepository`；
   - `EventTypes.ets`：`EventType`（5 类）、`ContextEvent`、`SessionChangedEvent`。
3. `docs/guides/part2-build-and-test.md` —— 构建、安装、运行测试的完整命令和常见问题。
4. 《软件代码分工》中你负责的那一部分的（三）截止前至少完成的工作 与（四）提交文件目录树。

---

## 三、构建与测试速查

环境：DevEco Studio 26.0.1.450（`F:\DevEco\DevEco Studio`）、HarmonyOS SDK API 26、Phone 模拟器（`hdc tconn 127.0.0.1:5555` 连接）。命令均在工程根目录用 **Git Bash** 执行：

```bash
export DEVECO_SDK_HOME="/f/DevEco/DevEco Studio/sdk"
NODE="/f/DevEco/DevEco Studio/tools/node/node.exe"
HVIGOR="/f/DevEco/DevEco Studio/tools/hvigor/bin/hvigorw.js"
HDC="/f/DevEco/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe"

# 构建（以 core 为例；sdk 用 -p module=sdk，demo-tour 用 -p module=demo_tour）
"$NODE" "$HVIGOR" onDeviceTest -p module=core -p product=default -p coverage=false --no-daemon
# 只看关键错误：
#   ... 2>&1 | awk 'length($0)<500' | grep -E "Error Message|At File|COMPILE RESULT|Failed :.*GenerateDeviceCoverage|BUILD"

# 运行 core 单元测试
"$HDC" install -r core/build/default/outputs/ohosTest/core-ohosTest-unsigned.hap
"$HDC" shell aa test -b com.nuaa.jiequan -m core_test -s unittest OpenHarmonyTestRunner -s timeout 120000
```

要点与踩过的坑：

- 构建最后一步 `GenerateDeviceCoverage` 因未配置签名失败**属正常**，只要前面没有 `Error Message` / `COMPILE RESULT:FAIL` 且 HAP 已生成就是编译成功。
- 结果看 `OHOS_REPORT_RESULT: stream=Tests run: N, Failure: F, Error: E, Pass: P, Ignore: I`。
- relationalStore API 26：`commit()`/`rollback()` 无参重载已移除，必须用 `store.createTransaction()` 得到 `Transaction` 对象（`querySql` / `execute` / `commit` / `rollback`）。
- 测试里 `getAbilityDelegator().getAppContext()` 传给 `getRdbStore`/`deleteRdbStore` 会报 `Illegal context`，要先 `.getApplicationContext()` 再传入。
- DevEco 里也可以直接右键测试文件运行；命令行方式见 `docs/guides/part2-build-and-test.md`。

---

## 四、协作规则（请务必遵守）

1. **不要修改第二部分已经提交的文件**：
   `core/src/main/ets/{api,context,event,session,demo,bootstrap}/`、`sdk/`、`demo-tour/`、`docs/interfaces/part2-*`、`docs/guides/part2-*`、`docs/guides/demo-tour-guide.md`、`docs/records/part2-*`。
   第二部分的测试依赖这些文件已全部通过，改动会直接把它们弄挂。
2. **共享契约（`core/src/main/ets/api/`）不要直接改**。如果你觉得某个草案接口字段不够或不合适：先提出来（群里说或 GitHub Issue），由谢锦清统一修改后大家再同步。你自己的接口定义（`PolicyTypes.ets`、`DecisionTypes.ets`、`StoragePorts.ets` 等）可以新增文件，但不要与已有的 `CommonTypes.ets` 等重名或重复定义 `ReasonCode`、`AuditEntry`、`IConfigProvider` 等。
3. **`core/src/ohosTest/ets/test/List.test.ets` 只追加不删除**：第一部分的测试也注册在这里。加你自己的 `import xxxTest from './policy/xxxTest'` 和 `testsuite()` 里的调用，保留所有已有行。若发生 pull 冲突，保留双方。
4. **`core/Index.ets` 也只追加**：你把第一部分的类写好之后在文件末尾追加 `export * from './src/main/ets/policy/...'` 等导出行。
5. **提交规范**：每次开工先 `git pull --rebase origin master`；按功能小步提交，提交信息用 `feat(part1-policy): ...` / `feat(part1-decision): ...` / `feat(part3-audit): ...` 这类前缀；提交前 `git status` 确认没有把 `build/`、`oh_modules/`、`local.properties`、密钥、签名文件带进去（`.gitignore` 已覆盖大部分）；**禁止提交构建产物、密钥和个人配置**。
6. **测试先于实现**（Hypium，在 `src/ohosTest/ets/test/` 下写），不要引入任何第三方库（禁止 `any`/`unknown`、对象展开；只用 ArkTS + 系统 `@kit.*`/`@ohos.*` API；`@ohos/@kit` API 必须编译验证过再用）。

---

## 五、汪文浩（第一部分：策略与裁决内核）接下来做什么

目录树和完整清单以《软件代码分工》第一部分（四）为准。建议顺序：

### 第 1 步：接口与数据基础（优先，第二部分等着接线）

- `core/src/main/ets/api/` 下新增 `PolicyTypes.ets`、`DecisionTypes.ets`、`StoragePorts.ets`（你设计的策略结构体、存储端口等），在 `core/Index.ets` 末尾追加导出。
- `infra/SystemClock.ets` 实现 `IClock`；`infra/ConfigProvider.ets` 实现 `IConfigProvider` 的 14 个方法（默认值见 `docs/interfaces/part2-context-session-sdk-api.md` 1.1 节：切后台宽限 30 s、暂停上限 10 min、待授权超时 5 min、围栏迟滞 60 s、事件幂等 5 s、快照缓存 500 ms、缓存 500 条、补写队列 500 条、会话保留 90 天、快照保留 30 天、审计与告警保留 180 天、衰减阈值 1800 s / 会话最大生命周期 3600 s）。
- `infra/DbGateway.ets`、`SchemaV1.ets`、`SchemaMigrator.ets`：建 `jq.db`（WAL 模式），建 7 张业务表 + `schema_version` 表 + 3 个索引（`idx_session_state`、`idx_audit_session`、`idx_audit_created`），可重复执行。**`permission_session` 与 `context_snapshot` 两表的列必须与设计书表 3-9 及 `core/src/ohosTest/ets/test/session/RepositoryImplTest.ets` 里的 `SESSION_DDL` / `SNAPSHOT_DDL` 完全一致**（第二部分已有 `SessionRepositoryImpl(store: relationalStore.RdbStore)` 和 `SnapshotRepositoryImpl(store)` 直接读写这两张表；快照表没有原始坐标列，只有摘要与哈希）。
- 提供 `DbGateway` 返回 `relationalStore.RdbStore`，第二部分用它在 demo / 集成时构造两个仓储。

### 第 2 步：裁决引擎（对接草案接口）

`core/src/main/ets/decision/DecisionEngine.ets` 实现 `IDecisionEngine`：

```ts
interface DecisionRequest {
  appId: string; permission: string; purpose: string;
  snapshot: ContextSnapshot; sessionId?: string; sessionAgeMs?: number;
  options?: PermissionRequestOptions; now: number;
}
interface Decision {
  result: 'ALLOW' | 'DEGRADE' | 'DENY';
  reasonCode: ReasonCode | null;   // ALLOW 必须为 null；DEGRADE 必带 DEGRADE_APPLIED；DENY 必带 7 码之一
  message: string;
  effectivePrecision?: 'fine' | 'coarse';
  policyId?: string; ttlMs?: number;   // 命中的策略与生效时长，sdk 用它建会话，缺省时用默认值
  sessionId?: string;
}
```

裁决顺序按设计书固定：原生权限（由调用方 sdk 先查，引擎内按 `DecisionRequest` 求值）→ 策略完整性 → 条件求值 → 核心条件 → 降级能力，逐级短路。演示用策略为校园导览（前台 + `nuaa_campus` 围栏 + 本地时间 08:00–18:00，`sessionAgeMs >= 1800 s` 降为 `coarse`，`>= 3600 s` 返回 `SESSION_EXPIRED`），可对照 demo-tour 里的临时替身 `TourDemoDecisionEngine`（`demo-tour/src/main/ets/...`）理解调用方怎么消费 `Decision`。
其余 decision 文件：`ConditionEvaluator`、`EvaluatorRegistry`、`ForegroundEvaluator`、`GeofenceEvaluator`、`TimeWindowEvaluator`、`DurationEvaluator`、`LogicalEvaluator`、`ConflictResolver`、`AttenuationRule`。

### 第 3 步：策略模块与完整性

`core/src/main/ets/policy/` 下 `DslToken`、`DslLexer`、`DslParser`、`DslFormatter`、`ConditionNode`、`ConditionTreeBuilder`、`PolicyValidator`、`Policy`、`PolicyVersion`、`PolicyService`、`PolicyRepositoryImpl`；`security/` 下 `CanonicalJson`、`Sha256`、`HmacSigner`、`KeyProvider`（用系统 `@kit.CryptoArchitectureKit`，不引入库）；`bootstrap/PolicyDecisionModule.ets`。
策略完整性校验失败时：策略状态置 2（禁用）、返回 `SIGNATURE_INVALID`、高风险权限不放行，并调用 `IAlertService.raise(AlertNotice)` 通知告警（第三部分的 `AlertService` 实现，测试用 `core/src/ohosTest/ets/test/fixtures/FakeAlertService.ets`）。

### 第 4 步：测试与文档

- `core/src/ohosTest/ets/test/policy/`、`decision/`、`infra/` 三组测试 + `fixtures/`（`PolicyFixtures`、`ConditionTreeFixtures`、`SnapshotFixtures`、`TamperedPolicyFixtures`、`ClockFixtures`），并在 `List.test.ets` 追加注册。已有的 `fixtures/FakeClock.ets`、`fixtures/FakeAuditService.ets`、`fixtures/ContextSnapshotFixtures.ets`、`fixtures/FakeAlertService.ets` 可以直接复用，不要覆盖同名文件。
- 文档：`docs/interfaces/part1-policy-decision-api.md`、`docs/guides/part1-build-and-test.md`、`docs/records/part1-test-record.csv`、`part1-defect-record.csv`、`part1-test-environment.md`。

### 第 5 步：完成后告知谢锦清

我会把 demo-tour 里的 `TourDemoDecisionEngine` 替换成你的 `DecisionEngine`，并接上你的 `DbGateway`/`jq.db` 做联调；你也可以自己先在 `demo-tour` 外验证好再告诉我。

---

## 六、郑济东（第三部分：审计告警与控制台）接下来做什么

目录树和完整清单以《软件代码分工》第三部分（四）为准。建议顺序：

### 第 1 步：审计服务（优先，第二部分已经在调用 `append`）

新建 `audit/` HAR 模块（参考 `sdk/` 的 `oh-package.json5`、`build-profile.json5`、`src/main/module.json5` 写法，包名建议 `@jiequan/audit`，依赖 `@jiequan/core": "file:../core"`），并在根 `build-profile.json5` 的 `modules` 里注册。实现 `IAuditService`：

```ts
interface AuditEntry {
  sessionId: string | null;         // 原生拒绝/服务不可用时为 null
  permission: string;
  decision: 'ALLOW' | 'DEGRADE' | 'DENY';   // 字符串，写 access_audit_log 时映射为 INTEGER
  triggerType: TriggerType;         // 整数枚举 APP_CALL=0 / CONTEXT_EVENT=1 / USER_ACTION=2 / SYSTEM=3
  reasonCode?: ReasonCode | null;
  snapshotDigest?: string;
  callEntry?: string;
  createdAt: number;
}
interface IAuditService { append(entry: AuditEntry): Promise<void>; }
```

第二部分已经在这些时机调用 `append`：每次会话状态迁移成功后（`SessionManager`，写 ALLOW/DEGRADE/DENY，归档不写）、代理 `ProxyClient` 在原生拒绝 / 引擎异常 / 裁决拒绝时写入。`snapshotDigest`、`callEntry` 目前第二部分没有填，你这边要允许缺省。
其余按分工文档：`AuditRecord`、`AuditRecordHasher`（首条固定种子、prev_hash + 规范化内容 SHA-256）、`AuditService`、`AuditRetryQueue`（上限 500，溢出丢弃最旧并高优告警）、`AuditRepositoryImpl`、`ChainHeadRepositoryImpl`（记录与 `audit_chain_head` 同事务）、`AuditQueryService`、`ChainVerifier`、`CsvWriter`、`bootstrap/AuditAlertModule.ets`。
`access_audit_log`、`alert_record`、`audit_chain_head` 表由第一部分的 `SchemaV1` 建，字段取设计书表 3-11；写 DDL 前先和汪文浩对齐列名（可先用内存仓储写测试，不依赖建表）。

### 第 2 步：告警服务与模板

- `AlertService` 实现 `IAlertService.raise(AlertNotice): Promise<void>`（`AlertSeverity` 0 低 / 1 中 / 2 高，对应 `alert_record` Severity）；`AlertRuleEngine`（策略完整性失败 SIGNATURE_INVALID 直接高、高风险权限越界、高频违规三条规则）、`AlertNotifier`（控制台面板 + 日志）、`AlertRepositoryImpl`（状态 0 待处理 / 1 已处理 / 2 已忽略）。
- `entry/src/main/resources/rawfile/templates/` 下 4 个模板 JSON（`campus_tour.json`、`meeting_record.json`、`business_trip_album.json`、`lab_device.json`）和 `TemplateRepository`。

### 第 3 步：用户控制台

新建 `entry/` HAP 模块（参考 `demo-tour/` 的配置），在根 `build-profile.json5` 注册。**包名（bundleName）务必与 demo-tour 的 `com.nuaa.jiequan` 区分**（例如 `com.nuaa.jiequan.console`），否则装控制台会覆盖掉演示应用；测试模块名也不要和 `demo_tour_test`、`core_test`、`sdk_test` 冲突。
六个页面、六个 VM、`ConsoleFacade`、`ReasonCodeTranslator`、组件、`ServiceContainer`、`TestConsoleContainer`、`entryability/EntryAbility.ets` 按分工文档。
读会话数据可以直接用已实现的 `SessionRepositoryImpl.findById/findAll`（构造传 `RdbStore`）、`SessionManager`（`get`/`list`），状态变化订阅 `EventBus.subscribeSessionChanged`（`core/src/main/ets/event/EventBus.ets`）；上下文事件可用 `EventBus.publish` 驱动演示场景。具体 API 见 `docs/interfaces/part2-context-session-sdk-api.md` 第 4、5 节。

### 第 4 步：测试与文档

`audit/src/ohosTest/ets/test/` 全部测试 + fixtures；`entry/src/ohosTest/ets/test/` 下 facade、viewmodel、pages 测试与 `ConsoleFakes`；文档 `docs/interfaces/part3-audit-alert-console-api.md`、`docs/guides/part3-build-and-test.md`、`console-guide.md`、`template-description.md`、`docs/samples/audit-export-sample.csv` 与五张关键界面截图、`docs/records/part3-test-record.csv`、`part3-defect-record.csv`、`part3-performance-data.csv`、`part3-test-environment.md`。

### 第 5 步：完成后告知谢锦清

确认 `IAuditService`/`IAlertService` 字段与 `docs/interfaces/part2-context-session-sdk-api.md` 第 9 节一致后，我们在集成阶段把 `SessionContextModule` 里的审计/告警替身替换成你的实现，并做 `jq.db` 联调。

---

## 七、完成后要回传给第二部分（谢锦清）的东西

你们完成各自部分后，请把下面这些交给谢锦清，用于三部分集成（替换演示替身、接正式数据库、跑全量测试）。

### 汪文浩（第一部分）

1. **可用的 `DecisionEngine` 实例怎么创建**：`bootstrap/PolicyDecisionModule` 的构造参数、提供哪些依赖（策略仓储、配置、时钟、告警接口等），以及一段 5–10 行的装配示例代码，供 `TourContainer` 和 `SessionContextModule` 集成时照抄。
2. **`Decision` 返回值的实际口径确认**：命中的 `policyId` 与 `ttlMs` 是否填、缺省值；`DEGRADE` 的 `effectivePrecision` 给 `coarse`；`DENY` 使用哪 7 个原因码之一；`sessionAgeMs`、`options.precision` 的消费方式（衰减 1800 s → coarse、3600 s → `SESSION_EXPIRED` 由谁判定）。
3. **`DbGateway` / `SchemaV1` 的初始化入口**：如何拿到 `jq.db` 的 `RdbStore`（如 `DbGateway.open(context)`），建表是否幂等、WAL 是否开启；确认 `permission_session`、`context_snapshot` 列与 `RepositoryImplTest.ets` 的 `SESSION_DDL` / `SNAPSHOT_DDL` 完全一致；把 `access_audit_log`、`alert_record`、`audit_chain_head` 最终列名同步给郑济东。
4. **`IConfigProvider` 和 `IClock` 的实现对象**（`ConfigProvider`、`SystemClock`）。
5. **演示策略数据**：校园导览策略（和一条对照策略）由谁装入、`policy_id` 用哪个、默认种子数据从哪来。
6. **契约变更通知**：若改动或新增 `core/src/main/ets/api/` 下文件，说明改了什么；`core/Index.ets` 与 `List.test.ets` 只追加；回传 `part1-build-and-test.md` 与 core 测试通过记录（条数、提交 hash）。

### 郑济东（第三部分）

1. **`AuditService` 实现 `IAuditService`**，并确认两点：
   - `append(entry)` **不能向外抛异常**（内部异步队列 + 补写队列）；第二部分在会话迁移和代理拒绝路径上直接 `await append`，抛错会连带使迁移/裁决失败。如确实会失败，请说明失败语义。
   - `AuditEntry.decision` 是字符串（写库映射 INTEGER）、`triggerType` 整数枚举、`sessionId` 可为 `null`、`snapshotDigest`/`callEntry` 可缺省——是否保持。
2. **`AlertService` 实现 `IAlertService.raise(AlertNotice)`**，以及 `source` / `code` 的约定值（例如策略完整性失败时 `code` 用什么）。
3. **`AuditAlertModule` 的装配方式**：构造参数、需要哪些外部对象（`RdbStore`、`IClock`、`IConfigProvider` 等）。
4. **控制台对第二部分的依赖确认**：控制台使用 `SessionRepositoryImpl` / `SessionManager` / `EventBus.subscribeSessionChanged` 时若需要新增或调整第二部分的接口，提前告知。
5. **`entry` 的包名（bundleName）和测试模块名**（避免与 `com.nuaa.jiequan`、`demo_tour_test` 冲突）及联调运行方式。
6. **文档与记录**：`docs/interfaces/part3-audit-alert-console-api.md`、`docs/guides/part3-build-and-test.md`、`docs/records/part3-*` 与测试通过记录（条数、提交 hash）。

### 双方共同

- 对 `core/src/main/ets/api/` 草案契约的任何修改意见：**先告诉谢锦清改，由谢锦清统一更新接口文档并重跑第二部分测试**，不要直接改第二部分已提交文件。
- 各自部分测试全过的实际执行结果（条数、提交 hash）。

### 第二部分收到后会做的收尾

`SessionContextModule` / `TourContainer` 接正式 `RdbStore` 与 `AuditService` / `AlertService`；把 `TourDemoDecisionEngine` 换成正式 `DecisionEngine`；跑全量测试套件；12-26 起做集成联调。

---

## 八、共同的时间与验收提醒

- 课程设计排期：核心引擎 11-28～12-11 → 接入与上下文 12-12～12-18 → 控制台与审计 12-19～12-25 → **集成测试 12-26～01-01** → 报告答辩 01-02～01-08 → 缓冲 01-09～01-12。
- 各部分的**测试、记录（test-record / defect-record / test-environment）和接口说明文档**和代码一样是必交物，缺一不可。
- 约束（来自 CLAUDE.md）：C1 HarmonyOS NEXT API 12+；C2 不修改系统权限数据库、不 hook、不 root、不绕过原生拒绝；C3 不依赖系统签名假设，模拟来源须标注"模拟/仅审计"；C5 不引入重型规则引擎、第三方 ORM、云数据库、跨语言运行时；C7 原始位置坐标、原始照片内容不落库不上传，只存摘要与哈希；错误必须映射到 7 个原因码；日志不得输出原始坐标、照片内容或完整策略文本；核心算法（条件树求值器、会话状态机、审计哈希链）以人为主设计并做到每段代码可解释。
- 有任何契约问题（尤其 `core/src/main/ets/api/` 里的草案接口）先在这里提出来，不要各自改；改完接口由谢锦清同步回 `docs/interfaces/` 并通知大家。
