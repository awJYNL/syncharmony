import http from '@ohos.net.http';
import { HttpClient } from './HttpClient';
import { ISyncBackend } from './ISyncBackend';
import { ProfileDto, ServerType } from '../types/ApiTypes';
import { HashUtil } from '../utils/HashUtil';
import { ProfileCodec } from '../utils/ProfileCodec';
import { LogService } from './LogService';

/**
 * WebDAV Backend Client for SyncClipboard protocol (SyncClipboard.json + file/{name})
 */
export class WebDAVService implements ISyncBackend {
  private readonly httpClient: HttpClient;
  private readonly log = LogService.getInstance();

  constructor(baseUrl: string, username?: string, password?: string) {
    this.httpClient = new HttpClient(baseUrl, username, password);
  }

  getBackendType(): ServerType {
    return 'webdav';
  }

  supportsHistory(): boolean {
    return false;
  }

  supportsSignalR(): boolean {
    return false;
  }

  async getProfile(): Promise<ProfileDto> {
    const resp = await this.httpClient.getRaw('/SyncClipboard.json', {
      'Cache-Control': 'no-cache',
      'Pragma': 'no-cache'
    });
    this.log.info('WebDAVService', `GET SyncClipboard.json -> HTTP ${resp.statusCode} (${resp.bodyText.length}B)`);
    if (resp.statusCode === 404) {
      return { type: 'Text', text: '', hasData: false };
    }
    if (resp.statusCode < 200 || resp.statusCode > 299) {
      throw new Error(`WebDAV HTTP ${resp.statusCode}`);
    }
    return ProfileCodec.parseProfileJson(resp.bodyText);
  }

  async putProfile(profile: ProfileDto): Promise<void> {
    this.log.info(
      'WebDAVService',
      `PUT SyncClipboard.json type=${profile.type} hasData=${profile.hasData} dataName=${profile.dataName || ''}`
    );
    await this.httpClient.put('/SyncClipboard.json', profile);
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
    await this.putProfile(profile);
    return profile;
  }

  async uploadBinaryContent(
    type: 'Image' | 'File',
    fileName: string,
    buffer: ArrayBuffer
  ): Promise<ProfileDto> {
    const profile = await ProfileCodec.buildBinaryProfile(type, fileName, buffer);
    await this.ensureFileDirectory();

    const uploadPath = `/file/${encodeURIComponent(fileName)}`;
    this.log.info('WebDAVService', `PUT ${uploadPath} (${buffer.byteLength} bytes)`);
    await this.httpClient.putBinary(uploadPath, buffer, 'application/octet-stream');

    await this.putProfile(profile);
    return profile;
  }

  async downloadProfileBinary(profile: ProfileDto): Promise<ArrayBuffer> {
    const fileName = profile.dataName || profile.text;
    if (!fileName) {
      throw new Error('Missing dataName in WebDAV profile');
    }
    const downloadPath = `/file/${encodeURIComponent(fileName)}`;
    this.log.info('WebDAVService', `GET ${downloadPath}`);
    return await this.httpClient.getArrayBuffer(downloadPath);
  }

  async downloadProfileText(profile: ProfileDto): Promise<string> {
    if (profile.hasData && profile.dataName) {
      try {
        const buf = await this.downloadProfileBinary(profile);
        return HashUtil.uint8ArrayToString(new Uint8Array(buf));
      } catch (_e) {
        return profile.text;
      }
    }
    return profile.text;
  }

  private async ensureFileDirectory(): Promise<void> {
    const headers: Record<string, string> = {};
    const auth = this.httpClient.getAuthHeader();
    if (auth) {
      headers['Authorization'] = auth;
    }
    // Try both /file (official WebDAVClient) and /file/ for server compatibility
    const paths = ['/file', '/file/'];
    for (let i = 0; i < paths.length; i++) {
      try {
        const resp = await HttpClient.rawRequest(
          `${this.httpClient.getBaseUrl()}${paths[i]}`,
          'MKCOL' as http.RequestMethod,
          headers
        );
        if (resp.statusCode >= 200 && resp.statusCode < 300) {
          return;
        }
      } catch (e) {
        this.log.warn('WebDAVService', `MKCOL ${paths[i]} ignored: ${String(e)}`);
      }
    }
  }

  async testConnection(): Promise<string> {
    const start = Date.now();
    const headers: Record<string, string> = { 'Depth': '0' };
    const auth = this.httpClient.getAuthHeader();
    if (auth) {
      headers['Authorization'] = auth;
    }
    try {
      const resp = await HttpClient.rawRequest(
        `${this.httpClient.getBaseUrl()}/`,
        'PROPFIND' as http.RequestMethod,
        headers
      );
      const latency = Date.now() - start;
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        return `WebDAV OK (${latency}ms)`;
      }
      if (resp.statusCode === 401 || resp.statusCode === 403) {
        throw new Error(`WebDAV 认证失败 (HTTP ${resp.statusCode})`);
      }
    } catch (e) {
      const msg = e instanceof Error ? e.message : String(e);
      if (msg.includes('认证失败')) {
        throw e instanceof Error ? e : new Error(msg);
      }
      this.log.warn('WebDAVService', `PROPFIND fallback to GET: ${msg}`);
    }
    const fallback = await this.httpClient.getRaw('/SyncClipboard.json');
    if (fallback.statusCode >= 200 && fallback.statusCode < 300) {
      return `WebDAV OK (${Date.now() - start}ms)`;
    }
    if (fallback.statusCode === 404) {
      return `WebDAV OK (${Date.now() - start}ms)`;
    }
    throw new Error(`WebDAV HTTP ${fallback.statusCode}`);
  }
}
