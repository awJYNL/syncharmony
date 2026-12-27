import http from '@ohos.net.http';
import { HttpClient } from './HttpClient';
import { ISyncBackend } from './ISyncBackend';
import { ProfileDto, ServerProfile, ServerType } from '../types/ApiTypes';
import { HashUtil } from '../utils/HashUtil';
import { ProfileCodec } from '../utils/ProfileCodec';

interface SignedS3Request {
  url: string;
  headers: Record<string, string>;
}

/**
 * S3-Compatible Object Storage Backend using AWS Signature V4
 */
export class S3Service implements ISyncBackend {
  private readonly serviceUrl: string;
  private readonly region: string;
  private readonly bucketName: string;
  private readonly objectPrefix: string;
  private readonly forcePathStyle: boolean;
  private readonly accessKeyId: string;
  private readonly secretAccessKey: string;

  constructor(profile: ServerProfile) {
    this.serviceUrl = (profile.url || '').trim().replace(/\/+$/, '');
    this.region = (profile.region || 'us-east-1').trim();
    this.bucketName = (profile.bucketName || '').trim();
    this.objectPrefix = (profile.objectPrefix || '').replace(/\\/g, '/').replace(/^\/+|\/+$/g, '');
    this.forcePathStyle = profile.forcePathStyle !== false;
    this.accessKeyId = (profile.username || '').trim();
    this.secretAccessKey = profile.password || '';
  }

  getBackendType(): ServerType {
    return 's3';
  }

  supportsHistory(): boolean {
    return false;
  }

  supportsSignalR(): boolean {
    return false;
  }

  private buildObjectKey(relKey: string): string {
    if (!this.objectPrefix) {
      return relKey;
    }
    return `${this.objectPrefix}/${relKey}`;
  }

  private encodeUriPath(path: string): string {
    return path
      .split('/')
      .map((seg: string) => encodeURIComponent(seg))
      .join('/');
  }

  private resolveEndpointHostAndPrefix(): [string, string, string] {
    let base = this.serviceUrl;
    if (!base) {
      base = `https://s3.${this.region}.amazonaws.com`;
    }
    const match = base.match(/^(https?:)\/\/([^\/]+)(.*)$/i);
    if (!match) {
      throw new Error('无效的 S3 端点地址');
    }
    const scheme = match[1];
    const host = match[2];
    const basePath = (match[3] || '').replace(/\/+$/, '');

    if (this.forcePathStyle) {
      const canonicalPrefix = `${basePath}/${this.bucketName}`;
      return [`${scheme}//${host}`, host, canonicalPrefix];
    }
    const virtualHost = `${this.bucketName}.${host}`;
    return [`${scheme}//${virtualHost}`, virtualHost, basePath];
  }

  private async signRequest(
    method: string,
    objectKey: string,
    extraHeaders?: Record<string, string>,
    canonicalQuery: string = ''
  ): Promise<SignedS3Request> {
    if (!this.bucketName) {
      throw new Error('请填写 S3 存储桶名称 (Bucket)');
    }
    if (!this.accessKeyId || !this.secretAccessKey) {
      throw new Error('请填写 S3 Access Key 与 Secret Key');
    }

    const endpoint = this.resolveEndpointHostAndPrefix();
    const origin = endpoint[0];
    const host = endpoint[1];
    const canonicalBucketPath = endpoint[2];

    const keySegment = objectKey ? `/${this.encodeUriPath(objectKey)}` : '/';
    const canonicalUri =
      objectKey
        ? `${this.encodeUriPath(canonicalBucketPath)}${keySegment}`
        : `${this.encodeUriPath(canonicalBucketPath)}/`;

    const now = new Date();
    const amzDate =
      `${now.getUTCFullYear()}` +
      `${(now.getUTCMonth() + 1).toString().padStart(2, '0')}` +
      `${now.getUTCDate().toString().padStart(2, '0')}T` +
      `${now.getUTCHours().toString().padStart(2, '0')}` +
      `${now.getUTCMinutes().toString().padStart(2, '0')}` +
      `${now.getUTCSeconds().toString().padStart(2, '0')}Z`;
    const dateStamp = amzDate.slice(0, 8);
    const payloadHash = 'UNSIGNED-PAYLOAD';

    const lowerHeaders: Record<string, string> = {};
    lowerHeaders['host'] = host;
    lowerHeaders['x-amz-content-sha256'] = payloadHash;
    lowerHeaders['x-amz-date'] = amzDate;
    if (extraHeaders) {
      const ek = Object.keys(extraHeaders);
      for (let i = 0; i < ek.length; i++) {
        lowerHeaders[ek[i].toLowerCase()] = extraHeaders[ek[i]].trim();
      }
    }

    const sortedKeys = Object.keys(lowerHeaders).sort();
    let canonicalHeaders = '';
    for (let i = 0; i < sortedKeys.length; i++) {
      const k = sortedKeys[i];
      canonicalHeaders += `${k}:${lowerHeaders[k]}\n`;
    }
    const signedHeaders = sortedKeys.join(';');

    const canonicalRequest =
      `${method}\n${canonicalUri}\n${canonicalQuery}\n${canonicalHeaders}\n${signedHeaders}\n${payloadHash}`;
    const canonicalRequestHash = await HashUtil.sha256HexLower(canonicalRequest);

    const credentialScope = `${dateStamp}/${this.region}/s3/aws4_request`;
    const stringToSign = `AWS4-HMAC-SHA256\n${amzDate}\n${credentialScope}\n${canonicalRequestHash}`;

    const kSecret = HashUtil.stringToUint8Array(`AWS4${this.secretAccessKey}`);
    const kDate = await HashUtil.hmacSha256(kSecret, dateStamp);
    const kRegion = await HashUtil.hmacSha256(kDate, this.region);
    const kService = await HashUtil.hmacSha256(kRegion, 's3');
    const kSigning = await HashUtil.hmacSha256(kService, 'aws4_request');
    const signatureBytes = await HashUtil.hmacSha256(kSigning, stringToSign);
    const signature = HashUtil.bytesToHex(signatureBytes).toLowerCase();

    const authorization =
      `AWS4-HMAC-SHA256 Credential=${this.accessKeyId}/${credentialScope}, ` +
      `SignedHeaders=${signedHeaders}, Signature=${signature}`;

    const reqHeaders: Record<string, string> = {
      'Host': host,
      'x-amz-date': amzDate,
      'x-amz-content-sha256': payloadHash,
      'Authorization': authorization
    };
    if (extraHeaders) {
      const ek = Object.keys(extraHeaders);
      for (let i = 0; i < ek.length; i++) {
        reqHeaders[ek[i]] = extraHeaders[ek[i]];
      }
    }

    const fullUrl = canonicalQuery ? `${origin}${canonicalUri}?${canonicalQuery}` : `${origin}${canonicalUri}`;
    return { url: fullUrl, headers: reqHeaders };
  }

