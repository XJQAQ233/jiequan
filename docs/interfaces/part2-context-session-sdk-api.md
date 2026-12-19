# 第二部分接口说明：上下文、会话与接入

适用范围：`core/src/main/ets/api`、`core/src/main/ets/context`、`core/src/main/ets/event`、`core/src/main/ets/session`、`core/src/main/ets/bootstrap`、`core/src/main/ets/demo`、`sdk/src/main/ets`、`demo-tour/src/main/ets`。

依赖方向：`demo-tour → sdk → core`。core 不依赖 sdk 或系统权限接口；上下文、事件、会话逻辑全部通过接口注入时钟、配置、审计、仓储与提供者，便于在模拟器上替换为测试替身。

> 标注“草案”的跨部分契约由第二部分起草，待对应负责人确认：审计与告警契约待第三部分（郑济东）确认，裁决引擎契约与数据库接线待第一部分（汪文浩）确认。第二部分内部接口已冻结并全部有测试覆盖。

---

## 1. 跨部分共享契约

### 1.1 `core/src/main/ets/api/CommonTypes.ets`

| 名称 | 形式 | 说明 |
| --- | --- | --- |
| `ReasonCode` | 字符串枚举 | `NATIVE_DENIED`、`POLICY_DENIED`、`CONTEXT_LOST`、`DEGRADE_APPLIED`、`SESSION_EXPIRED`、`SERVICE_UNAVAILABLE`、`SIGNATURE_INVALID`，全部错误必须映射到这 7 个原因码之一 |
| `DecisionResult` | 类型别名 | `'ALLOW' \| 'DEGRADE' \| 'DENY'` |
| `Precision` | 类型别名 | `'fine' \| 'coarse'` |
| `IClock` | 接口 | `now(): number`，毫秒时间戳 |
| `TriggerType` | 整数枚举 | `APP_CALL=0`、`CONTEXT_EVENT=1`、`USER_ACTION=2`、`SYSTEM=3`，与表 3-11 一致 |
| `AuditEntry`（草案） | 接口 | `sessionId`、`permission`、`decision`、`triggerType`、`reasonCode?`、`snapshotDigest?`、`callEntry?`、`createdAt` |
| `IAuditService`（草案） | 接口 | `append(entry: AuditEntry): Promise<void>`；由第三部分 AuditService 实现或适配。第二部分在会话迁移成功时调用 |
| `AlertSeverity`（草案） | 整数枚举 | `LOW=0`、`MEDIUM=1`、`HIGH=2`，与表 3-11 Severity 一致 |
| `AlertNotice`（草案） | 接口 | `source`、`code`、`severity`、`message`、`sessionId?`、`policyId?`、`createdAt` |
| `IAlertService`（草案） | 接口 | `raise(notice: AlertNotice): Promise<void>`；由第三部分 AlertService 实现，第一部分策略完整性失败时通知 |
| `IConfigProvider` | 接口 | 14 个配置方法，默认值：切后台宽限 30 s、暂停上限 10 min、待授权超时 5 min、围栏迟滞 60 s、事件幂等窗口 5 s、快照缓存 500 ms、缓存上限 500 条、补写队列上限 500 条、会话保留 90 天、快照保留 30 天、审计与告警保留 180 天、衰减阈值 1800 s、会话最大生命周期 3600 s |

### 1.2 `core/src/main/ets/api/ContextTypes.ets`

- `NetworkType = 'wifi' | 'cellular' | 'ethernet' | 'none'`。
- `ContextReading`：提供者原始读数，可选字段 `foreground`、`page`、`now`、`latitude`、`longitude`、`geofenceId`、`precision`、`network`、`screenLocked`、`biometricAgeSec`。`latitude/longitude` 只用于归一化计算摘要，不进入快照、不落库、不写日志。
- `ContextSnapshot`：裁决时刻冻结的上下文摘要，只读字段 `snapshotId`、`sessionId`、`foreground?`、`page?`、`now?`、`geofenceId?`、`precision?`、`network?`、`screenLocked?`、`biometricAgeSec?`、`riskScore`、`locationDigest?`、`rawHash`、`createdAt`。缺失字段为 `undefined`（求值时按保守值）。`snapshotId` 格式为 `sessionId + '#' + 序号`。
- `SnapshotRepository`：`save(snapshot): Promise<void>`、`findBySession(sessionId): Promise<ContextSnapshot[]>`（按 `createdAt`、`snapshotId` 升序）。

