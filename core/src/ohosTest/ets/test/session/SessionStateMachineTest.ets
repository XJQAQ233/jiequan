import { describe, it, expect } from '@ohos/hypium';
import { ReasonCode } from '../../../../main/ets/api/CommonTypes';
import { SessionEvent, SessionState } from '../../../../main/ets/api/SessionTypes';
import { Session } from '../../../../main/ets/session/Session';
import { SessionIdGenerator } from '../../../../main/ets/session/SessionIdGenerator';

const T0 = 1700000000000;
const HOUR = 3600000;

function newSession(): Session {
  return new Session('sq_1700000000000_a', 'pl_1_1', 'com.nuaa.jiequan.demo', 'ohos.permission.LOCATION',
    T0, T0 + HOUR);
}

function sessionIn(state: SessionState): Session {
  const s = newSession();
  if (state === SessionState.PENDING) {
    return s;
  }
  s.transit(SessionEvent.AUTHORIZE, T0 + 1000);
  if (state === SessionState.ACTIVE) {
    return s;
  }
  if (state === SessionState.DEGRADED) {
    s.transit(SessionEvent.DEGRADE, T0 + 1800000);
    return s;
  }
  if (state === SessionState.SUSPENDED) {
    s.transit(SessionEvent.SUSPEND, T0 + 600000);
    return s;
  }
  if (state === SessionState.REVOKED || state === SessionState.ARCHIVED) {
    s.transit(SessionEvent.DEGRADE, T0 + 1800000);
    s.transit(SessionEvent.REVOKE, T0 + 3600000, ReasonCode.CONTEXT_LOST);
    if (state === SessionState.REVOKED) {
      return s;
    }
    s.transit(SessionEvent.ARCHIVE, T0 + 90000000);
  }
  return s;
}

