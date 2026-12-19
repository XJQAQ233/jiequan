import { describe, it, expect } from '@ohos/hypium';
import { ContextSnapshot } from '../../../../main/ets/api/ContextTypes';
import { SnapshotCache } from '../../../../main/ets/context/SnapshotCache';
import { snapshotStub } from '../fixtures/ContextSnapshotFixtures';
import { FakeClock } from '../fixtures/FakeClock';
import { T0 } from '../fixtures/SessionFixtures';

export default function snapshotCacheTest() {
  describe('SnapshotCacheTest', () => {
    it('returns_cached_snapshot_within_ttl_and_drops_after_500ms', 0, () => {
      const clock = new FakeClock(T0);
      const cache = new SnapshotCache(clock, 500, 10);
      cache.put(snapshotStub('sq_a', T0));
      clock.set(T0 + 499);
      const hit = cache.get('sq_a');
      expect(hit !== null).assertTrue();
      if (hit !== null) {
        expect(hit.sessionId).assertEqual('sq_a');
      }
      clock.set(T0 + 500);
      expect(cache.get('sq_a')).assertNull();
      expect(cache.size()).assertEqual(0);
    });

    it('evicts_least_recently_used_when_capacity_exceeded', 0, () => {
      const clock = new FakeClock(T0);
      const cache = new SnapshotCache(clock, 500, 2);
      cache.put(snapshotStub('sq_a', T0));
      cache.put(snapshotStub('sq_b', T0));
      const touched = cache.get('sq_a');
      expect(touched !== null).assertTrue();
      cache.put(snapshotStub('sq_c', T0));
      expect(cache.size()).assertEqual(2);
      expect(cache.get('sq_b')).assertNull();
      expect(cache.get('sq_a') !== null).assertTrue();
      expect(cache.get('sq_c') !== null).assertTrue();
    });

    it('put_same_session_replaces_entry_without_growing', 0, () => {
      const clock = new FakeClock(T0);
      const cache = new SnapshotCache(clock, 500, 2);
      cache.put(snapshotStub('sq_a', T0, 1));
      cache.put(snapshotStub('sq_a', T0, 2));
      expect(cache.size()).assertEqual(1);
      const hit = cache.get('sq_a');
      expect(hit !== null).assertTrue();
      if (hit !== null) {
        expect(hit.snapshotId).assertEqual('sq_a#2');
      }
    });

    it('invalidate_removes_only_target_session', 0, () => {
      const clock = new FakeClock(T0);
      const cache = new SnapshotCache(clock, 500, 10);
      cache.put(snapshotStub('sq_a', T0));
      cache.put(snapshotStub('sq_b', T0));
      cache.invalidate('sq_a');
      expect(cache.get('sq_a')).assertNull();
      const other: ContextSnapshot | null = cache.get('sq_b');
      expect(other !== null).assertTrue();
      cache.clear();
      expect(cache.size()).assertEqual(0);
      expect(cache.get('sq_b')).assertNull();
    });
  });
}
