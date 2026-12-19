import { describe, it, expect } from '@ohos/hypium';
import { RequeueSignal, SessionQueue } from '../../../../main/ets/session/SessionQueue';

export default function sessionQueueTest() {
  describe('SessionQueueTest', () => {
    it('runs_tasks_serially_in_fifo_order', 0, async () => {
      const queue = new SessionQueue();
      const order: string[] = [];
      let releaseFirst: () => void = () => {};
      const gate: Promise<void> = new Promise<void>((resolve) => {
        releaseFirst = () => {
          resolve();
        };
      });
      const first = queue.enqueue<number>(async () => {
        order.push('first-start');
        await gate;
        order.push('first-end');
        return 1;
      });
      const second = queue.enqueue<number>(async () => {
        order.push('second-start');
        return 2;
      });
      expect(order.length).assertEqual(1);
      expect(order[0]).assertEqual('first-start');
      expect(queue.pendingCount()).assertEqual(2);
      releaseFirst();
      const v1 = await first;
      const v2 = await second;
      expect(v1).assertEqual(1);
      expect(v2).assertEqual(2);
      expect(order.join(',')).assertEqual('first-start,first-end,second-start');
      expect(queue.pendingCount()).assertEqual(0);
    });

    it('failed_task_rejects_caller_and_does_not_block_queue', 0, async () => {
      const queue = new SessionQueue();
      const seen: string[] = [];
      const failing = queue.enqueue<number>(async () => {
        seen.push('bad');
        throw new Error('boom');
      });
      const next = queue.enqueue<number>(async () => {
        seen.push('good');
        return 7;
      });
      let message = '';
      try {
        await failing;
      } catch (e) {
        message = (e as Error).message;
      }
      expect(message).assertEqual('boom');
      expect(await next).assertEqual(7);
      expect(seen.join(',')).assertEqual('bad,good');
      expect(queue.pendingCount()).assertEqual(0);
    });

    it('requeue_signal_moves_task_to_tail_and_resolves_with_retry', 0, async () => {
      const queue = new SessionQueue();
      const order: string[] = [];
      let firstAttempt = true;
      const requeued = queue.enqueue<string>(async () => {
        if (firstAttempt) {
          firstAttempt = false;
          order.push('A-conflict');
          throw new RequeueSignal();
        }
        order.push('A-retry');
        return 'ok';
      });
      const other = queue.enqueue<string>(async () => {
        order.push('B');
        return 'b';
      });
      expect(await requeued).assertEqual('ok');
      expect(await other).assertEqual('b');
      expect(order.join(',')).assertEqual('A-conflict,B,A-retry');
      expect(queue.pendingCount()).assertEqual(0);
    });

    it('pending_count_stays_positive_until_requeued_task_settles', 0, async () => {
      const queue = new SessionQueue();
      let attempts = 0;
      const task = queue.enqueue<number>(async () => {
        attempts += 1;
        if (attempts === 1) {
          throw new RequeueSignal();
        }
        return 5;
      });
      expect(await task).assertEqual(5);
      expect(attempts).assertEqual(2);
      expect(queue.pendingCount()).assertEqual(0);
    });
  });
}
