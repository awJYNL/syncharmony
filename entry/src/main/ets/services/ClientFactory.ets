import { ServerProfile } from '../types/ApiTypes';
import { ConfigService } from './ConfigService';
import { ISyncBackend } from './ISyncBackend';
import { SyncClipboardService } from './SyncClipboardService';
import { WebDAVService } from './WebDAVService';
import { S3Service } from './S3Service';

/**
 * Factory creating the appropriate backend client for a ServerProfile
 */
export class ClientFactory {
  static create(profile: ServerProfile): ISyncBackend {
    if (profile.type === 'webdav') {
      return new WebDAVService(profile.url, profile.username, profile.password);
    }
    if (profile.type === 's3') {
      return new S3Service(profile);
    }
    return new SyncClipboardService(profile.url, profile.username, profile.password);
  }

  static createActive(): ISyncBackend | null {
    const active = ConfigService.getInstance().getActiveServer();
    if (!active) {
      return null;
    }
    return ClientFactory.create(active);
  }

  static createActiveSyncClipboard(): SyncClipboardService | null {
    const active = ConfigService.getInstance().getActiveServer();
    if (!active || active.type !== 'syncclipboard') {
      return null;
    }
    return new SyncClipboardService(active.url, active.username, active.password);
  }
}
