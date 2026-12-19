import {
  AuditEntry,
  ContextEvent,
  ContextProvider,
  ContextReading,
  ContextSnapshot,
  EventType,
  IAuditService,
  IClock,
  IConfigProvider,
  IDecisionEngine,
  Decision,
  DecisionRequest,
  PermissionRequest,
  Precision,
  ReasonCode,
  SessionContextModule,
  SessionRecord,
  SessionRepository,
  SessionState,
  SnapshotRepository,
  TriggerType
} from '@jiequan/core';
import { DecisionCache } from '../../../../main/ets/DecisionCache';
import { NativePermissionChecker } from '../../../../main/ets/NativePermissionChecker';
import { ProxyClient, ProxyClientOptions } from '../../../../main/ets/ProxyClient';
import { RequestAssembler } from '../../../../main/ets/RequestAssembler';

export const SDK_APP_ID = 'com.nuaa.jiequan.demo';
export const SDK_LOCATION = 'ohos.permission.LOCATION';
export const SDK_POLICY_ID = 'pl_campus_1';
export const SDK_TTL_MS = 3600000;
export const SDK_START = 1700000000000;

export class SdkClock implements IClock {
  private current: number;

  constructor(start: number) {
    this.current = start;
  }

  now(): number {
    return this.current;
  }

  advance(ms: number): void {
    this.current += ms;
  }

  set(ms: number): void {
    this.current = ms;
  }
}

export class SdkConfig implements IConfigProvider {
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
    return 90 * 24 * 3600000;
  }

  snapshotRetentionMs(): number {
    return 30 * 24 * 3600000;
  }

  auditRetentionMs(): number {
    return 180 * 24 * 3600000;
  }

  alertRetentionMs(): number {
    return 180 * 24 * 3600000;
  }

  attenuationThresholdMs(): number {
    return 1800000;
  }

  sessionMaxLifetimeMs(): number {
    return 3600000;
  }
}

function cloneRecord(record: SessionRecord): SessionRecord {
  const copy: SessionRecord = {
    sessionId: record.sessionId,
    policyId: record.policyId,
    appId: record.appId,
    permission: record.permission,
    state: record.state,
    createdAt: record.createdAt,
    expireAt: record.expireAt,
    revokeReason: record.revokeReason,
    stateVersion: record.stateVersion
  };
  return copy;
}

export class MemorySessionRepository implements SessionRepository {
  private readonly records: Map<string, SessionRecord> = new Map<string, SessionRecord>();

  async findById(sessionId: string): Promise<SessionRecord | null> {
    const found = this.records.get(sessionId);
    return found === undefined ? null : cloneRecord(found);
  }

  async findAll(): Promise<SessionRecord[]> {
    const result: SessionRecord[] = [];
    this.records.forEach((record: SessionRecord): void => {
      result.push(cloneRecord(record));
    });
    return result;
  }

  async saveIfVersion(record: SessionRecord, expectedVersion: number): Promise<boolean> {
    const stored = this.records.get(record.sessionId);
    if (stored === undefined) {
      if (expectedVersion !== 0) {
        return false;
      }
      this.records.set(record.sessionId, cloneRecord(record));
      return true;
    }
    if (stored.stateVersion !== expectedVersion) {
      return false;
    }
    this.records.set(record.sessionId, cloneRecord(record));
    return true;
  }

  count(): number {
    return this.records.size;
  }
}

export class MemorySnapshotRepository implements SnapshotRepository {
  private readonly byId: Map<string, ContextSnapshot> = new Map<string, ContextSnapshot>();

  async save(snapshot: ContextSnapshot): Promise<void> {
    this.byId.set(snapshot.snapshotId, snapshot);
  }

  async findBySession(sessionId: string): Promise<ContextSnapshot[]> {
    const result: ContextSnapshot[] = [];
    this.byId.forEach((snapshot: ContextSnapshot): void => {
      if (snapshot.sessionId === sessionId) {
        result.push(snapshot);
      }
    });
    return result;
  }

  count(): number {
    return this.byId.size;
  }
}

export class RecordingAuditService implements IAuditService {
  private readonly entries: AuditEntry[] = [];

  async append(entry: AuditEntry): Promise<void> {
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
    this.entries.push(copy);
  }

  all(): AuditEntry[] {
    const result: AuditEntry[] = [];
    for (const entry of this.entries) {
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
      result.push(copy);
    }
    return result;
  }

  count(): number {
    return this.entries.length;
  }

  last(): AuditEntry | null {
    if (this.entries.length === 0) {
      return null;
    }
    const entry = this.entries[this.entries.length - 1];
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
}

// 固定上下文提供者：给出满足全套变量的固定读数，时间跟随可控时钟
export class FixedContextProvider implements ContextProvider {
  readonly name: string = 'fixed_context';
  private readonly clock: IClock;

  constructor(clock: IClock) {
    this.clock = clock;
  }

