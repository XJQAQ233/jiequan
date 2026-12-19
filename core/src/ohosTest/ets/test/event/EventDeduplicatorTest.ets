import { describe, it, expect } from '@ohos/hypium';
import { EventType } from '../../../../main/ets/api/EventTypes';
import { EventDeduplicator } from '../../../../main/ets/event/EventDeduplicator';
import { contextEvent } from '../fixtures/EventScripts';
import { T0 } from '../fixtures/SessionFixtures';

export default function eventDeduplicatorTest() {
  describe('EventDeduplicatorTest', () => {
    it('accepts_first_event_and_drops_duplicate_in_same_bucket', 0, () => {
      const dedup = new EventDeduplicator(5000);
      expect(dedup.accept(contextEvent(EventType.APP_BACKGROUND, 'app.a', T0))).assertTrue();
      expect(dedup.accept(contextEvent(EventType.APP_BACKGROUND, 'app.a', T0 + 1))).assertFalse();
      expect(dedup.accept(contextEvent(EventType.APP_BACKGROUND, 'app.a', T0 + 4999))).assertFalse();
    });

    it('accepts_event_in_next_window_bucket', 0, () => {
      const dedup = new EventDeduplicator(5000);
      expect(dedup.accept(contextEvent(EventType.APP_BACKGROUND, 'app.a', T0))).assertTrue();
      expect(dedup.accept(contextEvent(EventType.APP_BACKGROUND, 'app.a', T0 + 5000))).assertTrue();
      expect(dedup.accept(contextEvent(EventType.APP_BACKGROUND, 'app.a', T0 + 9999))).assertFalse();
    });

    it('distinguishes_event_type_and_app', 0, () => {
      const dedup = new EventDeduplicator(5000);
      expect(dedup.accept(contextEvent(EventType.APP_BACKGROUND, 'app.a', T0))).assertTrue();
      expect(dedup.accept(contextEvent(EventType.APP_FOREGROUND, 'app.a', T0))).assertTrue();
      expect(dedup.accept(contextEvent(EventType.APP_BACKGROUND, 'app.b', T0))).assertTrue();
      expect(dedup.accept(contextEvent(EventType.GEOFENCE_EXIT, 'app.a', T0, 'nuaa_campus'))).assertTrue();
      expect(dedup.accept(contextEvent(EventType.GEOFENCE_EXIT, 'app.a', T0 + 100, 'lab_demo'))).assertFalse();
    });

    it('rejects_late_event_from_older_bucket_then_accepts_newer', 0, () => {
      const dedup = new EventDeduplicator(5000);
      expect(dedup.accept(contextEvent(EventType.APP_BACKGROUND, 'app.a', T0 + 10000))).assertTrue();
      expect(dedup.accept(contextEvent(EventType.APP_BACKGROUND, 'app.a', T0 + 1000))).assertFalse();
      expect(dedup.accept(contextEvent(EventType.APP_BACKGROUND, 'app.a', T0 + 15000))).assertTrue();
    });
  });
}
