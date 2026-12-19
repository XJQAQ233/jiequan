import { describe, it, expect } from '@ohos/hypium';
import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { ReasonCode } from '../../../../main/ets/api/CommonTypes';
import { ContextSnapshot } from '../../../../main/ets/api/ContextTypes';
import { SessionRecord, SessionState } from '../../../../main/ets/api/SessionTypes';
import { SessionRepositoryImpl } from '../../../../main/ets/session/SessionRepositoryImpl';
import { SnapshotRepositoryImpl } from '../../../../main/ets/session/SnapshotRepositoryImpl';

let dbSequence = 0;

const SESSION_DDL = 'CREATE TABLE IF NOT EXISTS permission_session (' +
  'session_id TEXT PRIMARY KEY, policy_id TEXT NOT NULL, app_id TEXT NOT NULL, ' +
  'permission TEXT NOT NULL, state INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL, ' +
  'expire_at INTEGER NOT NULL, revoke_reason TEXT, state_version INTEGER NOT NULL DEFAULT 0, ' +
  'CHECK (expire_at > created_at))';

const SNAPSHOT_DDL = 'CREATE TABLE IF NOT EXISTS context_snapshot (' +
  'snapshot_id TEXT PRIMARY KEY, session_id TEXT NOT NULL, foreground INTEGER, page TEXT, ' +
  'now_ms INTEGER, geofence_id TEXT, precision TEXT, network TEXT, screen_locked INTEGER, ' +
  'biometric_age_sec INTEGER, risk_score REAL NOT NULL, location_digest TEXT, ' +
  'raw_hash TEXT NOT NULL, created_at INTEGER NOT NULL)';

class RepoEnv {
  context: common.Context;
  dbName: string;
  store: relationalStore.RdbStore;
  sessions: SessionRepositoryImpl;
  snapshots: SnapshotRepositoryImpl;

  constructor(context: common.Context, dbName: string, store: relationalStore.RdbStore) {
    this.context = context;
    this.dbName = dbName;
    this.store = store;
    this.sessions = new SessionRepositoryImpl(store);
    this.snapshots = new SnapshotRepositoryImpl(store);
  }

  async close(): Promise<void> {
    await this.store.close();
    await relationalStore.deleteRdbStore(this.context, this.dbName);
  }
}

async function openRepoEnv(): Promise<RepoEnv> {
  dbSequence += 1;
  const name = 'part2_repo_test_' + dbSequence.toString() + '.db';
  const context: common.Context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext();
  // getAppContext 返回的包装对象缺少 stageMode 属性，RDB 会报 Illegal context，需转成 ApplicationContext
  const appContext: common.Context = context.getApplicationContext();
  const config: relationalStore.StoreConfig = {
    name: name,
    securityLevel: relationalStore.SecurityLevel.S1
  };
  const store = await relationalStore.getRdbStore(appContext, config);
  await store.executeSql(SESSION_DDL);
  await store.executeSql(SNAPSHOT_DDL);
  return new RepoEnv(appContext, name, store);
}

function sessionRecord(sessionId: string, createdAt: number, stateVersion: number,
  state: SessionState = SessionState.PENDING): SessionRecord {
  const record: SessionRecord = {
    sessionId: sessionId,
    policyId: 'pl_campus_1',
    appId: 'com.nuaa.jiequan.demo',
    permission: 'ohos.permission.LOCATION',
    state: state,
    createdAt: createdAt,
    expireAt: createdAt + 3600000,
    revokeReason: null,
    stateVersion: stateVersion
  };
  return record;
}

function fullSnapshot(): ContextSnapshot {
  const snapshot: ContextSnapshot = {
    snapshotId: 'sq_s1#1',
    sessionId: 'sq_s1',
    foreground: true,
    page: 'pages/TourPage',
    now: 1700000000000,
    geofenceId: 'nuaa_campus',
    precision: 'fine',
    network: 'wifi',
    screenLocked: false,
    biometricAgeSec: 60,
    riskScore: 25,
    locationDigest: 'digest_geo_1',
    rawHash: 'raw_hash_1',
    createdAt: 1700000000100
  };
  return snapshot;
}

function sparseSnapshot(): ContextSnapshot {
  const snapshot: ContextSnapshot = {
    snapshotId: 'sq_s1#2',
    sessionId: 'sq_s1',
    riskScore: 95,
    rawHash: 'raw_hash_2',
    createdAt: 1700000000200
  };
  return snapshot;
}