### 1.3 `core/src/main/ets/api/EventTypes.ets`

- `EventType`：`APP_BACKGROUND`、`APP_FOREGROUND`、`GEOFENCE_ENTER`、`GEOFENCE_EXIT`、`TIMEOUT`。
- `ContextEvent`：`type`、`appId`、`sessionId?`、`geofenceId?`、`timestamp`。
- `SessionChangedEvent`：`sessionId`、`appId`、`state`、`reason`、`timestamp`；`DecisionCache` 据此按键失效。
- `ContextEventHandler`、`SessionChangedHandler`、`EventSubscription`（`unsubscribe(): void`）。

### 1.4 `core/src/main/ets/api/SessionTypes.ets`

- `SessionState`（整数枚举）：`PENDING=0`、`ACTIVE=1`、`DEGRADED=2`、`SUSPENDED=3`、`REVOKED=4`、`ARCHIVED=5`。
- `SessionEvent`：`AUTHORIZE`、`DEGRADE`、`RECOVER`、`SUSPEND`、`RESUME`、`REVOKE`、`ARCHIVE`、`CANCEL`。
- `SessionRecord`：`sessionId`、`policyId`、`appId`、`permission`、`state`、`createdAt`、`expireAt`、`revokeReason`、`stateVersion`。
- `SessionView`：在 `SessionRecord` 基础上增加 `ttlLeftMs`。
- `SessionRepository`：`findById`、`findAll`、`saveIfVersion(record, expectedVersion): Promise<boolean>`（乐观并发，版本不符返回 `false`）。

### 1.5 `core/src/main/ets/api/SdkTypes.ets`

- `PermissionRequestOptions`：`precision?`、`maxDuration?`。
- `PermissionRequest`：`permission`、`purpose`、`options?`。
- `Decision`：`result`、`sessionId?`、`reasonCode: ReasonCode | null`（ALLOW 为 `null`，DEGRADE 必带 `DEGRADE_APPLIED`，DENY 必带 7 个原因码之一）、`message`、`effectivePrecision?`、`policyId?`（草案）、`ttlMs?`（草案）。
- `DecisionRequest`（草案）：`appId`、`permission`、`purpose`、`snapshot`、`sessionId?`、`sessionAgeMs?`、`options?`、`now`。
- `IDecisionEngine`（草案）：`decide(request: DecisionRequest): Promise<Decision>`，由第一部分 DecisionEngine 实现或适配。
- `NativePermissionChecker`：`isGranted(permission: string): Promise<boolean>`，只读查询原生授权状态；系统实现位于 sdk，core 仅持有接口。
- `IProxyClient`：`requestPermission(req)`、`execute<T>(permission, action)`、`getSession(sessionId)`。

---

## 2. 上下文模块 `core/src/main/ets/context`

### 2.1 `ContextProvider`

```ts
export interface ContextProvider {
  readonly name: string;
  read(): Promise<ContextReading>;
}
```

模拟提供者（全部离线，不访问真实 GPS、系统广播或外设）：

| 类 | `name` | 默认读数 |
| --- | --- | --- |
| `SimulatedForegroundProvider(foreground=true, page='TourPage')` | `simulated_foreground` | 前后台与页面 |
| `ClockContextProvider(clock)` | `clock` | `now = clock.now()` |
| `SimulatedLocationProvider(lat=31.937, lon=118.793, precision='fine')` | `simulated_location` | 模拟坐标与精度 |
| `SimulatedGeofenceProvider(geofenceId='nuaa_campus')` | `simulated_geofence` | 围栏标识 |
| `SimulatedNetworkProvider(network='wifi')` | `simulated_network` | 网络类型 |
| `SimulatedScreenLockProvider(locked=false)` | `simulated_screen_lock` | 锁屏状态 |
| `SimulatedBiometricProvider(ageSec=60)` | `simulated_biometric` | 生物认证距今秒数 |

### 2.2 `ContextNormalizer`

```ts
export class ContextNormalizer {
  constructor(clock: IClock);
  normalize(sessionId: string, sequence: number, reading: ContextReading): Promise<ContextSnapshot>;
}
```

