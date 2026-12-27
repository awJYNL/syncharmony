import relationalStore from '@ohos.data.relationalStore';
import { ClipboardContentType, HistoryRecordDto } from '../types/ApiTypes';
import { LogService } from './LogService';

export interface LocalHistoryFilter {
  limit?: number;
  offset?: number;
  starredOnly?: boolean;
  tag?: string;
  searchText?: string;
  typeFilter?: 'all' | 'Text' | 'Image' | 'File';
}

/**
 * History Storage Service (RDB v2)
 * Persists full official history fields: title, tagsJson, dataName, localFilePath, starred, pinned
 */
export class HistoryStorageService {
  private static instance: HistoryStorageService;
  private store: relationalStore.RdbStore | null = null;
  private initPromise: Promise<void> | null = null;
  private initError: Error | null = null;
  private readonly log = LogService.getInstance();
  private readonly DB_NAME = 'SyncClipboardHistory.db';
  private readonly TABLE_NAME = 'history';

  private constructor() {}

  private getAbilityContext(): Context {
    const context = AppStorage.get<Context>('abilityContext');
    if (!context) {
      throw new Error('Ability context is not initialized');
    }
    return context as Context;
  }

  static getInstance(): HistoryStorageService {
    if (!HistoryStorageService.instance) {
      HistoryStorageService.instance = new HistoryStorageService();
    }
    return HistoryStorageService.instance;
  }

  async init(): Promise<void> {
    const config: relationalStore.StoreConfig = {
      name: this.DB_NAME,
      securityLevel: relationalStore.SecurityLevel.S1
    };

    try {
      this.initError = null;
      this.store = await relationalStore.getRdbStore(this.getAbilityContext(), config);

      const createTableSql = `
        CREATE TABLE IF NOT EXISTS ${this.TABLE_NAME} (
          profileHash TEXT PRIMARY KEY,
          type TEXT NOT NULL,
          text TEXT,
          title TEXT,
          tagsJson TEXT,
          createTime TEXT,
          lastModified TEXT,
          lastAccessed TEXT,
          starred INTEGER DEFAULT 0,
          pinned INTEGER DEFAULT 0,
          size INTEGER DEFAULT 0,
          hasData INTEGER DEFAULT 0,
          dataName TEXT,
          localFilePath TEXT,
          version INTEGER DEFAULT 0,
          isDeleted INTEGER DEFAULT 0
        )
      `;
      await this.store.executeSql(createTableSql);

      // Safe column migrations for existing databases created by v1 ClipLink
      await this.ensureColumn('title', 'TEXT');
      await this.ensureColumn('tagsJson', 'TEXT');
      await this.ensureColumn('dataName', 'TEXT');
      await this.ensureColumn('localFilePath', 'TEXT');

      this.log.info('HistoryStorage', 'RDB v2 initialized');
    } catch (error) {
      this.log.error('HistoryStorage', `init error: ${String(error)}`);
      this.store = null;
      throw error instanceof Error ? error : new Error(String(error));
    }
  }

  private async ensureColumn(columnName: string, columnType: string): Promise<void> {
    if (!this.store) {
      return;
    }
    try {
      await this.store.executeSql(
        `ALTER TABLE ${this.TABLE_NAME} ADD COLUMN ${columnName} ${columnType}`
      );
    } catch (_e) {
      // Column already exists
    }
  }

  private async ensureStore(): Promise<relationalStore.RdbStore> {
    if (this.initError) {
      throw this.initError;
    }
    if (!this.store) {
      if (!this.initPromise) {
        this.initPromise = this.init()
          .then(() => {
            this.initError = null;
          })
          .catch((error: Error | Object | string) => {
            this.initError = error instanceof Error ? error : new Error(String(error));
            throw this.initError;
          })
          .finally(() => {
            this.initPromise = null;
          });
      }
      await this.initPromise;
    }
    if (!this.store) {
      throw this.initError || new Error('History database is unavailable');
    }
    return this.store;
  }

  private parseTags(raw: string | null | undefined): string[] {
    if (!raw || raw.length === 0) {
      return [];
    }
    try {
      const parsed = JSON.parse(raw) as Object[];
      if (Array.isArray(parsed)) {
        const res: string[] = [];
        for (let i = 0; i < parsed.length; i++) {
          const item = String(parsed[i]).trim();
          if (item.length > 0) {
            res.push(item);
          }
        }
        return res;
      }
    } catch (_e) {
      // ignore
    }
    return [];
  }

