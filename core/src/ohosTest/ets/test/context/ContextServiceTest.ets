import { describe, it, expect } from '@ohos/hypium';
import { ContextSnapshot } from '../../../../main/ets/api/ContextTypes';
import { ContextProvider } from '../../../../main/ets/context/ContextProvider';
import { ContextService } from '../../../../main/ets/context/ContextService';
import {
  CAMPUS_FENCE,
  ContextFixture,
  FailingContextProvider,
  FIXED_PAGE,
  newContextFixture
} from '../fixtures/ContextSnapshotFixtures';
import { T0 } from '../fixtures/SessionFixtures';

export default function contextServiceTest() {
  describe('ContextServiceTest', () => {
    it('samples_fixed_context_without_raw_coordinates', 0, async () => {
      const fx = newContextFixture();
      const snapshot = await fx.service.snapshot('sq_a');
      expect(snapshot.snapshotId).assertEqual('sq_a#1');
      expect(snapshot.sessionId).assertEqual('sq_a');
      expect(snapshot.foreground).assertTrue();
      expect(snapshot.page).assertEqual(FIXED_PAGE);
      expect(snapshot.now).assertEqual(T0);
      expect(snapshot.geofenceId).assertEqual(CAMPUS_FENCE);
      expect(snapshot.precision).assertEqual('fine');
      expect(snapshot.network).assertEqual('wifi');
      expect(snapshot.screenLocked).assertFalse();
      expect(snapshot.biometricAgeSec).assertEqual(60);
      expect(snapshot.riskScore).assertEqual(0);
      expect(snapshot.createdAt).assertEqual(T0);
      expect(snapshot.locationDigest !== undefined).assertTrue();
      expect(snapshot.rawHash.length).assertEqual(64);
      const text = JSON.stringify(snapshot);
      expect(text.indexOf('31.937')).assertEqual(-1);
      expect(text.indexOf('118.793')).assertEqual(-1);
      expect(text.indexOf('latitude')).assertEqual(-1);
      expect(text.indexOf('longitude')).assertEqual(-1);
    });

    it('hits_cache_within_500ms_and_recollects_after_expiry', 0, async () => {
      const fx = newContextFixture();
      const first = await fx.service.snapshot('sq_a');
      expect(first.snapshotId).assertEqual('sq_a#1');
      expect(first.foreground).assertTrue();
      fx.foreground.setForeground(false);
      fx.clock.set(T0 + 499);
      const cached = await fx.service.snapshot('sq_a');
      expect(cached.snapshotId).assertEqual('sq_a#1');
      expect(cached.foreground).assertTrue();
      fx.clock.set(T0 + 500);
      const fresh = await fx.service.snapshot('sq_a');
      expect(fresh.snapshotId).assertEqual('sq_a#2');
      expect(fresh.foreground).assertFalse();
      expect(fresh.page === undefined).assertTrue();
      expect(fresh.createdAt).assertEqual(T0 + 500);
    });

    it('snapshot_id_uses_session_id_and_per_session_sequence', 0, async () => {
      const fx = newContextFixture();
      const a1 = await fx.service.snapshot('sq_a');
      expect(a1.snapshotId).assertEqual('sq_a#1');
      fx.clock.advance(500);
      const a2 = await fx.service.snapshot('sq_a');
      expect(a2.snapshotId).assertEqual('sq_a#2');
      const b1 = await fx.service.snapshot('sq_b');
      expect(b1.snapshotId).assertEqual('sq_b#1');
    });

    it('missing_location_and_network_are_flagged_unavailable_with_higher_risk', 0, async () => {
      const fx = newContextFixture();
      fx.location.setUnavailable();
      fx.network.setUnavailable();
      const snapshot = await fx.service.snapshot('sq_a');
      expect(snapshot.network === undefined).assertTrue();
      expect(snapshot.precision === undefined).assertTrue();
      expect(snapshot.locationDigest === undefined).assertTrue();
      expect(snapshot.geofenceId).assertEqual(CAMPUS_FENCE);
      expect(snapshot.riskScore).assertEqual(50);
    });

    it('all_context_missing_returns_conservative_snapshot', 0, async () => {
      const fx = newContextFixture();
      const service = new ContextService([], fx.normalizer, fx.cache);
      const snapshot = await service.snapshot('sq_x');
      expect(snapshot.snapshotId).assertEqual('sq_x#1');
      expect(snapshot.foreground === undefined).assertTrue();
      expect(snapshot.now === undefined).assertTrue();
      expect(snapshot.geofenceId === undefined).assertTrue();
      expect(snapshot.network === undefined).assertTrue();
      expect(snapshot.screenLocked === undefined).assertTrue();
      expect(snapshot.biometricAgeSec === undefined).assertTrue();
      expect(snapshot.locationDigest === undefined).assertTrue();
      expect(snapshot.riskScore).assertEqual(80);
      expect(snapshot.rawHash.length).assertEqual(64);
    });

    it('failing_provider_is_unavailable_and_other_providers_still_collected', 0, async () => {
      const fx = newContextFixture();
      const providers: ContextProvider[] = [new FailingContextProvider(), fx.foreground];
      const service = new ContextService(providers, fx.normalizer, fx.cache);
      const snapshot: ContextSnapshot = await service.snapshot('sq_a');
      expect(snapshot.foreground).assertTrue();
      expect(snapshot.page).assertEqual(FIXED_PAGE);
      expect(snapshot.now === undefined).assertTrue();
      expect(snapshot.network === undefined).assertTrue();
      expect(snapshot.riskScore).assertEqual(60);
    });
  });
}