- `snapshotId = sessionId + '#' + sequence`；`createdAt = clock.now()`。
- `locationDigest = SHA-256('geo:' + lat.toFixed(6) + ',' + lon.toFixed(6))`（坐标缺失或越界时为 `undefined`）；`rawHash = SHA-256('raw:' + 按键字母序拼接的原始读数)`。原始坐标不进入快照。
- `riskScore`（0–100）：缺失字段加分（`foreground` +20、`now` +10、`network` +15、`screenLocked` +10、`biometricAgeSec` +10、位置缺失 +15/越界 +20、精度缺失或与位置不符 +5/+10），时间偏差超过 60 s +20，并做一致性检查（前台且锁屏 +15、后台却带页面 +10、有围栏却无位置 +20、围栏与粗精度 +10）。

### 2.3 `SnapshotCache`

```ts
export class SnapshotCache {
  constructor(clock: IClock, ttlMs: number, capacity: number);
  get(sessionId: string): ContextSnapshot | null;
  put(snapshot: ContextSnapshot): void;
  invalidate(sessionId: string): void;
  clear(): void;
  size(): number;
}
```

按会话缓存，TTL 内命中直接返回；容量满时淘汰最旧条目。

### 2.4 `ContextService`

```ts
export class ContextService {
  constructor(providers: ContextProvider[], normalizer: ContextNormalizer, cache: SnapshotCache);
  snapshot(sessionId: string): Promise<ContextSnapshot>;
}
```

TTL 内命中缓存；未命中时依次读取所有提供者（单个提供者异常按不可用处理，不中断采集），合并读数、按会话生成递增序号并归一化，写回缓存。**不负责落库**；需要持久化的调用入口是 `SessionContextModule.captureSnapshot`。

---

## 3. 事件模块 `core/src/main/ets/event`

| 类 | 接口 | 说明 |
| --- | --- | --- |
| `EventQueue` | `enqueue(task: () => Promise<void>): Promise<void>`；`pendingCount(): number` | 单写者串行队列；任务失败只拒绝调用方，不阻塞后续任务 |
| `EventDeduplicator` | `constructor(windowMs)`；`accept(event: ContextEvent): boolean` | 5 s 幂等窗口内相同事件只放行一次 |
| `EventRules` | `constructor(sessions: SessionManager, clock: IClock, config: IConfigProvider)`；`evaluate(event): Promise<SessionChangedEvent[]>` | 把事件翻译为会话迁移：`APP_BACKGROUND` 记录后台起点，`APP_FOREGROUND` 恢复已暂停会话；`GEOFENCE_EXIT/ENTER` 维护越界迟滞计时；`TIMEOUT` 扫场结算宽限期、暂停上限、围栏迟滞、衰减阈值与会话过期 |
| `EventBus` | `publish(event): Promise<void>`；`subscribe(handler): EventSubscription`；`subscribeType(type, handler)`；`subscribeSessionChanged(handler)` | 发布时先去重再入队执行规则，并把规则产生的 `SessionChangedEvent` 通知订阅者 |

关键默认行为：切后台超过 30 s 暂停；暂停超过 10 min 回收；离开围栏持续 60 s 回收（`CONTEXT_LOST`）；回前台未超时可恢复；事件到达后主动推进受影响会话。

---

## 4. 会话模块 `core/src/main/ets/session`

### 4.1 `Session`

```ts
export interface SessionSuspension {
  suspendedAt: number;
  frozenRemainingMs: number;
}

export class Session {
  constructor(sessionId, policyId, appId, permission, createdAt, expireAt, stateVersion);
  transit(event: SessionEvent, now: number, reason?: ReasonCode): boolean; // 合法迁移时 stateVersion+1
  ttlLeft(now: number): number;   // 已回收/归档返回 0
  toRecord(): SessionRecord;
  toView(now: number): SessionView;
  renewExpiry(until: number): boolean;
  isActive(): boolean;
  // getSessionId/getPolicyId/getAppId/getPermission/getState/getCreatedAt/getExpireAt/
  // getRevokeReason/getStateVersion/getSuspendedAt/getFrozenRemainingMs
}
```

暂停时冻结剩余 TTL，恢复后接着计时。

### 4.2 `SessionStateMachine`

`static targetOf(state: SessionState, event: SessionEvent): SessionState | null` 与 `static isLegal(state, event): boolean`。合法迁移共 8 条事件驱动 9 条路径：

