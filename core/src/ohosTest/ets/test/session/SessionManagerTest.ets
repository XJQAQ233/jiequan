import { describe, it, expect } from '@ohos/hypium';
import { ReasonCode, TriggerType } from '../../../../main/ets/api/CommonTypes';
import { SessionState, SessionView } from '../../../../main/ets/api/SessionTypes';
import {
  DEMO_APP,
  DEMO_POLICY,
  HALF_HOUR,
  HOUR,
  LOCATION,
  MINUTE,
  newFixture,
  request,
  T0
} from '../fixtures/SessionFixtures';

export default function sessionManagerTest() {
  describe('SessionManagerTest', () => {
    it('create_session_is_active_and_writes_allow_audit', 0, async () => {
      const fx = newFixture();
      const view = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      expect(view.state).assertEqual(SessionState.ACTIVE);
      expect(view.stateVersion).assertEqual(1);
      expect(view.createdAt).assertEqual(T0);
      expect(view.expireAt).assertEqual(T0 + HALF_HOUR);
      expect(view.ttlLeftMs).assertEqual(HALF_HOUR);
      expect(view.policyId).assertEqual(DEMO_POLICY);
      expect(view.revokeReason).assertNull();
      expect(view.sessionId.startsWith('sq_')).assertTrue();
      expect(fx.audit.count()).assertEqual(1);
      const entry = fx.audit.last();
      expect(entry !== null).assertTrue();
      if (entry !== null) {
        expect(entry.sessionId).assertEqual(view.sessionId);
        expect(entry.permission).assertEqual(LOCATION);
        expect(entry.decision).assertEqual('ALLOW');
        expect(entry.triggerType).assertEqual(TriggerType.APP_CALL);
        expect(entry.createdAt).assertEqual(T0);
      }
      const stored = await fx.repo.findById(view.sessionId);
      expect(stored !== null).assertTrue();
      if (stored !== null) {
        expect(stored.state).assertEqual(SessionState.ACTIVE);
        expect(stored.stateVersion).assertEqual(1);
      }
    });

    it('renew_existing_active_session_extends_expiry_and_version', 0, async () => {
      const fx = newFixture();
      const first = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      fx.clock.advance(10 * MINUTE);
      const second = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      expect(second.sessionId).assertEqual(first.sessionId);
      expect(second.state).assertEqual(SessionState.ACTIVE);
      expect(second.expireAt).assertEqual(T0 + 10 * MINUTE + HALF_HOUR);
      expect(second.ttlLeftMs).assertEqual(HALF_HOUR);
      expect(second.stateVersion).assertEqual(2);
      expect(fx.audit.count()).assertEqual(2);
      expect(fx.repo.recordCount()).assertEqual(1);
    });

    it('renew_is_capped_by_session_max_lifetime', 0, async () => {
      const fx = newFixture();
      const first = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HOUR));
      fx.clock.advance(50 * MINUTE);
      const second = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HOUR));
      expect(second.sessionId).assertEqual(first.sessionId);
      expect(second.expireAt).assertEqual(T0 + HOUR);
      expect(second.stateVersion).assertEqual(1);
      expect(fx.audit.count()).assertEqual(2);
    });

    it('createOrRenew_after_degrade_recovers_to_active_and_extends', 0, async () => {
      const fx = newFixture();
      const first = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      fx.clock.advance(5 * MINUTE);
      const degraded = await fx.manager.markDegraded(first.sessionId);
      expect(degraded !== null).assertTrue();
      if (degraded !== null) {
        expect(degraded.state).assertEqual(SessionState.DEGRADED);
        expect(degraded.stateVersion).assertEqual(2);
      }
      fx.clock.advance(5 * MINUTE);
      const renewed = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      expect(renewed.sessionId).assertEqual(first.sessionId);
      expect(renewed.state).assertEqual(SessionState.ACTIVE);
      expect(renewed.expireAt).assertEqual(T0 + 10 * MINUTE + HALF_HOUR);
      expect(renewed.stateVersion).assertEqual(4);
      expect(fx.audit.count()).assertEqual(3);
      const entries = fx.audit.all();
      expect(entries[0].decision).assertEqual('ALLOW');
      expect(entries[1].decision).assertEqual('DEGRADE');
      expect(entries[1].reasonCode).assertEqual(ReasonCode.DEGRADE_APPLIED);
      expect(entries[1].triggerType).assertEqual(TriggerType.CONTEXT_EVENT);
      expect(entries[2].decision).assertEqual('ALLOW');
    });

    it('markDegraded_on_non_active_returns_null_and_writes_no_audit', 0, async () => {
      const fx = newFixture();
      const view = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      const degraded = await fx.manager.markDegraded(view.sessionId);
      expect(degraded !== null).assertTrue();
      const again = await fx.manager.markDegraded(view.sessionId);
      expect(again).assertNull();
      expect(fx.audit.count()).assertEqual(2);
      const current = await fx.manager.get(view.sessionId);
      expect(current !== null).assertTrue();
      if (current !== null) {
        expect(current.state).assertEqual(SessionState.DEGRADED);
        expect(current.stateVersion).assertEqual(2);
      }
    });

    it('suspend_freezes_ttl_and_resume_continues', 0, async () => {
      const fx = newFixture();
      const created = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      fx.clock.advance(10 * MINUTE);
      const suspended = await fx.manager.suspend(created.sessionId);
      expect(suspended !== null).assertTrue();
      if (suspended !== null) {
        expect(suspended.state).assertEqual(SessionState.SUSPENDED);
        expect(suspended.stateVersion).assertEqual(2);
        expect(suspended.ttlLeftMs).assertEqual(HALF_HOUR - 10 * MINUTE);
      }
      const suspendAudit = fx.audit.last();
      expect(suspendAudit !== null).assertTrue();
      if (suspendAudit !== null) {
        expect(suspendAudit.decision).assertEqual('DENY');
        expect(suspendAudit.triggerType).assertEqual(TriggerType.CONTEXT_EVENT);
      }
      fx.clock.advance(5 * MINUTE);
      const frozen = await fx.manager.get(created.sessionId);
      expect(frozen !== null).assertTrue();
      if (frozen !== null) {
        expect(frozen.state).assertEqual(SessionState.SUSPENDED);
        expect(frozen.ttlLeftMs).assertEqual(HALF_HOUR - 10 * MINUTE);
      }
      const resumed = await fx.manager.resume(created.sessionId);
      expect(resumed !== null).assertTrue();
      if (resumed !== null) {
        expect(resumed.state).assertEqual(SessionState.ACTIVE);
        expect(resumed.stateVersion).assertEqual(3);
        expect(resumed.expireAt).assertEqual(T0 + 15 * MINUTE + (HALF_HOUR - 10 * MINUTE));
        expect(resumed.ttlLeftMs).assertEqual(HALF_HOUR - 10 * MINUTE);
      }
      expect(fx.audit.count()).assertEqual(3);
      const resumeAudit = fx.audit.last();
      if (resumeAudit !== null) {
        expect(resumeAudit.decision).assertEqual('ALLOW');
      }
    });

    it('resume_after_pause_limit_revokes_session', 0, async () => {
      const fx = newFixture();
      const created = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      fx.clock.advance(MINUTE);
      await fx.manager.suspend(created.sessionId);
      fx.clock.advance(10 * MINUTE);
      const resumed = await fx.manager.resume(created.sessionId);
      expect(resumed).assertNull();
      const current = await fx.manager.get(created.sessionId);
      expect(current !== null).assertTrue();
      if (current !== null) {
        expect(current.state).assertEqual(SessionState.REVOKED);
        expect(current.revokeReason).assertEqual(ReasonCode.SESSION_EXPIRED);
        expect(current.ttlLeftMs).assertEqual(0);
        expect(current.stateVersion).assertEqual(3);
      }
      const lastAudit = fx.audit.last();
      expect(lastAudit !== null).assertTrue();
      if (lastAudit !== null) {
        expect(lastAudit.decision).assertEqual('DENY');
        expect(lastAudit.reasonCode).assertEqual(ReasonCode.SESSION_EXPIRED);
      }
    });

    it('revoke_active_session_degrades_then_revokes', 0, async () => {
      const fx = newFixture();
      const created = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      const revoked = await fx.manager.revoke(created.sessionId, ReasonCode.CONTEXT_LOST);
      expect(revoked !== null).assertTrue();
      if (revoked !== null) {
        expect(revoked.state).assertEqual(SessionState.REVOKED);
        expect(revoked.revokeReason).assertEqual(ReasonCode.CONTEXT_LOST);
        expect(revoked.stateVersion).assertEqual(3);
        expect(revoked.ttlLeftMs).assertEqual(0);
      }
      expect(fx.audit.count()).assertEqual(2);
      const last = fx.audit.last();
      expect(last !== null).assertTrue();
      if (last !== null) {
        expect(last.decision).assertEqual('DENY');
        expect(last.reasonCode).assertEqual(ReasonCode.CONTEXT_LOST);
        expect(last.triggerType).assertEqual(TriggerType.SYSTEM);
      }
    });

    it('revoke_degraded_and_suspended_sessions_in_single_step', 0, async () => {
      const fx1 = newFixture();
      const c1 = await fx1.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      await fx1.manager.markDegraded(c1.sessionId);
      const r1 = await fx1.manager.revoke(c1.sessionId, ReasonCode.CONTEXT_LOST);
      expect(r1 !== null).assertTrue();
      if (r1 !== null) {
        expect(r1.state).assertEqual(SessionState.REVOKED);
        expect(r1.stateVersion).assertEqual(3);
      }

      const fx2 = newFixture();
      const c2 = await fx2.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      await fx2.manager.suspend(c2.sessionId);
      const r2 = await fx2.manager.revoke(c2.sessionId, ReasonCode.SESSION_EXPIRED);
      expect(r2 !== null).assertTrue();
      if (r2 !== null) {
        expect(r2.state).assertEqual(SessionState.REVOKED);
        expect(r2.revokeReason).assertEqual(ReasonCode.SESSION_EXPIRED);
        expect(r2.stateVersion).assertEqual(3);
      }
    });

    it('revoke_is_idempotent_without_extra_audit_or_version_bump', 0, async () => {
      const fx = newFixture();
      const created = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      const first = await fx.manager.revoke(created.sessionId, ReasonCode.CONTEXT_LOST);
      const auditAfterFirst = fx.audit.count();
      const second = await fx.manager.revoke(created.sessionId, ReasonCode.SESSION_EXPIRED);
      expect(second !== null).assertTrue();
      if (first !== null && second !== null) {
        expect(second.state).assertEqual(SessionState.REVOKED);
        expect(second.revokeReason).assertEqual(ReasonCode.CONTEXT_LOST);
        expect(second.stateVersion).assertEqual(first.stateVersion);
      }
      expect(fx.audit.count()).assertEqual(auditAfterFirst);
    });

    it('archive_requires_revoked_and_is_idempotent', 0, async () => {
      const fx = newFixture();
      const created = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      const onActive = await fx.manager.archive(created.sessionId);
      expect(onActive).assertNull();
      await fx.manager.revoke(created.sessionId, ReasonCode.CONTEXT_LOST);
      const auditBefore = fx.audit.count();
      const archived = await fx.manager.archive(created.sessionId);
      expect(archived !== null).assertTrue();
      if (archived !== null) {
        expect(archived.state).assertEqual(SessionState.ARCHIVED);
        expect(archived.stateVersion).assertEqual(4);
        expect(archived.ttlLeftMs).assertEqual(0);
        expect(archived.revokeReason).assertEqual(ReasonCode.CONTEXT_LOST);
      }
      const archivedAgain = await fx.manager.archive(created.sessionId);
      expect(archivedAgain !== null).assertTrue();
      if (archivedAgain !== null) {
        expect(archivedAgain.state).assertEqual(SessionState.ARCHIVED);
        expect(archivedAgain.stateVersion).assertEqual(4);
      }
      expect(fx.audit.count()).assertEqual(auditBefore);
      const revokedAfterArchive = await fx.manager.revoke(created.sessionId, ReasonCode.CONTEXT_LOST);
      expect(revokedAfterArchive).assertNull();
      const stored = await fx.repo.findById(created.sessionId);
      expect(stored !== null).assertTrue();
    });

    it('freeze_all_revokes_surviving_sessions_and_skips_terminal_ones', 0, async () => {
      const fx = newFixture();
      const appA = await fx.manager.createOrRenew(request('app.a', LOCATION, HALF_HOUR));
      const appB = await fx.manager.createOrRenew(request('app.b', 'ohos.permission.CAMERA', HALF_HOUR));
      await fx.manager.suspend(appB.sessionId);
      const appC = await fx.manager.createOrRenew(request('app.c', 'ohos.permission.MICROPHONE', HALF_HOUR));
      await fx.manager.revoke(appC.sessionId, ReasonCode.CONTEXT_LOST);
      await fx.manager.archive(appC.sessionId);
      const auditBefore = fx.audit.count();
      const affected = await fx.manager.freezeAll(ReasonCode.CONTEXT_LOST);
      expect(affected.length).assertEqual(2);
      for (const view of affected) {
        expect(view.state).assertEqual(SessionState.REVOKED);
        expect(view.revokeReason).assertEqual(ReasonCode.CONTEXT_LOST);
      }
      expect(fx.audit.count()).assertEqual(auditBefore + 2);
      const entries = fx.audit.all();
      expect(entries[entries.length - 2].triggerType).assertEqual(TriggerType.USER_ACTION);
      expect(entries[entries.length - 1].triggerType).assertEqual(TriggerType.USER_ACTION);
      const viewA = await fx.manager.get(appA.sessionId);
      const viewB = await fx.manager.get(appB.sessionId);
      const viewC = await fx.manager.get(appC.sessionId);
      expect(viewA !== null && viewA.state === SessionState.REVOKED).assertTrue();
      expect(viewB !== null && viewB.state === SessionState.REVOKED).assertTrue();
      expect(viewC !== null && viewC.state === SessionState.ARCHIVED).assertTrue();
    });

    it('expired_active_session_is_lazily_revoked_on_get', 0, async () => {
      const fx = newFixture();
      const created = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      fx.clock.advance(HALF_HOUR);
      const view = await fx.manager.get(created.sessionId);
      expect(view !== null).assertTrue();
      if (view !== null) {
        expect(view.state).assertEqual(SessionState.REVOKED);
        expect(view.revokeReason).assertEqual(ReasonCode.SESSION_EXPIRED);
        expect(view.ttlLeftMs).assertEqual(0);
        expect(view.stateVersion).assertEqual(3);
      }
      expect(fx.audit.count()).assertEqual(2);
      const last = fx.audit.last();
      expect(last !== null).assertTrue();
      if (last !== null) {
        expect(last.decision).assertEqual('DENY');
        expect(last.reasonCode).assertEqual(ReasonCode.SESSION_EXPIRED);
      }
    });

    it('createOrRenew_replaces_expired_session_with_new_one', 0, async () => {
      const fx = newFixture();
      const old = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      fx.clock.advance(HALF_HOUR + MINUTE);
      const fresh = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      expect(fresh.sessionId !== old.sessionId).assertTrue();
      expect(fresh.state).assertEqual(SessionState.ACTIVE);
      expect(fresh.createdAt).assertEqual(T0 + HALF_HOUR + MINUTE);
      expect(fresh.expireAt).assertEqual(T0 + HALF_HOUR + MINUTE + HALF_HOUR);
      expect(fresh.stateVersion).assertEqual(1);
      const oldView = await fx.manager.get(old.sessionId);
      expect(oldView !== null).assertTrue();
      if (oldView !== null) {
        expect(oldView.state).assertEqual(SessionState.REVOKED);
        expect(oldView.revokeReason).assertEqual(ReasonCode.SESSION_EXPIRED);
      }
      expect(fx.audit.count()).assertEqual(3);
    });

    it('createOrRenew_on_suspended_session_resumes_and_renews', 0, async () => {
      const fx = newFixture();
      const created = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      fx.clock.advance(10 * MINUTE);
      await fx.manager.suspend(created.sessionId);
      fx.clock.advance(2 * MINUTE);
      const renewed = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      expect(renewed.sessionId).assertEqual(created.sessionId);
      expect(renewed.state).assertEqual(SessionState.ACTIVE);
      expect(renewed.expireAt).assertEqual(T0 + 12 * MINUTE + HALF_HOUR);
      expect(renewed.stateVersion).assertEqual(4);
      expect(fx.audit.count()).assertEqual(3);
    });

    it('version_conflict_is_requeued_and_retried', 0, async () => {
      const fx = newFixture();
      const created = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      fx.repo.conflictNext();
      const suspended = await fx.manager.suspend(created.sessionId);
      expect(suspended !== null).assertTrue();
      if (suspended !== null) {
        expect(suspended.state).assertEqual(SessionState.SUSPENDED);
        expect(suspended.stateVersion).assertEqual(3);
      }
      expect(fx.repo.getConflictCount()).assertEqual(1);
      expect(fx.audit.count()).assertEqual(2);
    });

    it('persistent_version_conflict_rejects_after_three_attempts', 0, async () => {
      const fx = newFixture();
      const created = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      fx.repo.setAlwaysConflict(true);
      let message = '';
      try {
        await fx.manager.suspend(created.sessionId);
      } catch (e) {
        message = (e as Error).message;
      }
      expect(message).assertEqual('会话版本冲突，重试次数已用尽');
      expect(fx.repo.getConflictCount()).assertEqual(3);
      expect(fx.audit.count()).assertEqual(1);
      const stored = await fx.repo.findById(created.sessionId);
      expect(stored !== null).assertTrue();
      if (stored !== null) {
        expect(stored.state).assertEqual(SessionState.ACTIVE);
      }
    });

    it('concurrent_calls_are_serialized_in_arrival_order', 0, async () => {
      const fx = newFixture();
      const created = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      const p1 = fx.manager.suspend(created.sessionId);
      const p2 = fx.manager.revoke(created.sessionId, ReasonCode.CONTEXT_LOST);
      const results: (SessionView | null)[] = await Promise.all([p1, p2]);
      const suspended = results[0];
      const revoked = results[1];
      expect(suspended !== null).assertTrue();
      expect(revoked !== null).assertTrue();
      if (suspended !== null) {
        expect(suspended.state).assertEqual(SessionState.SUSPENDED);
        expect(suspended.stateVersion).assertEqual(2);
      }
      if (revoked !== null) {
        expect(revoked.state).assertEqual(SessionState.REVOKED);
        expect(revoked.stateVersion).assertEqual(3);
      }
      const entries = fx.audit.all();
      expect(entries[1].decision).assertEqual('DENY');
      expect(entries[1].reasonCode).assertNull();
      expect(entries[2].reasonCode).assertEqual(ReasonCode.CONTEXT_LOST);
    });

    it('get_list_and_queryAffected_behave_as_specified', 0, async () => {
      const fx = newFixture();
      expect(await fx.manager.get('sq_missing')).assertNull();
      const a1 = await fx.manager.createOrRenew(request('app.a', LOCATION, HALF_HOUR));
      fx.clock.advance(1000);
      const a2 = await fx.manager.createOrRenew(request('app.a', 'ohos.permission.CAMERA', HALF_HOUR));
      fx.clock.advance(1000);
      const b1 = await fx.manager.createOrRenew(request('app.b', LOCATION, HALF_HOUR));
      await fx.manager.revoke(b1.sessionId, ReasonCode.CONTEXT_LOST);
      const all = await fx.manager.list();
      expect(all.length).assertEqual(3);
      expect(all[0].sessionId).assertEqual(a1.sessionId);
      expect(all[1].sessionId).assertEqual(a2.sessionId);
      expect(all[2].sessionId).assertEqual(b1.sessionId);
      const affectedA = await fx.manager.queryAffected('app.a');
      expect(affectedA.length).assertEqual(2);
      const affectedALocation = await fx.manager.queryAffected('app.a', LOCATION);
      expect(affectedALocation.length).assertEqual(1);
      expect(affectedALocation[0].sessionId).assertEqual(a1.sessionId);
      const affectedB = await fx.manager.queryAffected('app.b');
      expect(affectedB.length).assertEqual(0);
    });

    it('invalid_transitions_return_null_without_side_effects', 0, async () => {
      const fx = newFixture();
      const created = await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, HALF_HOUR));
      expect(await fx.manager.resume(created.sessionId)).assertNull();
      expect(await fx.manager.archive(created.sessionId)).assertNull();
      expect(await fx.manager.revoke('sq_missing', ReasonCode.CONTEXT_LOST)).assertNull();
      const current = await fx.manager.get(created.sessionId);
      expect(current !== null).assertTrue();
      if (current !== null) {
        expect(current.state).assertEqual(SessionState.ACTIVE);
        expect(current.stateVersion).assertEqual(1);
      }
      expect(fx.audit.count()).assertEqual(1);
    });

    it('createOrRenew_validates_request_fields', 0, async () => {
      const fx = newFixture();
      let message = '';
      try {
        await fx.manager.createOrRenew(request(DEMO_APP, '', HALF_HOUR));
      } catch (e) {
        message = (e as Error).message;
      }
      expect(message).assertEqual('创建会话需要应用标识与权限名');
      message = '';
      try {
        await fx.manager.createOrRenew(request(DEMO_APP, LOCATION, 0));
      } catch (e) {
        message = (e as Error).message;
      }
      expect(message).assertEqual('会话有效期必须大于 0');
      expect(fx.audit.count()).assertEqual(0);
      expect(fx.repo.recordCount()).assertEqual(0);
    });
  });
}
