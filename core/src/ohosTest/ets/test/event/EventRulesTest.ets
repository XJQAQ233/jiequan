import { describe, it, expect } from '@ohos/hypium';
import { ReasonCode } from '../../../../main/ets/api/CommonTypes';
import { EventType } from '../../../../main/ets/api/EventTypes';
import { SessionState } from '../../../../main/ets/api/SessionTypes';
import { DEMO_APP, HOUR, LOCATION, request, T0 } from '../fixtures/SessionFixtures';
import { campusTourScript, contextEvent, EventFixture, runScript } from '../fixtures/EventScripts';

const CAMERA = 'ohos.permission.CAMERA';
const OTHER_APP = 'com.nuaa.other';

export default function eventRulesTest() {
  describe('EventRulesTest', () => {
    it('background_grace_suspends_active_sessions_after_30s', 0, async () => {
      const fx = new EventFixture(T0);
      const loc = await fx.sessions.manager.createOrRenew(request(DEMO_APP, LOCATION, HOUR));
      const cam = await fx.sessions.manager.createOrRenew(request(DEMO_APP, CAMERA, HOUR));
      await fx.bus.publish(contextEvent(EventType.APP_BACKGROUND, DEMO_APP, T0));
      expect(fx.changes.length).assertEqual(0);
      fx.clock.set(T0 + 29999);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 29999));
      expect(fx.changes.length).assertEqual(0);
      fx.clock.set(T0 + 30000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 30000));
      expect(fx.changes.length).assertEqual(2);
      expect(fx.changes[0].state).assertEqual(SessionState.SUSPENDED);
      expect(fx.changes[1].state).assertEqual(SessionState.SUSPENDED);
      const locView = await fx.sessions.manager.get(loc.sessionId);
      const camView = await fx.sessions.manager.get(cam.sessionId);
      expect(locView !== null).assertTrue();
      if (locView !== null) {
        expect(locView.state).assertEqual(SessionState.SUSPENDED);
      }
      expect(camView !== null).assertTrue();
      if (camView !== null) {
        expect(camView.state).assertEqual(SessionState.SUSPENDED);
      }
      fx.clock.set(T0 + 40000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 40000));
      expect(fx.changes.length).assertEqual(2);
    });

    it('foreground_cancels_pending_suspend', 0, async () => {
      const fx = new EventFixture(T0);
      const loc = await fx.sessions.manager.createOrRenew(request(DEMO_APP, LOCATION, HOUR));
      await fx.bus.publish(contextEvent(EventType.APP_BACKGROUND, DEMO_APP, T0));
      fx.clock.set(T0 + 10000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 10000));
      fx.clock.set(T0 + 20000);
      await fx.bus.publish(contextEvent(EventType.APP_FOREGROUND, DEMO_APP, T0 + 20000));
      fx.clock.set(T0 + 40000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 40000));
      expect(fx.changes.length).assertEqual(0);
      const view = await fx.sessions.manager.get(loc.sessionId);
      expect(view !== null).assertTrue();
      if (view !== null) {
        expect(view.state).assertEqual(SessionState.ACTIVE);
      }
    });

    it('foreground_resumes_suspended_session_with_frozen_ttl', 0, async () => {
      const fx = new EventFixture(T0);
      const loc = await fx.sessions.manager.createOrRenew(request(DEMO_APP, LOCATION, HOUR));
      await fx.bus.publish(contextEvent(EventType.APP_BACKGROUND, DEMO_APP, T0));
      fx.clock.set(T0 + 30000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 30000));
      expect(fx.changes.length).assertEqual(1);
      fx.clock.set(T0 + 45000);
      await fx.bus.publish(contextEvent(EventType.APP_FOREGROUND, DEMO_APP, T0 + 45000));
      expect(fx.changes.length).assertEqual(2);
      expect(fx.changes[0].state).assertEqual(SessionState.SUSPENDED);
      expect(fx.changes[1].state).assertEqual(SessionState.ACTIVE);
      expect(fx.changes[1].reason).assertNull();
      const view = await fx.sessions.manager.get(loc.sessionId);
      expect(view !== null).assertTrue();
      if (view !== null) {
        expect(view.state).assertEqual(SessionState.ACTIVE);
        expect(view.expireAt).assertEqual(T0 + 45000 + HOUR - 30000);
      }
    });

    it('geofence_exit_hysteresis_revokes_location_session_after_60s', 0, async () => {
      const fx = new EventFixture(T0);
      const loc = await fx.sessions.manager.createOrRenew(request(DEMO_APP, LOCATION, HOUR));
      const cam = await fx.sessions.manager.createOrRenew(request(DEMO_APP, CAMERA, HOUR));
      await fx.bus.publish(contextEvent(EventType.GEOFENCE_EXIT, DEMO_APP, T0, 'nuaa_campus'));
      fx.clock.set(T0 + 59999);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 59999));
      expect(fx.changes.length).assertEqual(0);
      const before = await fx.sessions.manager.get(loc.sessionId);
      expect(before !== null).assertTrue();
      if (before !== null) {
        expect(before.state).assertEqual(SessionState.ACTIVE);
      }
      fx.clock.set(T0 + 60000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 60000));
      expect(fx.changes.length).assertEqual(1);
      expect(fx.changes[0].sessionId).assertEqual(loc.sessionId);
      expect(fx.changes[0].state).assertEqual(SessionState.REVOKED);
      expect(fx.changes[0].reason).assertEqual(ReasonCode.CONTEXT_LOST);
      const locAfter = await fx.sessions.manager.get(loc.sessionId);
      const camAfter = await fx.sessions.manager.get(cam.sessionId);
      expect(locAfter !== null).assertTrue();
      if (locAfter !== null) {
        expect(locAfter.state).assertEqual(SessionState.REVOKED);
      }
      expect(camAfter !== null).assertTrue();
      if (camAfter !== null) {
        expect(camAfter.state).assertEqual(SessionState.ACTIVE);
      }
    });

    it('geofence_enter_within_hysteresis_cancels_revoke', 0, async () => {
      const fx = new EventFixture(T0);
      const loc = await fx.sessions.manager.createOrRenew(request(DEMO_APP, LOCATION, HOUR));
      await fx.bus.publish(contextEvent(EventType.GEOFENCE_EXIT, DEMO_APP, T0, 'nuaa_campus'));
      fx.clock.set(T0 + 30000);
      await fx.bus.publish(contextEvent(EventType.GEOFENCE_ENTER, DEMO_APP, T0 + 30000, 'nuaa_campus'));
      fx.clock.set(T0 + 90000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 90000));
      expect(fx.changes.length).assertEqual(0);
      const view = await fx.sessions.manager.get(loc.sessionId);
      expect(view !== null).assertTrue();
      if (view !== null) {
        expect(view.state).assertEqual(SessionState.ACTIVE);
      }
    });

    it('pause_beyond_limit_revokes_with_session_expired', 0, async () => {
      const fx = new EventFixture(T0);
      const loc = await fx.sessions.manager.createOrRenew(request(DEMO_APP, LOCATION, HOUR));
      await fx.bus.publish(contextEvent(EventType.APP_BACKGROUND, DEMO_APP, T0));
      fx.clock.set(T0 + 30000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 30000));
      expect(fx.changes.length).assertEqual(1);
      fx.clock.set(T0 + 629000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 629000));
      expect(fx.changes.length).assertEqual(1);
      const paused = await fx.sessions.manager.get(loc.sessionId);
      expect(paused !== null).assertTrue();
      if (paused !== null) {
        expect(paused.state).assertEqual(SessionState.SUSPENDED);
      }
      fx.clock.set(T0 + 630000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 630000));
      expect(fx.changes.length).assertEqual(2);
      expect(fx.changes[1].state).assertEqual(SessionState.REVOKED);
      expect(fx.changes[1].reason).assertEqual(ReasonCode.SESSION_EXPIRED);
    });

    it('timeout_degrades_at_30min_and_expires_at_60min', 0, async () => {
      const fx = new EventFixture(T0);
      const loc = await fx.sessions.manager.createOrRenew(request(DEMO_APP, LOCATION, HOUR));
      fx.clock.set(T0 + 1799000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 1799000));
      expect(fx.changes.length).assertEqual(0);
      const early = await fx.sessions.manager.get(loc.sessionId);
      expect(early !== null).assertTrue();
      if (early !== null) {
        expect(early.state).assertEqual(SessionState.ACTIVE);
      }
      fx.clock.set(T0 + 1800000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 1800000));
      expect(fx.changes.length).assertEqual(1);
      expect(fx.changes[0].state).assertEqual(SessionState.DEGRADED);
      expect(fx.changes[0].reason).assertEqual(ReasonCode.DEGRADE_APPLIED);
      fx.clock.set(T0 + 3599000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 3599000));
      expect(fx.changes.length).assertEqual(1);
      const degraded = await fx.sessions.manager.get(loc.sessionId);
      expect(degraded !== null).assertTrue();
      if (degraded !== null) {
        expect(degraded.state).assertEqual(SessionState.DEGRADED);
      }
      fx.clock.set(T0 + 3600000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 3600000));
      expect(fx.changes.length).assertEqual(2);
      expect(fx.changes[1].state).assertEqual(SessionState.REVOKED);
      expect(fx.changes[1].reason).assertEqual(ReasonCode.SESSION_EXPIRED);
    });

    it('repeated_geofence_exit_keeps_first_exit_time', 0, async () => {
      const fx = new EventFixture(T0);
      const loc = await fx.sessions.manager.createOrRenew(request(DEMO_APP, LOCATION, HOUR));
      await fx.bus.publish(contextEvent(EventType.GEOFENCE_EXIT, DEMO_APP, T0, 'nuaa_campus'));
      await fx.bus.publish(contextEvent(EventType.GEOFENCE_EXIT, DEMO_APP, T0 + 3000, 'nuaa_campus'));
      await fx.bus.publish(contextEvent(EventType.GEOFENCE_EXIT, DEMO_APP, T0 + 6000, 'nuaa_campus'));
      fx.clock.set(T0 + 60000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, DEMO_APP, T0 + 60000));
      expect(fx.changes.length).assertEqual(1);
      expect(fx.changes[0].state).assertEqual(SessionState.REVOKED);
      expect(fx.changes[0].reason).assertEqual(ReasonCode.CONTEXT_LOST);
      const view = await fx.sessions.manager.get(loc.sessionId);
      expect(view !== null).assertTrue();
      if (view !== null) {
        expect(view.state).assertEqual(SessionState.REVOKED);
      }
    });

    it('events_for_other_app_do_not_touch_sessions', 0, async () => {
      const fx = new EventFixture(T0);
      const loc = await fx.sessions.manager.createOrRenew(request(DEMO_APP, LOCATION, HOUR));
      await fx.bus.publish(contextEvent(EventType.APP_BACKGROUND, OTHER_APP, T0));
      fx.clock.set(T0 + 35000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, OTHER_APP, T0 + 35000));
      await fx.bus.publish(contextEvent(EventType.GEOFENCE_EXIT, OTHER_APP, T0 + 35000, 'nuaa_campus'));
      fx.clock.set(T0 + 100000);
      await fx.bus.publish(contextEvent(EventType.TIMEOUT, OTHER_APP, T0 + 100000));
      expect(fx.changes.length).assertEqual(0);
      const view = await fx.sessions.manager.get(loc.sessionId);
      expect(view !== null).assertTrue();
      if (view !== null) {
        expect(view.state).assertEqual(SessionState.ACTIVE);
      }
    });

    it('campus_tour_script_end_to_end', 0, async () => {
      const fx = new EventFixture(T0);
      await fx.sessions.manager.createOrRenew(request(DEMO_APP, LOCATION, HOUR));
      await runScript(fx.bus, fx.clock, campusTourScript(DEMO_APP, T0));
      expect(fx.changes.length).assertEqual(3);
      expect(fx.changes[0].state).assertEqual(SessionState.SUSPENDED);
      expect(fx.changes[1].state).assertEqual(SessionState.ACTIVE);
      expect(fx.changes[2].state).assertEqual(SessionState.REVOKED);
      expect(fx.changes[2].reason).assertEqual(ReasonCode.CONTEXT_LOST);
    });
  });
}
