export type ClipboardContentType = 'Text' | 'Image' | 'File' | 'Group';

export type ServerType = 'syncclipboard' | 'webdav' | 's3';

export type ThemeMode = 'light' | 'dark' | 'auto';

export type LanguageMode = 'auto' | 'zh' | 'en';

export type SignalRState = 'disconnected' | 'connecting' | 'connected' | 'reconnecting';

export interface MultipartField {
  key: string;
  value: string;
}

/**
 * Profile DTO - matches SyncClipboard server /SyncClipboard.json format
 */
export interface ProfileDto {
  type: ClipboardContentType;
  hash?: string;
  text: string;
  hasData: boolean;
  dataName?: string;
  transferDataHash?: string;
  size?: number;
}

/**
 * History Record DTO - matches /api/history format (aligned with official syncclipboard-mobile)
 */
export interface HistoryRecordDto {
  hash: string;
  type: ClipboardContentType;
  text?: string;
  title?: string;
  tags?: string[];
  createTime?: string;
  lastModified?: string;
  lastAccessed?: string;
  starred?: boolean;
  pinned?: boolean;
  size?: number;
  hasData?: boolean;
  dataName?: string;
  version?: number;
  isDeleted?: boolean;
  localFilePath?: string;
}

/**
 * History Record PATCH payload
 */
export interface HistoryRecordUpdateDto {
  title?: string;
  tags?: string[];
  starred?: boolean;
  pinned?: boolean;
  isDelete?: boolean;
  version?: number;
  lastModified?: string;
  lastAccessed?: string;
}

/**
 * History Query Parameters
 */
export interface HistoryQueryParams {
  page?: number;
  before?: string;
  after?: string;
  modifiedAfter?: string;
  types?: number;
  searchText?: string;
  starred?: boolean;
  sortByLastAccessed?: boolean;
}

export interface HistoryStatisticsDto {
  totalCount: number;
  starredCount: number;
  deletedCount: number;
  activeCount: number;
  totalFileSizeMB: number;
}

export interface HistoryCapabilities {
  historySync: boolean;
  historyTitle: boolean;
  historyTags: boolean;
}

/**
 * Clipboard Content - unified internal representation for remote & local cards
 */
export interface ClipboardContent {
  type: ClipboardContentType;
  text?: string;
  profileHash?: string;
  timestamp?: number;
  hasData?: boolean;
  fileName?: string;
  fileSize?: number;
  fileUri?: string;
  title?: string;
  tags?: string[];
}

export interface TransferProgress {
  loaded: number;
  total: number;
  percent: number;
  stage?: string;
}

/**
 * Multi-server profile configuration (SyncClipboard / WebDAV / S3)
 */
export interface ServerProfile {
  id: string;
  name: string;
  type: ServerType;
  url: string;
  username?: string;
  password?: string;
  // S3 specific fields
  region?: string;
  bucketName?: string;
  objectPrefix?: string;
  forcePathStyle?: boolean;
  deletePreviousFilesOnPush?: boolean;
}

/**
 * Network auto-switch rule
 */
export interface NetworkSwitchRule {
  id: string;
  name: string;
  networkType: 'wifi' | 'cellular' | 'any';
  ssid?: string;
  serverId: string;
  enabled: boolean;
}

/**
 * Legacy single server config kept for migration compatibility
 */
export interface ServerConfig {
  type: ServerType;
  url: string;
  username?: string;
  password?: string;
}

/**
 * Full Application Config
 */
export interface AppConfig {
  server: ServerConfig;
  servers: ServerProfile[];
  activeServerId: string;
  networkAutoSwitchEnabled: boolean;
  networkRules: NetworkSwitchRule[];
  pollingInterval: number;
  autoSync: boolean;
  syncOnStartup: boolean;
  enableSignalR: boolean;
  enableHistorySync: boolean;
  autoDownloadMaxSizeMB: number;
  theme: ThemeMode;
  preferPureBlackInDark: boolean;
  accentColor: string;
  language: LanguageMode;
  maxHistorySize: number;
  protectStarred: boolean;
  protectTagged: boolean;
  widgetStyle: string;
  debugMode: boolean;
}

export interface ServerInfo {
  version: string;
  serverTime: Date;
  online: boolean;
}

export interface LogEntry {
  timestamp: number;
  level: 'INFO' | 'WARN' | 'ERROR';
  tag: string;
  message: string;
}

export interface IncomingSharePayload {
  type: 'Text' | 'Image' | 'File';
  text?: string;
  uri?: string;
  fileName?: string;
  timestamp: number;
}
