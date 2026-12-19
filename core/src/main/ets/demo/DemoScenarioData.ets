import { IClock, IConfigProvider, Precision } from '../api/CommonTypes';
import { NetworkType } from '../api/ContextTypes';

export const DEMO_APP_ID = 'com.nuaa.jiequan.demo';
export const DEMO_POLICY_ID = 'pl_campus_1';
export const DEMO_PERMISSION_LOCATION = 'ohos.permission.LOCATION';
export const DEMO_PAGE = 'TourPage';
export const DEMO_FENCE_CAMPUS = 'nuaa_campus';
export const DEMO_FENCE_HOTEL = 'hotel_demo';
export const DEMO_FENCE_LAB = 'lab_demo';
// 2026-01-01 10:00 UTC+8，固定且为 5 秒去重窗口的整数倍，便于演示脚本按秒推进
export const DEMO_START_TIME = 1767232800000;
export const DEMO_SESSION_TTL_MS = 3600000;
export const DEMO_LOCATION_LAT = 31.937;
export const DEMO_LOCATION_LON = 118.793;

export interface DemoGeofence {
  readonly id: string;
  readonly name: string;
  readonly latitude: number;
  readonly longitude: number;
  readonly radiusM: number;
}

export const DEMO_GEOFENCES: DemoGeofence[] = [
  { id: DEMO_FENCE_CAMPUS, name: '南京航空航天大学校园', latitude: 31.9386, longitude: 118.7966, radiusM: 800 },
  { id: DEMO_FENCE_HOTEL, name: '演示酒店', latitude: 31.95, longitude: 118.81, radiusM: 300 },
  { id: DEMO_FENCE_LAB, name: '演示实验室', latitude: 31.93, longitude: 118.785, radiusM: 200 }
];

function toRadians(deg: number): number {
  return deg * Math.PI / 180;
}

// 球面距离（米）：仅用于演示地图上判定所在围栏，不参与快照计算
export function distanceMeters(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const earthRadiusM = 6371000;
  const dLat = toRadians(lat2 - lat1);
  const dLon = toRadians(lon2 - lon1);
  const a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRadians(lat1)) * Math.cos(toRadians(lat2)) *
    Math.sin(dLon / 2) * Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return earthRadiusM * c;
}

// 演示时钟：从固定起点开始，由演示脚本或快进操作手动推进
export class DemoClock implements IClock {
  private current: number;

  constructor(start: number = DEMO_START_TIME) {
    this.current = start;
  }

  now(): number {
    return this.current;
  }

  advance(deltaMs: number): void {
    if (deltaMs > 0) {
      this.current += deltaMs;
    }
  }

  set(time: number): void {
    this.current = time;
  }
}

// 冻结契约的默认配置值：演示与测试共用同一组阈值
export class DemoConfig implements IConfigProvider {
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

// 演示场景的可变状态：固定样例数据（前台、校园围栏、Wi-Fi、未锁屏、生物认证 60 秒前）
export class DemoScenarioData {
  appId: string = DEMO_APP_ID;
  policyId: string = DEMO_POLICY_ID;
  permission: string = DEMO_PERMISSION_LOCATION;
  page: string = DEMO_PAGE;
  foreground: boolean = true;
  geofenceId: string | undefined = DEMO_FENCE_CAMPUS;
  network: NetworkType = 'wifi';
  screenLocked: boolean = false;
  biometricAgeSec: number = 60;
  latitude: number = DEMO_LOCATION_LAT;
  longitude: number = DEMO_LOCATION_LON;
  precision: Precision = 'fine';
}
