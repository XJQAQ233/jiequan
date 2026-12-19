import { AuditEntry, IAuditService } from '../api/CommonTypes';
import { ContextSnapshot, SnapshotRepository } from '../api/ContextTypes';
import {
  ContextEvent,
  EventSubscription,
  EventType,
  SessionChangedHandler
} from '../api/EventTypes';
import { SessionRecord, SessionRepository, SessionView } from '../api/SessionTypes';
import { SessionContextModule } from '../bootstrap/SessionContextModule';
import { ContextProvider } from '../context/ContextProvider';
import { ClockContextProvider } from '../context/providers/ClockContextProvider';
import { SimulatedBiometricProvider } from '../context/providers/SimulatedBiometricProvider';
import { SimulatedForegroundProvider } from '../context/providers/SimulatedForegroundProvider';
import { SimulatedGeofenceProvider } from '../context/providers/SimulatedGeofenceProvider';
import { SimulatedLocationProvider } from '../context/providers/SimulatedLocationProvider';
import { SimulatedNetworkProvider } from '../context/providers/SimulatedNetworkProvider';
import { SimulatedScreenLockProvider } from '../context/providers/SimulatedScreenLockProvider';
import { CreateOrRenewRequest } from '../session/SessionManager';
import {
  DEMO_FENCE_CAMPUS,
  DEMO_SESSION_TTL_MS,
  DEMO_START_TIME,
  DemoClock,
  DemoConfig,
  DemoScenarioData
} from './DemoScenarioData';

export interface DemoCoreContainerOptions {
  audit?: IAuditService;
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

// 演示用内存会话仓储：读写拷贝，保留 stateVersion 乐观校验语义
export class DemoSessionRepository implements SessionRepository {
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
}

// 演示用快照仓储：按 snapshot_id 幂等覆盖，快照本身只含摘要与哈希
export class DemoSnapshotRepository implements SnapshotRepository {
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
}

export class DemoAuditRecorder implements IAuditService {
  private readonly stored: AuditEntry[] = [];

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
    this.stored.push(copy);
  }

  entries(): AuditEntry[] {
    const result: AuditEntry[] = [];
    for (const entry of this.stored) {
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
}

// 演示容器：用固定场景数据装配第二部分全部模块，不依赖系统权限与真实传感器，
// 通过显式控制方法模拟前后台、围栏进出与时间快进
export class DemoCoreContainer {
  readonly scenario: DemoScenarioData;
  readonly clock: DemoClock;
  readonly config: DemoConfig;
  readonly module: SessionContextModule;
  readonly sessionRepository: DemoSessionRepository;
  readonly snapshotRepository: DemoSnapshotRepository;
  readonly audit: IAuditService;

  private readonly auditRecorder: DemoAuditRecorder;
  private readonly foregroundProvider: SimulatedForegroundProvider;
  private readonly locationProvider: SimulatedLocationProvider;
  private readonly geofenceProvider: SimulatedGeofenceProvider;
  private readonly networkProvider: SimulatedNetworkProvider;
  private readonly screenLockProvider: SimulatedScreenLockProvider;
  private readonly biometricProvider: SimulatedBiometricProvider;
  private startedAt: number | null = null;

  constructor(options?: DemoCoreContainerOptions) {
    this.scenario = new DemoScenarioData();
    this.clock = new DemoClock(DEMO_START_TIME);
    this.config = new DemoConfig();
    this.auditRecorder = new DemoAuditRecorder();
    this.audit = options !== undefined && options.audit !== undefined ?
      options.audit : this.auditRecorder;
    this.foregroundProvider = new SimulatedForegroundProvider(this.scenario.foreground, this.scenario.page);
    this.locationProvider = new SimulatedLocationProvider(this.scenario.latitude, this.scenario.longitude,
      this.scenario.precision);
    this.geofenceProvider = new SimulatedGeofenceProvider(this.scenario.geofenceId);
    this.networkProvider = new SimulatedNetworkProvider(this.scenario.network);
    this.screenLockProvider = new SimulatedScreenLockProvider(this.scenario.screenLocked);
    this.biometricProvider = new SimulatedBiometricProvider(this.scenario.biometricAgeSec);
    const clockProvider = new ClockContextProvider(this.clock);
    const providers: ContextProvider[] = [
      this.foregroundProvider,
      clockProvider,
      this.locationProvider,
      this.geofenceProvider,
      this.networkProvider,
      this.screenLockProvider,
      this.biometricProvider
    ];
    this.sessionRepository = new DemoSessionRepository();
    this.snapshotRepository = new DemoSnapshotRepository();
    this.module = new SessionContextModule({
      clock: this.clock,
      config: this.config,
      audit: this.audit,
      sessionRepository: this.sessionRepository,
      snapshotRepository: this.snapshotRepository,
      providers: providers
    });
  }

  async startSession(): Promise<SessionView> {
    const req: CreateOrRenewRequest = {
      policyId: this.scenario.policyId,
      appId: this.scenario.appId,
      permission: this.scenario.permission,
      ttlMs: DEMO_SESSION_TTL_MS
    };
    const view = await this.module.sessionManager.createOrRenew(req);
    this.startedAt = view.createdAt;
    await this.module.captureSnapshot(view.sessionId);
    return view;
  }

  captureSnapshot(sessionId: string): Promise<ContextSnapshot> {
    return this.module.captureSnapshot(sessionId);
  }

  subscribeSessionChanged(handler: SessionChangedHandler): EventSubscription {
    return this.module.eventBus.subscribeSessionChanged(handler);
  }

  enterBackground(): Promise<void> {
    this.scenario.foreground = false;
    this.foregroundProvider.setForeground(false);
    return this.module.publish(this.makeEvent(EventType.APP_BACKGROUND));
  }

  enterForeground(): Promise<void> {
    this.scenario.foreground = true;
    this.foregroundProvider.setForeground(true, this.scenario.page);
    return this.module.publish(this.makeEvent(EventType.APP_FOREGROUND));
  }

  leaveGeofence(): Promise<void> {
    const previous = this.scenario.geofenceId;
    this.scenario.geofenceId = undefined;
    this.geofenceProvider.setGeofence(undefined);
    return this.module.publish(this.makeEvent(EventType.GEOFENCE_EXIT, previous));
  }

  reenterGeofence(geofenceId: string = DEMO_FENCE_CAMPUS): Promise<void> {
    this.scenario.geofenceId = geofenceId;
    this.geofenceProvider.setGeofence(geofenceId);
    return this.module.publish(this.makeEvent(EventType.GEOFENCE_ENTER, geofenceId));
  }

  emitTimeout(): Promise<void> {
    return this.module.publish(this.makeEvent(EventType.TIMEOUT));
  }

  // 把演示时钟推进到距会话创建 elapsedMs 的时间点，并触发一次超时扫场
  fastForwardTo(elapsedMs: number): Promise<void> {
    const base = this.startedAt !== null ? this.startedAt : this.clock.now();
    const target = base + elapsedMs;
    if (target > this.clock.now()) {
      this.clock.set(target);
    }
    return this.emitTimeout();
  }

  auditEntries(): AuditEntry[] {
    return this.auditRecorder.entries();
  }

  private makeEvent(type: EventType, geofenceId?: string): ContextEvent {
    const event: ContextEvent = {
      type: type,
      appId: this.scenario.appId,
      timestamp: this.clock.now()
    };
    if (geofenceId !== undefined) {
      event.geofenceId = geofenceId;
    }
    return event;
  }
}