| 起始状态 | 事件 | 目标状态 |
| --- | --- | --- |
| PENDING | AUTHORIZE | ACTIVE |
| PENDING | CANCEL | ARCHIVED |
| ACTIVE | DEGRADE | DEGRADED |
| ACTIVE | SUSPEND | SUSPENDED |
| DEGRADED | RECOVER | ACTIVE |
| DEGRADED | REVOKE | REVOKED |
| SUSPENDED | RESUME | ACTIVE |
| SUSPENDED | REVOKE | REVOKED |
| REVOKED | ARCHIVE | ARCHIVED |

其余组合一律非法，`transit` 返回 `false`。

### 4.3 `SessionIdGenerator`

`nextId(now: number): string`，格式 `sq_<时间戳>_<随机>`，保证进程内唯一。

### 4.4 `SessionQueue`

单写者串行队列，支持冲突重排（`RequeueSignal`）与 `pendingCount()`，保证同一时刻只有一个状态推进在读写仓储。

### 4.5 `SessionManager`

```ts
export interface CreateOrRenewRequest {
  policyId: string;
  appId: string;
  permission: string;
  ttlMs: number;
}

export class SessionManager {
  constructor(queue: SessionQueue, repo: SessionRepository, audit: IAuditService,
    clock: IClock, config: IConfigProvider, idGen: SessionIdGenerator);
  createOrRenew(req: CreateOrRenewRequest, trigger?: TriggerType): Promise<SessionView>;
  markDegraded(sessionId: string, trigger?: TriggerType): Promise<SessionView | null>;
  suspend(sessionId: string, trigger?: TriggerType): Promise<SessionView | null>;
  resume(sessionId: string, trigger?: TriggerType): Promise<SessionView | null>;
  revoke(sessionId: string, reason?: ReasonCode, trigger?: TriggerType): Promise<SessionView | null>;
  archive(sessionId: string): Promise<SessionView | null>;
  freezeAll(reason?: ReasonCode, trigger?: TriggerType): Promise<SessionView[]>;
  get(sessionId: string): Promise<SessionView | null>;
  list(): Promise<SessionView[]>;
  queryAffected(appId: string, permission?: string): Promise<SessionView[]>;
}
```

- 每次迁移 `stateVersion` 加一并通过 `SessionRepository.saveIfVersion` 校验；并发冲突最多重试 3 次后拒绝。
- 迁移成功后才写入一条审计，`decision` 按结果状态映射：`ACTIVE → ALLOW`、`DEGRADED → DEGRADE`、`SUSPENDED/REVOKED → DENY`；归档不写访问裁决审计。
- 回收对已回收会话幂等（保持原状态与原原因码）；`ttlLeft` 由 `IClock` 计算，已回收为 0。

### 4.6 持久化实现

```ts
export class SessionRepositoryImpl implements SessionRepository {
  constructor(store: relationalStore.RdbStore);
}

export class SnapshotRepositoryImpl implements SnapshotRepository {
  constructor(store: relationalStore.RdbStore);
}
```

- 表的列与设计书表 3-9 / 快照表一致（`permission_session`、`context_snapshot`），枚举按契约存储（`state` 整数、`revoke_reason` 原因码字符串、`precision/network` 字符串）。
- `saveIfVersion` 使用 `store.createTransaction()` 创建事务对象：事务内先读 `state_version`，不存在时要求 `expectedVersion === 0` 并插入，存在时版本一致才更新，否则回滚返回 `false`；写入异常回滚并抛出。
- `SnapshotRepositoryImpl` 只落摘要、哈希与风险分，没有原始坐标列；`findBySession` 按 `created_at ASC, snapshot_id ASC` 排序，可空列读回为 `undefined`，`foreground/screen_locked` 以 0/1 存取。
- **与第一部分的接线**：构造函数直接接收 `relationalStore.RdbStore`，待第一部分 `DbGateway`、`SchemaV1`（建表和 `jq.db` 打开）完成后，由装配代码把同一个 `RdbStore` 注入即可，无需修改本实现。

---

## 5. 模块装配 `core/src/main/ets/bootstrap/SessionContextModule.ets`

