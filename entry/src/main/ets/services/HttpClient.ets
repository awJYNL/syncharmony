import http from '@ohos.net.http';
import { BusinessError } from '@kit.BasicServicesKit';
import { MultipartField } from '../types/ApiTypes';
import { HashUtil } from '../utils/HashUtil';

export interface RawHttpResponse {
  statusCode: number;
  bodyText: string;
  bodyBuffer?: ArrayBuffer;
  headers: Record<string, string>;
}

/**
 * HTTP Client - supports JSON, PATCH, binary upload/download, multipart with binary file, and raw custom URLs
 */
export class HttpClient {
  private baseUrl: string = '';
  private username: string = '';
  private password: string = '';

  constructor(baseUrl?: string, username?: string, password?: string) {
    if (baseUrl) {
      this.setBaseUrl(baseUrl);
    }
    if (username) {
      this.username = username;
    }
    if (password) {
      this.password = password;
    }
  }

  setBaseUrl(url: string): void {
    const trimmed = url.trim();
    this.baseUrl = trimmed.endsWith('/') ? trimmed.slice(0, -1) : trimmed;
  }

  getBaseUrl(): string {
    return this.baseUrl;
  }

  setCredentials(username: string, password: string): void {
    this.username = username;
    this.password = password;
  }

  getAuthHeader(): string {
    if (this.username || this.password) {
      const encoded = HashUtil.stringToBase64(`${this.username}:${this.password}`);
      return `Basic ${encoded}`;
    }
    return '';
  }

  private parseJson<T>(json: string): T {
    return JSON.parse(json) as T;
  }