  async getProfile(): Promise<ProfileDto> {
    const key = this.buildObjectKey('SyncClipboard.json');
    const signed = await this.signRequest('GET', key);
    const resp = await HttpClient.rawRequest(signed.url, http.RequestMethod.GET, signed.headers);
    if (resp.statusCode === 404) {
      return { type: 'Text', text: '', hasData: false };
    }
    if (resp.statusCode < 200 || resp.statusCode > 299) {
      throw new Error(`S3 HTTP ${resp.statusCode}: ${resp.bodyText}`);
    }
    return ProfileCodec.parseProfileJson(resp.bodyText);
  }

  async putProfile(profile: ProfileDto): Promise<void> {
    const key = this.buildObjectKey('SyncClipboard.json');
    const body = JSON.stringify(profile);
    const md5 = await HashUtil.md5Base64FromString(body);
    const signed = await this.signRequest('PUT', key, {
      'Content-Type': 'application/json; charset=utf-8',
      'Content-MD5': md5
    });
    const resp = await HttpClient.rawRequest(
      signed.url,
      http.RequestMethod.PUT,
      signed.headers,
      body
    );
    if (resp.statusCode < 200 || resp.statusCode > 299) {
      throw new Error(`S3 PUT HTTP ${resp.statusCode}: ${resp.bodyText}`);
    }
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
    const key = this.buildObjectKey(`file/${fileName}`);
    const md5 = await HashUtil.md5Base64FromBuffer(buffer);
    const signed = await this.signRequest('PUT', key, {
      'Content-Type': 'application/octet-stream',
      'Content-MD5': md5
    });
    const resp = await HttpClient.rawRequest(
      signed.url,
      http.RequestMethod.PUT,
      signed.headers,
      buffer,
      false,
      120000
    );
    if (resp.statusCode < 200 || resp.statusCode > 299) {
      throw new Error(`S3 Upload HTTP ${resp.statusCode}: ${resp.bodyText}`);
    }
    await this.putProfile(profile);
    return profile;
  }

  async downloadProfileBinary(profile: ProfileDto): Promise<ArrayBuffer> {
    if (!profile.dataName) {
      throw new Error('Missing dataName in S3 profile');
    }
    const key = this.buildObjectKey(`file/${profile.dataName}`);
    const signed = await this.signRequest('GET', key);
    const resp = await HttpClient.rawRequest(
      signed.url,
      http.RequestMethod.GET,
      signed.headers,
      undefined,
      true,
      60000
    );
    if (resp.statusCode < 200 || resp.statusCode > 299 || !resp.bodyBuffer) {
      throw new Error(`S3 Download HTTP ${resp.statusCode}`);
    }
    return resp.bodyBuffer;
  }

  async downloadProfileText(profile: ProfileDto): Promise<string> {
    return profile.text;
  }

  async testConnection(): Promise<string> {
    const start = Date.now();
    const query = `list-type=2&max-keys=1&prefix=${encodeURIComponent(this.objectPrefix)}`;
    const signed = await this.signRequest('GET', '', undefined, query);
    const resp = await HttpClient.rawRequest(signed.url, http.RequestMethod.GET, signed.headers);
    const latency = Date.now() - start;
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return `S3 OK (${latency}ms)`;
    }
    throw new Error(`S3 HTTP ${resp.statusCode}: ${resp.bodyText.slice(0, 120)}`);
  }
}
