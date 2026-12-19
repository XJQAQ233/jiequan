import { relationalStore } from '@kit.ArkData';
import { Precision } from '../api/CommonTypes';
import { ContextSnapshot, NetworkType, SnapshotRepository } from '../api/ContextTypes';

const INSERT_SQL = 'INSERT INTO context_snapshot(snapshot_id, session_id, foreground, page, now_ms, ' +
  'geofence_id, precision, network, screen_locked, biometric_age_sec, risk_score, location_digest, ' +
  'raw_hash, created_at) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)';
const FIND_BY_SESSION_SQL = 'SELECT snapshot_id, session_id, foreground, page, now_ms, geofence_id, ' +
  'precision, network, screen_locked, biometric_age_sec, risk_score, location_digest, raw_hash, ' +
  'created_at FROM context_snapshot WHERE session_id = ? ORDER BY created_at ASC, snapshot_id ASC';

function toPrecision(value: string | undefined): Precision | undefined {
  if (value === 'fine') {
    return 'fine';
  }
  if (value === 'coarse') {
    return 'coarse';
  }
  return undefined;
}

function toNetwork(value: string | undefined): NetworkType | undefined {
  if (value === 'wifi') {
    return 'wifi';
  }
  if (value === 'cellular') {
    return 'cellular';
  }
  if (value === 'ethernet') {
    return 'ethernet';
  }
  if (value === 'none') {
    return 'none';
  }
  return undefined;
}

function readStringOrUndefined(rs: relationalStore.ResultSet, column: string): string | undefined {
  const index = rs.getColumnIndex(column);
  if (rs.isColumnNull(index)) {
    return undefined;
  }
  return rs.getString(index);
}

function readIntegerOrUndefined(rs: relationalStore.ResultSet, column: string): number | undefined {
  const index = rs.getColumnIndex(column);
  if (rs.isColumnNull(index)) {
    return undefined;
  }
  return rs.getLong(index);
}

function readBooleanOrUndefined(rs: relationalStore.ResultSet, column: string): boolean | undefined {
  const value = readIntegerOrUndefined(rs, column);
  if (value === undefined) {
    return undefined;
  }
  return value !== 0;
}

function readSnapshot(rs: relationalStore.ResultSet): ContextSnapshot {
  const snapshot: ContextSnapshot = {
    snapshotId: rs.getString(rs.getColumnIndex('snapshot_id')),
    sessionId: rs.getString(rs.getColumnIndex('session_id')),
    foreground: readBooleanOrUndefined(rs, 'foreground'),
    page: readStringOrUndefined(rs, 'page'),
    now: readIntegerOrUndefined(rs, 'now_ms'),
    geofenceId: readStringOrUndefined(rs, 'geofence_id'),
    precision: toPrecision(readStringOrUndefined(rs, 'precision')),
    network: toNetwork(readStringOrUndefined(rs, 'network')),
    screenLocked: readBooleanOrUndefined(rs, 'screen_locked'),
    biometricAgeSec: readIntegerOrUndefined(rs, 'biometric_age_sec'),
    riskScore: rs.getDouble(rs.getColumnIndex('risk_score')),
    locationDigest: readStringOrUndefined(rs, 'location_digest'),
    rawHash: rs.getString(rs.getColumnIndex('raw_hash')),
    createdAt: rs.getLong(rs.getColumnIndex('created_at'))
  };
  return snapshot;
}

function nullableBoolean(value: boolean | undefined): relationalStore.ValueType {
  if (value === undefined) {
    return null;
  }
  return value ? 1 : 0;
}

function nullableString(value: string | undefined): relationalStore.ValueType {
  return value === undefined ? null : value;
}

function nullableNumber(value: number | undefined): relationalStore.ValueType {
  return value === undefined ? null : value;
}

// 快照仓储的 SQLite 实现：只落摘要、哈希与风险分，原始坐标没有对应列
export class SnapshotRepositoryImpl implements SnapshotRepository {
  private readonly store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async save(snapshot: ContextSnapshot): Promise<void> {
    const args: relationalStore.ValueType[] = [
      snapshot.snapshotId,
      snapshot.sessionId,
      nullableBoolean(snapshot.foreground),
      nullableString(snapshot.page),
      nullableNumber(snapshot.now),
      nullableString(snapshot.geofenceId),
      nullableString(snapshot.precision),
      nullableString(snapshot.network),
      nullableBoolean(snapshot.screenLocked),
      nullableNumber(snapshot.biometricAgeSec),
      snapshot.riskScore,
      nullableString(snapshot.locationDigest),
      snapshot.rawHash,
      snapshot.createdAt
    ];
    await this.store.executeSql(INSERT_SQL, args);
  }

  async findBySession(sessionId: string): Promise<ContextSnapshot[]> {
    const rs = await this.store.querySql(FIND_BY_SESSION_SQL, [sessionId]);
    const result: ContextSnapshot[] = [];
    try {
      while (rs.goToNextRow()) {
        result.push(readSnapshot(rs));
      }
    } finally {
      rs.close();
    }
    return result;
  }
}
