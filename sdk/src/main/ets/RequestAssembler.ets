import {
  ContextSnapshot,
  DecisionRequest,
  PermissionRequest,
  ReasonCode,
  SessionView
} from '@jiequan/core';
import { ProxyError } from './ProxyError';

// 尚未创建会话时的快照归属键：让新建会话前的请求也有一致的快照编号序列
export function pendingContextKey(appId: string, permission: string): string {
  return 'pending:' + appId + ':' + permission;
}

// 请求组装器：校验权限名与用途说明，组装裁决请求并生成缓存键；
// 缺少必要字段时抛带原因码的 ProxyError（失败关闭）
export class RequestAssembler {
  validate(req: PermissionRequest): void {
    const permission: string | undefined = req.permission;
    if (permission === undefined || permission.trim().length === 0) {
      throw new ProxyError(ReasonCode.POLICY_DENIED, '请求缺少权限名');
    }
    const purpose: string | undefined = req.purpose;
    if (purpose === undefined || purpose.trim().length === 0) {
      throw new ProxyError(ReasonCode.POLICY_DENIED, '请求缺少用途说明');
    }
  }

  cacheKey(appId: string, req: PermissionRequest): string {
    let precision = '';
    let maxDuration = 0;
    const options = req.options;
    if (options !== undefined) {
      if (options.precision !== undefined) {
        precision = options.precision;
      }
      if (options.maxDuration !== undefined) {
        maxDuration = options.maxDuration;
      }
    }
    return appId + '|' + req.permission + '|' + precision + '|' + maxDuration.toString();
  }

  assemble(appId: string, req: PermissionRequest, snapshot: ContextSnapshot, session: SessionView | null,
    now: number): DecisionRequest {
    this.validate(req);
    const request: DecisionRequest = {
      appId: appId,
      permission: req.permission,
      purpose: req.purpose,
      snapshot: snapshot,
      now: now
    };
    if (req.options !== undefined) {
      request.options = req.options;
    }
    if (session !== null) {
      request.sessionId = session.sessionId;
      request.sessionAgeMs = Math.max(0, now - session.createdAt);
    }
    return request;
  }
}