export default function sessionStateMachineTest() {
  describe('SessionStateMachineTest', () => {
    it('pending_authorize_to_active', 0, () => {
      const s = newSession();
      expect(s.getState()).assertEqual(SessionState.PENDING);
      expect(s.transit(SessionEvent.AUTHORIZE, T0 + 1000)).assertTrue();
      expect(s.getState()).assertEqual(SessionState.ACTIVE);
      expect(s.getStateVersion()).assertEqual(1);
    });

    it('pending_cancel_to_archived', 0, () => {
      const s = sessionIn(SessionState.PENDING);
      expect(s.transit(SessionEvent.CANCEL, T0 + 300000)).assertTrue();
      expect(s.getState()).assertEqual(SessionState.ARCHIVED);
      expect(s.getStateVersion()).assertEqual(1);
      expect(s.isActive()).assertFalse();
    });

    it('active_degrade_to_degraded', 0, () => {
      const s = sessionIn(SessionState.ACTIVE);
      expect(s.transit(SessionEvent.DEGRADE, T0 + 1800000)).assertTrue();
      expect(s.getState()).assertEqual(SessionState.DEGRADED);
      expect(s.getStateVersion()).assertEqual(2);
      expect(s.isActive()).assertTrue();
    });

    it('degraded_recover_to_active', 0, () => {
      const s = sessionIn(SessionState.DEGRADED);
      expect(s.transit(SessionEvent.RECOVER, T0 + 1900000)).assertTrue();
      expect(s.getState()).assertEqual(SessionState.ACTIVE);
      expect(s.getStateVersion()).assertEqual(3);
    });

    it('active_suspend_to_suspended', 0, () => {
      const s = sessionIn(SessionState.ACTIVE);
      expect(s.transit(SessionEvent.SUSPEND, T0 + 600000)).assertTrue();
      expect(s.getState()).assertEqual(SessionState.SUSPENDED);
      expect(s.getStateVersion()).assertEqual(2);
      expect(s.isActive()).assertFalse();
    });

    it('suspended_resume_to_active', 0, () => {
      const s = sessionIn(SessionState.SUSPENDED);
      expect(s.transit(SessionEvent.RESUME, T0 + 1200000)).assertTrue();
      expect(s.getState()).assertEqual(SessionState.ACTIVE);
      expect(s.getStateVersion()).assertEqual(3);
    });

    it('degraded_revoke_to_revoked_with_reason', 0, () => {
      const s = sessionIn(SessionState.DEGRADED);
      expect(s.transit(SessionEvent.REVOKE, T0 + 2000000, ReasonCode.CONTEXT_LOST)).assertTrue();
      expect(s.getState()).assertEqual(SessionState.REVOKED);
      expect(s.getRevokeReason()).assertEqual(ReasonCode.CONTEXT_LOST);
      expect(s.getStateVersion()).assertEqual(3);
      expect(s.isActive()).assertFalse();
    });

    it('suspended_revoke_to_revoked_with_session_expired', 0, () => {
      const s = sessionIn(SessionState.SUSPENDED);
      expect(s.transit(SessionEvent.REVOKE, T0 + 1500000, ReasonCode.SESSION_EXPIRED)).assertTrue();
      expect(s.getState()).assertEqual(SessionState.REVOKED);
      expect(s.getRevokeReason()).assertEqual(ReasonCode.SESSION_EXPIRED);
      expect(s.getStateVersion()).assertEqual(3);
    });

    it('revoked_archive_to_archived', 0, () => {
      const s = sessionIn(SessionState.REVOKED);
      expect(s.transit(SessionEvent.ARCHIVE, T0 + 90000000)).assertTrue();
      expect(s.getState()).assertEqual(SessionState.ARCHIVED);
      expect(s.getStateVersion()).assertEqual(4);
    });

    it('illegal_transitions_rejected_without_state_change', 0, () => {
      const pending = sessionIn(SessionState.PENDING);
      expect(pending.transit(SessionEvent.RESUME, T0 + 1000)).assertFalse();
      expect(pending.transit(SessionEvent.DEGRADE, T0 + 1000)).assertFalse();
      expect(pending.transit(SessionEvent.REVOKE, T0 + 1000)).assertFalse();
      expect(pending.getState()).assertEqual(SessionState.PENDING);
      expect(pending.getStateVersion()).assertEqual(0);

      const active = sessionIn(SessionState.ACTIVE);
      expect(active.transit(SessionEvent.RECOVER, T0 + 2000)).assertFalse();
      expect(active.transit(SessionEvent.REVOKE, T0 + 2000)).assertFalse();
      expect(active.transit(SessionEvent.AUTHORIZE, T0 + 2000)).assertFalse();
      expect(active.transit(SessionEvent.ARCHIVE, T0 + 2000)).assertFalse();
      expect(active.getState()).assertEqual(SessionState.ACTIVE);
      expect(active.getStateVersion()).assertEqual(1);

      const degraded = sessionIn(SessionState.DEGRADED);
      expect(degraded.transit(SessionEvent.SUSPEND, T0 + 2000)).assertFalse();
      expect(degraded.transit(SessionEvent.DEGRADE, T0 + 2000)).assertFalse();
      expect(degraded.transit(SessionEvent.CANCEL, T0 + 2000)).assertFalse();
      expect(degraded.getState()).assertEqual(SessionState.DEGRADED);
      expect(degraded.getStateVersion()).assertEqual(2);

      const suspended = sessionIn(SessionState.SUSPENDED);
      expect(suspended.transit(SessionEvent.DEGRADE, T0 + 2000)).assertFalse();
      expect(suspended.transit(SessionEvent.SUSPEND, T0 + 2000)).assertFalse();
      expect(suspended.transit(SessionEvent.CANCEL, T0 + 2000)).assertFalse();
      expect(suspended.getState()).assertEqual(SessionState.SUSPENDED);
      expect(suspended.getStateVersion()).assertEqual(2);

      const revoked = sessionIn(SessionState.REVOKED);
      expect(revoked.transit(SessionEvent.RESUME, T0 + 2000)).assertFalse();
      expect(revoked.transit(SessionEvent.REVOKE, T0 + 2000)).assertTrue();
      expect(revoked.getState()).assertEqual(SessionState.REVOKED);
      expect(revoked.getStateVersion()).assertEqual(3);

      const archived = sessionIn(SessionState.ARCHIVED);
      expect(archived.transit(SessionEvent.ARCHIVE, T0 + 2000)).assertFalse();
      expect(archived.transit(SessionEvent.REVOKE, T0 + 2000)).assertFalse();
      expect(archived.transit(SessionEvent.AUTHORIZE, T0 + 2000)).assertFalse();
      expect(archived.getState()).assertEqual(SessionState.ARCHIVED);
      expect(archived.getStateVersion()).assertEqual(4);
    });

    it('revoke_on_revoked_is_idempotent', 0, () => {
      const s = sessionIn(SessionState.REVOKED);
      const versionBefore = s.getStateVersion();
      const reasonBefore = s.getRevokeReason();
      expect(s.transit(SessionEvent.REVOKE, T0 + 5000000, ReasonCode.SESSION_EXPIRED)).assertTrue();
      expect(s.getState()).assertEqual(SessionState.REVOKED);
      expect(s.getStateVersion()).assertEqual(versionBefore);
      expect(s.getRevokeReason()).assertEqual(reasonBefore);
    });

    it('authorize_rejected_when_session_expired', 0, () => {
      const s = newSession();
      expect(s.transit(SessionEvent.AUTHORIZE, T0 + HOUR)).assertFalse();
      expect(s.getState()).assertEqual(SessionState.PENDING);
      expect(s.getStateVersion()).assertEqual(0);
    });

    it('ttl_frozen_while_suspended_and_continues_after_resume', 0, () => {
      const s = sessionIn(SessionState.ACTIVE);
      expect(s.ttlLeft(T0 + 600000)).assertEqual(HOUR - 600000);

      s.transit(SessionEvent.SUSPEND, T0 + 600000);
      expect(s.ttlLeft(T0 + 600000)).assertEqual(HOUR - 600000);
      expect(s.ttlLeft(T0 + 1200000)).assertEqual(HOUR - 600000);

      s.transit(SessionEvent.RESUME, T0 + 1500000);
      expect(s.getExpireAt()).assertEqual(T0 + 1500000 + (HOUR - 600000));
      expect(s.ttlLeft(T0 + 1500000)).assertEqual(HOUR - 600000);
      expect(s.ttlLeft(T0 + 1500000 + (HOUR - 600000) - 1)).assertEqual(1);
      expect(s.ttlLeft(T0 + 1500000 + (HOUR - 600000))).assertEqual(0);
    });

    it('ttl_left_is_zero_when_revoked_or_archived', 0, () => {
      expect(sessionIn(SessionState.REVOKED).ttlLeft(T0 + 1000)).assertEqual(0);
      expect(sessionIn(SessionState.ARCHIVED).ttlLeft(T0 + 1000)).assertEqual(0);
      expect(sessionIn(SessionState.REVOKED).ttlLeft(T0)).assertEqual(0);
    });

    it('is_active_only_for_active_and_degraded', 0, () => {
      expect(sessionIn(SessionState.PENDING).isActive()).assertFalse();
      expect(sessionIn(SessionState.ACTIVE).isActive()).assertTrue();
      expect(sessionIn(SessionState.DEGRADED).isActive()).assertTrue();
      expect(sessionIn(SessionState.SUSPENDED).isActive()).assertFalse();
      expect(sessionIn(SessionState.REVOKED).isActive()).assertFalse();
      expect(sessionIn(SessionState.ARCHIVED).isActive()).assertFalse();
    });
  });

  describe('SessionIdGeneratorTest', () => {
    it('generates_unique_ids_with_expected_format', 0, () => {
      const gen = new SessionIdGenerator();
      const seen: Map<string, boolean> = new Map();
      const pattern = /^sq_\d+_[0-9a-z]+$/;
      for (let i = 0; i < 200; i++) {
        const id = gen.nextId(T0);
        expect(pattern.test(id)).assertTrue();
        expect(id.startsWith('sq_' + T0 + '_')).assertTrue();
        expect(seen.has(id)).assertFalse();
        seen.set(id, true);
      }
    });
  });
}
