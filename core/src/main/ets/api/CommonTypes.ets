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
