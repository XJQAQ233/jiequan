import { IConfigProvider } from '../../../../main/ets/api/CommonTypes';
import { CreateOrRenewRequest, SessionManager } from '../../../../main/ets/session/SessionManager';
import { SessionIdGenerator } from '../../../../main/ets/session/SessionIdGenerator';
import { SessionQueue } from '../../../../main/ets/session/SessionQueue';
import { FakeAuditService } from './FakeAuditService';
import { FakeClock } from './FakeClock';
import { InMemorySessionRepository } from './InMemorySessionRepository';

export const T0 = 1700000000000;
export const MINUTE = 60000;
export const HALF_HOUR = 1800000;
export const HOUR = 3600000;
export const DEMO_APP = 'com.nuaa.jiequan.demo';
export const DEMO_POLICY = 'pl_campus_1';
export const LOCATION = 'ohos.permission.LOCATION';

// 冻结契约的默认配置值
export class TestConfig implements IConfigProvider {
  backgroundGraceMs(): number {
    return 30000;
  }

  pauseLimitMs(): number {
    return 600000;
  }

  pendingAuthTimeoutMs(): number {
    return 300000;
  }

  geofenceExitHysteresisMs(): number {
    return 60000;
  }

  eventDedupWindowMs(): number {
    return 5000;
  }

  snapshotCacheTtlMs(): number {
    return 500;
  }

  cacheCapacity(): number {
    return 500;
  }

  auditRetryQueueCapacity(): number {
    return 500;
  }

  sessionRetentionMs(): number {
    return 90 * 24 * HOUR;
  }

  snapshotRetentionMs(): number {
    return 30 * 24 * HOUR;
  }

  auditRetentionMs(): number {
    return 180 * 24 * HOUR;
  }

  alertRetentionMs(): number {
    return 180 * 24 * HOUR;
  }

  attenuationThresholdMs(): number {
    return 1800000;
  }

  sessionMaxLifetimeMs(): number {
    return HOUR;
  }
}

export class SessionManagerFixture {
  clock: FakeClock;
  repo: InMemorySessionRepository;
  audit: FakeAuditService;
  queue: SessionQueue;
  idGen: SessionIdGenerator;
  manager: SessionManager;

  constructor(start: number) {
    this.clock = new FakeClock(start);
    this.repo = new InMemorySessionRepository();
    this.audit = new FakeAuditService();
    this.queue = new SessionQueue();
    this.idGen = new SessionIdGenerator();
    this.manager = new SessionManager(this.queue, this.repo, this.audit, this.clock, new TestConfig(), this.idGen);
  }
}

export function newFixture(start: number = T0): SessionManagerFixture {
  return new SessionManagerFixture(start);
}

export function request(appId: string, permission: string, ttlMs: number, policyId: string = DEMO_POLICY): CreateOrRenewRequest {
  const req: CreateOrRenewRequest = {
    policyId: policyId,
    appId: appId,
    permission: permission,
    ttlMs: ttlMs
  };
  return req;
}