  async getByProfileHash(profileHash: string): Promise<HistoryRecordDto | null> {
    try {
      const store = await this.ensureStore();
      const predicates = new relationalStore.RdbPredicates(this.TABLE_NAME);
      predicates.equalTo('profileHash', profileHash);
      const rs = await store.query(predicates);
      try {
        if (rs.goToNextRow()) {
          return this.readRow(rs);
        }
      } finally {
        rs.close();
      }
    } catch (_e) {
      // ignore
    }
    return null;
  }

  async upsertRecord(record: HistoryRecordDto): Promise<void> {
    try {
      const store = await this.ensureStore();
      const profileHash = `${record.type}-${record.hash}`;
      const existing = await this.getByProfileHash(profileHash);

      const finalTitle = record.title !== undefined ? record.title : (existing?.title ?? '');
      const finalTags = record.tags !== undefined ? record.tags : (existing?.tags ?? []);
      const finalDataName = record.dataName !== undefined ? record.dataName : (existing?.dataName ?? '');
      const finalLocalPath =
        record.localFilePath !== undefined ? record.localFilePath : (existing?.localFilePath ?? '');

      const valueBucket: relationalStore.ValuesBucket = {
        profileHash: profileHash,
        type: record.type,
        text: record.text ?? existing?.text ?? '',
        title: finalTitle,
        tagsJson: JSON.stringify(finalTags),
        createTime: record.createTime || existing?.createTime || new Date().toISOString(),
        lastModified: record.lastModified || new Date().toISOString(),
        lastAccessed: record.lastAccessed || existing?.lastAccessed || new Date().toISOString(),
        starred: (record.starred !== undefined ? record.starred : (existing?.starred ?? false)) ? 1 : 0,
        pinned: (record.pinned !== undefined ? record.pinned : (existing?.pinned ?? false)) ? 1 : 0,
        size: record.size !== undefined ? record.size : (existing?.size ?? 0),
        hasData: (record.hasData !== undefined ? record.hasData : (existing?.hasData ?? false)) ? 1 : 0,
        dataName: finalDataName,
        localFilePath: finalLocalPath,
        version: record.version !== undefined ? record.version : (existing?.version ?? 0),
        isDeleted: (record.isDeleted !== undefined ? record.isDeleted : false) ? 1 : 0
      };

      await store.insert(
        this.TABLE_NAME,
        valueBucket,
        relationalStore.ConflictResolution.ON_CONFLICT_REPLACE
      );
    } catch (error) {
      this.log.error('HistoryStorage', `upsertRecord error: ${String(error)}`);
      throw error instanceof Error ? error : new Error(String(error));
    }
  }

  private readRow(rs: relationalStore.ResultSet): HistoryRecordDto {
    const profileHash = rs.getString(rs.getColumnIndex('profileHash'));
    const dashIndex = profileHash.indexOf('-');
    const hash = dashIndex >= 0 ? profileHash.slice(dashIndex + 1) : profileHash;
    const titleIdx = rs.getColumnIndex('title');
    const tagsIdx = rs.getColumnIndex('tagsJson');
    const dataNameIdx = rs.getColumnIndex('dataName');
    const localPathIdx = rs.getColumnIndex('localFilePath');

    return {
      hash: hash,
      type: rs.getString(rs.getColumnIndex('type')) as ClipboardContentType,
      text: rs.getString(rs.getColumnIndex('text')),
      title: titleIdx >= 0 ? rs.getString(titleIdx) : '',
      tags: tagsIdx >= 0 ? this.parseTags(rs.getString(tagsIdx)) : [],
      createTime: rs.getString(rs.getColumnIndex('createTime')),
      lastModified: rs.getString(rs.getColumnIndex('lastModified')),
      lastAccessed: rs.getString(rs.getColumnIndex('lastAccessed')),
      starred: rs.getLong(rs.getColumnIndex('starred')) === 1,
      pinned: rs.getLong(rs.getColumnIndex('pinned')) === 1,
      size: rs.getLong(rs.getColumnIndex('size')),
      hasData: rs.getLong(rs.getColumnIndex('hasData')) === 1,
      dataName: dataNameIdx >= 0 ? rs.getString(dataNameIdx) : '',
      localFilePath: localPathIdx >= 0 ? rs.getString(localPathIdx) : '',
      version: rs.getLong(rs.getColumnIndex('version')),
      isDeleted: rs.getLong(rs.getColumnIndex('isDeleted')) === 1
    };
  }

