import { describe, it, expect } from '@ohos/hypium';
import { Decision, ReasonCode } from '@jiequan/core';
import { DecisionCache } from '../../../main/ets/DecisionCache';
import { SdkClock } from './fixtures/SdkTestFakes';

function allowWithSession(sessionId: string | null, message: string = '允许访问'): Decision {
  const decision: Decision = {
    result: 'ALLOW',
    reasonCode: null,
    message: message
  };
  if (sessionId !== null) {
    decision.sessionId = sessionId;
  }
  return decision;
}

export default function decisionCacheTest() {
  describe('DecisionCacheTest', () => {
    it('returns_cached_decision_within_ttl_and_expires_after', 0, () => {
      const clock = new SdkClock(1000);
      const cache = new DecisionCache(clock, 1000, 500);
      cache.put('com.demo|loc', allowWithSession('sq_1'));
      expect(cache.size()).assertEqual(1);
      clock.advance(999);
      const hit = cache.get('com.demo|loc');
      expect(hit !== null).assertTrue();
      if (hit !== null) {
        expect(hit.result).assertEqual('ALLOW');
        expect(hit.sessionId).assertEqual('sq_1');
      }
      clock.advance(1);
      expect(cache.get('com.demo|loc') === null).assertTrue();
      expect(cache.size()).assertEqual(0);
    });

    it('put_same_key_replaces_existing_entry', 0, () => {
      const clock = new SdkClock(1000);
      const cache = new DecisionCache(clock, 1000, 500);
      cache.put('k', allowWithSession('sq_1', '第一次'));
      cache.put('k', allowWithSession('sq_2', '第二次'));
      expect(cache.size()).assertEqual(1);
      const hit = cache.get('k');
      expect(hit !== null).assertTrue();
      if (hit !== null) {
        expect(hit.sessionId).assertEqual('sq_2');
        expect(hit.message).assertEqual('第二次');
      }
    });

    it('evicts_least_recently_used_when_capacity_exceeded', 0, () => {
      const clock = new SdkClock(1000);
      const cache = new DecisionCache(clock, 1000, 2);
      cache.put('a', allowWithSession('sq_a'));
      cache.put('b', allowWithSession('sq_b'));
      const refreshed = cache.get('a');
      expect(refreshed !== null).assertTrue();
      cache.put('c', allowWithSession('sq_c'));
      expect(cache.size()).assertEqual(2);
      expect(cache.get('b') === null).assertTrue();
      expect(cache.get('a') !== null).assertTrue();
      expect(cache.get('c') !== null).assertTrue();
    });

    it('invalidate_session_removes_only_matching_entries', 0, () => {
      const clock = new SdkClock(1000);
      const cache = new DecisionCache(clock, 1000, 500);
      cache.put('k1', allowWithSession('sq_1'));
      cache.put('k2', allowWithSession('sq_2'));
      cache.put('k3', allowWithSession(null));
      cache.invalidateSession('sq_1');
      expect(cache.get('k1') === null).assertTrue();
      expect(cache.get('k2') !== null).assertTrue();
      expect(cache.get('k3') !== null).assertTrue();
      expect(cache.size()).assertEqual(2);
    });

    it('put_respects_shorter_ttl_override', 0, () => {
      const clock = new SdkClock(1000);
      const cache = new DecisionCache(clock, 1000, 500);
      cache.put('k', allowWithSession('sq_1'), 200);
      clock.advance(199);
      expect(cache.get('k') !== null).assertTrue();
      clock.advance(1);
      expect(cache.get('k') === null).assertTrue();
    });

    it('invalidate_and_clear_remove_entries', 0, () => {
      const clock = new SdkClock(1000);
      const cache = new DecisionCache(clock, 1000, 500);
      cache.put('k1', allowWithSession('sq_1'));
      cache.put('k2', allowWithSession('sq_2'));
      cache.invalidate('k1');
      expect(cache.get('k1') === null).assertTrue();
      expect(cache.size()).assertEqual(1);
      cache.clear();
      expect(cache.size()).assertEqual(0);
      expect(cache.get('k2') === null).assertTrue();
    });
  });
}
