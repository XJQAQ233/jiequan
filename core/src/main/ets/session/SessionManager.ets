import {
  AuditEntry,
  DecisionResult,
  IAuditService,
  IClock,
  IConfigProvider,
  ReasonCode,
  TriggerType
} from '../api/CommonTypes';
import { SessionEvent, SessionRecord, SessionRepository, SessionState, SessionView } from '../api/SessionTypes';
import { Session, SessionSuspension } from './Session';
import { SessionIdGenerator } from './SessionIdGenerator';
import { RequeueSignal, SessionQueue } from './SessionQueue';

export interface CreateOrRenewRequest {
  policyId: string;
  appId: string;
  permission: string;
  ttlMs: number;
}

const MAX_CONFLICT_ATTEMPTS = 3;

// 会话管理器：所有状态推进经单写者队列串行执行，写入带 stateVersion 乐观校验，
// 迁移成功后才写一条审计；审计的 decision 按结果状态映射：
// ACTIVE→ALLOW，DEGRADED→DEGRADE，SUSPENDED/REVOKED→DENY；归档不产生访问裁决审计
export class SessionManager {
  private readonly queue: SessionQueue;
  private readonly repo: SessionRepository;
  private readonly audit: IAuditService;
  private readonly clock: IClock;
  private readonly config: IConfigProvider;
  private readonly idGen: SessionIdGenerator;
  private readonly suspensions: Map<string, SessionSuspension> = new Map<string, SessionSuspension>();

  constructor(queue: SessionQueue, repo: SessionRepository, audit: IAuditService, clock: IClock,
    config: IConfigProvider, idGen: SessionIdGenerator) {
    this.queue = queue;
    this.repo = repo;
    this.audit = audit;
    this.clock = clock;
    this.config = config;
    this.idGen = idGen;
  }

  // 创建或续约：同一应用同一权限已有存活会话则恢复/续约并延长有效期，否则新建并激活
  createOrRenew(req: CreateOrRenewRequest, trigger: TriggerType = TriggerType.APP_CALL): Promise<SessionView> {
    return this.submit<SessionView>(async (): Promise<SessionView> => {
      if (req.appId.length === 0 || req.permission.length === 0) {
        throw new Error('创建会话需要应用标识与权限名');
      }
      if (req.ttlMs <= 0) {
        throw new Error('会话有效期必须大于 0');
      }
      const now = this.clock.now();
      const records = await this.repo.findAll();
      let existing: SessionRecord | null = null;
      for (const record of records) {
        if (record.appId !== req.appId || record.permission !== req.permission) {
          continue;
        }
        if (record.state !== SessionState.ACTIVE && record.state !== SessionState.DEGRADED &&
          record.state !== SessionState.SUSPENDED) {
          continue;
        }
        if (existing === null || record.createdAt > existing.createdAt ||
          (record.createdAt === existing.createdAt && record.sessionId > existing.sessionId)) {
          existing = record;
        }
      }
      if (existing !== null) {
        const session = this.toSession(existing);
        const state = session.getState();
        const expired = (state === SessionState.ACTIVE || state === SessionState.DEGRADED) &&
          now >= session.getExpireAt();
        const suspension = this.suspensions.get(existing.sessionId);
        const pauseExpired = state === SessionState.SUSPENDED && suspension !== undefined &&
          suspension.suspendedAt > 0 && now - suspension.suspendedAt >= this.config.pauseLimitMs();
        if (expired || pauseExpired) {
          await this.revokeLoaded(session, ReasonCode.SESSION_EXPIRED, trigger, existing.stateVersion);
        } else {
          if (state === SessionState.DEGRADED) {
            session.transit(SessionEvent.RECOVER, now);
          } else if (state === SessionState.SUSPENDED) {
            session.transit(SessionEvent.RESUME, now);
            this.suspensions.delete(existing.sessionId);
          }
          const cap = session.getCreatedAt() + this.config.sessionMaxLifetimeMs();
          const targetExpireAt = Math.min(now + req.ttlMs, cap);
          session.renewExpiry(targetExpireAt);
          if (session.getState() !== existing.state || session.getExpireAt() !== existing.expireAt) {
            await this.persist(session, existing.stateVersion);
          }
          await this.appendAudit(session, 'ALLOW', trigger, null, now);
          return session.toView(now);
        }
      }
      const maxLifetime = this.config.sessionMaxLifetimeMs();
      const lifetime = Math.min(req.ttlMs, maxLifetime);
      const sessionId = this.idGen.nextId(now);
      const created = new Session(sessionId, req.policyId, req.appId, req.permission, now, now + lifetime);
      created.transit(SessionEvent.AUTHORIZE, now);
      await this.persist(created, 0);
      await this.appendAudit(created, 'ALLOW', trigger, null, now);
      return created.toView(now);
    });
  }

