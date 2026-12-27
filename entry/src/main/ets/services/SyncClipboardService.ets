import { HttpClient } from './HttpClient';
import {
  ClipboardContent,
  HistoryCapabilities,
  HistoryQueryParams,
  HistoryRecordDto,
  HistoryRecordUpdateDto,
  HistoryStatisticsDto,
  MultipartField,
  ProfileDto,
  ServerType
} from '../types/ApiTypes';
import { HashUtil } from '../utils/HashUtil';
import { ProfileCodec } from '../utils/ProfileCodec';
import { ISyncBackend } from './ISyncBackend';
import { LogService } from './LogService';

/**
 * SyncClipboard Official Server API Service
 * Supports Profile sync, Binary file/image upload & download, History CRUD + title/tags PATCH, and Capabilities
 */
export class SyncClipboardService implements ISyncBackend {
  private httpClient: HttpClient;
  private readonly log = LogService.getInstance();

  constructor(baseUrl: string, username?: string, password?: string) {
    this.httpClient = new HttpClient(baseUrl, username, password);
  }

  getBackendType(): ServerType {
    return 'syncclipboard';
  }

  supportsHistory(): boolean {
    return true;
  }

  supportsSignalR(): boolean {
    return true;
  }

  updateConfig(baseUrl: string, username?: string, password?: string): void {
    this.httpClient.setBaseUrl(baseUrl);
    this.httpClient.setCredentials(username || '', password || '');
  }

  async getProfile(): Promise<ProfileDto> {
    const raw = await this.httpClient.getText('/SyncClipboard.json');
    return ProfileCodec.parseProfileJson(raw);
  }

  async putProfile(profile: ProfileDto): Promise<void> {
    await this.httpClient.put('/SyncClipboard.json', profile);
  }

  async uploadFileData(fileName: string, buffer: ArrayBuffer): Promise<void> {
    const encodedName = encodeURIComponent(fileName);
    await this.httpClient.putBinary(`/file/${encodedName}`, buffer, 'application/octet-stream');
  }

  async downloadFileData(fileName: string): Promise<ArrayBuffer> {
    const encodedName = encodeURIComponent(fileName);
    return await this.httpClient.getArrayBuffer(`/file/${encodedName}`);
  }

  async queryHistory(params?: HistoryQueryParams): Promise<HistoryRecordDto[]> {
    const fields = this.buildFormFields(params);
    const result = await this.httpClient.postMultipart<HistoryRecordDto[]>('/api/history/query', fields);
    return Array.isArray(result) ? result : [];
  }

  async queryHistoryPage(page: number, params?: HistoryQueryParams): Promise<HistoryRecordDto[]> {
    const merged: HistoryQueryParams = {
      page: page,
      before: params?.before,
      after: params?.after,
      modifiedAfter: params?.modifiedAfter,
      types: params?.types,
      searchText: params?.searchText,
      starred: params?.starred,
      sortByLastAccessed: params?.sortByLastAccessed
    };
    return await this.queryHistory(merged);
  }

  async queryHistoryPages(limit: number): Promise<HistoryRecordDto[]> {
    const merged: HistoryRecordDto[] = [];
    const seen = new Set<string>();
    let page = 1;

    while (merged.length < limit) {
      const pageRecords = await this.queryHistory({ page: page });
      if (pageRecords.length === 0) {
        break;
      }

      let added = 0;
      for (let i = 0; i < pageRecords.length; i++) {
        const record = pageRecords[i];
        const key = `${record.type}-${record.hash}`;
        if (!seen.has(key)) {
          seen.add(key);
          merged.push(record);
          added += 1;
        }
        if (merged.length >= limit) {
          break;
        }
      }

      if (added === 0) {
        break;
      }
      page += 1;
    }

    return merged.slice(0, limit);
  }

  async getHistoryRecord(profileId: string): Promise<HistoryRecordDto> {
    return await this.httpClient.get<HistoryRecordDto>(`/api/history/${encodeURIComponent(profileId)}`);
  }

