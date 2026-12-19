import { IClock } from '../api/CommonTypes';
import { ContextSnapshot } from '../api/ContextTypes';

interface CacheEntry {
  snapshot: ContextSnapshot;
  expiresAt: number;
}

// 快照缓存：按会话缓存 500 ms，命中刷新最近使用顺序，容量满时淘汰最久未使用条目
export class SnapshotCache {
  private readonly clock: IClock;
  private readonly ttlMs: number;
  private readonly capacity: number;
  private readonly entries: Map<string, CacheEntry> = new Map<string, CacheEntry>();

  constructor(clock: IClock, ttlMs: number, capacity: number) {
    this.clock = clock;
    this.ttlMs = ttlMs;
    this.capacity = capacity;
  }

  get(sessionId: string): ContextSnapshot | null {
    const entry = this.entries.get(sessionId);
    if (entry === undefined) {
      return null;
    }
    if (this.clock.now() >= entry.expiresAt) {
      this.entries.delete(sessionId);
      return null;
    }
    this.entries.delete(sessionId);
    this.entries.set(sessionId, entry);
    return entry.snapshot;
  }

  put(snapshot: ContextSnapshot): void {
    const key = snapshot.sessionId;
    if (this.entries.has(key)) {
      this.entries.delete(key);
    }
    const entry: CacheEntry = {
      snapshot: snapshot,
      expiresAt: this.clock.now() + this.ttlMs
    };
    this.entries.set(key, entry);
    while (this.entries.size > this.capacity) {
      let oldest: string | undefined = undefined;
      this.entries.forEach((value: CacheEntry, mapKey: string): void => {
        if (oldest === undefined) {
          oldest = mapKey;
        }
      });
      if (oldest === undefined) {
        break;
      }
      this.entries.delete(oldest);
    }
  }

  invalidate(sessionId: string): void {
    this.entries.delete(sessionId);
  }

  clear(): void {
    this.entries.clear();
  }

  size(): number {
    return this.entries.size;
  }
}
