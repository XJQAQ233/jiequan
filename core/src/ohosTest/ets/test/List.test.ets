import sessionStateMachineTest from './session/SessionStateMachineTest';
import sessionQueueTest from './session/SessionQueueTest';
import sessionManagerTest from './session/SessionManagerTest';
import eventDeduplicatorTest from './event/EventDeduplicatorTest';
import eventQueueTest from './event/EventQueueTest';
import eventRulesTest from './event/EventRulesTest';
import eventBusTest from './event/EventBusTest';

export default function testsuite() {
  sessionStateMachineTest();
  sessionQueueTest();
  sessionManagerTest();
  eventDeduplicatorTest();
  eventQueueTest();
  eventRulesTest();
  eventBusTest();
}
