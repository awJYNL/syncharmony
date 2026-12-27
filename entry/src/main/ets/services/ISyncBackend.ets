import {
  HistoryCapabilities,
  HistoryQueryParams,
  HistoryRecordDto,
  HistoryRecordUpdateDto,
  ProfileDto,
  ServerType
} from '../types/ApiTypes';

/**
 * Unified backend interface across SyncClipboard server, WebDAV, and S3-compatible storage
 */
export interface ISyncBackend {
  getBackendType(): ServerType;
  supportsHistory(): boolean;
  supportsSignalR(): boolean;
  getProfile(): Promise<ProfileDto>;
  putProfile(profile: ProfileDto): Promise<void>;
  uploadTextContent(text: string): Promise<ProfileDto>;
  uploadBinaryContent(
    type: 'Image' | 'File',
    fileName: string,
    buffer: ArrayBuffer
  ): Promise<ProfileDto>;
  downloadProfileBinary(profile: ProfileDto): Promise<ArrayBuffer>;
  downloadProfileText(profile: ProfileDto): Promise<string>;
  testConnection(): Promise<string>;

  // Optional history endpoints (full support on SyncClipboard server)
  getHistoryCapabilities?(): Promise<HistoryCapabilities>;
  queryHistoryPage?(page: number, params?: HistoryQueryParams): Promise<HistoryRecordDto[]>;
  updateHistoryRecord?(
    type: string,
    hash: string,
    update: HistoryRecordUpdateDto
  ): Promise<HistoryRecordDto>;
  downloadHistoryBinary?(profileId: string): Promise<ArrayBuffer>;
  downloadHistoryText?(profileId: string): Promise<string>;
}
