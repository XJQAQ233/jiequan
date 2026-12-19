import { describe, it, expect } from '@ohos/hypium';
import { EventQueue } from '../../../../main/ets/event/EventQueue';

export default function eventQueueTest() {
  describe('EventQueueTest', () => {
    it('processes_events_serially_in_fifo_order', 0, async () => {
      const queue = new EventQueue();
      const order: string[] = [];
      let releaseFirst: () => void = () => {};
      const gate: Promise<void> = new Promise<void>((resolve) => {
        releaseFirst = () => {
          resolve();
        };
      });
      const p1 = queue.enqueue(async (): Promise<void> => {
        order.push('first-start');
        await gate;
        order.push('first-end');
      });
      const p2 = queue.enqueue(async (): Promise<void> => {
        order.push('second');
      });
      expect(order.length).assertEqual(1);
      expect(queue.pendingCount()).assertEqual(2);
      releaseFirst();
      await p1;
      await p2;
      expect(order.join(',')).assertEqual('first-start,first-end,second');
      expect(queue.pendingCount()).assertEqual(0);
    });

    it('isolates_failure_and_continues_with_next_event', 0, async () => {
      const queue = new EventQueue();
      const seen: string[] = [];
      const bad = queue.enqueue(async (): Promise<void> => {
        seen.push('bad');
        throw new Error('event failed');
      });
      const good = queue.enqueue(async (): Promise<void> => {
        seen.push('good');
      });
      let message = '';
      try {
        await bad;
      } catch (e) {
        message = (e as Error).message;
      }
      expect(message).assertEqual('event failed');
      await good;
      expect(seen.join(',')).assertEqual('bad,good');
      expect(queue.pendingCount()).assertEqual(0);
    });
  });
}