  async queryRecords(limit: number = 200, offset: number = 0): Promise<HistoryRecordDto[]> {
    try {
      const store = await this.ensureStore();
      const predicates = new relationalStore.RdbPredicates(this.TABLE_NAME);
      predicates.equalTo('isDeleted', 0);
      predicates.orderByDesc('pinned');
      predicates.orderByDesc('lastAccessed');
      predicates.limitAs(limit);
      if (offset > 0) {
        predicates.offsetAs(offset);
      }

      const rs = await store.query(predicates);
      const records: HistoryRecordDto[] = [];
      try {
        while (rs.goToNextRow()) {
          records.push(this.readRow(rs));
        }
      } finally {
        rs.close();
      }
      return records;
    } catch (error) {
      this.log.error('HistoryStorage', `queryRecords error: ${String(error)}`);
      return [];
    }
  }

  async queryFiltered(filter: LocalHistoryFilter): Promise<HistoryRecordDto[]> {
    const all = await this.queryRecords(filter.limit ?? 500, filter.offset ?? 0);
    const searchLower = (filter.searchText || '').trim().toLowerCase();
    const targetTag = (filter.tag || '').trim();
    const result: HistoryRecordDto[] = [];

    for (let i = 0; i < all.length; i++) {
      const rec = all[i];
      if (filter.starredOnly && !rec.starred) {
        continue;
      }
      if (filter.typeFilter && filter.typeFilter !== 'all') {
        if (filter.typeFilter === 'File') {
          if (rec.type !== 'File' && rec.type !== 'Group') {
            continue;
          }
        } else if (rec.type !== filter.typeFilter) {
          continue;
        }
      }
      if (targetTag.length > 0) {
        const recTags = rec.tags || [];
        if (recTags.indexOf(targetTag) < 0) {
          continue;
        }
      }
      if (searchLower.length > 0) {
        const inText = (rec.text || '').toLowerCase().includes(searchLower);
        const inTitle = (rec.title || '').toLowerCase().includes(searchLower);
        const inTags = (rec.tags || []).some((t: string) => t.toLowerCase().includes(searchLower));
        if (!inText && !inTitle && !inTags) {
          continue;
        }
      }
      result.push(rec);
    }
    return result;
  }

  async getAllTags(): Promise<string[]> {
    const all = await this.queryRecords(500, 0);
    const tagSet = new Set<string>();
    for (let i = 0; i < all.length; i++) {
      const tags = all[i].tags || [];
      for (let j = 0; j < tags.length; j++) {
        if (tags[j].trim().length > 0) {
          tagSet.add(tags[j].trim());
        }
      }
    }
    return Array.from(tagSet).sort();
  }

  async softDeleteRecord(profileHash: string): Promise<void> {
    const store = await this.ensureStore();
    const predicates = new relationalStore.RdbPredicates(this.TABLE_NAME);
    predicates.equalTo('profileHash', profileHash);
    await store.update({ isDeleted: 1, lastModified: new Date().toISOString() }, predicates);
  }

  async deleteRecord(profileHash: string): Promise<void> {
    const store = await this.ensureStore();
    const predicates = new relationalStore.RdbPredicates(this.TABLE_NAME);
    predicates.equalTo('profileHash', profileHash);
    await store.delete(predicates);
  }

  async enforceMaxHistory(
    maxCount: number,
    protectStarred: boolean,
    protectTagged: boolean
  ): Promise<number> {
    const all = await this.queryRecords(1000, 0);
    if (all.length <= maxCount) {
      return 0;
    }
    let deleted = 0;
    for (let i = all.length - 1; i >= maxCount; i--) {
      const rec = all[i];
      if (rec.pinned) {
        continue;
      }
      if (protectStarred && rec.starred) {
        continue;
      }
      if (protectTagged && rec.tags && rec.tags.length > 0) {
        continue;
      }
      await this.deleteRecord(`${rec.type}-${rec.hash}`);
      deleted += 1;
    }
    return deleted;
  }

  async clearAll(): Promise<void> {
    const store = await this.ensureStore();
    await store.executeSql(`DELETE FROM ${this.TABLE_NAME}`);
  }
}
