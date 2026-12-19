import { describe, it, expect } from '@ohos/hypium';
import { ContextEvent, EventSubscription, EventType } from '../../../../main/ets/api/EventTypes';
import { contextEvent, EventFixture } from '../fixtures/EventScripts';
import { T0 } from '../fixtures/SessionFixtures';

export default function eventBusTest() {
  describe('EventBusTest', () => {
    it('publishes_to_general_and_type_subscribers_and_unsubscribe_stops', 0, async () => {
      const fx = new EventFixture(T0);
      const all: string[] = [];
      const backgrounds: string[] = [];
      const generalSub: EventSubscription = fx.bus.subscribe((event: ContextEvent): void => {
        all.push(event.type);
      });
      fx.bus.subscribeType(EventType.APP_BACKGROUND, (event: ContextEvent): void => {
        backgrounds.push(event.appId);
      });
      await fx.bus.publish(contextEvent(EventType.APP_FOREGROUND, 'app.a', T0));
      await fx.bus.publish(contextEvent(EventType.APP_BACKGROUND, 'app.a', T0 + 10000));
      expect(all.join(',')).assertEqual('APP_FOREGROUND,APP_BACKGROUND');
      expect(backgrounds.join(',')).assertEqual('app.a');
      generalSub.unsubscribe();
      await fx.bus.publish(contextEvent(EventType.GEOFENCE_ENTER, 'app.a', T0 + 20000));
      expect(all.length).assertEqual(2);
      expect(backgrounds.length).assertEqual(1);
    });

    it('drops_duplicate_event_in_same_window', 0, async () => {
      const fx = new EventFixture(T0);
      let calls = 0;
      fx.bus.subscribe((event: ContextEvent): void => {
        calls += 1;
      });
      await fx.bus.publish(contextEvent(EventType.APP_FOREGROUND, 'app.a', T0));
      await fx.bus.publish(contextEvent(EventType.APP_FOREGROUND, 'app.a', T0 + 1000));
      await fx.bus.publish(contextEvent(EventType.APP_FOREGROUND, 'app.a', T0 + 4999));
      expect(calls).assertEqual(1);
      await fx.bus.publish(contextEvent(EventType.APP_FOREGROUND, 'app.a', T0 + 5000));
      expect(calls).assertEqual(2);
      await fx.bus.publish(contextEvent(EventType.APP_BACKGROUND, 'app.a', T0 + 5000));
      expect(calls).assertEqual(3);
    });
  });
}
