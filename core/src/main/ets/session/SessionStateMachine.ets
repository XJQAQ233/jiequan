import { SessionEvent, SessionState } from '../api/SessionTypes';

// 6 态 9 迁移：仅此表内的 (state, event) 组合合法
export class SessionStateMachine {
  static targetOf(state: SessionState, event: SessionEvent): SessionState | null {
    switch (state) {
      case SessionState.PENDING:
        if (event === SessionEvent.AUTHORIZE) {
          return SessionState.ACTIVE;
        }
        if (event === SessionEvent.CANCEL) {
          return SessionState.ARCHIVED;
        }
        return null;
      case SessionState.ACTIVE:
        if (event === SessionEvent.DEGRADE) {
          return SessionState.DEGRADED;
        }
        if (event === SessionEvent.SUSPEND) {
          return SessionState.SUSPENDED;
        }
        return null;
      case SessionState.DEGRADED:
        if (event === SessionEvent.RECOVER) {
          return SessionState.ACTIVE;
        }
        if (event === SessionEvent.REVOKE) {
          return SessionState.REVOKED;
        }
        return null;
      case SessionState.SUSPENDED:
        if (event === SessionEvent.RESUME) {
          return SessionState.ACTIVE;
        }
        if (event === SessionEvent.REVOKE) {
          return SessionState.REVOKED;
        }
        return null;
      case SessionState.REVOKED:
        if (event === SessionEvent.ARCHIVE) {
          return SessionState.ARCHIVED;
        }
        return null;
      case SessionState.ARCHIVED:
        return null;
      default:
        return null;
    }
  }

  static isLegal(state: SessionState, event: SessionEvent): boolean {
    return SessionStateMachine.targetOf(state, event) !== null;
  }
}
