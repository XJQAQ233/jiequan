import { relationalStore } from '@kit.ArkData';
import { ReasonCode } from '../api/CommonTypes';
import { SessionRecord, SessionRepository, SessionState } from '../api/SessionTypes';

const SELECT_COLUMNS =
  'session_id, policy_id, app_id, permission, state, created_at, expire_at, revoke_reason, state_version';
const FIND_BY_ID_SQL = 'SELECT ' + SELECT_COLUMNS + ' FROM permission_session WHERE session_id = ?';
const FIND_ALL_SQL = 'SELECT ' + SELECT_COLUMNS + ' FROM permission_session ORDER BY created_at ASC, session_id ASC';
const INSERT_SQL = 'INSERT INTO permission_session(session_id, policy_id, app_id, permission, state, created_at, ' +
  'expire_at, revoke_reason, state_version) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)';
const UPDATE_SQL = 'UPDATE permission_session SET policy_id = ?, app_id = ?, permission = ?, state = ?, ' +
  'created_at = ?, expire_at = ?, revoke_reason = ?, state_version = ? WHERE session_id = ? AND state_version = ?';
const VERSION_SQL = 'SELECT state_version FROM permission_session WHERE session_id = ?';

function toReasonCode(value: string | null): ReasonCode | null {
  if (value === null) {
    return null;
  }
  if (value === 'NATIVE_DENIED') {
    return ReasonCode.NATIVE_DENIED;
  }
  if (value === 'POLICY_DENIED') {
    return ReasonCode.POLICY_DENIED;
  }
  if (value === 'CONTEXT_LOST') {
    return ReasonCode.CONTEXT_LOST;
  }
  if (value === 'DEGRADE_APPLIED') {
    return ReasonCode.DEGRADE_APPLIED;
  }
  if (value === 'SESSION_EXPIRED') {
    return ReasonCode.SESSION_EXPIRED;
  }
  if (value === 'SERVICE_UNAVAILABLE') {
    return ReasonCode.SERVICE_UNAVAILABLE;
  }
  if (value === 'SIGNATURE_INVALID') {
    return ReasonCode.SIGNATURE_INVALID;
  }
  return null;
}

function readRecord(rs: relationalStore.ResultSet): SessionRecord {
  const reasonIndex = rs.getColumnIndex('revoke_reason');
  let reasonText: string | null = null;
  if (!rs.isColumnNull(reasonIndex)) {
    reasonText = rs.getString(reasonIndex);
  }
  const record: SessionRecord = {
    sessionId: rs.getString(rs.getColumnIndex('session_id')),
    policyId: rs.getString(rs.getColumnIndex('policy_id')),
    appId: rs.getString(rs.getColumnIndex('app_id')),
    permission: rs.getString(rs.getColumnIndex('permission')),
    state: rs.getLong(rs.getColumnIndex('state')) as SessionState,
    createdAt: rs.getLong(rs.getColumnIndex('created_at')),
    expireAt: rs.getLong(rs.getColumnIndex('expire_at')),
    revokeReason: toReasonCode(reasonText),
    stateVersion: rs.getLong(rs.getColumnIndex('state_version'))
  };
  return record;
}

// 会话仓储的 SQLite 实现：permission_session 表按整数存取枚举，
// saveIfVersion 在事务内校验 state_version 保证乐观并发
export class SessionRepositoryImpl implements SessionRepository {
  private readonly store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async findById(sessionId: string): Promise<SessionRecord | null> {
    const rs = await this.store.querySql(FIND_BY_ID_SQL, [sessionId]);
    try {
      if (rs.goToFirstRow()) {
        return readRecord(rs);
      }
      return null;
    } finally {
      rs.close();
    }
  }

  async findAll(): Promise<SessionRecord[]> {
    const rs = await this.store.querySql(FIND_ALL_SQL, []);
    const result: SessionRecord[] = [];
    try {
      while (rs.goToNextRow()) {
        result.push(readRecord(rs));
      }
    } finally {
      rs.close();
    }
    return result;
  }

  async saveIfVersion(record: SessionRecord, expectedVersion: number): Promise<boolean> {
    const tx: relationalStore.Transaction = await this.store.createTransaction();
    try {
      let exists = false;
      let currentVersion = -1;
      const rs = await tx.querySql(VERSION_SQL, [record.sessionId]);
      try {
        if (rs.goToFirstRow()) {
          exists = true;
          currentVersion = rs.getLong(rs.getColumnIndex('state_version'));
        }
      } finally {
        rs.close();
      }
      if (exists) {
        if (currentVersion !== expectedVersion) {
          await tx.rollback();
          return false;
        }
        const updateArgs: relationalStore.ValueType[] = [
          record.policyId, record.appId, record.permission, record.state,
          record.createdAt, record.expireAt, record.revokeReason,
          record.stateVersion, record.sessionId, expectedVersion
        ];
        await tx.execute(UPDATE_SQL, updateArgs);
      } else {
        if (expectedVersion !== 0) {
          await tx.rollback();
          return false;
        }
        const insertArgs: relationalStore.ValueType[] = [
          record.sessionId, record.policyId, record.appId, record.permission,
          record.state, record.createdAt, record.expireAt, record.revokeReason,
          record.stateVersion
        ];
        await tx.execute(INSERT_SQL, insertArgs);
      }
      await tx.commit();
      return true;
    } catch (e) {
      await tx.rollback();
      throw new Error('session repository write failed: ' + (e as Error).message);
    }
  }
}