  markDegraded(sessionId: string, trigger: TriggerType = TriggerType.CONTEXT_EVENT): Promise<SessionView | null> {
    return this.submit<SessionView | null>(async (): Promise<SessionView | null> => {
      const record = await this.repo.findById(sessionId);
      if (record === null) {
        return null;
      }
      const session = this.toSession(record);
      if (session.getState() !== SessionState.ACTIVE) {
        return null;
      }
      const now = this.clock.now();
      if (!session.transit(SessionEvent.DEGRADE, now)) {
        return null;
      }
      await this.persist(session, record.stateVersion);
      await this.appendAudit(session, 'DEGRADE', trigger, ReasonCode.DEGRADE_APPLIED, now);
      return session.toView(now);
    });
  }

  suspend(sessionId: string, trigger: TriggerType = TriggerType.CONTEXT_EVENT): Promise<SessionView | null> {
    return this.submit<SessionView | null>(async (): Promise<SessionView | null> => {
      const record = await this.repo.findById(sessionId);
      if (record === null) {
        return null;
      }
      const session = this.toSession(record);
      if (session.getState() !== SessionState.ACTIVE) {
        return null;
      }
      const now = this.clock.now();
      if (!session.transit(SessionEvent.SUSPEND, now)) {
        return null;
      }
      await this.persist(session, record.stateVersion);
      const suspension: SessionSuspension = {
        suspendedAt: now,
        frozenRemainingMs: session.getFrozenRemainingMs()
      };
      this.suspensions.set(sessionId, suspension);
      await this.appendAudit(session, 'DENY', trigger, null, now);
      return session.toView(now);
    });
  }

  resume(sessionId: string, trigger: TriggerType = TriggerType.CONTEXT_EVENT): Promise<SessionView | null> {
    return this.submit<SessionView | null>(async (): Promise<SessionView | null> => {
      const record = await this.repo.findById(sessionId);
      if (record === null) {
        return null;
      }
      const session = this.toSession(record);
      if (session.getState() !== SessionState.SUSPENDED) {
        return null;
      }
      const now = this.clock.now();
      const suspension = this.suspensions.get(sessionId);
      if (suspension !== undefined && suspension.suspendedAt > 0 &&
        now - suspension.suspendedAt >= this.config.pauseLimitMs()) {
        // 暂停超过上限：不恢复，直接按超时回收
        await this.revokeLoaded(session, ReasonCode.SESSION_EXPIRED, trigger, record.stateVersion);
        return null;
      }
      if (!session.transit(SessionEvent.RESUME, now)) {
        return null;
      }
      await this.persist(session, record.stateVersion);
      this.suspensions.delete(sessionId);
      await this.appendAudit(session, 'ALLOW', trigger, null, now);
      return session.toView(now);
    });
  }

  // 回收幂等：已回收直接返回当前视图，不重复写审计、不重复加版本
  revoke(sessionId: string, reason: ReasonCode = ReasonCode.CONTEXT_LOST,
    trigger: TriggerType = TriggerType.SYSTEM): Promise<SessionView | null> {
    return this.submit<SessionView | null>(async (): Promise<SessionView | null> => {
      const record = await this.repo.findById(sessionId);
      if (record === null) {
        return null;
      }
      const session = this.toSession(record);
      const state = session.getState();
      if (state === SessionState.REVOKED) {
        return session.toView(this.clock.now());
      }
      if (state === SessionState.ACTIVE || state === SessionState.DEGRADED ||
        state === SessionState.SUSPENDED) {
        await this.revokeLoaded(session, reason, trigger, record.stateVersion);
        return session.toView(this.clock.now());
      }
      return null;
    });
  }

  // 归档只改变可见性：已回收或待授权的会话可归档，重复归档幂等
  archive(sessionId: string): Promise<SessionView | null> {
    return this.submit<SessionView | null>(async (): Promise<SessionView | null> => {
      const record = await this.repo.findById(sessionId);
      if (record === null) {
        return null;
      }
      const session = this.toSession(record);
      const state = session.getState();
      const now = this.clock.now();
      if (state === SessionState.ARCHIVED) {
        return session.toView(now);
      }
      if (state === SessionState.REVOKED) {
        if (!session.transit(SessionEvent.ARCHIVE, now)) {
          return null;
        }
      } else if (state === SessionState.PENDING) {
        if (!session.transit(SessionEvent.CANCEL, now)) {
          return null;
        }
      } else {
        return null;
      }
      await this.persist(session, record.stateVersion);
      this.suspensions.delete(sessionId);
      return session.toView(now);
    });
  }

  // 冻结并回收全部存活会话（活跃、衰减、已暂停），终态会话不受影响
  freezeAll(reason: ReasonCode = ReasonCode.CONTEXT_LOST,
    trigger: TriggerType = TriggerType.USER_ACTION): Promise<SessionView[]> {
    const revokedIds: Set<string> = new Set<string>();
    return this.submit<SessionView[]>(async (): Promise<SessionView[]> => {
      const records = await this.repo.findAll();
      for (const record of records) {
        if (record.state !== SessionState.ACTIVE && record.state !== SessionState.DEGRADED &&
          record.state !== SessionState.SUSPENDED) {
          continue;
        }
        if (revokedIds.has(record.sessionId)) {
          continue;
        }
        const session = this.toSession(record);
        await this.revokeLoaded(session, reason, trigger, record.stateVersion);
        revokedIds.add(record.sessionId);
      }
      const updated = await this.repo.findAll();
      const now = this.clock.now();
      const result: SessionView[] = [];
      for (const record of updated) {
        if (revokedIds.has(record.sessionId)) {
          result.push(Session.restore(record, {
            suspendedAt: 0,
            frozenRemainingMs: 0
          }).toView(now));
        }
      }
      result.sort((a: SessionView, b: SessionView): number => {
        return a.sessionId < b.sessionId ? -1 : (a.sessionId > b.sessionId ? 1 : 0);
      });
      return result;
    });
  }

