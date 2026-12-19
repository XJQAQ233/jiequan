import { IAuditService, IClock, IConfigProvider } from '../api/CommonTypes';
import { ContextSnapshot, SnapshotRepository } from '../api/ContextTypes';
import { ContextEvent } from '../api/EventTypes';
import { SessionRepository } from '../api/SessionTypes';
import { ContextNormalizer } from '../context/ContextNormalizer';
import { ContextProvider } from '../context/ContextProvider';
import { ContextService } from '../context/ContextService';
import { SnapshotCache } from '../context/SnapshotCache';
import { EventBus } from '../event/EventBus';
import { EventDeduplicator } from '../event/EventDeduplicator';
import { EventQueue } from '../event/EventQueue';
import { EventRules } from '../event/EventRules';
import { SessionIdGenerator } from '../session/SessionIdGenerator';
import { SessionManager } from '../session/SessionManager';
import { SessionQueue } from '../session/SessionQueue';

export interface SessionContextOptions {
  clock: IClock;
  config: IConfigProvider;
  audit: IAuditService;
  sessionRepository: SessionRepository;
  snapshotRepository: SnapshotRepository;
  providers: ContextProvider[];
  idGenerator?: SessionIdGenerator;
}

// 第二部分的模块装配：由外部注入仓储与审计实现，统一接线上下文、会话与事件三个子模块
export class SessionContextModule {
  readonly snapshotCache: SnapshotCache;
  readonly normalizer: ContextNormalizer;
  readonly contextService: ContextService;
  readonly sessionQueue: SessionQueue;
  readonly sessionManager: SessionManager;
  readonly eventQueue: EventQueue;
  readonly eventDeduplicator: EventDeduplicator;
  readonly eventRules: EventRules;
  readonly eventBus: EventBus;
  readonly snapshotRepository: SnapshotRepository;

  constructor(options: SessionContextOptions) {
    this.snapshotRepository = options.snapshotRepository;
    this.snapshotCache = new SnapshotCache(options.clock, options.config.snapshotCacheTtlMs(),
      options.config.cacheCapacity());
    this.normalizer = new ContextNormalizer(options.clock);
    this.contextService = new ContextService(options.providers, this.normalizer, this.snapshotCache);
    this.sessionQueue = new SessionQueue();
    const idGen = options.idGenerator !== undefined ? options.idGenerator : new SessionIdGenerator();
    this.sessionManager = new SessionManager(this.sessionQueue, options.sessionRepository, options.audit,
      options.clock, options.config, idGen);
    this.eventQueue = new EventQueue();
    this.eventDeduplicator = new EventDeduplicator(options.config.eventDedupWindowMs());
    this.eventRules = new EventRules(this.sessionManager, options.clock, options.config);
    this.eventBus = new EventBus(this.eventQueue, this.eventDeduplicator, this.eventRules, options.clock);
  }

  async captureSnapshot(sessionId: string): Promise<ContextSnapshot> {
    const snapshot = await this.contextService.snapshot(sessionId);
    await this.snapshotRepository.save(snapshot);
    return snapshot;
  }

  publish(event: ContextEvent): Promise<void> {
    return this.eventBus.publish(event);
  }
}
