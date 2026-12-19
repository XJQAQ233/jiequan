import { describe, it, expect } from '@ohos/hypium';
import { AlertNotice, AlertSeverity, ReasonCode } from '../../../../main/ets/api/CommonTypes';
import { ContextSnapshot } from '../../../../main/ets/api/ContextTypes';
import { Decision, DecisionRequest } from '../../../../main/ets/api/SdkTypes';
import { allowDecision, degradeDecision, denyDecision, FakeDecisionEngine } from './FakeDecisionEngine';
import { FakeAlertService } from './FakeAlertService';
import { FakeNativePermissionChecker } from './FakeNativePermissionChecker';

function decisionRequest(now: number): DecisionRequest {
  const snapshot: ContextSnapshot = {
    snapshotId: 'sq_fx#1',
    sessionId: 'sq_fx',
    riskScore: 10,
    rawHash: 'raw_hash_fx',
    createdAt: now
  };
  const request: DecisionRequest = {
    appId: 'com.nuaa.jiequan.demo',
    permission: 'ohos.permission.LOCATION',
    purpose: '展示校园导览',
    snapshot: snapshot,
    now: now
  };
  return request;
}

export default function fakeServicesTest() {
  describe('FakeServicesTest', () => {
    it('fake_decision_engine_returns_scripted_decisions_and_records_requests', 0, async () => {
      const engine = new FakeDecisionEngine();
      const allow: Decision = allowDecision();
      const degrade: Decision = degradeDecision();
      const deny: Decision = denyDecision(ReasonCode.POLICY_DENIED);
      engine.scriptNext(allow);
      engine.scriptNext(degrade);
      engine.scriptNext(deny);

      const first = await engine.decide(decisionRequest(1000));
      expect(first.result).assertEqual('ALLOW');
      expect(first.reasonCode === null).assertTrue();

      const second = await engine.decide(decisionRequest(2000));
      expect(second.result).assertEqual('DEGRADE');
      expect(second.reasonCode).assertEqual(ReasonCode.DEGRADE_APPLIED);
      expect(second.effectivePrecision).assertEqual('coarse');

      const third = await engine.decide(decisionRequest(3000));
      expect(third.result).assertEqual('DENY');
      expect(third.reasonCode).assertEqual(ReasonCode.POLICY_DENIED);

      expect(engine.callCount()).assertEqual(3);
      const last = engine.lastRequest();
      expect(last !== null).assertTrue();
      if (last !== null) {
        expect(last.now).assertEqual(3000);
        expect(last.permission).assertEqual('ohos.permission.LOCATION');
      }

      let exhausted = false;
      try {
        await engine.decide(decisionRequest(4000));
      } catch (e) {
        exhausted = true;
      }
      expect(exhausted).assertTrue();
      expect(engine.callCount()).assertEqual(4);
    });

    it('fake_alert_service_records_and_clones_notices', 0, async () => {
      const alerts = new FakeAlertService();
      expect(alerts.count()).assertEqual(0);
      expect(alerts.last() === null).assertTrue();

      const notice: AlertNotice = {
        source: 'policy_service',
        code: 'SIGNATURE_INVALID',
        severity: AlertSeverity.HIGH,
        message: '策略完整性校验失败',
        policyId: 'pl_campus_1',
        createdAt: 1700000000000
      };
      await alerts.raise(notice);
      expect(alerts.count()).assertEqual(1);

      const saved = alerts.last();
      expect(saved !== null).assertTrue();
      if (saved !== null) {
        expect(saved.source).assertEqual('policy_service');
        expect(saved.code).assertEqual('SIGNATURE_INVALID');
        expect(saved.severity).assertEqual(AlertSeverity.HIGH);
        expect(saved.message).assertEqual('策略完整性校验失败');
        expect(saved.policyId).assertEqual('pl_campus_1');
        expect(saved.sessionId === undefined).assertTrue();
        expect(saved.createdAt).assertEqual(1700000000000);
      }

      const all = alerts.all();
      all[0].message = '被外部修改';
      const again = alerts.last();
      expect(again !== null).assertTrue();
      if (again !== null) {
        expect(again.message).assertEqual('策略完整性校验失败');
      }
    });

    it('fake_native_permission_checker_tracks_state_and_calls', 0, async () => {
      const checker = new FakeNativePermissionChecker();
      expect(await checker.isGranted('ohos.permission.LOCATION')).assertTrue();
      expect(checker.checkCount()).assertEqual(1);
      expect(checker.lastCheckedPermission()).assertEqual('ohos.permission.LOCATION');

      checker.setGranted(false);
      expect(await checker.isGranted('ohos.permission.APPROXIMATELY_LOCATION')).assertFalse();
      expect(checker.checkCount()).assertEqual(2);
      expect(checker.lastCheckedPermission()).assertEqual('ohos.permission.APPROXIMATELY_LOCATION');
    });
  });
}