```ts
export interface SessionContextOptions {
  clock: IClock;
  config: IConfigProvider;
  audit: IAuditService;
  sessionRepository: SessionRepository;
  snapshotRepository: SnapshotRepository;
  providers: ContextProvider[];
  idGenerator?: SessionIdGenerator;
}

export class SessionContextModule {
  readonly snapshotCache: SnapshotCache;
  readonly normalizer: ContextNormalizer;
  readonly contextService: ContextService;
  readonly sessionQueue: SessionQueue;
  readonly sessionManager: SessionManager;
  readonly eventQueue: EventQueue;
  readonly eventDeduplicator: EventDeduplicator;
  readonly eventRules: EventRules;
  readonly eventBus: EventBus;
  readonly snapshotRepository: SnapshotRepository;

  constructor(options: SessionContextOptions);
  captureSnapshot(sessionId: string): Promise<ContextSnapshot>; // 采集并落库
  publish(event: ContextEvent): Promise<void>;
}
```

---

## 6. 演示容器 `core/src/main/ets/demo`

- `DemoScenarioData` / `DemoClock` / `DemoConfig` / 常量：`DEMO_APP_ID`、`DEMO_POLICY_ID`、`DEMO_PERMISSION_LOCATION`、`DEMO_FENCE_CAMPUS/HOTEL/LAB`、`DEMO_START_TIME`、`DEMO_SESSION_TTL_MS`、`DEMO_LOCATION_LAT/LON`、`DEMO_GEOFENCES`、`distanceMeters`。
- `DemoSessionRepository`、`DemoSnapshotRepository`、`DemoAuditRecorder`：内存实现，供演示与无数据库场景使用。
- `DemoCoreContainer(options?: { audit?: IAuditService })`：固定场景装配第二部分全部模块，提供 `startSession`、`captureSnapshot`、`subscribeSessionChanged`、`enterBackground`、`enterForeground`、`leaveGeofence`、`reenterGeofence`、`emitTimeout`、`fastForwardTo`、`auditEntries` 等显式控制方法，不依赖系统权限与真实传感器。

---

## 7. 代理 SDK `sdk/src/main/ets`

### 7.1 `ProxyClient`

```ts
export interface ProxyClientOptions {
  appId: string;
  clock: IClock;
  config: IConfigProvider;
  engine: IDecisionEngine;
  nativeChecker: NativePermissionChecker;
  contextService: ContextService;
  snapshotRepository: SnapshotRepository;
  sessionManager: SessionManager;
  audit: IAuditService;
  decisionCache: DecisionCache;
  eventBus?: EventBus;
  assembler?: RequestAssembler;
}

export class ProxyClient implements IProxyClient {
  constructor(options: ProxyClientOptions);
  requestPermission(req: PermissionRequest): Promise<Decision>;
  execute<T>(permission: string, action: () => Promise<T>): Promise<T>;
  getSession(sessionId: string): Promise<SessionView>;
}
```

`requestPermission` 流程：

1. 校验请求（缺少权限名或用途抛 `ProxyError(POLICY_DENIED)`）。
2. 查询原生授权；拒绝时写审计并直接返回 `DENY / NATIVE_DENIED`，不创建会话。
3. 查询 `DecisionCache`；命中直接返回缓存裁决（不调用引擎）。
4. 未命中时采集快照并落库，经 `RequestAssembler` 组装 `DecisionRequest` 调 `IDecisionEngine.decide`。
5. `ALLOW`：调 `createOrRenew` 并写审计、写入本地缓存；`DEGRADE`：推进衰减并返回 `effectivePrecision` 与 `DEGRADE_APPLIED`；`DENY`：核心条件破坏且已有会话时调用 `revoke` 并返回 `CONTEXT_LOST`（其它原因码透传）。
6. 订阅 `SessionChanged` 事件：会话暂停、回收、冻结或过期时主动失效缓存条目。

`execute` 先经 `requestPermission` 判断，`DENY` 时不执行 `action` 并抛出带 `reasonCode` 的 `ProxyError`，否则执行并返回 `action` 的结果。`getSession` 直接返回 `SessionManager` 的 `SessionView`。

### 7.2 `RequestAssembler`

- `validate(req)`：权限名与用途不能为空，否则抛 `ProxyError(POLICY_DENIED)`。
- `cacheKey(appId, req)`：`appId|permission|precision|maxDuration`。
- `assemble(appId, req, snapshot, session, now)`：生成 `DecisionRequest`，有会话时带 `sessionId` 与 `sessionAgeMs`。
- 辅助函数 `pendingContextKey(appId, permission)`：会话创建前的快照编号归属键。

