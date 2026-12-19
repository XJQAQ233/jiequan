import sessionStateMachineTest from './session/SessionStateMachineTest';
import sessionQueueTest from './session/SessionQueueTest';
import sessionManagerTest from './session/SessionManagerTest';

export default function testsuite() {
  sessionStateMachineTest();
  sessionQueueTest();
  sessionManagerTest();
}
