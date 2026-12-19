import { describe, it, expect } from '@ohos/hypium';
import {
  Decision,
  DecisionRequest,
  DemoScenarioData,
  IDecisionEngine,
  ReasonCode,
  SessionState,
  SessionView
} from '@jiequan/core';
import { NativePermissionChecker } from '@jiequan/sdk';
import { TourContainer, TourOutcome } from '../../../main/ets/assembly/TourContainer';
import { LocationCapabilityAdapter, TourLocation } from '../../../main/ets/service/LocationCapabilityAdapter';

const TOUR_POLICY_ID = 'pl_campus_1';
const TOUR_TTL_MS = 3600000;

class TourFakeNativeChecker implements NativePermissionChecker {
  granted: boolean = true;
  checkCount: number = 0;
  lastPermission: string = '';

  async isGranted(permission: string): Promise<boolean> {
    this.checkCount++;
    this.lastPermission = permission;
    return this.granted;
  }
}

class TourScriptedEngine implements IDecisionEngine {
  private readonly script: Decision[] = [];
  calls: number = 0;

  scriptNext(decision: Decision): void {
    this.script.push(decision);
  }

  async decide(request: DecisionRequest): Promise<Decision> {
    this.calls++;
    const next = this.script.shift();
    if (next === undefined) {
      throw new Error('scripted engine exhausted');
    }
    return next;
  }
}

function tourAllow(): Decision {
  const decision: Decision = {
    result: 'ALLOW',
    reasonCode: null,
    message: '允许访问（校园导览定位）',
    policyId: TOUR_POLICY_ID,
    ttlMs: TOUR_TTL_MS
  };
  return decision;
}

function tourDegrade(): Decision {
  const decision: Decision = {
    result: 'DEGRADE',
    reasonCode: ReasonCode.DEGRADE_APPLIED,
    message: '会话已满 30 分钟，已降级为粗略定位',
    effectivePrecision: 'coarse',
    policyId: TOUR_POLICY_ID,
    ttlMs: TOUR_TTL_MS
  };
  return decision;
}

function tourDeny(reasonCode: ReasonCode, message: string): Decision {
  const decision: Decision = {
    result: 'DENY',
    reasonCode: reasonCode,
    message: message
  };
  return decision;
}