### 7.3 `DecisionCache`

`new DecisionCache(clock, ttlMs, capacity=500)`：`get(key)`、`put(key, decision, ttlMs?)`、`invalidate(key)`、`invalidateSession(sessionId)`、`clear()`、`size()`。最近最少使用淘汰（命中刷新顺序）；容量上限 500 条；取值为副本，避免外部修改。

### 7.4 `ProxyError`

`class ProxyError extends Error`，构造 `new ProxyError(reasonCode: ReasonCode, message: string)`，实例字段 `reasonCode`。

### 7.5 `NativePermissionChecker`

- 接口定义在 `core` 的 `SdkTypes`，sdk 的 `NativePermissionChecker.ets` 重导出该接口。
- `SystemNativePermissionChecker(tokenId: number)` 实现：`isGranted(permission)` 通过 `abilityAccessCtrl.createAtManager().checkAccessTokenSync` 只读查询，异常时按未授权处理（失败关闭）；不修改系统权限数据库，不提供绕过入口。

---

## 8. 演示应用 demo-tour

- `TourContainer(options?: { nativeChecker?; engine? })`：装配 `DemoCoreContainer`、`DecisionCache`、`ProxyClient`、`LocationCapabilityAdapter`。默认原生检查用 `SystemNativePermissionChecker`（`accessTokenId` 取自 `bundleManager.getBundleInfoForSelfSync`），默认引擎为 `TourDemoDecisionEngine`（按校园导览策略求值：前台、`nuaa_campus` 围栏、本地时间 08:00–18:00 内 ALLOW，会话满 30 分钟 DEGRADE 为 coarse，不满足条件 DENY 且原因码 `CONTEXT_LOST`），两者均可注入替身。`getSharedTourContainer()` 返回进程单例。
- `TourContainer.requestLocation(purpose?)`：经 `ProxyClient.requestPermission` 请求 `ohos.permission.LOCATION`，非 DENY 时按生效精度经 `LocationCapabilityAdapter.locate` 取模拟坐标，返回 `TourOutcome`（`result`、`sessionId?`、`reasonCode`、`message`、`effectivePrecision?`、`location?`）。
- `LocationCapabilityAdapter`：精细定位返回 31.937/118.793，粗略定位按两位小数取整为 31.94/118.79，均标记 `simulated: true`（模拟坐标，仅用于演示）。
- `TourAbility`：`onCreate` 装配共享容器，`onWindowStageCreate` 加载 `pages/TourPage`。
- `TourPage`：按钮 `request_button`（“请求定位”），结果区 `tour_result`，显示 `结果`、`会话编号`、`原因码`、`生效精度`、`位置`、`说明` 六行；未授权时通过 `UIAbilityContext.requestPermissionsFromUser` 申请 `ohos.permission.APPROXIMATELY_LOCATION` 与 `ohos.permission.LOCATION`，最终结论仍由代理 SDK 的系统原生检查判定；页面只有一个按钮、无绕过入口。

---

## 9. 待对齐事项（跨部分）

| 契约 | 当前状态 | 对接对象 |
| --- | --- | --- |
| `AuditEntry`、`IAuditService`、`TriggerType` | 草案，第二部分会话迁移与代理已调用 `append` | 第三部分 郑济东（AuditService 实现/适配） |
| `AlertNotice`、`IAlertService`、`AlertSeverity` | 草案，core 测试替身 `FakeAlertService` 已实现 | 第三部分 郑济东（AlertService）与第一部分告警通知 |
| `DecisionRequest`、`Decision.policyId/ttlMs`、`IDecisionEngine` | 草案，sdk 与 demo-tour 已按此消费 | 第一部分 汪文浩（DecisionEngine 实现或适配） |
| `SessionRepositoryImpl`、`SnapshotRepositoryImpl` 的 `RdbStore` 注入 | 已实现并测试（临时测试库） | 第一部分 汪文浩（DbGateway / SchemaV1 提供 `jq.db` 的 `RdbStore`） |
| 演示裁决引擎 `TourDemoDecisionEngine` | demo-tour 内临时替身，演示 ALLOW/DEGRADE/DENY 三档 | 第一部分 DecisionEngine 就绪后替换注入 |
