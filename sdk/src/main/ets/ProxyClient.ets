import {
  AuditEntry,
  ContextService,
  CreateOrRenewRequest,
  Decision,
  DecisionRequest,
  DecisionResult,
  EventBus,
  IAuditService,
  IClock,
  IConfigProvider,
  IDecisionEngine,
  IProxyClient,
  PermissionRequest,
  Precision,
  ReasonCode,
  SessionChangedEvent,
  SessionManager,
  SessionState,
  SessionView,
  SnapshotRepository,
  TriggerType
} from '@jiequan/core';
import { DecisionCache } from './DecisionCache';
import { NativePermissionChecker } from './NativePermissionChecker';
import { ProxyError } from './ProxyError';
import { pendingContextKey, RequestAssembler } from './RequestAssembler';

const DEFAULT_POLICY_ID = 'pl_default';
const NATIVE_DENIED_MESSAGE = '系统尚未授权该能力，请前往系统设置重新授权';
const POLICY_DENIED_MESSAGE = '当前条件不满足策略要求';
const SERVICE_UNAVAILABLE_MESSAGE = '权限保护服务暂不可用';
const DEFAULT_ALLOW_MESSAGE = '允许访问';
const DEFAULT_DEGRADE_MESSAGE = '已降级为粗略定位';
const EXECUTE_PURPOSE_PREFIX = '执行受控操作：';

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

// 代理客户端：对外仅暴露 requestPermission / execute / getSession。
// 每次调用先查原生授权（拒绝即短路并留痕），再查本地缓存（命中跳过引擎），
// 未命中时采集快照、调用裁决引擎，并按 ALLOW/DEGRADE/DENY 推进会话与缓存
export class ProxyClient implements IProxyClient {
  private readonly appId: string;
  private readonly clock: IClock;
  private readonly config: IConfigProvider;
  private readonly engine: IDecisionEngine;
  private readonly nativeChecker: NativePermissionChecker;
  private readonly contextService: ContextService;
  private readonly snapshotRepository: SnapshotRepository;
  private readonly sessionManager: SessionManager;
  private readonly audit: IAuditService;
  private readonly decisionCache: DecisionCache;
  private readonly assembler: RequestAssembler;

  constructor(options: ProxyClientOptions) {
    this.appId = options.appId;
    this.clock = options.clock;
    this.config = options.config;
    this.engine = options.engine;
    this.nativeChecker = options.nativeChecker;
    this.contextService = options.contextService;
    this.snapshotRepository = options.snapshotRepository;
    this.sessionManager = options.sessionManager;
    this.audit = options.audit;
    this.decisionCache = options.decisionCache;
    this.assembler = options.assembler !== undefined ? options.assembler : new RequestAssembler();
    if (options.eventBus !== undefined) {
      options.eventBus.subscribeSessionChanged((change: SessionChangedEvent): void => {
        // 会话暂停、回收、冻结、衰减、归档都让缓存立即失效，避免“已失效但仍放行”
        if (change.state !== SessionState.ACTIVE) {
          this.decisionCache.invalidateSession(change.sessionId);
        }
      });
    }
  }

  async requestPermission(req: PermissionRequest): Promise<Decision> {
    this.assembler.validate(req);
    const cacheKey = this.assembler.cacheKey(this.appId, req);
    const granted = await this.nativeChecker.isGranted(req.permission);
    if (!granted) {
      this.decisionCache.invalidate(cacheKey);
      const now = this.clock.now();
      await this.writeAudit(null, req.permission, 'DENY', ReasonCode.NATIVE_DENIED, now);
      return this.makeDecision('DENY', undefined, ReasonCode.NATIVE_DENIED, NATIVE_DENIED_MESSAGE);
    }
    const cached = this.decisionCache.get(cacheKey);
    if (cached !== null) {
      return cached;
    }
    const now = this.clock.now();
    const existing = await this.findCurrentSession(req.permission);
    const contextKey = existing !== null ? existing.sessionId : pendingContextKey(this.appId, req.permission);
    const snapshot = await this.contextService.snapshot(contextKey);
    await this.snapshotRepository.save(snapshot);
    const request: DecisionRequest = this.assembler.assemble(this.appId, req, snapshot, existing, now);
    let engineDecision: Decision;
    try {
      engineDecision = await this.engine.decide(request);
    } catch (e) {
      await this.writeAudit(existing !== null ? existing.sessionId : null, req.permission, 'DENY',
        ReasonCode.SERVICE_UNAVAILABLE, now);
      return this.makeDecision('DENY', existing !== null ? existing.sessionId : undefined,
        ReasonCode.SERVICE_UNAVAILABLE, SERVICE_UNAVAILABLE_MESSAGE);
    }
    if (engineDecision.result === 'ALLOW') {
      return await this.applyAllow(req, engineDecision, cacheKey);
    }
    if (engineDecision.result === 'DEGRADE') {
      return await this.applyDegrade(req, engineDecision, cacheKey);
    }
    return await this.applyDeny(req, engineDecision, existing, now);
  }

  async execute<T>(permission: string, action: () => Promise<T>): Promise<T> {
    const req: PermissionRequest = {
      permission: permission,
      purpose: EXECUTE_PURPOSE_PREFIX + permission
    };
    const decision = await this.requestPermission(req);
    if (decision.result === 'DENY') {
      const code: ReasonCode = decision.reasonCode !== null ? decision.reasonCode : ReasonCode.POLICY_DENIED;
      throw new ProxyError(code, decision.message);
    }
    return await action();
  }

