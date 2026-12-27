import fs from '@ohos.file.fs';
import { LogService } from './LogService';

/**
 * Manages cached attachments, downloaded images, and upload staging files
 */
export class CacheService {
  private static instance: CacheService;
  private readonly log = LogService.getInstance();

  private constructor() {}

  static getInstance(): CacheService {
    if (!CacheService.instance) {
      CacheService.instance = new CacheService();
    }
    return CacheService.instance;
  }

  private getBaseCacheDir(): string {
    const context = AppStorage.get<Context>('abilityContext');
    if (!context) {
      throw new Error('Ability context is not initialized');
    }
    return (context as Context).cacheDir;
  }

  getAttachmentsDir(): string {
    const dir = `${this.getBaseCacheDir()}/attachments`;
    this.ensureDir(dir);
    return dir;
  }

  getUploadsDir(): string {
    const dir = `${this.getBaseCacheDir()}/uploads`;
    this.ensureDir(dir);
    return dir;
  }

  private ensureDir(path: string): void {
    try {
      if (!fs.accessSync(path)) {
        fs.mkdirSync(path, true);
      }
    } catch (e) {
      this.log.warn('CacheService', `ensureDir failed: ${String(e)}`);
    }
  }

  saveAttachment(key: string, buffer: ArrayBuffer, ext: string = '.bin'): string {
    const safeKey = key.replace(/[^a-zA-Z0-9_-]/g, '_');
    const safeExt = ext.startsWith('.') ? ext : `.${ext}`;
    const target = `${this.getAttachmentsDir()}/${safeKey}${safeExt}`;
    const file = fs.openSync(
      target,
      fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC
    );
    try {
      fs.writeSync(file.fd, buffer);
    } finally {
      fs.closeSync(file);
    }
    return target;
  }

  readFileAsArrayBuffer(filePath: string): ArrayBuffer {
    const stat = fs.statSync(filePath);
    const size = stat.size;
    const output = new Uint8Array(size);
    const chunkSize = 256 * 1024;
    const chunkBuf = new ArrayBuffer(chunkSize);
    const file = fs.openSync(filePath, fs.OpenMode.READ_ONLY);
    try {
      let offset = 0;
      while (offset < size) {
        const toRead = Math.min(chunkSize, size - offset);
        const readLen = fs.readSync(file.fd, chunkBuf, { offset: offset, length: toRead });
        if (readLen <= 0) {
          break;
        }
        output.set(new Uint8Array(chunkBuf, 0, readLen), offset);
        offset += readLen;
      }
    } finally {
      fs.closeSync(file);
    }
    return output.buffer;
  }

  getCachedAttachmentPath(key: string): string {
    const dir = this.getAttachmentsDir();
    const safeKey = key.replace(/[^a-zA-Z0-9_-]/g, '_');
    try {
      const files = fs.listFileSync(dir);
      for (let i = 0; i < files.length; i++) {
        if (files[i].startsWith(`${safeKey}.`)) {
          return `${dir}/${files[i]}`;
        }
      }
    } catch (_e) {
      // ignore
    }
    return '';
  }

  getTotalCacheBytes(): number {
    return this.calcDirBytes(this.getAttachmentsDir()) + this.calcDirBytes(this.getUploadsDir());
  }

  private calcDirBytes(dir: string): number {
    let total = 0;
    try {
      if (!fs.accessSync(dir)) {
        return 0;
      }
      const names = fs.listFileSync(dir);
      for (let i = 0; i < names.length; i++) {
        try {
          const st = fs.statSync(`${dir}/${names[i]}`);
          if (st.isFile()) {
            total += st.size;
          }
        } catch (_e) {
          // ignore
        }
      }
    } catch (_e) {
      return 0;
    }
    return total;
  }

  clearAllCache(): number {
    let removed = 0;
    removed += this.clearDir(this.getAttachmentsDir());
    removed += this.clearDir(this.getUploadsDir());
    this.log.info('CacheService', `Cleared ${removed} cached files`);
    return removed;
  }

  private clearDir(dir: string): number {
    let count = 0;
    try {
      if (!fs.accessSync(dir)) {
        return 0;
      }
      const names = fs.listFileSync(dir);
      for (let i = 0; i < names.length; i++) {
        try {
          fs.unlinkSync(`${dir}/${names[i]}`);
          count += 1;
        } catch (_e) {
          // ignore
        }
      }
    } catch (_e) {
      return 0;
    }
    return count;
  }
}
