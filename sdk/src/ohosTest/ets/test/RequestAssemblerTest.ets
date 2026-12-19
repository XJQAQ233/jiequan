import { describe, it, expect } from '@ohos/hypium';
import {
  ContextSnapshot,
  DecisionRequest,
  PermissionRequest,
  ReasonCode,
  SessionState,
  SessionView
} from '@jiequan/core';
import { ProxyError } from '../../../main/ets/ProxyError';
import { pendingContextKey, RequestAssembler } from '../../../main/ets/RequestAssembler';

function snapshotStub(): ContextSnapshot {
  const snapshot: ContextSnapshot = {
    snapshotId: 'pending:app#1',
    sessionId: 'pending:app',
    foreground: true,
    network: 'wifi',
    riskScore: 0,
    rawHash: 'rawhash',
    createdAt: 1700000000000
  };
  return snapshot;
}

function sessionStub(sessionId: string, createdAt: number): SessionView {
  const view: SessionView = {
    sessionId: sessionId,
    policyId: 'pl_campus_1',
    appId: 'com.nuaa.jiequan.demo',
    permission: 'ohos.permission.LOCATION',
    state: SessionState.ACTIVE,
    createdAt: createdAt,
    expireAt: createdAt + 3600000,
    revokeReason: null,
    stateVersion: 1,
    ttlLeftMs: 3600000
  };
  return view;
}

export default function requestAssemblerTest() {
  describe('RequestAssemblerTest', () => {
    it('assembles_request_with_snapshot_and_session_age', 0, () => {
      const assembler = new RequestAssembler();
      const req: PermissionRequest = {
        permission: 'ohos.permission.LOCATION',
        purpose: '展示校园导览'
      };
      const assembled: DecisionRequest = assembler.assemble('com.nuaa.jiequan.demo', req,
        snapshotStub(), sessionStub('sq_1', 1699999990000), 1700000000000);
      expect(assembled.appId).assertEqual('com.nuaa.jiequan.demo');
      expect(assembled.permission).assertEqual('ohos.permission.LOCATION');
      expect(assembled.purpose).assertEqual('展示校园导览');
      expect(assembled.snapshot.snapshotId).assertEqual('pending:app#1');
      expect(assembled.sessionId).assertEqual('sq_1');
      expect(assembled.sessionAgeMs).assertEqual(10000);
      expect(assembled.now).assertEqual(1700000000000);
    });

    it('omits_session_fields_when_no_live_session', 0, () => {
      const assembler = new RequestAssembler();
      const req: PermissionRequest = {
        permission: 'ohos.permission.LOCATION',
        purpose: '展示校园导览'
      };
      const assembled: DecisionRequest = assembler.assemble('com.nuaa.jiequan.demo', req,
        snapshotStub(), null, 1700000000000);
      expect(assembled.sessionId === undefined).assertTrue();
      expect(assembled.sessionAgeMs === undefined).assertTrue();
    });

    it('forwards_request_options', 0, () => {
      const assembler = new RequestAssembler();
      const req: PermissionRequest = {
        permission: 'ohos.permission.LOCATION',
        purpose: '展示校园导览',
        options: { precision: 'coarse', maxDuration: 600000 }
      };
      const assembled: DecisionRequest = assembler.assemble('com.nuaa.jiequan.demo', req,
        snapshotStub(), null, 1700000000000);
      expect(assembled.options !== undefined).assertTrue();
      if (assembled.options !== undefined) {
        expect(assembled.options.precision).assertEqual('coarse');
        expect(assembled.options.maxDuration).assertEqual(600000);
      }
    });

    it('rejects_missing_permission_or_purpose_with_proxy_error', 0, () => {
      const assembler = new RequestAssembler();
      let missingPermission: ProxyError | null = null;
      try {
        assembler.validate({ permission: '', purpose: '展示校园导览' });
      } catch (e) {
        if (e instanceof ProxyError) {
          missingPermission = e;
        }
      }
      expect(missingPermission !== null).assertTrue();
      if (missingPermission !== null) {
        expect(missingPermission.reasonCode).assertEqual(ReasonCode.POLICY_DENIED);
      }
      let missingPurpose: ProxyError | null = null;
      try {
        assembler.validate({ permission: 'ohos.permission.LOCATION', purpose: '' });
      } catch (e) {
        if (e instanceof ProxyError) {
          missingPurpose = e;
        }
      }
      expect(missingPurpose !== null).assertTrue();
      if (missingPurpose !== null) {
        expect(missingPurpose.reasonCode).assertEqual(ReasonCode.POLICY_DENIED);
      }
    });

    it('cache_key_distinguishes_app_permission_and_options', 0, () => {
      const assembler = new RequestAssembler();
      const base: PermissionRequest = {
        permission: 'ohos.permission.LOCATION',
        purpose: '展示校园导览'
      };
      const coarse: PermissionRequest = {
        permission: 'ohos.permission.LOCATION',
        purpose: '展示校园导览',
        options: { precision: 'coarse' }
      };
      const baseKey = assembler.cacheKey('com.a', base);
      expect(baseKey).assertEqual(assembler.cacheKey('com.a', {
        permission: 'ohos.permission.LOCATION',
        purpose: '另一段用途文字'
      }));
      expect(baseKey !== assembler.cacheKey('com.b', base)).assertTrue();
      expect(baseKey !== assembler.cacheKey('com.a', coarse)).assertTrue();
      expect(assembler.cacheKey('com.a', coarse) !== assembler.cacheKey('com.a', {
        permission: 'ohos.permission.CAMERA',
        purpose: '展示校园导览',
        options: { precision: 'coarse' }
      })).assertTrue();
    });

    it('builds_pending_context_key_from_app_and_permission', 0, () => {
      expect(pendingContextKey('com.nuaa.jiequan.demo', 'ohos.permission.LOCATION'))
        .assertEqual('pending:com.nuaa.jiequan.demo:ohos.permission.LOCATION');
    });
  });
}
