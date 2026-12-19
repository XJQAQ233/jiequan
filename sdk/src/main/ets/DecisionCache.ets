import { Decision, IClock } from '@jiequan/core';

interface CacheEntry {
  decision: Decision;
  sessionId: string | null;
  expiresAt: number;
}

function cloneDecision(decision: Decision): Decision {
  const copy: Decision = {
    result: decision.result,
    reasonCode: decision.reasonCode,
    message: decision.message
  };
  if (decision.sessionId !== undefined) {
    copy.sessionId = decision.sessionId;
  }
  if (decision.effectivePrecision !== undefined) {
    copy.effectivePrecision = decision.effectivePrecision;
  }
  if (decision.policyId !== undefined) {
    copy.policyId = decision.policyId;
  }
  if (decision.ttlMs !== undefined) {
    copy.ttlMs = decision.ttlMs;
  }
  return copy;
}

// 裁决缓存：按应用与权限缓存最近一次放行/降级结果，带有效期与 500 条容量上限，
// 命中刷新最近使用顺序，容量满时淘汰最久未使用条目；会话状态变化时按会话失效
export class DecisionCache {
  private readonly clock: IClock;
  private readonly ttlMs: number;
  private readonly capacity: number;
  private readonly entries: Map<string, CacheEntry> = new Map<string, CacheEntry>();

  constructor(clock: IClock, ttlMs: number, capacity: number = 500) {
    this.clock = clock;
    this.ttlMs = ttlMs;
    this.capacity = capacity;
  }

  get(key: string): Decision | null {
    const entry = this.entries.get(key);
    if (entry === undefined) {
      return null;
    }
    if (this.clock.now() >= entry.expiresAt) {
      this.entries.delete(key);
      return null;
    }
    this.entries.delete(key);
    this.entries.set(key, entry);
    return cloneDecision(entry.decision);
  }

  put(key: string, decision: Decision, ttlMs?: number): void {
    let effectiveTtl = this.ttlMs;
    if (ttlMs !== undefined && ttlMs < effectiveTtl) {
      effectiveTtl = ttlMs;
    }
    if (this.entries.has(key)) {
      this.entries.delete(key);
    }
    const sessionId = decision.sessionId !== undefined ? decision.sessionId : null;
    const entry: CacheEntry = {
      decision: cloneDecision(decision),
      sessionId: sessionId,
      expiresAt: this.clock.now() + effectiveTtl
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

  invalidate(key: string): void {
    this.entries.delete(key);
  }

  invalidateSession(sessionId: string): void {
    const keys: string[] = [];
    this.entries.forEach((entry: CacheEntry, key: string): void => {
      if (entry.sessionId === sessionId) {
        keys.push(key);
      }
    });
    for (const key of keys) {
      this.entries.delete(key);
    }
  }

  clear(): void {
    this.entries.clear();
  }

  size(): number {
    return this.entries.size;
  }
}
