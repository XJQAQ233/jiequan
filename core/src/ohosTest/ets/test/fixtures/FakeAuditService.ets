import { AuditEntry, IAuditService } from '../../../../main/ets/api/CommonTypes';

function cloneEntry(entry: AuditEntry): AuditEntry {
  const copy: AuditEntry = {
    sessionId: entry.sessionId,
    permission: entry.permission,
    decision: entry.decision,
    triggerType: entry.triggerType,
    reasonCode: entry.reasonCode,
    snapshotDigest: entry.snapshotDigest,
    callEntry: entry.callEntry,
    createdAt: entry.createdAt
  };
  return copy;
}

// 记录型审计替身：只记录追加的审计条目，供断言使用
export class FakeAuditService implements IAuditService {
  private entries: AuditEntry[] = [];

  async append(entry: AuditEntry): Promise<void> {
    this.entries.push(cloneEntry(entry));
  }

  all(): AuditEntry[] {
    return this.entries.map((entry: AuditEntry): AuditEntry => cloneEntry(entry));
  }

  count(): number {
    return this.entries.length;
  }

  last(): AuditEntry | null {
    if (this.entries.length === 0) {
      return null;
    }
    return cloneEntry(this.entries[this.entries.length - 1]);
  }
}
