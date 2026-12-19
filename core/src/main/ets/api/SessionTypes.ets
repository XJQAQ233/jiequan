import { ReasonCode } from './CommonTypes';

export enum SessionState {
  PENDING = 0,
  ACTIVE = 1,
  DEGRADED = 2,
  SUSPENDED = 3,
  REVOKED = 4,
  ARCHIVED = 5
}

// 8 个事件驱动 9 条迁移（REVOKE 从衰减、已暂停两条路径触发）
export enum SessionEvent {
  AUTHORIZE = 'AUTHORIZE',
  DEGRADE = 'DEGRADE',
  RECOVER = 'RECOVER',
  SUSPEND = 'SUSPEND',
  RESUME = 'RESUME',
  REVOKE = 'REVOKE',
  ARCHIVE = 'ARCHIVE',
  CANCEL = 'CANCEL'
}

export interface SessionRecord {
  sessionId: string;
  policyId: string;
  appId: string;
  permission: string;
  state: SessionState;
  createdAt: number;
  expireAt: number;
  revokeReason: ReasonCode | null;
  stateVersion: number;
}

export interface SessionView {
  sessionId: string;
  policyId: string;
  appId: string;
  permission: string;
  state: SessionState;
  createdAt: number;
  expireAt: number;
  revokeReason: ReasonCode | null;
  stateVersion: number;
  ttlLeftMs: number;
}

export interface SessionRepository {
  findById(sessionId: string): Promise<SessionRecord | null>;
  findAll(): Promise<SessionRecord[]>;
  // 乐观并发：库里 state_version 等于 expectedVersion 才写入，否则返回 false
  saveIfVersion(record: SessionRecord, expectedVersion: number): Promise<boolean>;
}
