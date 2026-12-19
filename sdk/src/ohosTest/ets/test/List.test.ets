import decisionCacheTest from './DecisionCacheTest';
import requestAssemblerTest from './RequestAssemblerTest';
import proxyClientTest from './ProxyClientTest';

export default function testsuite() {
  decisionCacheTest();
  requestAssemblerTest();
  proxyClientTest();
}
