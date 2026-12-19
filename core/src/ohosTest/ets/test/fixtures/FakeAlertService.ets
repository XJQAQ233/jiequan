import { AlertNotice, IAlertService } from '../../../../main/ets/api/CommonTypes';

function cloneNotice(notice: AlertNotice): AlertNotice {
  const copy: AlertNotice = {
    source: notice.source,
    code: notice.code,
    severity: notice.severity,
    message: notice.message,
    sessionId: notice.sessionId,
    policyId: notice.policyId,
    createdAt: notice.createdAt
  };
  return copy;
}

// 记录型告警替身：只记录 raise 的告警，供断言使用
export class FakeAlertService implements IAlertService {
  private notices: AlertNotice[] = [];

  async raise(notice: AlertNotice): Promise<void> {
    this.notices.push(cloneNotice(notice));
  }

  all(): AlertNotice[] {
    return this.notices.map((notice: AlertNotice): AlertNotice => cloneNotice(notice));
  }

  count(): number {
    return this.notices.length;
  }

  last(): AlertNotice | null {
    if (this.notices.length === 0) {
      return null;
    }
    return cloneNotice(this.notices[this.notices.length - 1]);
  }
}
