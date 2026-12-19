import { describe, it, expect } from '@ohos/hypium';
import { ReasonCode, TriggerType } from '../../../../main/ets/api/CommonTypes';
import { SessionChangedEvent } from '../../../../main/ets/api/EventTypes';
import { SessionState, SessionView } from '../../../../main/ets/api/SessionTypes';
import { DemoCoreContainer } from '../../../../main/ets/demo/DemoCoreContainer';
import {
  DEMO_APP_ID,
  DEMO_FENCE_CAMPUS,
  DEMO_PERMISSION_LOCATION,
  DEMO_POLICY_ID,
  DEMO_START_TIME
} from '../../../../main/ets/demo/DemoScenarioData';
import { FakeAuditService } from '../fixtures/FakeAuditService';

async function currentOf(container: DemoCoreContainer, sessionId: string): Promise<SessionView> {
  const view = await container.module.sessionManager.get(sessionId);
  if (view === null) {
    throw new Error('session missing: ' + sessionId);
  }
  return view;
}

export default function demoCoreContainerTest() {
  describe('DemoCoreContainerTest', () => {
    it('fixed_demo_context_produces_snapshot_without_raw_coordinates', 0, async () => {
      const c = new DemoCoreContainer();
      const session = await c.startSession();
      expect(session.state).assertEqual(SessionState.ACTIVE);
      expect(session.appId).assertEqual(DEMO_APP_ID);
      expect(session.permission).assertEqual(DEMO_PERMISSION_LOCATION);
      expect(session.policyId).assertEqual(DEMO_POLICY_ID);
      expect(session.createdAt).assertEqual(DEMO_START_TIME);
      expect(session.ttlLeftMs).assertEqual(3600000);
      const snapshot = await c.captureSnapshot(session.sessionId);
      expect(snapshot.snapshotId).assertEqual(session.sessionId + '#1');
      expect(snapshot.foreground).assertTrue();
      expect(snapshot.network).assertEqual('wifi');
      expect(snapshot.geofenceId).assertEqual(DEMO_FENCE_CAMPUS);
      expect(snapshot.screenLocked).assertFalse();
      expect(snapshot.biometricAgeSec).assertEqual(60);
      expect(snapshot.now).assertEqual(DEMO_START_TIME);
      expect(snapshot.riskScore).assertEqual(0);
      expect(snapshot.locationDigest !== undefined).assertTrue();
      const text = JSON.stringify(snapshot);
      expect(text.indexOf('31.937')).assertEqual(-1);
      expect(text.indexOf('118.793')).assertEqual(-1);
      const repeated = await c.captureSnapshot(session.sessionId);
      expect(repeated.snapshotId).assertEqual(snapshot.snapshotId);
      const stored = await c.module.snapshotRepository.findBySession(session.sessionId);
      expect(stored.length).assertEqual(1);
      expect(stored[0].snapshotId).assertEqual(snapshot.snapshotId);
      expect(stored[0].foreground).assertTrue();
      expect(c.auditEntries().length).assertEqual(1);
      expect(c.auditEntries()[0].decision).assertEqual('ALLOW');
      expect(c.auditEntries()[0].triggerType).assertEqual(TriggerType.APP_CALL);
    });

    it('background_grace_then_timeout_suspends_and_foreground_resumes', 0, async () => {
      const c = new DemoCoreContainer();
      const changes: SessionChangedEvent[] = [];
      c.subscribeSessionChanged((change: SessionChangedEvent): void => {
        changes.push(change);
      });
      const session = await c.startSession();
      await c.enterBackground();
      await c.fastForwardTo(29999);
      const still = await currentOf(c, session.sessionId);
      expect(still.state).assertEqual(SessionState.ACTIVE);
      expect(changes.length).assertEqual(0);
      await c.fastForwardTo(30000);
      const suspended = await currentOf(c, session.sessionId);
      expect(suspended.state).assertEqual(SessionState.SUSPENDED);
      expect(changes.length).assertEqual(1);
      expect(changes[0].state).assertEqual(SessionState.SUSPENDED);
      await c.enterForeground();
      const active = await currentOf(c, session.sessionId);
      expect(active.state).assertEqual(SessionState.ACTIVE);
      expect(active.expireAt).assertEqual(DEMO_START_TIME + 3600000);
      expect(changes.length).assertEqual(2);
      expect(changes[1].state).assertEqual(SessionState.ACTIVE);
    });

    it('geofence_exit_hysteresis_revokes_with_context_lost', 0, async () => {
      const c = new DemoCoreContainer();
      const changes: SessionChangedEvent[] = [];
      c.subscribeSessionChanged((change: SessionChangedEvent): void => {
        changes.push(change);
      });
      const session = await c.startSession();
      await c.leaveGeofence();
      await c.fastForwardTo(59999);
      const before = await currentOf(c, session.sessionId);
      expect(before.state).assertEqual(SessionState.ACTIVE);
      await c.fastForwardTo(60000);
      const after = await currentOf(c, session.sessionId);
      expect(after.state).assertEqual(SessionState.REVOKED);
      expect(after.revokeReason).assertEqual(ReasonCode.CONTEXT_LOST);
      expect(changes.length).assertEqual(1);
      expect(changes[0].state).assertEqual(SessionState.REVOKED);
      expect(changes[0].reason).assertEqual(ReasonCode.CONTEXT_LOST);
      const snapshot = await c.captureSnapshot(session.sessionId);
      expect(snapshot.snapshotId).assertEqual(session.sessionId + '#2');
      expect(snapshot.geofenceId === undefined).assertTrue();
      expect(snapshot.riskScore).assertEqual(0);
      expect(snapshot.createdAt).assertEqual(DEMO_START_TIME + 60000);
      await c.reenterGeofence();
      const still = await currentOf(c, session.sessionId);
      expect(still.state).assertEqual(SessionState.REVOKED);
      c.clock.advance(500);
      const restored = await c.captureSnapshot(session.sessionId);
      expect(restored.snapshotId).assertEqual(session.sessionId + '#3');
      expect(restored.geofenceId).assertEqual(DEMO_FENCE_CAMPUS);
    });

    it('fast_forward_to_30min_degrades_and_60min_revokes_session_expired', 0, async () => {
      const c = new DemoCoreContainer();
      const session = await c.startSession();
      await c.fastForwardTo(1800000);
      const degraded = await currentOf(c, session.sessionId);
      expect(degraded.state).assertEqual(SessionState.DEGRADED);
      await c.fastForwardTo(3600000);
      const revoked = await currentOf(c, session.sessionId);
      expect(revoked.state).assertEqual(SessionState.REVOKED);
      expect(revoked.revokeReason).assertEqual(ReasonCode.SESSION_EXPIRED);
      expect(c.auditEntries().length).assertEqual(3);
      expect(c.auditEntries()[1].decision).assertEqual('DEGRADE');
      expect(c.auditEntries()[2].decision).assertEqual('DENY');
      expect(c.auditEntries()[2].reasonCode).assertEqual(ReasonCode.SESSION_EXPIRED);
    });

    it('injected_audit_service_receives_transition_audits', 0, async () => {
      const audit = new FakeAuditService();
      const c = new DemoCoreContainer({ audit: audit });
      const session = await c.startSession();
      await c.enterBackground();
      await c.fastForwardTo(30000);
      expect(audit.count()).assertEqual(2);
      const entries = audit.all();
      expect(entries[0].decision).assertEqual('ALLOW');
      expect(entries[1].decision).assertEqual('DENY');
      expect(entries[1].triggerType).assertEqual(TriggerType.CONTEXT_EVENT);
      expect(entries[1].sessionId).assertEqual(session.sessionId);
      expect(c.auditEntries().length).assertEqual(0);
    });
  });
}
