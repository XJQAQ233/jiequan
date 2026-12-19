import { ContextReading, ContextSnapshot } from '../../../../main/ets/api/ContextTypes';
import { ContextProvider } from '../../../../main/ets/context/ContextProvider';
import { ContextNormalizer } from '../../../../main/ets/context/ContextNormalizer';
import { ContextService } from '../../../../main/ets/context/ContextService';
import { SnapshotCache } from '../../../../main/ets/context/SnapshotCache';
import { ClockContextProvider } from '../../../../main/ets/context/providers/ClockContextProvider';
import { SimulatedBiometricProvider } from '../../../../main/ets/context/providers/SimulatedBiometricProvider';
import { SimulatedForegroundProvider } from '../../../../main/ets/context/providers/SimulatedForegroundProvider';
import { SimulatedGeofenceProvider } from '../../../../main/ets/context/providers/SimulatedGeofenceProvider';
import { SimulatedLocationProvider } from '../../../../main/ets/context/providers/SimulatedLocationProvider';
import { SimulatedNetworkProvider } from '../../../../main/ets/context/providers/SimulatedNetworkProvider';
import { SimulatedScreenLockProvider } from '../../../../main/ets/context/providers/SimulatedScreenLockProvider';
import { FakeClock } from './FakeClock';
import { T0, TestConfig } from './SessionFixtures';

export const FIXED_PAGE = 'TourPage';
export const FIXED_LAT = 31.937;
export const FIXED_LON = 118.793;
export const CAMPUS_FENCE = 'nuaa_campus';

// 固定上下文读数：前台为真、在围栏内、Wi-Fi、未锁屏、生物认证 60 秒前
export function fixedReading(now: number = T0): ContextReading {
  const reading: ContextReading = {
    foreground: true,
    page: FIXED_PAGE,
    now: now,
    latitude: FIXED_LAT,
    longitude: FIXED_LON,
    geofenceId: CAMPUS_FENCE,
    precision: 'fine',
    network: 'wifi',
    screenLocked: false,
    biometricAgeSec: 60
  };
  return reading;
}

export function snapshotStub(sessionId: string, createdAt: number, seq: number = 1): ContextSnapshot {
  const snapshot: ContextSnapshot = {
    snapshotId: sessionId + '#' + seq.toString(),
    sessionId: sessionId,
    riskScore: 0,
    rawHash: 'raw-' + sessionId,
    createdAt: createdAt
  };
  return snapshot;
}

// 模拟提供者抛出异常：用于验证单个来源失败不阻断其余来源采集
export class FailingContextProvider implements ContextProvider {
  readonly name: string = 'failing';

  async read(): Promise<ContextReading> {
    throw new Error('provider failed');
  }
}

export class ContextFixture {
  clock: FakeClock;
  config: TestConfig;
  foreground: SimulatedForegroundProvider;
  clockProvider: ClockContextProvider;
  location: SimulatedLocationProvider;
  geofence: SimulatedGeofenceProvider;
  network: SimulatedNetworkProvider;
  screenLock: SimulatedScreenLockProvider;
  biometric: SimulatedBiometricProvider;
  providers: ContextProvider[];
  normalizer: ContextNormalizer;
  cache: SnapshotCache;
  service: ContextService;

  constructor(start: number = T0) {
    this.clock = new FakeClock(start);
    this.config = new TestConfig();
    this.foreground = new SimulatedForegroundProvider(true, FIXED_PAGE);
    this.clockProvider = new ClockContextProvider(this.clock);
    this.location = new SimulatedLocationProvider(FIXED_LAT, FIXED_LON, 'fine');
    this.geofence = new SimulatedGeofenceProvider(CAMPUS_FENCE);
    this.network = new SimulatedNetworkProvider('wifi');
    this.screenLock = new SimulatedScreenLockProvider(false);
    this.biometric = new SimulatedBiometricProvider(60);
    this.providers = [
      this.foreground,
      this.clockProvider,
      this.location,
      this.geofence,
      this.network,
      this.screenLock,
      this.biometric
    ];
    this.normalizer = new ContextNormalizer(this.clock);
    this.cache = new SnapshotCache(this.clock, this.config.snapshotCacheTtlMs(), this.config.cacheCapacity());
    this.service = new ContextService(this.providers, this.normalizer, this.cache);
  }
}

export function newContextFixture(start: number = T0): ContextFixture {
  return new ContextFixture(start);
}
