import { IClock, IConfigProvider, ReasonCode, TriggerType } from '../api/CommonTypes';
import { ContextEvent, EventType, SessionChangedEvent } from '../api/EventTypes';
import { SessionState, SessionView } from '../api/SessionTypes';
import { SessionManager } from '../session/SessionManager';

const LOCATION_PERMISSION = 'ohos.permission.LOCATION';

// 时间规则：把上下文事件翻译成会话状态推进。
// 处理时间统一取 clock.now()；宽限、迟滞、暂停上限、衰减、过期都在 TIMEOUT 扫场时结算
export class EventRules {
  private readonly sessions: SessionManager;
  private readonly clock: IClock;
  private readonly config: IConfigProvider;
  private readonly backgroundSince: Map<string, number> = new Map<string, number>();
  private readonly geofenceExitSince: Map<string, number> = new Map<string, number>();
  private readonly suspendedSince: Map<string, number> = new Map<string, number>();

  constructor(sessions: SessionManager, clock: IClock, config: IConfigProvider) {
    this.sessions = sessions;
    this.clock = clock;
    this.config = config;
  }

  async evaluate(event: ContextEvent): Promise<SessionChangedEvent[]> {
    const now = this.clock.now();
    if (event.type === EventType.APP_BACKGROUND) {
      this.backgroundSince.set(event.appId, now);
      return [];
    }
    if (event.type === EventType.APP_FOREGROUND) {
      return await this.onForeground(event.appId, now);
    }
    if (event.type === EventType.GEOFENCE_EXIT) {
      // 重复的离开事件不重置迟滞计时，以首次离开时间为准
      if (!this.geofenceExitSince.has(event.appId)) {
        this.geofenceExitSince.set(event.appId, now);
      }
      return [];
    }
    if (event.type === EventType.GEOFENCE_ENTER) {
      this.geofenceExitSince.delete(event.appId);
      return [];
    }
    if (event.type === EventType.TIMEOUT) {
      return await this.onTimeout(now);
    }
    return [];
  }

  // 回到前台：取消后台宽限计时，并恢复该应用被暂停的会话
  private async onForeground(appId: string, now: number): Promise<SessionChangedEvent[]> {
    this.backgroundSince.delete(appId);
    const changes: SessionChangedEvent[] = [];
    const affected = await this.sessions.queryAffected(appId);
    for (const view of affected) {
      if (view.state !== SessionState.SUSPENDED) {
        continue;
      }
      const resumed = await this.sessions.resume(view.sessionId, TriggerType.CONTEXT_EVENT);
      if (resumed !== null && resumed.state === SessionState.ACTIVE) {
        this.suspendedSince.delete(view.sessionId);
        changes.push(this.change(resumed, null, now));
      } else {
        // 暂停超过上限时 resume 会按 SESSION_EXPIRED 回收并返回 null
        const current = await this.sessions.get(view.sessionId);
        if (current !== null && current.state === SessionState.REVOKED) {
          this.suspendedSince.delete(view.sessionId);
          changes.push(this.change(current, current.revokeReason, now));
        }
      }
    }
    return changes;
  }

  private async onTimeout(now: number): Promise<SessionChangedEvent[]> {
    const changes: SessionChangedEvent[] = [];

    // 1. 后台宽限到期：暂停该应用所有活跃会话
    const graceApps: string[] = [];
    this.backgroundSince.forEach((since: number, appId: string): void => {
      if (now - since >= this.config.backgroundGraceMs()) {
        graceApps.push(appId);
      }
    });
    for (const appId of graceApps) {
      const affected = await this.sessions.queryAffected(appId);
      for (const view of affected) {
        if (view.state !== SessionState.ACTIVE) {
          continue;
        }
        const suspended = await this.sessions.suspend(view.sessionId, TriggerType.CONTEXT_EVENT);
        if (suspended !== null && suspended.state === SessionState.SUSPENDED) {
          this.suspendedSince.set(view.sessionId, now);
          changes.push(this.change(suspended, null, now));
        }
      }
    }

    // 2. 离开围栏迟滞到期：回收该应用的位置相关会话
    const exitApps: string[] = [];
    this.geofenceExitSince.forEach((since: number, appId: string): void => {
      if (now - since >= this.config.geofenceExitHysteresisMs()) {
        exitApps.push(appId);
      }
    });
    for (const appId of exitApps) {
      const affected = await this.sessions.queryAffected(appId, LOCATION_PERMISSION);
      for (const view of affected) {
        const revoked = await this.sessions.revoke(view.sessionId, ReasonCode.CONTEXT_LOST,
          TriggerType.CONTEXT_EVENT);
        if (revoked !== null && revoked.state === SessionState.REVOKED) {
          this.suspendedSince.delete(view.sessionId);
          changes.push(this.change(revoked, ReasonCode.CONTEXT_LOST, now));
        }
      }
    }

    // 3. 暂停超限：超过暂停上限的已暂停会话按超时回收
    const expiredPaused: string[] = [];
    this.suspendedSince.forEach((since: number, sessionId: string): void => {
      if (now - since >= this.config.pauseLimitMs()) {
        expiredPaused.push(sessionId);
      }
    });
    for (const sessionId of expiredPaused) {
      const current = await this.sessions.get(sessionId);
      this.suspendedSince.delete(sessionId);
      if (current === null || current.state !== SessionState.SUSPENDED) {
        continue;
      }
      const revoked = await this.sessions.revoke(sessionId, ReasonCode.SESSION_EXPIRED,
        TriggerType.CONTEXT_EVENT);
      if (revoked !== null && revoked.state === SessionState.REVOKED) {
        changes.push(this.change(revoked, ReasonCode.SESSION_EXPIRED, now));
      }
    }

    // 4. 到期回收：活跃/衰减会话剩余有效期归零
    const views = await this.sessions.list();
    for (const view of views) {
      if ((view.state === SessionState.ACTIVE || view.state === SessionState.DEGRADED) &&
        view.ttlLeftMs <= 0) {
        const revoked = await this.sessions.revoke(view.sessionId, ReasonCode.SESSION_EXPIRED,
          TriggerType.CONTEXT_EVENT);
        if (revoked !== null && revoked.state === SessionState.REVOKED) {
          changes.push(this.change(revoked, ReasonCode.SESSION_EXPIRED, now));
        }
      }
    }

    // 5. 衰减阈值：活跃会话存活超过阈值转衰减
    const refreshed = await this.sessions.list();
    for (const view of refreshed) {
      if (view.state === SessionState.ACTIVE &&
        now - view.createdAt >= this.config.attenuationThresholdMs()) {
        const degraded = await this.sessions.markDegraded(view.sessionId, TriggerType.CONTEXT_EVENT);
        if (degraded !== null && degraded.state === SessionState.DEGRADED) {
          changes.push(this.change(degraded, ReasonCode.DEGRADE_APPLIED, now));
        }
      }
    }
    return changes;
  }

  private change(view: SessionView, reason: ReasonCode | null, now: number): SessionChangedEvent {
    const event: SessionChangedEvent = {
      sessionId: view.sessionId,
      appId: view.appId,
      state: view.state,
      reason: reason,
      timestamp: now
    };
    return event;
  }
}