export default function tourFlowTest() {
  describe('TourFlowTest', () => {
    it('allow_outcome_returns_fine_simulated_location_and_active_session', 0, async () => {
      const checker = new TourFakeNativeChecker();
      const engine = new TourScriptedEngine();
      engine.scriptNext(tourAllow());
      const container = new TourContainer({ nativeChecker: checker, engine: engine });
      const outcome: TourOutcome = await container.requestLocation();
      expect(outcome.result).assertEqual('ALLOW');
      expect(outcome.reasonCode).assertEqual(null);
      expect(outcome.sessionId !== undefined).assertTrue();
      expect(outcome.effectivePrecision).assertEqual('fine');
      expect(outcome.location !== null).assertTrue();
      if (outcome.location !== null) {
        expect(outcome.location.latitude).assertEqual(31.937);
        expect(outcome.location.longitude).assertEqual(118.793);
        expect(outcome.location.precision).assertEqual('fine');
        expect(outcome.location.simulated).assertTrue();
      }
      expect(checker.checkCount).assertEqual(1);
      expect(checker.lastPermission).assertEqual('ohos.permission.LOCATION');
      expect(engine.calls).assertEqual(1);
      const sessionId = outcome.sessionId !== undefined ? outcome.sessionId : '';
      const view: SessionView | null = await container.core.module.sessionManager.get(sessionId);
      expect(view !== null).assertTrue();
      if (view !== null) {
        expect(view.state).assertEqual(SessionState.ACTIVE);
        expect(view.policyId).assertEqual(TOUR_POLICY_ID);
        expect(view.permission).assertEqual('ohos.permission.LOCATION');
      }
      const audits = container.core.auditEntries();
      expect(audits.length).assertEqual(1);
      expect(audits[0].decision).assertEqual('ALLOW');
      expect(audits[0].sessionId).assertEqual(sessionId);
    });

    it('degrade_outcome_returns_coarse_location_and_degraded_session', 0, async () => {
      const checker = new TourFakeNativeChecker();
      const engine = new TourScriptedEngine();
      engine.scriptNext(tourDegrade());
      const container = new TourContainer({ nativeChecker: checker, engine: engine });
      const outcome: TourOutcome = await container.requestLocation();
      expect(outcome.result).assertEqual('DEGRADE');
      expect(outcome.reasonCode).assertEqual(ReasonCode.DEGRADE_APPLIED);
      expect(outcome.effectivePrecision).assertEqual('coarse');
      expect(outcome.location !== null).assertTrue();
      if (outcome.location !== null) {
        expect(outcome.location.latitude).assertEqual(31.94);
        expect(outcome.location.longitude).assertEqual(118.79);
        expect(outcome.location.precision).assertEqual('coarse');
        expect(outcome.location.simulated).assertTrue();
      }
      const sessionId = outcome.sessionId !== undefined ? outcome.sessionId : '';
      const view: SessionView | null = await container.core.module.sessionManager.get(sessionId);
      expect(view !== null).assertTrue();
      if (view !== null) {
        expect(view.state).assertEqual(SessionState.DEGRADED);
      }
    });

    it('deny_outcome_returns_no_location', 0, async () => {
      const checker = new TourFakeNativeChecker();
      const engine = new TourScriptedEngine();
      engine.scriptNext(tourDeny(ReasonCode.POLICY_DENIED, '当前条件不满足策略要求'));
      const container = new TourContainer({ nativeChecker: checker, engine: engine });
      const outcome: TourOutcome = await container.requestLocation();
      expect(outcome.result).assertEqual('DENY');
      expect(outcome.reasonCode).assertEqual(ReasonCode.POLICY_DENIED);
      expect(outcome.message).assertEqual('当前条件不满足策略要求');
      expect(outcome.location === null).assertTrue();
      expect(outcome.sessionId === undefined).assertTrue();
      expect(outcome.effectivePrecision === undefined).assertTrue();
      expect(engine.calls).assertEqual(1);
      const audits = container.core.auditEntries();
      expect(audits.length).assertEqual(1);
      expect(audits[0].decision).assertEqual('DENY');
      expect(audits[0].reasonCode).assertEqual(ReasonCode.POLICY_DENIED);
    });

    it('native_denied_skips_engine_and_returns_no_location', 0, async () => {
      const checker = new TourFakeNativeChecker();
      checker.granted = false;
      const engine = new TourScriptedEngine();
      const container = new TourContainer({ nativeChecker: checker, engine: engine });
      const outcome: TourOutcome = await container.requestLocation();
      expect(outcome.result).assertEqual('DENY');
      expect(outcome.reasonCode).assertEqual(ReasonCode.NATIVE_DENIED);
      expect(outcome.location === null).assertTrue();
      expect(outcome.sessionId === undefined).assertTrue();
      expect(checker.checkCount).assertEqual(1);
      expect(engine.calls).assertEqual(0);
      const audits = container.core.auditEntries();
      expect(audits.length).assertEqual(1);
      expect(audits[0].sessionId).assertEqual(null);
      expect(audits[0].decision).assertEqual('DENY');
      expect(audits[0].reasonCode).assertEqual(ReasonCode.NATIVE_DENIED);
      const sessions: SessionView[] = await container.core.module.sessionManager.list();
      expect(sessions.length).assertEqual(0);
    });

    it('default_demo_engine_allows_then_degrades_at_30min_and_denies_after_geofence_exit', 0, async () => {
      const checker = new TourFakeNativeChecker();
      const container = new TourContainer({ nativeChecker: checker });
      const first = await container.requestLocation();
      expect(first.result).assertEqual('ALLOW');
      expect(first.effectivePrecision).assertEqual('fine');
      expect(first.location !== null).assertTrue();
      expect(first.sessionId !== undefined).assertTrue();
      const sessionId = first.sessionId !== undefined ? first.sessionId : '';
      await container.core.fastForwardTo(1800000);
      const second = await container.requestLocation();
      expect(second.result).assertEqual('DEGRADE');
      expect(second.reasonCode).assertEqual(ReasonCode.DEGRADE_APPLIED);
      expect(second.effectivePrecision).assertEqual('coarse');
      expect(second.sessionId).assertEqual(sessionId);
      expect(second.location !== null).assertTrue();
      if (second.location !== null) {
        expect(second.location.latitude).assertEqual(31.94);
        expect(second.location.longitude).assertEqual(118.79);
      }
      await container.core.leaveGeofence();
      await container.core.fastForwardTo(60000);
      const third = await container.requestLocation();
      expect(third.result).assertEqual('DENY');
      expect(third.reasonCode).assertEqual(ReasonCode.CONTEXT_LOST);
      expect(third.location === null).assertTrue();
      const revoked: SessionView | null = await container.core.module.sessionManager.get(sessionId);
      expect(revoked !== null).assertTrue();
      if (revoked !== null) {
        expect(revoked.state).assertEqual(SessionState.REVOKED);
        expect(revoked.revokeReason).assertEqual(ReasonCode.CONTEXT_LOST);
      }
    });

    it('location_adapter_rounds_coordinates_only_for_coarse_precision', 0, async () => {
      const adapter = new LocationCapabilityAdapter(new DemoScenarioData());
      const fine: TourLocation = await adapter.locate('fine');
      expect(fine.latitude).assertEqual(31.937);
      expect(fine.longitude).assertEqual(118.793);
      expect(fine.precision).assertEqual('fine');
      expect(fine.simulated).assertTrue();
      const coarse: TourLocation = await adapter.locate('coarse');
      expect(coarse.latitude).assertEqual(31.94);
      expect(coarse.longitude).assertEqual(118.79);
      expect(coarse.precision).assertEqual('coarse');
      expect(coarse.simulated).assertTrue();
    });
  });
}
