import { describe, it, expect } from '@ohos/hypium';
import {
  EventType,
  PermissionRequest,
  ReasonCode,
  SessionState,
  SessionView,
  TriggerType
} from '@jiequan/core';
import { ProxyError } from '../../../main/ets/ProxyError';
import { pendingContextKey } from '../../../main/ets/RequestAssembler';
import {
  allowDecision,
  degradeDecision,
  denyDecision,
  locationRequest,
  ProxyFixture,
  SDK_APP_ID,
  SDK_LOCATION,
  SDK_POLICY_ID,
  SDK_START,
  SDK_TTL_MS,
  sdkEvent
} from './fixtures/SdkTestFakes';

export default function proxyClientTest() {
  describe('ProxyClientTest', () => {
    it('allow_creates_session_audits_snapshot_and_caches_decision', 0, async () => {
      const fx = new ProxyFixture();
      fx.engine.scriptNext(allowDecision());
      const decision = await fx.client.requestPermission(locationRequest());
      expect(decision.result).assertEqual('ALLOW');
      expect(decision.reasonCode === null).assertTrue();
      expect(decision.message).assertEqual('允许访问');
      expect(decision.sessionId !== undefined).assertTrue();
      const views: SessionView[] = await fx.module.sessionManager.list();
      expect(views.length).assertEqual(1);
      expect(views[0].state).assertEqual(SessionState.ACTIVE);
      expect(views[0].policyId).assertEqual(SDK_POLICY_ID);
      expect(views[0].appId).assertEqual(SDK_APP_ID);
      expect(views[0].permission).assertEqual(SDK_LOCATION);
      expect(views[0].createdAt).assertEqual(SDK_START);
      expect(views[0].expireAt).assertEqual(SDK_START + SDK_TTL_MS);
      expect(decision.sessionId).assertEqual(views[0].sessionId);
      expect(fx.engine.callCount()).assertEqual(1);
      expect(fx.nativeChecker.checkCount()).assertEqual(1);
      expect(fx.nativeChecker.lastCheckedPermission()).assertEqual(SDK_LOCATION);
      const assembled = fx.engine.lastRequest();
      expect(assembled !== null).assertTrue();
      if (assembled !== null) {
        expect(assembled.appId).assertEqual(SDK_APP_ID);
        expect(assembled.permission).assertEqual(SDK_LOCATION);
        expect(assembled.purpose).assertEqual('展示校园导览');
        expect(assembled.now).assertEqual(SDK_START);
        expect(assembled.sessionId === undefined).assertTrue();
        expect(assembled.snapshot.sessionId).assertEqual(pendingContextKey(SDK_APP_ID, SDK_LOCATION));
        expect(assembled.snapshot.riskScore).assertEqual(0);
        expect(JSON.stringify(assembled.snapshot).indexOf('31.937')).assertEqual(-1);
      }
      expect(fx.audit.count()).assertEqual(1);
      const entry = fx.audit.all()[0];
      expect(entry.decision).assertEqual('ALLOW');
      expect(entry.reasonCode === null).assertTrue();
      expect(entry.sessionId).assertEqual(decision.sessionId);
      expect(entry.permission).assertEqual(SDK_LOCATION);
      expect(entry.triggerType).assertEqual(TriggerType.APP_CALL);
      const stored = await fx.snapshotRepository.findBySession(pendingContextKey(SDK_APP_ID, SDK_LOCATION));
      expect(stored.length).assertEqual(1);
      // 缓存命中：500ms 内重复请求不再调用引擎、不新增审计
      const repeated = await fx.client.requestPermission(locationRequest());
      expect(repeated.result).assertEqual('ALLOW');
      expect(repeated.sessionId).assertEqual(decision.sessionId);
      expect(fx.engine.callCount()).assertEqual(1);
      expect(fx.audit.count()).assertEqual(1);
      const stillOne: SessionView[] = await fx.module.sessionManager.list();
      expect(stillOne.length).assertEqual(1);
    });

    it('cache_expiry_leads_to_new_engine_decision_on_existing_session', 0, async () => {
      const fx = new ProxyFixture(1000);
      fx.engine.scriptNext(allowDecision());
      const first = await fx.client.requestPermission(locationRequest());
      expect(first.sessionId !== undefined).assertTrue();
      fx.clock.advance(1000);
      fx.engine.scriptNext(allowDecision());
      const second = await fx.client.requestPermission(locationRequest());
      expect(fx.engine.callCount()).assertEqual(2);
      expect(second.result).assertEqual('ALLOW');
      expect(second.sessionId).assertEqual(first.sessionId);
      const assembled = fx.engine.lastRequest();
      expect(assembled !== null).assertTrue();
      if (assembled !== null) {
        expect(assembled.sessionId).assertEqual(first.sessionId);
        expect(assembled.sessionAgeMs).assertEqual(1000);
        expect(assembled.snapshot.sessionId).assertEqual(first.sessionId);
      }
      const views: SessionView[] = await fx.module.sessionManager.list();
      expect(views.length).assertEqual(1);
      expect(views[0].state).assertEqual(SessionState.ACTIVE);
      // 续约受会话最大存活时长约束：expireAt = min(now + ttl, createdAt + sessionMaxLifetimeMs)
      expect(views[0].expireAt).assertEqual(SDK_START + SDK_TTL_MS);
      expect(fx.audit.count()).assertEqual(2);
    });

    it('native_denied_short_circuits_without_session_snapshot_or_engine', 0, async () => {
      const fx = new ProxyFixture();
      fx.nativeChecker.setGranted(false);
      const decision = await fx.client.requestPermission(locationRequest());
      expect(decision.result).assertEqual('DENY');
      expect(decision.reasonCode).assertEqual(ReasonCode.NATIVE_DENIED);
      expect(decision.sessionId === undefined).assertTrue();
      expect(fx.engine.callCount()).assertEqual(0);
      expect(fx.nativeChecker.checkCount()).assertEqual(1);
      const views: SessionView[] = await fx.module.sessionManager.list();
      expect(views.length).assertEqual(0);
      expect(fx.sessionRepository.count()).assertEqual(0);
      expect(fx.snapshotRepository.count()).assertEqual(0);
      expect(fx.audit.count()).assertEqual(1);
      const entry = fx.audit.all()[0];
      expect(entry.sessionId === null).assertTrue();
      expect(entry.permission).assertEqual(SDK_LOCATION);
      expect(entry.decision).assertEqual('DENY');
      expect(entry.reasonCode).assertEqual(ReasonCode.NATIVE_DENIED);
      expect(entry.triggerType).assertEqual(TriggerType.APP_CALL);
      expect(entry.createdAt).assertEqual(SDK_START);
    });

    it('native_denial_overrides_cached_allow_and_clears_cache', 0, async () => {
      const fx = new ProxyFixture(60000);
      fx.engine.scriptNext(allowDecision());
      const first = await fx.client.requestPermission(locationRequest());
      expect(first.result).assertEqual('ALLOW');
      fx.nativeChecker.setGranted(false);
      const denied = await fx.client.requestPermission(locationRequest());
      expect(denied.result).assertEqual('DENY');
      expect(denied.reasonCode).assertEqual(ReasonCode.NATIVE_DENIED);
      fx.nativeChecker.setGranted(true);
      fx.engine.scriptNext(allowDecision());
      const again = await fx.client.requestPermission(locationRequest());
      expect(again.result).assertEqual('ALLOW');
      expect(fx.engine.callCount()).assertEqual(2);
      expect(again.sessionId).assertEqual(first.sessionId);
    });

    it('degrade_marks_session_degraded_and_returns_coarse_precision', 0, async () => {
      const fx = new ProxyFixture();
      fx.engine.scriptNext(degradeDecision());
      const decision = await fx.client.requestPermission(locationRequest());
      expect(decision.result).assertEqual('DEGRADE');
      expect(decision.reasonCode).assertEqual(ReasonCode.DEGRADE_APPLIED);
      expect(decision.effectivePrecision).assertEqual('coarse');
      expect(decision.message).assertEqual('已降级为粗略定位');
      expect(decision.sessionId !== undefined).assertTrue();
      const views: SessionView[] = await fx.module.sessionManager.list();
      expect(views.length).assertEqual(1);
      expect(views[0].state).assertEqual(SessionState.DEGRADED);
      expect(decision.sessionId).assertEqual(views[0].sessionId);
      expect(fx.audit.count()).assertEqual(2);
      expect(fx.audit.all()[0].decision).assertEqual('ALLOW');
      expect(fx.audit.all()[1].decision).assertEqual('DEGRADE');
      expect(fx.audit.all()[1].reasonCode).assertEqual(ReasonCode.DEGRADE_APPLIED);
      expect(fx.audit.all()[1].sessionId).assertEqual(decision.sessionId);
    });

    it('engine_deny_with_context_lost_revokes_existing_session', 0, async () => {
      const fx = new ProxyFixture(1000);
      fx.engine.scriptNext(allowDecision());
      const first = await fx.client.requestPermission(locationRequest());
      expect(first.sessionId !== undefined).assertTrue();
      if (first.sessionId === undefined) {
        return;
      }
      fx.clock.advance(1000);
      fx.engine.scriptNext(denyDecision(ReasonCode.CONTEXT_LOST, '授权已失效：离开允许范围'));
      const second = await fx.client.requestPermission(locationRequest());
      expect(second.result).assertEqual('DENY');
      expect(second.reasonCode).assertEqual(ReasonCode.CONTEXT_LOST);
      const view = await fx.module.sessionManager.get(first.sessionId);
      expect(view !== null).assertTrue();
      if (view !== null) {
        expect(view.state).assertEqual(SessionState.REVOKED);
        expect(view.revokeReason).assertEqual(ReasonCode.CONTEXT_LOST);
      }
      expect(fx.audit.count()).assertEqual(2);
      const last = fx.audit.last();
      expect(last !== null).assertTrue();
      if (last !== null) {
        expect(last.decision).assertEqual('DENY');
        expect(last.reasonCode).assertEqual(ReasonCode.CONTEXT_LOST);
        expect(last.sessionId).assertEqual(first.sessionId);
        expect(last.triggerType).assertEqual(TriggerType.APP_CALL);
      }
    });

    it('engine_deny_without_session_records_audit_and_returns_policy_denied', 0, async () => {
      const fx = new ProxyFixture();
      fx.engine.scriptNext(denyDecision(ReasonCode.POLICY_DENIED, '当前条件不满足策略要求'));
      const decision = await fx.client.requestPermission(locationRequest());
      expect(decision.result).assertEqual('DENY');
      expect(decision.reasonCode).assertEqual(ReasonCode.POLICY_DENIED);
      expect(decision.message).assertEqual('当前条件不满足策略要求');
      expect(decision.sessionId === undefined).assertTrue();
      const views: SessionView[] = await fx.module.sessionManager.list();
      expect(views.length).assertEqual(0);
      expect(fx.audit.count()).assertEqual(1);
      const entry = fx.audit.all()[0];
      expect(entry.sessionId === null).assertTrue();
      expect(entry.decision).assertEqual('DENY');
      expect(entry.reasonCode).assertEqual(ReasonCode.POLICY_DENIED);
      expect(entry.triggerType).assertEqual(TriggerType.APP_CALL);
    });

    it('session_suspended_event_invalidates_decision_cache', 0, async () => {
      const fx = new ProxyFixture(3600000);
      fx.engine.scriptNext(allowDecision());
      const first = await fx.client.requestPermission(locationRequest());
      expect(first.sessionId !== undefined).assertTrue();
      if (first.sessionId === undefined) {
        return;
      }
      const cached = await fx.client.requestPermission(locationRequest());
      expect(cached.result).assertEqual('ALLOW');
      expect(fx.engine.callCount()).assertEqual(1);
      await fx.module.publish(sdkEvent(EventType.APP_BACKGROUND, SDK_APP_ID, fx.clock.now()));
      fx.clock.advance(30000);
      await fx.module.publish(sdkEvent(EventType.TIMEOUT, SDK_APP_ID, fx.clock.now()));
      const suspended = await fx.module.sessionManager.get(first.sessionId);
      expect(suspended !== null).assertTrue();
      if (suspended !== null) {
        expect(suspended.state).assertEqual(SessionState.SUSPENDED);
      }
      fx.engine.scriptNext(allowDecision());
      const second = await fx.client.requestPermission(locationRequest());
      expect(fx.engine.callCount()).assertEqual(2);
      expect(second.result).assertEqual('ALLOW');
      expect(second.sessionId).assertEqual(first.sessionId);
      const resumed = await fx.module.sessionManager.get(first.sessionId);
      expect(resumed !== null).assertTrue();
      if (resumed !== null) {
        expect(resumed.state).assertEqual(SessionState.ACTIVE);
        expect(resumed.expireAt).assertEqual(SDK_START + SDK_TTL_MS);
      }
    });

    it('execute_runs_action_on_allow_and_throws_proxy_error_on_deny', 0, async () => {
      const fx = new ProxyFixture(1000);
      fx.engine.scriptNext(allowDecision());
      let runs = 0;
      const value = await fx.client.execute(SDK_LOCATION, async (): Promise<string> => {
        runs += 1;
        return 'located';
      });
      expect(value).assertEqual('located');
      expect(runs).assertEqual(1);
      const assembled = fx.engine.lastRequest();
      expect(assembled !== null).assertTrue();
      if (assembled !== null) {
        expect(assembled.purpose.length > 0).assertTrue();
        expect(assembled.permission).assertEqual(SDK_LOCATION);
      }
      fx.clock.advance(1000);
      fx.engine.scriptNext(denyDecision(ReasonCode.POLICY_DENIED, '当前条件不满足策略要求'));
      let deniedRuns = 0;
      let caught: ProxyError | null = null;
      try {
        await fx.client.execute(SDK_LOCATION, async (): Promise<string> => {
          deniedRuns += 1;
          return 'must-not-run';
        });
      } catch (e) {
        if (e instanceof ProxyError) {
          caught = e;
        }
      }
      expect(deniedRuns).assertEqual(0);
      expect(caught !== null).assertTrue();
      if (caught !== null) {
        expect(caught.reasonCode).assertEqual(ReasonCode.POLICY_DENIED);
        expect(caught.message).assertEqual('当前条件不满足策略要求');
      }
    });

    it('get_session_returns_view_and_throws_when_missing', 0, async () => {
      const fx = new ProxyFixture();
      fx.engine.scriptNext(allowDecision());
      const decision = await fx.client.requestPermission(locationRequest());
      expect(decision.sessionId !== undefined).assertTrue();
      if (decision.sessionId !== undefined) {
        const view = await fx.client.getSession(decision.sessionId);
        expect(view.sessionId).assertEqual(decision.sessionId);
        expect(view.state).assertEqual(SessionState.ACTIVE);
        expect(view.permission).assertEqual(SDK_LOCATION);
      }
      let missing: ProxyError | null = null;
      try {
        await fx.client.getSession('sq_missing');
      } catch (e) {
        if (e instanceof ProxyError) {
          missing = e;
        }
      }
      expect(missing !== null).assertTrue();
      if (missing !== null) {
        expect(missing.reasonCode).assertEqual(ReasonCode.SESSION_EXPIRED);
      }
    });

    it('malformed_request_is_rejected_before_native_check_or_engine', 0, async () => {
      const fx = new ProxyFixture();
      let caughtPermission: ProxyError | null = null;
      const noPermission: PermissionRequest = { permission: '', purpose: '展示校园导览' };
      try {
        await fx.client.requestPermission(noPermission);
      } catch (e) {
        if (e instanceof ProxyError) {
          caughtPermission = e;
        }
      }
      expect(caughtPermission !== null).assertTrue();
      if (caughtPermission !== null) {
        expect(caughtPermission.reasonCode).assertEqual(ReasonCode.POLICY_DENIED);
      }
      let caughtPurpose: ProxyError | null = null;
      const noPurpose: PermissionRequest = { permission: SDK_LOCATION, purpose: '' };
      try {
        await fx.client.requestPermission(noPurpose);
      } catch (e) {
        if (e instanceof ProxyError) {
          caughtPurpose = e;
        }
      }
      expect(caughtPurpose !== null).assertTrue();
      if (caughtPurpose !== null) {
        expect(caughtPurpose.reasonCode).assertEqual(ReasonCode.POLICY_DENIED);
      }
      expect(fx.nativeChecker.checkCount()).assertEqual(0);
      expect(fx.engine.callCount()).assertEqual(0);
      expect(fx.audit.count()).assertEqual(0);
    });
  });
}