  // 读取时惰性处理过期：活跃/衰减会话超过 expireAt 直接按 SESSION_EXPIRED 回收
  get(sessionId: string): Promise<SessionView | null> {
    return this.submit<SessionView | null>(async (): Promise<SessionView | null> => {
      const record = await this.repo.findById(sessionId);
      if (record === null) {
        return null;
      }
      const session = this.toSession(record);
      const now = this.clock.now();
      const state = session.getState();
      if ((state === SessionState.ACTIVE || state === SessionState.DEGRADED) &&
        now >= session.getExpireAt()) {
        await this.revokeLoaded(session, ReasonCode.SESSION_EXPIRED, TriggerType.SYSTEM, record.stateVersion);
      }
      return session.toView(now);
    });
  }

  list(): Promise<SessionView[]> {
    return this.submit<SessionView[]>(async (): Promise<SessionView[]> => {
      const records = await this.repo.findAll();
      const now = this.clock.now();
      const views: SessionView[] = [];
      for (const record of records) {
        views.push(this.toSession(record).toView(now));
      }
      views.sort((a: SessionView, b: SessionView): number => {
        if (a.createdAt !== b.createdAt) {
          return a.createdAt - b.createdAt;
        }
        return a.sessionId < b.sessionId ? -1 : (a.sessionId > b.sessionId ? 1 : 0);
      });
      return views;
    });
  }

  // 找出受某应用（及可选权限）影响的存活会话，供事件到达后主动推进状态
  queryAffected(appId: string, permission?: string): Promise<SessionView[]> {
    return this.submit<SessionView[]>(async (): Promise<SessionView[]> => {
      const records = await this.repo.findAll();
      const now = this.clock.now();
      const views: SessionView[] = [];
      for (const record of records) {
        if (record.appId !== appId) {
          continue;
        }
        if (permission !== undefined && record.permission !== permission) {
          continue;
        }
        if (record.state !== SessionState.ACTIVE && record.state !== SessionState.DEGRADED &&
          record.state !== SessionState.SUSPENDED) {
          continue;
        }
        views.push(this.toSession(record).toView(now));
      }
      return views;
    });
  }

  // 乐观并发冲突时抛 RequeueSignal 让单写者队列重排；最多尝试三次
  private submit<T>(task: () => Promise<T>): Promise<T> {
    let attempts = 0;
    const guarded: () => Promise<T> = async (): Promise<T> => {
      attempts += 1;
      if (attempts > MAX_CONFLICT_ATTEMPTS) {
        throw new Error('会话版本冲突，重试次数已用尽');
      }
      return await task();
    };
    return this.queue.enqueue<T>(guarded);
  }

  private toSession(record: SessionRecord): Session {
    if (record.state !== SessionState.SUSPENDED) {
      return Session.restore(record);
    }
    const known = this.suspensions.get(record.sessionId);
    if (known !== undefined) {
      return Session.restore(record, known);
    }
    // 进程重启后暂停元数据缺失：按保守值处理，剩余时间取 expireAt - now
    const fallback: SessionSuspension = {
      suspendedAt: 0,
      frozenRemainingMs: Math.max(0, record.expireAt - this.clock.now())
    };
    return Session.restore(record, fallback);
  }

  private async persist(session: Session, expectedVersion: number): Promise<void> {
    const saved = await this.repo.saveIfVersion(session.toRecord(), expectedVersion);
    if (!saved) {
      throw new RequeueSignal();
    }
  }

  private async revokeLoaded(session: Session, reason: ReasonCode, trigger: TriggerType,
    expectedVersion: number): Promise<void> {
    const now = this.clock.now();
    if (session.getState() === SessionState.ACTIVE) {
      // 九条合法迁移没有 活跃→已回收：先走 活跃→衰减，再到 已回收
      session.transit(SessionEvent.DEGRADE, now);
    }
    session.transit(SessionEvent.REVOKE, now, reason);
    await this.persist(session, expectedVersion);
    this.suspensions.delete(session.getSessionId());
    await this.appendAudit(session, 'DENY', trigger, reason, now);
  }

  private appendAudit(session: Session, decision: DecisionResult, trigger: TriggerType,
    reason: ReasonCode | null, createdAt: number): Promise<void> {
    const entry: AuditEntry = {
      sessionId: session.getSessionId(),
      permission: session.getPermission(),
      decision: decision,
      triggerType: trigger,
      reasonCode: reason,
      createdAt: createdAt
    };
    return this.audit.append(entry);
  }
}
