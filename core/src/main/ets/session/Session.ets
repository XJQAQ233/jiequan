import { ReasonCode } from '../api/CommonTypes';
import { SessionEvent, SessionState } from '../api/SessionTypes';
import { SessionStateMachine } from './SessionStateMachine';

export class Session {
  private sessionId: string;
  private policyId: string;
  private appId: string;
  private permission: string;
  private state: SessionState;
  private createdAt: number;
  private expireAt: number;
  private revokeReason: ReasonCode | null;
  private stateVersion: number;
  private suspendedAt: number;
  private frozenRemainingMs: number;

  constructor(sessionId: string, policyId: string, appId: string, permission: string,
    createdAt: number, expireAt: number) {
    this.sessionId = sessionId;
    this.policyId = policyId;
    this.appId = appId;
    this.permission = permission;
    this.state = SessionState.PENDING;
    this.createdAt = createdAt;
    this.expireAt = expireAt;
    this.revokeReason = null;
    this.stateVersion = 0;
    this.suspendedAt = 0;
    this.frozenRemainingMs = 0;
  }

  getSessionId(): string {
    return this.sessionId;
  }

  getPolicyId(): string {
    return this.policyId;
  }

  getAppId(): string {
    return this.appId;
  }

  getPermission(): string {
    return this.permission;
  }

  getState(): SessionState {
    return this.state;
  }

  getCreatedAt(): number {
    return this.createdAt;
  }

  getExpireAt(): number {
    return this.expireAt;
  }

  getRevokeReason(): ReasonCode | null {
    return this.revokeReason;
  }

  getStateVersion(): number {
    return this.stateVersion;
  }

  isActive(): boolean {
    return this.state === SessionState.ACTIVE || this.state === SessionState.DEGRADED;
  }

  // 一次 transit 只推进一步：校验守卫 → 记录时间侧效应 → 状态迁移 → 版本号加一
  transit(event: SessionEvent, now: number, reason?: ReasonCode): boolean {
    if (this.state === SessionState.REVOKED && event === SessionEvent.REVOKE) {
      return true;
    }
    const target = SessionStateMachine.targetOf(this.state, event);
    if (target === null) {
      return false;
    }
    if (this.state === SessionState.PENDING && event === SessionEvent.AUTHORIZE && now >= this.expireAt) {
      return false;
    }
    if (event === SessionEvent.SUSPEND) {
      this.suspendedAt = now;
      this.frozenRemainingMs = Math.max(0, this.expireAt - now);
    }
    if (event === SessionEvent.RESUME) {
      // 暂停期间 TTL 冻结：恢复时到期时间顺延暂停时长
      this.expireAt = now + this.frozenRemainingMs;
      this.suspendedAt = 0;
      this.frozenRemainingMs = 0;
    }
    if (event === SessionEvent.REVOKE) {
      if (reason !== undefined) {
        this.revokeReason = reason;
      } else {
        this.revokeReason = ReasonCode.CONTEXT_LOST;
      }
    }
    this.state = target;
    this.stateVersion += 1;
    return true;
  }

  // 剩余毫秒：已回收/已归档返回 0；暂停期间返回冻结值
  ttlLeft(now: number): number {
    if (this.state === SessionState.REVOKED || this.state === SessionState.ARCHIVED) {
      return 0;
    }
    if (this.state === SessionState.SUSPENDED) {
      return this.frozenRemainingMs;
    }
    return Math.max(0, this.expireAt - now);
  }
}
