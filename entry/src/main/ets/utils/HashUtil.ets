import cryptoFramework from '@ohos.security.cryptoFramework';
import fs from '@ohos.file.fs';
import util from '@ohos.util';

/**
 * Hash & Crypto utility - SHA256, HMAC-SHA256, MD5 Base64, UTF-8 & Base64 helpers
 */
export class HashUtil {
  static stringToUint8Array(str: string): Uint8Array {
    const encoder = new util.TextEncoder();
    return encoder.encodeInto(str);
  }

  static uint8ArrayToString(bytes: Uint8Array): string {
    const decoder = util.TextDecoder.create('utf-8');
    return decoder.decodeToString(bytes);
  }

  static bytesToHex(bytes: Uint8Array): string {
    const parts: string[] = [];
    for (let i = 0; i < bytes.length; i++) {
      parts.push(bytes[i].toString(16).padStart(2, '0'));
    }
    return parts.join('');
  }

  static bytesToBase64(bytes: Uint8Array): string {
    const helper = new util.Base64Helper();
    return helper.encodeToStringSync(bytes);
  }

  static stringToBase64(str: string): string {
    return HashUtil.bytesToBase64(HashUtil.stringToUint8Array(str));
  }

  /**
   * Calculate SHA256 hash of text (uppercase hex - SyncClipboard profile hash standard)
   */
  static async calculateTextHash(text: string): Promise<string> {
    return (await HashUtil.sha256BytesHex(HashUtil.stringToUint8Array(text))).toUpperCase();
  }

  /**
   * Calculate SHA256 hash of ArrayBuffer (uppercase hex) - used as transferDataHash
   */
  static async calculateBufferHash(buffer: ArrayBuffer): Promise<string> {
    return (await HashUtil.sha256BytesHex(new Uint8Array(buffer))).toUpperCase();
  }

  /**
   * Calculate official SyncClipboard file/image profileHash:
   * profileHash = SHA256(fileName + "|" + fileHash.toUpperCase()).toUpperCase()
   */
  static async calculateFileProfileHashFromBuffer(
    fileName: string,
    buffer: ArrayBuffer
  ): Promise<[string, string]> {
    const fileHash = await HashUtil.calculateBufferHash(buffer);
    const profileHash = await HashUtil.calculateTextHash(`${fileName}|${fileHash}`);
    return [profileHash, fileHash];
  }

  /**
   * Calculate SHA256 hash of a file on disk (uppercase hex, streaming chunks)
   */
  static async calculateFileHash(filePath: string): Promise<string> {
    const md = cryptoFramework.createMd('SHA256');
    const file = fs.openSync(filePath, fs.OpenMode.READ_ONLY);
    try {
      const chunkSize = 256 * 1024;
      const buf = new ArrayBuffer(chunkSize);
      let offset = 0;
      while (true) {
        const bytesRead = fs.readSync(file.fd, buf, { offset: offset, length: chunkSize });
        if (bytesRead <= 0) {
          break;
        }
        const slice = bytesRead === chunkSize ? new Uint8Array(buf) : new Uint8Array(buf, 0, bytesRead);
        await md.update({ data: slice });
        offset += bytesRead;
      }
      const digest = await md.digest();
      return HashUtil.bytesToHex(new Uint8Array(digest.data)).toUpperCase();
    } finally {
      fs.closeSync(file);
    }
  }

  /**
   * Calculate lowercase SHA256 hex (used for AWS SigV4)
   */
  static async sha256HexLower(text: string): Promise<string> {
    return (await HashUtil.sha256BytesHex(HashUtil.stringToUint8Array(text))).toLowerCase();
  }

  static async sha256BytesHex(bytes: Uint8Array): Promise<string> {
    const md = cryptoFramework.createMd('SHA256');
    if (bytes.byteLength > 0) {
      await md.update({ data: bytes });
    }
    const result = await md.digest();
    return HashUtil.bytesToHex(new Uint8Array(result.data));
  }

  /**
   * Calculate MD5 Base64 (used for S3 Content-MD5 header)
   */
  static async md5Base64FromString(text: string): Promise<string> {
    const md = cryptoFramework.createMd('MD5');
    const bytes = HashUtil.stringToUint8Array(text);
    if (bytes.byteLength > 0) {
      await md.update({ data: bytes });
    }
    const result = await md.digest();
    return HashUtil.bytesToBase64(new Uint8Array(result.data));
  }

  static async md5Base64FromBuffer(buffer: ArrayBuffer): Promise<string> {
    const md = cryptoFramework.createMd('MD5');
    const bytes = new Uint8Array(buffer);
    if (bytes.byteLength > 0) {
      await md.update({ data: bytes });
    }
    const result = await md.digest();
    return HashUtil.bytesToBase64(new Uint8Array(result.data));
  }

  /**
   * Pure HMAC-SHA256 using HarmonyOS cryptoFramework (for AWS S3 SigV4 signing)
   */
  static async hmacSha256(key: Uint8Array, message: string): Promise<Uint8Array> {
    const symKeyGenerator = cryptoFramework.createSymKeyGenerator('HMAC');
    const symKey = await symKeyGenerator.convertKey({ data: key });
    const mac = cryptoFramework.createMac('SHA256');
    await mac.init(symKey);
    const msgBytes = HashUtil.stringToUint8Array(message);
    if (msgBytes.byteLength > 0) {
      await mac.update({ data: msgBytes });
    }
    const macResult = await mac.doFinal();
    return new Uint8Array(macResult.data);
  }
}
