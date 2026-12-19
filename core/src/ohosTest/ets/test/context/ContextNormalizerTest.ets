import { describe, it, expect } from '@ohos/hypium';
import { ContextSnapshot } from '../../../../main/ets/api/ContextTypes';
import { CAMPUS_FENCE, FIXED_LAT, FIXED_PAGE, fixedReading } from '../fixtures/ContextSnapshotFixtures';
import { FakeClock } from '../fixtures/FakeClock';
import { T0 } from '../fixtures/SessionFixtures';
import { ContextNormalizer } from '../../../../main/ets/context/ContextNormalizer';

export default function contextNormalizerTest() {
  describe('ContextNormalizerTest', () => {
    it('normalizes_fixed_reading_to_snapshot_with_zero_risk', 0, async () => {
      const clock = new FakeClock(T0);
      const normalizer = new ContextNormalizer(clock);
      const snapshot = await normalizer.normalize('sq_a', 1, fixedReading(T0));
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
    });

    it('digest_is_stable_and_snapshot_hides_raw_coordinates', 0, async () => {
      const clock = new FakeClock(T0);
      const normalizer = new ContextNormalizer(clock);
      const reading = fixedReading(T0);
      const first = await normalizer.normalize('sq_a', 1, reading);
      const second = await normalizer.normalize('sq_a', 2, reading);
      expect(first.snapshotId).assertEqual('sq_a#1');
      expect(second.snapshotId).assertEqual('sq_a#2');
      expect(second.locationDigest).assertEqual(first.locationDigest);
      expect(second.rawHash).assertEqual(first.rawHash);
      expect((first.locationDigest as string).length).assertEqual(64);
      expect(first.rawHash).assertEqual(second.rawHash);
      expect(first.locationDigest !== first.rawHash).assertTrue();
      const text = JSON.stringify(first);
      expect(text.indexOf('31.937')).assertEqual(-1);
      expect(text.indexOf('118.793')).assertEqual(-1);
      expect(text.indexOf('latitude')).assertEqual(-1);
      expect(text.indexOf('longitude')).assertEqual(-1);
    });

    it('different_coordinates_change_location_digest', 0, async () => {
      const clock = new FakeClock(T0);
      const normalizer = new ContextNormalizer(clock);
      const base = await normalizer.normalize('sq_a', 1, fixedReading(T0));
      const moved = fixedReading(T0);
      moved.latitude = FIXED_LAT + 0.001;
      const other = await normalizer.normalize('sq_a', 1, moved);
      expect(other.locationDigest !== base.locationDigest).assertTrue();
      expect(other.rawHash !== base.rawHash).assertTrue();
      expect(other.riskScore).assertEqual(0);
    });

    it('rises_risk_for_foreground_with_screen_locked', 0, async () => {
      const clock = new FakeClock(T0);
      const normalizer = new ContextNormalizer(clock);
      const reading = fixedReading(T0);
      reading.screenLocked = true;
      const snapshot = await normalizer.normalize('sq_a', 1, reading);
      expect(snapshot.riskScore).assertEqual(15);
    });

    it('rises_risk_for_background_with_page', 0, async () => {
      const clock = new FakeClock(T0);
      const normalizer = new ContextNormalizer(clock);
      const reading = fixedReading(T0);
      reading.foreground = false;
      const snapshot = await normalizer.normalize('sq_a', 1, reading);
      expect(snapshot.riskScore).assertEqual(10);
    });

    it('rises_risk_for_time_skew_between_source_and_clock', 0, async () => {
      const clock = new FakeClock(T0);
      const normalizer = new ContextNormalizer(clock);
      const reading = fixedReading(T0 + 120000);
      const snapshot = await normalizer.normalize('sq_a', 1, reading);
      expect(snapshot.riskScore).assertEqual(20);
      expect(snapshot.now).assertEqual(T0 + 120000);
    });

    it('rises_risk_for_geofence_with_coarse_precision', 0, async () => {
      const clock = new FakeClock(T0);
      const normalizer = new ContextNormalizer(clock);
      const reading = fixedReading(T0);
      reading.precision = 'coarse';
      const snapshot = await normalizer.normalize('sq_a', 1, reading);
      expect(snapshot.riskScore).assertEqual(10);
      expect(snapshot.precision).assertEqual('coarse');
    });

    it('drops_out_of_range_location_and_flags_risk', 0, async () => {
      const clock = new FakeClock(T0);
      const normalizer = new ContextNormalizer(clock);
      const reading = fixedReading(T0);
      reading.latitude = 95;
      reading.geofenceId = undefined;
      reading.precision = undefined;
      const snapshot = await normalizer.normalize('sq_a', 1, reading);
      expect(snapshot.riskScore).assertEqual(20);
      expect(snapshot.locationDigest === undefined).assertTrue();
      expect(snapshot.precision === undefined).assertTrue();
      const text = JSON.stringify(snapshot);
      expect(text.indexOf('latitude')).assertEqual(-1);
      expect(text.indexOf('longitude')).assertEqual(-1);
    });

    it('treats_negative_biometric_age_as_unavailable', 0, async () => {
      const clock = new FakeClock(T0);
      const normalizer = new ContextNormalizer(clock);
      const reading = fixedReading(T0);
      reading.biometricAgeSec = -5;
      const snapshot = await normalizer.normalize('sq_a', 1, reading);
      expect(snapshot.riskScore).assertEqual(10);
      expect(snapshot.biometricAgeSec === undefined).assertTrue();
    });

    it('flags_geofence_without_location_reading', 0, async () => {
      const clock = new FakeClock(T0);
      const normalizer = new ContextNormalizer(clock);
      const reading = fixedReading(T0);
      reading.latitude = undefined;
      reading.longitude = undefined;
      reading.precision = undefined;
      const snapshot = await normalizer.normalize('sq_a', 1, reading);
      expect(snapshot.riskScore).assertEqual(35);
      expect(snapshot.locationDigest === undefined).assertTrue();
      expect(snapshot.geofenceId).assertEqual(CAMPUS_FENCE);
    });
  });
}
