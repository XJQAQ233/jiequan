import { SessionRecord, SessionRepository } from '../../../../main/ets/api/SessionTypes';

function cloneRecord(record: SessionRecord): SessionRecord {
  const copy: SessionRecord = {
    sessionId: record.sessionId,
    policyId: record.policyId,
    appId: record.appId,
    permission: record.permission,
    state: record.state,
    createdAt: record.createdAt,
    expireAt: record.expireAt,
    revokeReason: record.revokeReason,
    stateVersion: record.stateVersion
  };
  return copy;
}

// 内存会话仓储：读写都做拷贝，避免测试与实现共享可变对象
export class InMemorySessionRepository implements SessionRepository {
  private records: Map<string, SessionRecord> = new Map<string, SessionRecord>();
  private conflictsRemaining: number = 0;
  private alwaysConflictFlag: boolean = false;
  private conflictCount: number = 0;

  async findById(sessionId: string): Promise<SessionRecord | null> {
    const found = this.records.get(sessionId);
    return found === undefined ? null : cloneRecord(found);
  }

  async findAll(): Promise<SessionRecord[]> {
    const result: SessionRecord[] = [];
    this.records.forEach((record: SessionRecord) => {
      result.push(cloneRecord(record));
    });
    return result;
  }

  async saveIfVersion(record: SessionRecord, expectedVersion: number): Promise<boolean> {
    if (this.alwaysConflictFlag || this.conflictsRemaining > 0) {
      if (!this.alwaysConflictFlag) {
        this.conflictsRemaining -= 1;
      }
      this.conflictCount += 1;
      // 模拟另一个写者抢先提交：库中版本前进一步，本次写入被拒绝
      const stored = this.records.get(record.sessionId);
      if (stored !== undefined) {
        stored.stateVersion += 1;
        this.records.set(record.sessionId, stored);
      } else {
        const ghost = cloneRecord(record);
        ghost.stateVersion = 1;
        this.records.set(record.sessionId, ghost);
      }
      return false;
    }
    const stored = this.records.get(record.sessionId);
    if (stored === undefined) {
      if (expectedVersion !== 0) {
        return false;
      }
      this.records.set(record.sessionId, cloneRecord(record));
      return true;
    }
    if (stored.stateVersion !== expectedVersion) {
      return false;
    }
    this.records.set(record.sessionId, cloneRecord(record));
    return true;
  }

  conflictNext(): void {
    this.conflictsRemaining += 1;
  }

  setAlwaysConflict(value: boolean): void {
    this.alwaysConflictFlag = value;
  }

  getConflictCount(): number {
    return this.conflictCount;
  }

  recordCount(): number {
    return this.records.size;
  }
}
