import webSocket from '@ohos.net.webSocket';
import http from '@ohos.net.http';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  ClipboardContentType,
  HistoryRecordDto,
  ProfileDto,
  ServerProfile,
  SignalRState
} from '../types/ApiTypes';
import { HashUtil } from '../utils/HashUtil';
import { HttpClient } from './HttpClient';
import { LogService } from './LogService';

const RECORD_SEPARATOR = '\x1e';

export type ProfileChangedListener = (profile: ProfileDto) => void;
export type HistoryChangedListener = (record: HistoryRecordDto) => void;
export type StateChangedListener = (state: SignalRState) => void;

/**
 * Pure ArkTS SignalR JSON Hub Client for SyncClipboard (/SyncClipboardHub)
 */
export class SignalRService {
  private static instance: SignalRService;
  private readonly log = LogService.getInstance();

  private ws: webSocket.WebSocket | null = null;
  private activeProfile: ServerProfile | null = null;
  private state: SignalRState = 'disconnected';
  private isDisposed: boolean = false;
  private handshakeCompleted: boolean = false;
  private retryDelayMs: number = 2000;
  private reconnectTimer: number = -1;
  private pingTimer: number = -1;
  private sessionSeq: number = 0;

  private profileListeners: ProfileChangedListener[] = [];
  private historyListeners: HistoryChangedListener[] = [];
  private stateListeners: StateChangedListener[] = [];

  private constructor() {}

  static getInstance(): SignalRService {
    if (!SignalRService.instance) {
      SignalRService.instance = new SignalRService();
    }
    return SignalRService.instance;
  }

  getState(): SignalRState {
    return this.state;
  }

  private setState(next: SignalRState): void {
    this.state = next;
    AppStorage.setOrCreate('signalRState', next);
    for (let i = 0; i < this.stateListeners.length; i++) {
      try {
        this.stateListeners[i](next);
      } catch (_e) {
        // ignore listener errors
      }
    }
  }

  onProfileChanged(listener: ProfileChangedListener): () => void {
    this.profileListeners.push(listener);
    return (): void => {
      this.profileListeners = this.profileListeners.filter((l: ProfileChangedListener) => l !== listener);
    };
  }

  onHistoryChanged(listener: HistoryChangedListener): () => void {
    this.historyListeners.push(listener);
    return (): void => {
      this.historyListeners = this.historyListeners.filter((l: HistoryChangedListener) => l !== listener);
    };
  }

  onStateChanged(listener: StateChangedListener): () => void {
    this.stateListeners.push(listener);
    return (): void => {
      this.stateListeners = this.stateListeners.filter((l: StateChangedListener) => l !== listener);
    };
  }

  async connect(profile: ServerProfile): Promise<void> {
    if (profile.type !== 'syncclipboard' || !profile.url) {
      this.disconnect();
      return;
    }
    this.disconnect();
    this.isDisposed = false;
    this.activeProfile = profile;
    this.retryDelayMs = 2000;
    await this.openConnection(++this.sessionSeq);
  }

  disconnect(): void {
    this.isDisposed = true;
    this.sessionSeq += 1;
    this.clearTimers();
    this.closeSocketOnly();
    this.setState('disconnected');
  }