  async read(): Promise<ContextReading> {
    const reading: ContextReading = {
      foreground: true,
      page: 'TourPage',
      now: this.clock.now(),
      latitude: 31.937,
      longitude: 118.793,
      geofenceId: 'nuaa_campus',
      precision: 'fine',
      network: 'wifi',
      screenLocked: false,
      biometricAgeSec: 60
    };
    return reading;
  }
}

export class FakeNativePermissionChecker implements NativePermissionChecker {
  private granted: boolean = true;
  private checks: number = 0;
  private lastChecked: string = '';

  setGranted(granted: boolean): void {
    this.granted = granted;
  }

  checkCount(): number {
    return this.checks;
  }

  lastCheckedPermission(): string {
    return this.lastChecked;
  }

  async isGranted(permission: string): Promise<boolean> {
    this.checks += 1;
    this.lastChecked = permission;
    return this.granted;
  }
}

export class FakeDecisionEngine implements IDecisionEngine {
  private readonly script: Decision[] = [];
  private readonly recorded: DecisionRequest[] = [];

  scriptNext(decision: Decision): void {
    this.script.push(decision);
  }

  callCount(): number {
    return this.recorded.length;
  }

  lastRequest(): DecisionRequest | null {
    if (this.recorded.length === 0) {
      return null;
    }
    return this.recorded[this.recorded.length - 1];
  }

  async decide(request: DecisionRequest): Promise<Decision> {
    this.recorded.push(request);
    const next = this.script.shift();
    if (next === undefined) {
      throw new Error('fake decision engine script exhausted');
    }
    return next;
  }
}

export function allowDecision(message: string = '允许访问', policyId: string = SDK_POLICY_ID,
  ttlMs: number = SDK_TTL_MS): Decision {
  const decision: Decision = {
    result: 'ALLOW',
    reasonCode: null,
    message: message,
    policyId: policyId,
    ttlMs: ttlMs
  };
  return decision;
}

export function degradeDecision(precision: Precision = 'coarse',
  message: string = '已降级为粗略定位'): Decision {
  const decision: Decision = {
    result: 'DEGRADE',
    reasonCode: ReasonCode.DEGRADE_APPLIED,
    message: message,
    effectivePrecision: precision
  };
  return decision;
}

export function denyDecision(reasonCode: ReasonCode, message: string = '拒绝'): Decision {
  const decision: Decision = {
    result: 'DENY',
    reasonCode: reasonCode,
    message: message
  };
  return decision;
}

export function locationRequest(purpose: string = '展示校园导览'): PermissionRequest {
  const req: PermissionRequest = {
    permission: SDK_LOCATION,
    purpose: purpose
  };
  return req;
}

export function sdkEvent(type: EventType, appId: string, timestamp: number): ContextEvent {
  const event: ContextEvent = {
    type: type,
    appId: appId,
    timestamp: timestamp
  };
  return event;
}

// SDK 测试夹具：内存仓储 + 可控时钟 + 假引擎/假原生检查 + 固定上下文
export class ProxyFixture {
  clock: SdkClock;
  config: SdkConfig;
  sessionRepository: MemorySessionRepository;
  snapshotRepository: MemorySnapshotRepository;
  audit: RecordingAuditService;
  module: SessionContextModule;
  decisionCache: DecisionCache;
  nativeChecker: FakeNativePermissionChecker;
  engine: FakeDecisionEngine;
  assembler: RequestAssembler;
  client: ProxyClient;

  constructor(decisionCacheTtlMs: number = 1000, decisionCacheCapacity: number = 500) {
    this.clock = new SdkClock(SDK_START);
    this.config = new SdkConfig();
    this.sessionRepository = new MemorySessionRepository();
    this.snapshotRepository = new MemorySnapshotRepository();
    this.audit = new RecordingAuditService();
    const providers: ContextProvider[] = [new FixedContextProvider(this.clock)];
    this.module = new SessionContextModule({
      clock: this.clock,
      config: this.config,
      audit: this.audit,
      sessionRepository: this.sessionRepository,
      snapshotRepository: this.snapshotRepository,
      providers: providers
    });
    this.decisionCache = new DecisionCache(this.clock, decisionCacheTtlMs, decisionCacheCapacity);
    this.nativeChecker = new FakeNativePermissionChecker();
    this.engine = new FakeDecisionEngine();
    this.assembler = new RequestAssembler();
    const options: ProxyClientOptions = {
      appId: SDK_APP_ID,
      clock: this.clock,
      config: this.config,
      engine: this.engine,
      nativeChecker: this.nativeChecker,
      contextService: this.module.contextService,
      snapshotRepository: this.snapshotRepository,
      sessionManager: this.module.sessionManager,
      audit: this.audit,
      decisionCache: this.decisionCache,
      eventBus: this.module.eventBus,
      assembler: this.assembler
    };
    this.client = new ProxyClient(options);
  }
}