  async uploadHistoryRecord(
    record: HistoryRecordDto,
    fileName?: string,
    fileBuffer?: ArrayBuffer
  ): Promise<HistoryRecordDto> {
    const fields: MultipartField[] = [
      { key: 'hash', value: record.hash },
      { key: 'type', value: record.type }
    ];
    if (record.text !== undefined) {
      fields.push({ key: 'text', value: record.text });
    }
    if (record.title !== undefined) {
      fields.push({ key: 'title', value: record.title });
    }
    if (record.tags !== undefined) {
      fields.push({ key: 'tags', value: JSON.stringify(record.tags) });
    }
    if (record.createTime) {
      fields.push({ key: 'createTime', value: record.createTime });
    }
    if (record.lastModified) {
      fields.push({ key: 'lastModified', value: record.lastModified });
    }
    if (record.lastAccessed) {
      fields.push({ key: 'lastAccessed', value: record.lastAccessed });
    }
    if (record.starred !== undefined) {
      fields.push({ key: 'starred', value: record.starred.toString() });
    }
    if (record.pinned !== undefined) {
      fields.push({ key: 'pinned', value: record.pinned.toString() });
    }
    if (record.size !== undefined) {
      fields.push({ key: 'size', value: record.size.toString() });
    }
    if (record.hasData !== undefined) {
      fields.push({ key: 'hasData', value: record.hasData.toString() });
    }
    if (record.version !== undefined) {
      fields.push({ key: 'version', value: record.version.toString() });
    }
    if (record.isDeleted !== undefined) {
      fields.push({ key: 'isDeleted', value: record.isDeleted.toString() });
    }

    await this.httpClient.postMultipartWithBinary(
      '/api/history',
      fields,
      fileBuffer ? 'data' : undefined,
      fileName,
      fileBuffer
    );
    return await this.getHistoryRecord(`${record.type}-${record.hash}`);
  }

  async updateHistoryRecord(
    type: string,
    hash: string,
    update: HistoryRecordUpdateDto
  ): Promise<HistoryRecordDto> {
    const path = `/api/history/${encodeURIComponent(type)}/${encodeURIComponent(hash)}`;
    const response = await this.httpClient.patch<HistoryRecordDto>(path, update);
    const merged: HistoryRecordDto = {
      hash: response.hash || hash,
      type: (response.type || type) as 'Text' | 'Image' | 'File' | 'Group',
      text: response.text,
      title: response.title !== undefined ? response.title : update.title,
      tags: response.tags !== undefined ? response.tags : update.tags,
      createTime: response.createTime,
      lastModified: response.lastModified || update.lastModified || new Date().toISOString(),
      lastAccessed: response.lastAccessed || update.lastAccessed,
      starred: response.starred !== undefined ? response.starred : update.starred,
      pinned: response.pinned !== undefined ? response.pinned : update.pinned,
      size: response.size,
      hasData: response.hasData,
      version: response.version !== undefined ? response.version : update.version,
      isDeleted: response.isDeleted !== undefined ? response.isDeleted : update.isDelete
    };
    return merged;
  }

  async getHistoryCapabilities(): Promise<HistoryCapabilities> {
    try {
      const resp = await this.httpClient.getRaw('/api/capabilities');
      if (resp.statusCode === 404) {
        return { historySync: true, historyTitle: false, historyTags: false };
      }
      if (resp.statusCode >= 200 && resp.statusCode < 300 && resp.bodyText) {
        const parsed = JSON.parse(resp.bodyText) as Record<string, Object>;
        return {
          historySync: parsed['historySync'] === true,
          historyTitle: parsed['historyTitle'] === true,
          historyTags: parsed['historyTags'] === true
        };
      }
    } catch (e) {
      this.log.warn('SyncClipboardService', `getCapabilities fallback: ${String(e)}`);
    }
    return { historySync: true, historyTitle: false, historyTags: false };
  }

  async getStatistics(): Promise<HistoryStatisticsDto> {
    return await this.httpClient.get<HistoryStatisticsDto>('/api/history/statistics');
  }

  async contentToProfile(content: ClipboardContent): Promise<ProfileDto> {
    let hash = content.profileHash;
    if (!hash && content.text) {
      hash = await HashUtil.calculateTextHash(content.text);
    }

    return {
      type: content.type,
      text: content.text || '',
      hash: hash,
      hasData: content.hasData || false,
      dataName: content.fileName,
      size: content.fileSize || content.text?.length || 0
    };
  }

  async uploadTextContent(text: string): Promise<ProfileDto> {
    const hash = await HashUtil.calculateTextHash(text);
    const profile: ProfileDto = {
      type: 'Text',
      text: text,
      hash: hash,
      hasData: false,
      size: text.length
    };

    const profileId = `Text-${hash}`;
    try {
      const existing = await this.getHistoryRecord(profileId);
      if (existing.isDeleted) {
        await this.ensureUploadHistoryRecord(profile);
      }
    } catch (error) {
      const msg = error instanceof Error ? error.message : String(error);
      if (msg.includes('HTTP 404')) {
        await this.ensureUploadHistoryRecord(profile);
      } else {
        this.log.warn('SyncClipboardService', `History pre-check skipped: ${msg}`);
      }
    }

    await this.putProfile(profile);
    return profile;
  }