  async getSession(sessionId: string): Promise<SessionView> {
    const view = await this.sessionManager.get(sessionId);
    if (view === null) {
      throw new ProxyError(ReasonCode.SESSION_EXPIRED, '会话不存在或已归档：' + sessionId);
    }
    return view;
  }

  private async applyAllow(req: PermissionRequest, engineDecision: Decision, cacheKey: string): Promise<Decision> {
    const view = await this.sessionManager.createOrRenew(this.sessionRequest(req, engineDecision),
      TriggerType.APP_CALL);
    const message = engineDecision.message.length > 0 ? engineDecision.message : DEFAULT_ALLOW_MESSAGE;
    const decision = this.makeDecision('ALLOW', view.sessionId, null, message);
    this.cacheDecision(cacheKey, decision, view);
    return decision;
  }

  private async applyDegrade(req: PermissionRequest, engineDecision: Decision, cacheKey: string): Promise<Decision> {
    const created = await this.sessionManager.createOrRenew(this.sessionRequest(req, engineDecision),
      TriggerType.APP_CALL);
    const degraded = await this.sessionManager.markDegraded(created.sessionId, TriggerType.APP_CALL);
    const message = engineDecision.message.length > 0 ? engineDecision.message : DEFAULT_DEGRADE_MESSAGE;
    const precision: Precision = engineDecision.effectivePrecision !== undefined ?
      engineDecision.effectivePrecision : 'coarse';
    const decision = this.makeDecision('DEGRADE', created.sessionId, ReasonCode.DEGRADE_APPLIED, message, precision);
    this.cacheDecision(cacheKey, decision, degraded !== null ? degraded : created);
    return decision;
  }

  private async applyDeny(req: PermissionRequest, engineDecision: Decision, existing: SessionView | null,
    now: number): Promise<Decision> {
    const rawReason: ReasonCode | null | undefined = engineDecision.reasonCode;
    const reasonCode: ReasonCode = rawReason !== null && rawReason !== undefined ? rawReason : ReasonCode.POLICY_DENIED;
    const message = engineDecision.message.length > 0 ? engineDecision.message : POLICY_DENIED_MESSAGE;
    let revoked = false;
    if (reasonCode === ReasonCode.CONTEXT_LOST) {
      const affected = await this.sessionManager.queryAffected(this.appId, req.permission);
      for (const view of affected) {
        const result = await this.sessionManager.revoke(view.sessionId, ReasonCode.CONTEXT_LOST,
          TriggerType.APP_CALL);
        if (result !== null && result.state === SessionState.REVOKED) {
          revoked = true;
        }
      }
    }
    if (!revoked) {
      await this.writeAudit(existing !== null ? existing.sessionId : null, req.permission, 'DENY', reasonCode, now);
    }
    const sessionId = revoked && existing !== null ? existing.sessionId : undefined;
    return this.makeDecision('DENY', sessionId, reasonCode, message);
  }

  private async findCurrentSession(permission: string): Promise<SessionView | null> {
    const affected = await this.sessionManager.queryAffected(this.appId, permission);
    let current: SessionView | null = null;
    for (const view of affected) {
      if (current === null || view.createdAt > current.createdAt) {
        current = view;
      }
    }
    return current;
  }

  private sessionRequest(req: PermissionRequest, decision: Decision): CreateOrRenewRequest {
    let ttlMs = this.config.sessionMaxLifetimeMs();
    if (decision.ttlMs !== undefined && decision.ttlMs > 0) {
      ttlMs = decision.ttlMs;
    } else if (req.options !== undefined && req.options.maxDuration !== undefined &&
      req.options.maxDuration > 0) {
      ttlMs = req.options.maxDuration;
    }
    let policyId = DEFAULT_POLICY_ID;
    if (decision.policyId !== undefined && decision.policyId.length > 0) {
      policyId = decision.policyId;
    }
    const request: CreateOrRenewRequest = {
      policyId: policyId,
      appId: this.appId,
      permission: req.permission,
      ttlMs: ttlMs
    };
    return request;
  }

  private cacheDecision(key: string, decision: Decision, view: SessionView): void {
    const remaining = view.expireAt - this.clock.now();
    if (remaining > 0) {
      this.decisionCache.put(key, decision, remaining);
    }
  }

  private makeDecision(result: DecisionResult, sessionId: string | undefined, reasonCode: ReasonCode | null,
    message: string, effectivePrecision?: Precision): Decision {
    const decision: Decision = {
      result: result,
      reasonCode: reasonCode,
      message: message
    };
    if (sessionId !== undefined) {
      decision.sessionId = sessionId;
    }
    if (effectivePrecision !== undefined) {
      decision.effectivePrecision = effectivePrecision;
    }
    return decision;
  }

  private writeAudit(sessionId: string | null, permission: string, decision: DecisionResult,
    reasonCode: ReasonCode, createdAt: number): Promise<void> {
    const entry: AuditEntry = {
      sessionId: sessionId,
      permission: permission,
      decision: decision,
      triggerType: TriggerType.APP_CALL,
      reasonCode: reasonCode,
      createdAt: createdAt
    };
    return this.audit.append(entry);
  }
}
