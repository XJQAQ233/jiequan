// 跨部分共享的基础契约（草案：由第二部分起草，待第一部分负责人确认）

export enum ReasonCode {
  NATIVE_DENIED = 'NATIVE_DENIED',
  POLICY_DENIED = 'POLICY_DENIED',
  CONTEXT_LOST = 'CONTEXT_LOST',
  DEGRADE_APPLIED = 'DEGRADE_APPLIED',
  SESSION_EXPIRED = 'SESSION_EXPIRED',
  SERVICE_UNAVAILABLE = 'SERVICE_UNAVAILABLE',
  SIGNATURE_INVALID = 'SIGNATURE_INVALID'
}

export type DecisionResult = 'ALLOW' | 'DEGRADE' | 'DENY';

export type Precision = 'fine' | 'coarse';

export interface IClock {
  now(): number;
}

// 审计触发源，取值与表 3-11 TriggerType 一致
export enum TriggerType {
  APP_CALL = 0,
  CONTEXT_EVENT = 1,
  USER_ACTION = 2,
  SYSTEM = 3
}

// 审计端口契约（草案）：由第三部分 AuditService 实现或适配
export interface AuditEntry {
  sessionId: string | null;
  permission: string;
  decision: DecisionResult;
  triggerType: TriggerType;
  reasonCode?: ReasonCode | null;
  snapshotDigest?: string;
  callEntry?: string;
  createdAt: number;
}

export interface IAuditService {
  append(entry: AuditEntry): Promise<void>;
}

// 告警级别，取值与表 3-11 Severity 一致
export enum AlertSeverity {
  LOW = 0,
  MEDIUM = 1,
  HIGH = 2
}

// 告警通知（草案）：跨部分告警端口契约，待第三部分 AlertService 确认
export interface AlertNotice {
  source: string;
  code: string;
  severity: AlertSeverity;
  message: string;
  sessionId?: string | null;
  policyId?: string | null;
  createdAt: number;
}

export interface IAlertService {
  raise(notice: AlertNotice): Promise<void>;
}

export interface IConfigProvider {
  backgroundGraceMs(): number;
  pauseLimitMs(): number;
  pendingAuthTimeoutMs(): number;
  geofenceExitHysteresisMs(): number;
  eventDedupWindowMs(): number;
  snapshotCacheTtlMs(): number;
  cacheCapacity(): number;
  auditRetryQueueCapacity(): number;
  sessionRetentionMs(): number;
  snapshotRetentionMs(): number;
  auditRetentionMs(): number;
  alertRetentionMs(): number;
  attenuationThresholdMs(): number;
  sessionMaxLifetimeMs(): number;
}