export default function repositoryImplTest() {
  describe('RepositoryImplTest', () => {
    it('session_save_insert_read_back_and_find_all', 0, async () => {
      const env = await openRepoEnv();
      try {
        expect(await env.sessions.saveIfVersion(sessionRecord('sq_a', 2000, 0), 0)).assertTrue();
        expect(await env.sessions.saveIfVersion(sessionRecord('sq_b', 1000, 0), 0)).assertTrue();
        expect(await env.sessions.saveIfVersion(sessionRecord('sq_c', 3000, 0), 0)).assertTrue();

        const loaded = await env.sessions.findById('sq_b');
        expect(loaded !== null).assertTrue();
        if (loaded !== null) {
          expect(loaded.sessionId).assertEqual('sq_b');
          expect(loaded.policyId).assertEqual('pl_campus_1');
          expect(loaded.appId).assertEqual('com.nuaa.jiequan.demo');
          expect(loaded.permission).assertEqual('ohos.permission.LOCATION');
          expect(loaded.state).assertEqual(SessionState.PENDING);
          expect(loaded.createdAt).assertEqual(1000);
          expect(loaded.expireAt).assertEqual(1000 + 3600000);
          expect(loaded.revokeReason === null).assertTrue();
          expect(loaded.stateVersion).assertEqual(0);
        }
        const missing = await env.sessions.findById('sq_none');
        expect(missing === null).assertTrue();

        const all = await env.sessions.findAll();
        expect(all.length).assertEqual(3);
        if (all.length === 3) {
          expect(all[0].sessionId).assertEqual('sq_b');
          expect(all[1].sessionId).assertEqual('sq_a');
          expect(all[2].sessionId).assertEqual('sq_c');
        }
      } finally {
        await env.close();
      }
    });

    it('session_save_if_version_enforces_optimistic_concurrency', 0, async () => {
      const env = await openRepoEnv();
      try {
        expect(await env.sessions.saveIfVersion(sessionRecord('sq_a', 1000, 0), 0)).assertTrue();

        const active = sessionRecord('sq_a', 1000, 1, SessionState.ACTIVE);
        expect(await env.sessions.saveIfVersion(active, 0)).assertTrue();

        const stale = sessionRecord('sq_a', 1000, 1, SessionState.SUSPENDED);
        expect(await env.sessions.saveIfVersion(stale, 0)).assertFalse();

        const afterStale = await env.sessions.findById('sq_a');
        expect(afterStale !== null).assertTrue();
        if (afterStale !== null) {
          expect(afterStale.state).assertEqual(SessionState.ACTIVE);
          expect(afterStale.stateVersion).assertEqual(1);
        }

        const revoked = sessionRecord('sq_a', 1000, 2, SessionState.REVOKED);
        revoked.revokeReason = ReasonCode.CONTEXT_LOST;
        expect(await env.sessions.saveIfVersion(revoked, 1)).assertTrue();
        const afterRevoke = await env.sessions.findById('sq_a');
        expect(afterRevoke !== null).assertTrue();
        if (afterRevoke !== null) {
          expect(afterRevoke.state).assertEqual(SessionState.REVOKED);
          expect(afterRevoke.stateVersion).assertEqual(2);
          expect(afterRevoke.revokeReason).assertEqual(ReasonCode.CONTEXT_LOST);
        }

        expect(await env.sessions.saveIfVersion(sessionRecord('sq_missing', 1000, 1), 1)).assertFalse();
      } finally {
        await env.close();
      }
    });

    it('snapshot_save_and_find_by_session_round_trips_fields', 0, async () => {
      const env = await openRepoEnv();
      try {
        await env.snapshots.save(fullSnapshot());
        await env.snapshots.save(sparseSnapshot());
        const other: ContextSnapshot = {
          snapshotId: 'sq_s2#1',
          sessionId: 'sq_s2',
          foreground: false,
          riskScore: 50,
          rawHash: 'raw_hash_3',
          createdAt: 1700000000300
        };
        await env.snapshots.save(other);

        const loaded = await env.snapshots.findBySession('sq_s1');
        expect(loaded.length).assertEqual(2);
        if (loaded.length === 2) {
          const full = loaded[0];
          expect(full.snapshotId).assertEqual('sq_s1#1');
          expect(full.sessionId).assertEqual('sq_s1');
          expect(full.foreground).assertEqual(true);
          expect(full.page).assertEqual('pages/TourPage');
          expect(full.now).assertEqual(1700000000000);
          expect(full.geofenceId).assertEqual('nuaa_campus');
          expect(full.precision).assertEqual('fine');
          expect(full.network).assertEqual('wifi');
          expect(full.screenLocked).assertEqual(false);
          expect(full.biometricAgeSec).assertEqual(60);
          expect(full.riskScore).assertEqual(25);
          expect(full.locationDigest).assertEqual('digest_geo_1');
          expect(full.rawHash).assertEqual('raw_hash_1');
          expect(full.createdAt).assertEqual(1700000000100);

          const sparse = loaded[1];
          expect(sparse.snapshotId).assertEqual('sq_s1#2');
          expect(sparse.foreground === undefined).assertTrue();
          expect(sparse.page === undefined).assertTrue();
          expect(sparse.now === undefined).assertTrue();
          expect(sparse.geofenceId === undefined).assertTrue();
          expect(sparse.precision === undefined).assertTrue();
          expect(sparse.network === undefined).assertTrue();
          expect(sparse.screenLocked === undefined).assertTrue();
          expect(sparse.biometricAgeSec === undefined).assertTrue();
          expect(sparse.riskScore).assertEqual(95);
          expect(sparse.locationDigest === undefined).assertTrue();
          expect(sparse.rawHash).assertEqual('raw_hash_2');
        }

        const otherLoaded = await env.snapshots.findBySession('sq_s2');
        expect(otherLoaded.length).assertEqual(1);
        if (otherLoaded.length === 1) {
          expect(otherLoaded[0].snapshotId).assertEqual('sq_s2#1');
          expect(otherLoaded[0].foreground).assertEqual(false);
        }
        expect((await env.snapshots.findBySession('sq_none')).length).assertEqual(0);
      } finally {
        await env.close();
      }
    });
  });
}
