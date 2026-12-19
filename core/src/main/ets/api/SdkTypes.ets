import { DecisionResult, Precision, ReasonCode } from './CommonTypes';
import { ContextSnapshot } from './ContextTypes';
import { SessionView } from './SessionTypes';

export interface PermissionRequestOptions {
  precision?: Precision;
  maxDuration?: number;
}

export interface PermissionRequest {
  permission: string;
  purpose: string;
  options?: PermissionRequestOptions;
}

// ALLOW 没有失败原因码（null）；DEGRADE 必带 DEGRADE_APPLIED，DENY 必带 7 个原因码之一
export interface Decision {
  result: DecisionResult;
  sessionId?: string;
  reasonCode: ReasonCode | null;
  message: string;
  effectivePrecision?: Precision;
  // 草案：裁决引擎命中策略时返回，代理据此创建或续约会话；缺省时使用默认策略与配置上限
  policyId?: string;
  ttlMs?: number;
}

// 裁决请求（草案）：由代理 SDK 组装，裁决引擎按固定顺序逐级短路求值
export interface DecisionRequest {
  appId: string;
  permission: string;
  purpose: string;
  snapshot: ContextSnapshot;
  sessionId?: string;
  sessionAgeMs?: number;
  options?: PermissionRequestOptions;
  now: number;
}

// 裁决引擎端口（草案：由第一部分 DecisionEngine 实现或适配）
export interface IDecisionEngine {
  decide(request: DecisionRequest): Promise<Decision>;
}

// 原生授权检查端口：只做只读查询，由系统实现或测试替身实现
export interface NativePermissionChecker {
  isGranted(permission: string): Promise<boolean>;
}

export interface IProxyClient {
  requestPermission(req: PermissionRequest): Promise<Decision>;
  execute<T>(permission: string, action: () => Promise<T>): Promise<T>;
  getSession(sessionId: string): Promise<SessionView>;
}
