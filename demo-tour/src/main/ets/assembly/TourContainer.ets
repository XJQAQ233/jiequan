import { bundleManager } from '@kit.AbilityKit';
import {
  Decision,
  DecisionRequest,
  DecisionResult,
  DEMO_FENCE_CAMPUS,
  DEMO_PERMISSION_LOCATION,
  DEMO_POLICY_ID,
  DEMO_SESSION_TTL_MS,
  DemoCoreContainer,
  IDecisionEngine,
  PermissionRequest,
  Precision,
  ReasonCode
} from '@jiequan/core';
import {
  DecisionCache,
  NativePermissionChecker,
  ProxyClient,
  SystemNativePermissionChecker
} from '@jiequan/sdk';
import { LocationCapabilityAdapter, TourLocation } from '../service/LocationCapabilityAdapter';

export const TOUR_DEFAULT_PURPOSE = '校园导览展示当前位置（模拟坐标）';

const ATTENUATION_MS = 1800000;
const EIGHT_HOURS_MS = 8 * 3600000;
const DAY_MS = 24 * 3600000;
const MINUTE_MS = 60000;
const WINDOW_START_MIN = 8 * 60;
const WINDOW_END_MIN = 18 * 60;

function withinTourWindow(now: number): boolean {
  const shifted = now + EIGHT_HOURS_MS;
  const minutes = Math.floor((shifted % DAY_MS) / MINUTE_MS);
  return minutes >= WINDOW_START_MIN && minutes < WINDOW_END_MIN;
}

function tourAllow(): Decision {
  const decision: Decision = {
    result: 'ALLOW',
    reasonCode: null,
    message: '允许访问（校园导览定位）',
    policyId: DEMO_POLICY_ID,
    ttlMs: DEMO_SESSION_TTL_MS
  };
  return decision;
}

function tourDegrade(): Decision {
  const decision: Decision = {
    result: 'DEGRADE',
    reasonCode: ReasonCode.DEGRADE_APPLIED,
    message: '会话已满 30 分钟，已降级为粗略定位',
    effectivePrecision: 'coarse',
    policyId: DEMO_POLICY_ID,
    ttlMs: DEMO_SESSION_TTL_MS
  };
  return decision;
}

function tourDeny(message: string): Decision {
  const decision: Decision = {
    result: 'DENY',
    reasonCode: ReasonCode.CONTEXT_LOST,
    message: message
  };
  return decision;
}

// 演示用裁决引擎：按校园导览策略（前台、nuaa_campus 围栏、08:00-18:00）求值，
// 会话满 30 分钟降级为 coarse；第一部分正式 DecisionEngine 合入后可替换
export class TourDemoDecisionEngine implements IDecisionEngine {
  async decide(request: DecisionRequest): Promise<Decision> {
    const snapshot = request.snapshot;
    if (snapshot.foreground !== true) {
      return tourDeny('当前条件不满足策略要求：应用不在前台');
    }
    if (snapshot.geofenceId !== DEMO_FENCE_CAMPUS) {
      return tourDeny('当前条件不满足策略要求：当前不在校园围栏内');
    }
    if (!withinTourWindow(request.now)) {
      return tourDeny('当前条件不满足策略要求：不在允许时段 08:00-18:00');
    }
    const age = request.sessionAgeMs !== undefined ? request.sessionAgeMs : 0;
    if (age >= ATTENUATION_MS) {
      return tourDegrade();
    }
    return tourAllow();
  }
}

export interface TourContainerOptions {
  nativeChecker?: NativePermissionChecker;
  engine?: IDecisionEngine;
}

export interface TourOutcome {
  result: DecisionResult;
  sessionId?: string;
  reasonCode: ReasonCode | null;
  message: string;
  effectivePrecision?: Precision;
  location: TourLocation | null;
}

function currentAccessTokenId(): number {
  const info = bundleManager.getBundleInfoForSelfSync(
    bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
  return info.appInfo.accessTokenId;
}

// 演示应用装配容器：演示核心容器 + 代理 SDK；原生授权查询系统状态，裁决默认使用演示引擎，
// 两者都可注入替身用于测试
export class TourContainer {
  readonly core: DemoCoreContainer;
  readonly nativeChecker: NativePermissionChecker;
  readonly engine: IDecisionEngine;
  readonly decisionCache: DecisionCache;
  readonly proxy: ProxyClient;
  readonly locationAdapter: LocationCapabilityAdapter;

  constructor(options?: TourContainerOptions) {
    this.core = new DemoCoreContainer();
    this.nativeChecker = options !== undefined && options.nativeChecker !== undefined ?
      options.nativeChecker : new SystemNativePermissionChecker(currentAccessTokenId());
    this.engine = options !== undefined && options.engine !== undefined ?
      options.engine : new TourDemoDecisionEngine();
    this.decisionCache = new DecisionCache(this.core.clock, this.core.config.snapshotCacheTtlMs(),
      this.core.config.cacheCapacity());
    this.proxy = new ProxyClient({
      appId: this.core.scenario.appId,
      clock: this.core.clock,
      config: this.core.config,
      engine: this.engine,
      nativeChecker: this.nativeChecker,
      contextService: this.core.module.contextService,
      snapshotRepository: this.core.module.snapshotRepository,
      sessionManager: this.core.module.sessionManager,
      audit: this.core.audit,
      decisionCache: this.decisionCache,
      eventBus: this.core.module.eventBus
    });
    this.locationAdapter = new LocationCapabilityAdapter(this.core.scenario);
  }

  async requestLocation(purpose: string = TOUR_DEFAULT_PURPOSE): Promise<TourOutcome> {
    const request: PermissionRequest = {
      permission: DEMO_PERMISSION_LOCATION,
      purpose: purpose
    };
    const decision: Decision = await this.proxy.requestPermission(request);
    const outcome: TourOutcome = {
      result: decision.result,
      reasonCode: decision.reasonCode,
      message: decision.message,
      location: null
    };
    if (decision.sessionId !== undefined) {
      outcome.sessionId = decision.sessionId;
    }
    if (decision.result !== 'DENY') {
      const precision: Precision = decision.result === 'DEGRADE' ?
        (decision.effectivePrecision !== undefined ? decision.effectivePrecision : 'coarse') : 'fine';
      outcome.effectivePrecision = precision;
      outcome.location = await this.locationAdapter.locate(precision);
    }
    return outcome;
  }
}

let sharedTourContainer: TourContainer | null = null;

export function getSharedTourContainer(): TourContainer {
  if (sharedTourContainer === null) {
    sharedTourContainer = new TourContainer();
  }
  return sharedTourContainer;
}