  private buildHeaders(
    contentType: string = 'application/json',
    extraHeaders?: Record<string, string>
  ): Record<string, string> {
    const headers: Record<string, string> = {};
    if (contentType.length > 0) {
      headers['Content-Type'] = contentType;
    }
    const auth = this.getAuthHeader();
    if (auth) {
      headers['Authorization'] = auth;
    }
    if (extraHeaders) {
      const keys = Object.keys(extraHeaders);
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i];
        headers[k] = extraHeaders[k];
      }
    }
    return headers;
  }

  private normalizeResponseHeaders(rawHeader: Object | undefined): Record<string, string> {
    const result: Record<string, string> = {};
    if (!rawHeader) {
      return result;
    }
    try {
      const rec = rawHeader as Record<string, Object>;
      const keys = Object.keys(rec);
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i];
        const v = rec[k];
        if (v !== undefined && v !== null) {
          result[k.toLowerCase()] = String(v);
        }
      }
    } catch (_e) {
      // ignore
    }
    return result;
  }

  static rawRequest(
    fullUrl: string,
    method: http.RequestMethod,
    headers: Record<string, string>,
    body?: string | ArrayBuffer,
    expectBinary: boolean = false,
    timeoutMs: number = 30000
  ): Promise<RawHttpResponse> {
    return new Promise((resolve, reject) => {
      const request = http.createHttp();
      const options: http.HttpRequestOptions = {
        method: method,
        header: headers,
        readTimeout: timeoutMs,
        connectTimeout: Math.min(timeoutMs, 20000),
        usingCache: false,
        maxLimit: 100 * 1024 * 1024,
        expectDataType: expectBinary ? http.HttpDataType.ARRAY_BUFFER : http.HttpDataType.STRING
      };
      if (body !== undefined) {
        if (typeof body === 'string') {
          if (body.length > 0) {
            options.extraData = body;
          }
        } else {
          options.extraData = body;
        }
      }

      request.request(fullUrl, options, (err: BusinessError, data: http.HttpResponse) => {
        request.destroy();
        if (err) {
          reject(new Error(`REQUEST_${err.code}: ${err.message || ''}`));
          return;
        }
        const respHeaders: Record<string, string> = {};
        if (data.header) {
          try {
            const rec = data.header as Record<string, Object>;
            const keys = Object.keys(rec);
            for (let i = 0; i < keys.length; i++) {
              const k = keys[i];
              const v = rec[k];
              if (v !== undefined && v !== null) {
                respHeaders[k.toLowerCase()] = String(v);
              }
            }
          } catch (_e) {
            // ignore
          }
        }
        if (expectBinary) {
          resolve({
            statusCode: data.responseCode,
            bodyText: '',
            bodyBuffer: data.result instanceof ArrayBuffer ? data.result : undefined,
            headers: respHeaders
          });
        } else {
          const text = typeof data.result === 'string' ? data.result : JSON.stringify(data.result ?? '');
          resolve({
            statusCode: data.responseCode,
            bodyText: text,
            headers: respHeaders
          });
        }
      });
    });
  }

  private async request(
    path: string,
    method: http.RequestMethod,
    body?: string | ArrayBuffer,
    contentType: string = 'application/json',
    extraHeaders?: Record<string, string>,
    timeoutMs: number = 30000
  ): Promise<RawHttpResponse> {
    const resp = await HttpClient.rawRequest(
      `${this.baseUrl}${path}`,
      method,
      this.buildHeaders(contentType, extraHeaders),
      body,
      false,
      timeoutMs
    );
    if (resp.statusCode < 200 || resp.statusCode > 299) {
      throw new Error(`HTTP ${resp.statusCode}: ${resp.bodyText}`);
    }
    return resp;
  }

  async get<T>(path: string, extraHeaders?: Record<string, string>): Promise<T> {
    const resp = await this.request(path, http.RequestMethod.GET, undefined, 'application/json', extraHeaders);
    return this.parseJson<T>(resp.bodyText);
  }

  async getText(path: string, extraHeaders?: Record<string, string>): Promise<string> {
    const resp = await this.request(path, http.RequestMethod.GET, undefined, '', extraHeaders);
    return resp.bodyText;
  }

  async getRaw(path: string, extraHeaders?: Record<string, string>): Promise<RawHttpResponse> {
    return await HttpClient.rawRequest(
      `${this.baseUrl}${path}`,
      http.RequestMethod.GET,
      this.buildHeaders('', extraHeaders),
      undefined,
      false,
      30000
    );
  }

  async getArrayBuffer(path: string, extraHeaders?: Record<string, string>): Promise<ArrayBuffer> {
    const resp = await HttpClient.rawRequest(
      `${this.baseUrl}${path}`,
      http.RequestMethod.GET,
      this.buildHeaders('', extraHeaders),
      undefined,
      true,
      60000
    );
    if (resp.statusCode < 200 || resp.statusCode > 299) {
      throw new Error(`HTTP ${resp.statusCode}`);
    }
    if (!resp.bodyBuffer) {
      throw new Error('Unexpected binary response type');
    }
    return resp.bodyBuffer;
  }

  async put(path: string, data: object, extraHeaders?: Record<string, string>): Promise<void> {
    await this.request(
      path,
      http.RequestMethod.PUT,
      JSON.stringify(data),
      'application/json',
      extraHeaders
    );
  }

  async putBinary(
    path: string,
    buffer: ArrayBuffer,
    contentType: string = 'application/octet-stream',
    extraHeaders?: Record<string, string>
  ): Promise<void> {
    await this.request(path, http.RequestMethod.PUT, buffer, contentType, extraHeaders, 120000);
  }

  async post<T>(path: string, data: object, extraHeaders?: Record<string, string>): Promise<T> {
    const resp = await this.request(
      path,
      http.RequestMethod.POST,
      JSON.stringify(data),
      'application/json',
      extraHeaders
    );
    if (!resp.bodyText) {
      return this.parseJson<T>('null');
    }
    return this.parseJson<T>(resp.bodyText);
  }

  async patch<T>(path: string, data: object, extraHeaders?: Record<string, string>): Promise<T> {
    // Use HTTP.RequestMethod.PUT fallback only if PATCH isn't available; HarmonyOS http supports custom/OPTIONS/etc.
    const resp = await this.request(
      path,
      'PATCH' as http.RequestMethod,
      JSON.stringify(data),
      'application/json',
      extraHeaders
    );
    if (!resp.bodyText) {
      return this.parseJson<T>('{}');
    }
    return this.parseJson<T>(resp.bodyText);
  }

  async delete(path: string, extraHeaders?: Record<string, string>): Promise<void> {
    await this.request(path, http.RequestMethod.DELETE, undefined, '', extraHeaders);
  }

  async postMultipart<T>(path: string, fields: MultipartField[]): Promise<T> {
    const boundary = `----SyncClipboard${Date.now()}${Math.random().toString(16).slice(2)}`;
    const body = this.buildMultipartBody(boundary, fields);
    const resp = await this.request(
      path,
      http.RequestMethod.POST,
      body,
      `multipart/form-data; boundary=${boundary}`
    );
    if (!resp.bodyText) {
      return this.parseJson<T>('null');
    }
    return this.parseJson<T>(resp.bodyText);
  }

  /**
   * Multipart upload with optional binary file attachment (used by POST /api/history)
   */
  async postMultipartWithBinary(
    path: string,
    fields: MultipartField[],
    fileFieldName?: string,
    fileName?: string,
    fileBuffer?: ArrayBuffer
  ): Promise<string> {
    const boundary = `----SyncClipboard${Date.now()}${Math.random().toString(16).slice(2)}`;
    const chunks: Uint8Array[] = [];

    for (let i = 0; i < fields.length; i++) {
      const f = fields[i];
      const part =
        `--${boundary}\r\n` +
        `Content-Disposition: form-data; name="${f.key}"\r\n\r\n` +
        `${f.value}\r\n`;
      chunks.push(HashUtil.stringToUint8Array(part));
    }

    if (fileFieldName && fileName && fileBuffer) {
      const safeFileName = fileName.replace(/"/g, '_');
      const headerPart =
        `--${boundary}\r\n` +
        `Content-Disposition: form-data; name="${fileFieldName}"; filename="${safeFileName}"\r\n` +
        `Content-Type: application/octet-stream\r\n\r\n`;
      chunks.push(HashUtil.stringToUint8Array(headerPart));
      chunks.push(new Uint8Array(fileBuffer));
      chunks.push(HashUtil.stringToUint8Array('\r\n'));
    }

    chunks.push(HashUtil.stringToUint8Array(`--${boundary}--\r\n`));

    let totalLen = 0;
    for (let i = 0; i < chunks.length; i++) {
      totalLen += chunks[i].byteLength;
    }
    const merged = new Uint8Array(totalLen);
    let offset = 0;
    for (let i = 0; i < chunks.length; i++) {
      merged.set(chunks[i], offset);
      offset += chunks[i].byteLength;
    }

    const resp = await this.request(
      path,
      http.RequestMethod.POST,
      merged.buffer,
      `multipart/form-data; boundary=${boundary}`,
      undefined,
      120000
    );
    return resp.bodyText;
  }

  private buildMultipartBody(boundary: string, fields: MultipartField[]): string {
    let body = '';
    for (let i = 0; i < fields.length; i++) {
      const field = fields[i];
      body += `--${boundary}\r\n`;
      body += `Content-Disposition: form-data; name="${field.key}"\r\n\r\n`;
      body += `${field.value}\r\n`;
    }
    body += `--${boundary}--\r\n`;
    return body;
  }
}