  async uploadBinaryContent(
    type: 'Image' | 'File',
    fileName: string,
    buffer: ArrayBuffer
  ): Promise<ProfileDto> {
    const profile = await ProfileCodec.buildBinaryProfile(type, fileName, buffer);

    const profileId = `${profile.type}-${profile.hash}`;
    let historyUploaded = false;
    try {
      const existing = await this.getHistoryRecord(profileId);
      if (!existing.isDeleted) {
        historyUploaded = true;
      }
    } catch (error) {
      const msg = error instanceof Error ? error.message : String(error);
      if (!msg.includes('HTTP 404')) {
        this.log.warn('SyncClipboardService', `Binary history check warning: ${msg}`);
      }
    }

    if (!historyUploaded) {
      try {
        await this.ensureUploadHistoryRecord(profile, fileName, buffer);
        historyUploaded = true;
      } catch (e) {
        const msg = e instanceof Error ? e.message : String(e);
        if (!msg.includes('HTTP 409')) {
          this.log.warn('SyncClipboardService', `History multipart upload fallback to /file: ${msg}`);
          await this.uploadFileData(fileName, buffer);
        }
      }
    }

    // Ensure /file/{name} is also populated for clients that download via dataName
    try {
      await this.uploadFileData(fileName, buffer);
    } catch (e) {
      this.log.warn('SyncClipboardService', `uploadFileData non-fatal: ${String(e)}`);
    }

    await this.putProfile(profile);
    return profile;
  }

  private async ensureUploadHistoryRecord(
    profile: ProfileDto,
    fileName?: string,
    fileBuffer?: ArrayBuffer
  ): Promise<void> {
    const now = new Date().toISOString();
    const record: HistoryRecordDto = {
      hash: profile.hash || '',
      type: profile.type,
      text: profile.text,
      hasData: profile.hasData,
      size: profile.size || 0,
      createTime: now,
      lastModified: now,
      lastAccessed: now,
      starred: false,
      pinned: false,
      version: 0,
      isDeleted: false
    };
    try {
      await this.uploadHistoryRecord(record, fileName, fileBuffer);
    } catch (e) {
      const msg = e instanceof Error ? e.message : String(e);
      if (!msg.includes('HTTP 409')) {
        throw e instanceof Error ? e : new Error(msg);
      }
    }
  }

  async downloadProfileBinary(profile: ProfileDto): Promise<ArrayBuffer> {
    if (profile.hash) {
      try {
        return await this.downloadHistoryBinary(`${profile.type}-${profile.hash}`);
      } catch (e) {
        this.log.warn('SyncClipboardService', `History data fallback to /file: ${String(e)}`);
      }
    }
    if (profile.dataName) {
      return await this.downloadFileData(profile.dataName);
    }
    throw new Error('No binary data reference in profile');
  }

  async downloadProfileText(profile: ProfileDto): Promise<string> {
    if (profile.type === 'Text' && profile.hasData && profile.hash) {
      try {
        return await this.downloadHistoryText(`Text-${profile.hash}`);
      } catch (_e) {
        return profile.text;
      }
    }
    return profile.text;
  }

  async downloadTextContent(): Promise<string> {
    const profile = await this.getProfile();
    if (profile.type === 'Text') {
      return await this.downloadProfileText(profile);
    }
    return '';
  }

  async downloadHistoryText(profileId: string): Promise<string> {
    return await this.httpClient.getText(`/api/history/${encodeURIComponent(profileId)}/data`);
  }

  async downloadHistoryBinary(profileId: string): Promise<ArrayBuffer> {
    return await this.httpClient.getArrayBuffer(`/api/history/${encodeURIComponent(profileId)}/data`);
  }

  async testConnection(): Promise<string> {
    const start = Date.now();
    let version = '';
    try {
      version = (await this.httpClient.getText('/version')).replace(/"/g, '').trim();
    } catch (_e) {
      version = '';
    }
    const timeText = await this.httpClient.getText('/api/time');
    const serverMs = Date.parse(timeText.replace(/"/g, '').trim());
    const latency = Date.now() - start;
    if (!Number.isNaN(serverMs)) {
      const diffMin = Math.round(Math.abs(Date.now() - serverMs) / 60000);
      if (diffMin > 5) {
        throw new Error(`服务器时间差 ${diffMin} 分钟，请校准系统时间`);
      }
    }
    return version ? `v${version} (${latency}ms)` : `OK (${latency}ms)`;
  }

  private buildFormFields(params?: HistoryQueryParams): MultipartField[] {
    const fields: MultipartField[] = [];
    if (!params) {
      return fields;
    }
    if (params.page !== undefined) {
      fields.push({ key: 'page', value: params.page.toString() });
    }
    if (params.before) {
      fields.push({ key: 'before', value: params.before });
    }
    if (params.after) {
      fields.push({ key: 'after', value: params.after });
    }
    if (params.modifiedAfter) {
      fields.push({ key: 'modifiedAfter', value: params.modifiedAfter });
    }
    if (params.types !== undefined) {
      fields.push({ key: 'types', value: params.types.toString() });
    }
    if (params.searchText) {
      fields.push({ key: 'searchText', value: params.searchText });
    }
    if (params.starred !== undefined) {
      fields.push({ key: 'starred', value: params.starred.toString() });
    }
    if (params.sortByLastAccessed !== undefined) {
      fields.push({ key: 'sortByLastAccessed', value: params.sortByLastAccessed.toString() });
    }
    return fields;
  }
}
