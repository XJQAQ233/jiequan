import sessionStateMachineTest from './session/SessionStateMachineTest';
import sessionQueueTest from './session/SessionQueueTest';
import sessionManagerTest from './session/SessionManagerTest';
import repositoryImplTest from './session/RepositoryImplTest';
import eventDeduplicatorTest from './event/EventDeduplicatorTest';
import eventQueueTest from './event/EventQueueTest';
import eventRulesTest from './event/EventRulesTest';
import eventBusTest from './event/EventBusTest';
import contextNormalizerTest from './context/ContextNormalizerTest';
import snapshotCacheTest from './context/SnapshotCacheTest';
import contextServiceTest from './context/ContextServiceTest';
import demoCoreContainerTest from './demo/DemoCoreContainerTest';
import fakeServicesTest from './fixtures/FakeServicesTest';

export default function testsuite() {
  sessionStateMachineTest();
  sessionQueueTest();
  sessionManagerTest();
  repositoryImplTest();
  eventDeduplicatorTest();
  eventQueueTest();
  eventRulesTest();
  eventBusTest();
  contextNormalizerTest();
  snapshotCacheTest();
  contextServiceTest();
  demoCoreContainerTest();
  fakeServicesTest();
}