  private clearTimers(): void {
    if (this.reconnectTimer !== -1) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = -1;
    }
    if (this.pingTimer !== -1) {
      clearInterval(this.pingTimer);
      this.pingTimer = -1;
    }
  }

  private closeSocketOnly(): void {
    const sock = this.ws;
    this.ws = null;
    this.handshakeCompleted = false;
    if (sock) {
      try {
        sock.close();
      } catch (_e) {
        // ignore
      }
    }
  }

  private buildAuthHeader(profile: ServerProfile): string {
    const u = profile.username || '';
    const p = profile.password || '';
    if (!u && !p) {
      return '';
    }
    return `Basic ${HashUtil.stringToBase64(`${u}:${p}`)}`;
  }

  private async negotiate(baseUrl: string, authHeader: string): Promise<string> {
    const headers: Record<string, string> = {};
    if (authHeader) {
      headers['Authorization'] = authHeader;
    }
    const url = `${baseUrl}/SyncClipboardHub/negotiate?negotiateVersion=1`;
    const resp = await HttpClient.rawRequest(url, http.RequestMethod.POST, headers, '', false, 12000);
    if (resp.statusCode < 200 || resp.statusCode > 299) {
      throw new Error(`Negotiate HTTP ${resp.statusCode}`);
    }
    if (!resp.bodyText) {
      return '';
    }
    const parsed = JSON.parse(resp.bodyText) as Record<string, Object>;
    const token = parsed['connectionToken'] ?? parsed['connectionId'];
    return typeof token === 'string' ? token : '';
  }

  private async openConnection(seq: number): Promise<void> {
    if (this.isDisposed || seq !== this.sessionSeq || !this.activeProfile) {
      return;
    }
    const profile = this.activeProfile;
    const baseUrl = profile.url.trim().replace(/\/+$/, '');
    const authHeader = this.buildAuthHeader(profile);
    this.setState(this.state === 'reconnecting' ? 'reconnecting' : 'connecting');

    let wsUrl = '';
    try {
      const token = await this.negotiate(baseUrl, authHeader);
      if (this.isDisposed || seq !== this.sessionSeq) {
        return;
      }
      const wsBase = baseUrl.replace(/^http:\/\//i, 'ws://').replace(/^https:\/\//i, 'wss://');
      wsUrl = token
        ? `${wsBase}/SyncClipboardHub?id=${encodeURIComponent(token)}`
        : `${wsBase}/SyncClipboardHub`;
    } catch (err) {
      this.log.warn('SignalRService', `Negotiate failed, trying direct WS: ${String(err)}`);
      if (this.isDisposed || seq !== this.sessionSeq) {
        return;
      }
      const wsBase = baseUrl.replace(/^http:\/\//i, 'ws://').replace(/^https:\/\//i, 'wss://');
      wsUrl = `${wsBase}/SyncClipboardHub`;
    }

    try {
      const sock = webSocket.createWebSocket();
      this.ws = sock;
      this.handshakeCompleted = false;

      sock.on('open', () => {
        if (seq !== this.sessionSeq || this.isDisposed) {
          return;
        }
        this.log.info('SignalRService', 'WebSocket opened, sending JSON handshake');
        try {
          sock.send(`{"protocol":"json","version":1}${RECORD_SEPARATOR}`);
        } catch (sendErr) {
          this.log.error('SignalRService', `Handshake send error: ${String(sendErr)}`);
          this.scheduleReconnect(seq);
        }
      });

      sock.on('message', (_err: BusinessError, value: string | ArrayBuffer) => {
        if (seq !== this.sessionSeq || this.isDisposed) {
          return;
        }
        const text = typeof value === 'string'
          ? value
          : HashUtil.uint8ArrayToString(new Uint8Array(value));
        this.handleIncomingFrames(seq, sock, text);
      });

      sock.on('close', () => {
        if (seq !== this.sessionSeq || this.isDisposed) {
          return;
        }
        this.log.warn('SignalRService', 'WebSocket closed');
        this.scheduleReconnect(seq);
      });

      sock.on('error', (err: BusinessError) => {
        if (seq !== this.sessionSeq || this.isDisposed) {
          return;
        }
        this.log.error('SignalRService', `WebSocket error: ${JSON.stringify(err)}`);
        this.scheduleReconnect(seq);
      });

      const connectHeaders: Record<string, string> = {};
      if (authHeader) {
        connectHeaders['Authorization'] = authHeader;
      }
      await sock.connect(wsUrl, { header: connectHeaders });
    } catch (connectErr) {
      this.log.error('SignalRService', `Connect failed: ${String(connectErr)}`);
      this.scheduleReconnect(seq);
    }
  }

  private handleIncomingFrames(seq: number, sock: webSocket.WebSocket, raw: string): void {
    const frames = raw.split(RECORD_SEPARATOR);
    for (let i = 0; i < frames.length; i++) {
      const frame = frames[i].trim();
      if (!frame) {
        continue;
      }
      try {
        const msg = JSON.parse(frame) as Record<string, Object>;
        if (!this.handshakeCompleted) {
          const errMsg = msg['error'];
          if (typeof errMsg === 'string' && errMsg.length > 0) {
            this.log.error('SignalRService', `Handshake rejected: ${errMsg}`);
            this.scheduleReconnect(seq);
            return;
          }
          this.handshakeCompleted = true;
          this.retryDelayMs = 2000;
          this.setState('connected');
          this.startKeepAlivePing(seq, sock);
          this.log.info('SignalRService', 'SignalR connected');
          continue;
        }

        const msgType = msg['type'] as number;
        if (msgType === 6) {
          // Server ping -> reply ping
          try {
            sock.send(`{"type":6}${RECORD_SEPARATOR}`);
          } catch (_e) {
            // ignore
          }
          continue;
        }
        if (msgType === 7) {
          // Close message from server
          this.scheduleReconnect(seq);
          return;
        }
        if (msgType === 1) {
          const target = String(msg['target'] ?? '');
          const args = msg['arguments'] as Object[];
          if (Array.isArray(args) && args.length > 0) {
            this.dispatchInvocation(target, args[0] as Record<string, Object>);
          }
        }
      } catch (e) {
        this.log.warn('SignalRService', `Frame parse warning: ${String(e)}`);
      }
    }
  }

  private startKeepAlivePing(seq: number, sock: webSocket.WebSocket): void {
    if (this.pingTimer !== -1) {
      clearInterval(this.pingTimer);
    }
    this.pingTimer = setInterval(() => {
      if (this.isDisposed || seq !== this.sessionSeq || this.ws !== sock) {
        return;
      }
      try {
        sock.send(`{"type":6}${RECORD_SEPARATOR}`);
      } catch (_e) {
        this.scheduleReconnect(seq);
      }
    }, 15000);
  }

  private scheduleReconnect(seq: number): void {
    if (this.isDisposed || seq !== this.sessionSeq) {
      return;
    }
    this.clearTimers();
    this.closeSocketOnly();
    this.setState('reconnecting');
    const delay = this.retryDelayMs;
    this.retryDelayMs = Math.min(this.retryDelayMs * 2, 12000);
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = -1;
      void this.openConnection(seq);
    }, delay);
  }

  private getField(obj: Record<string, Object>, pascal: string, camel: string): Object | undefined {
    if (obj[pascal] !== undefined && obj[pascal] !== null) {
      return obj[pascal];
    }
    if (obj[camel] !== undefined && obj[camel] !== null) {
      return obj[camel];
    }
    return undefined;
  }

  private dispatchInvocation(target: string, payload: Record<string, Object>): void {
    if (!payload) {
      return;
    }
    if (target === 'RemoteProfileChanged') {
      const profile: ProfileDto = {
        type: String(this.getField(payload, 'Type', 'type') ?? 'Text') as ClipboardContentType,
        hash: String(this.getField(payload, 'Hash', 'hash') ?? ''),
        text: String(this.getField(payload, 'Text', 'text') ?? ''),
        hasData: Boolean(this.getField(payload, 'HasData', 'hasData') ?? false),
        dataName: this.getField(payload, 'DataName', 'dataName') !== undefined
          ? String(this.getField(payload, 'DataName', 'dataName'))
          : undefined,
        transferDataHash: this.getField(payload, 'TransferDataHash', 'transferDataHash') !== undefined
          ? String(this.getField(payload, 'TransferDataHash', 'transferDataHash'))
          : undefined,
        size: Number(this.getField(payload, 'Size', 'size') ?? 0)
      };
      this.log.info('SignalRService', `RemoteProfileChanged: ${profile.type}`);
      for (let i = 0; i < this.profileListeners.length; i++) {
        try {
          this.profileListeners[i](profile);
        } catch (_e) {
          // ignore
        }
      }
      return;
    }

    if (target === 'RemoteHistoryChanged') {
      const rawTags = this.getField(payload, 'Tags', 'tags');
      let tags: string[] | undefined = undefined;
      if (Array.isArray(rawTags)) {
        tags = [];
        for (let i = 0; i < rawTags.length; i++) {
          tags.push(String(rawTags[i]));
        }
      }
      const rawTitle = this.getField(payload, 'Title', 'title');
      const record: HistoryRecordDto = {
        hash: String(this.getField(payload, 'Hash', 'hash') ?? ''),
        type: String(this.getField(payload, 'Type', 'type') ?? 'Text') as ClipboardContentType,
        text: String(this.getField(payload, 'Text', 'text') ?? ''),
        title: rawTitle !== undefined ? String(rawTitle) : undefined,
        tags: tags,
        hasData: Boolean(this.getField(payload, 'HasData', 'hasData') ?? false),
        size: Number(this.getField(payload, 'Size', 'size') ?? 0),
        starred: Boolean(this.getField(payload, 'Starred', 'starred') ?? false),
        pinned: Boolean(this.getField(payload, 'Pinned', 'pinned') ?? false),
        version: Number(this.getField(payload, 'Version', 'version') ?? 0),
        isDeleted: Boolean(this.getField(payload, 'IsDeleted', 'isDeleted') ?? false),
        createTime: this.getField(payload, 'CreateTime', 'createTime') !== undefined
          ? String(this.getField(payload, 'CreateTime', 'createTime'))
          : undefined,
        lastModified: this.getField(payload, 'LastModified', 'lastModified') !== undefined
          ? String(this.getField(payload, 'LastModified', 'lastModified'))
          : undefined,
        lastAccessed: this.getField(payload, 'LastAccessed', 'lastAccessed') !== undefined
          ? String(this.getField(payload, 'LastAccessed', 'lastAccessed'))
          : undefined
      };
      this.log.info('SignalRService', `RemoteHistoryChanged: ${record.type}-${record.hash.slice(0, 8)}`);
      for (let i = 0; i < this.historyListeners.length; i++) {
        try {
          this.historyListeners[i](record);
        } catch (_e) {
          // ignore
        }
      }
    }
  }
}
