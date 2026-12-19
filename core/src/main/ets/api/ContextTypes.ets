import { Precision } from './CommonTypes';

export type NetworkType = 'wifi' | 'cellular' | 'ethernet' | 'none';

// 提供者的原始读数；latitude/longitude 只用于归一化计算摘要，不进入快照、不落库
export interface ContextReading {
  foreground?: boolean;
  page?: string;
  now?: number;
  latitude?: number;
  longitude?: number;
  geofenceId?: string;
  precision?: Precision;
  network?: NetworkType;
  screenLocked?: boolean;
  biometricAgeSec?: number;
}

// 裁决时刻冻结的上下文摘要：字段命名对应变量 app.foreground / app.page / time.now /
// location.geofence / network.type / screen.locked / biometric.age；缺失字段为 undefined
export interface ContextSnapshot {
  readonly snapshotId: string;
  readonly sessionId: string;
  readonly foreground?: boolean;
  readonly page?: string;
  readonly now?: number;
  readonly geofenceId?: string;
  readonly precision?: Precision;
  readonly network?: NetworkType;
  readonly screenLocked?: boolean;
  readonly biometricAgeSec?: number;
  readonly riskScore: number;
  readonly locationDigest?: string;
  readonly rawHash: string;
  readonly createdAt: number;
}

export interface SnapshotRepository {
  save(snapshot: ContextSnapshot): Promise<void>;
  findBySession(sessionId: string): Promise<ContextSnapshot[]>;
}
