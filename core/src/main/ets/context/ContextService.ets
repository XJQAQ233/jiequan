import { ContextReading, ContextSnapshot } from '../api/ContextTypes';
import { ContextNormalizer } from './ContextNormalizer';
import { ContextProvider } from './ContextProvider';
import { SnapshotCache } from './SnapshotCache';

// 上下文感知服务：同一会话在缓存有效期内复用快照，过期后重新采集全部提供者并归一化；
// 单个提供者抛出异常时该组字段按不可用处理，其余来源继续采集
export class ContextService {
  private readonly providers: ContextProvider[];
  private readonly normalizer: ContextNormalizer;
  private readonly cache: SnapshotCache;
  private readonly sequences: Map<string, number> = new Map<string, number>();

  constructor(providers: ContextProvider[], normalizer: ContextNormalizer, cache: SnapshotCache) {
    this.providers = providers;
    this.normalizer = normalizer;
    this.cache = cache;
  }

  async snapshot(sessionId: string): Promise<ContextSnapshot> {
    const cached = this.cache.get(sessionId);
    if (cached !== null) {
      return cached;
    }
    const reading = await this.collect();
    let sequence = 1;
    const last = this.sequences.get(sessionId);
    if (last !== undefined) {
      sequence = last + 1;
    }
    this.sequences.set(sessionId, sequence);
    const snapshot = await this.normalizer.normalize(sessionId, sequence, reading);
    this.cache.put(snapshot);
    return snapshot;
  }

  private async collect(): Promise<ContextReading> {
    const merged: ContextReading = {};
    for (const provider of this.providers) {
      try {
        const part = await provider.read();
        this.merge(merged, part);
      } catch (e) {
        // 单个来源异常只让该组字段缺失，归一化时按不可用计入风险分
      }
    }
    return merged;
  }

  private merge(target: ContextReading, part: ContextReading): void {
    if (part.foreground !== undefined) {
      target.foreground = part.foreground;
    }
    if (part.page !== undefined) {
      target.page = part.page;
    }
    if (part.now !== undefined) {
      target.now = part.now;
    }
    if (part.latitude !== undefined) {
      target.latitude = part.latitude;
    }
    if (part.longitude !== undefined) {
      target.longitude = part.longitude;
    }
    if (part.geofenceId !== undefined) {
      target.geofenceId = part.geofenceId;
    }
    if (part.precision !== undefined) {
      target.precision = part.precision;
    }
    if (part.network !== undefined) {
      target.network = part.network;
    }
    if (part.screenLocked !== undefined) {
      target.screenLocked = part.screenLocked;
    }
    if (part.biometricAgeSec !== undefined) {
      target.biometricAgeSec = part.biometricAgeSec;
    }
  }
}
