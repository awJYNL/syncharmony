import pasteboard from '@ohos.pasteboard';
import abilityAccessCtrl from '@ohos.abilityAccessCtrl';
import { image } from '@kit.ImageKit';
import { LogService } from '../services/LogService';

export interface DirectClipboardSnapshot {
  kind: 'empty' | 'text' | 'image';
  text?: string;
  pixelMap?: image.PixelMap;
  errorMessage?: string;
}

/**
 * Clipboard utility - supports both HarmonyOS PasteButton direct read (no ACL required)
 * and standard READ_PASTEBOARD permission read.
 */
export class ClipboardUtil {
  private static readonly log = LogService.getInstance();

  private static getAbilityContext(): Context {
    const context = AppStorage.get<Context>('abilityContext');
    if (!context) {
      throw new Error('Ability context is not initialized');
    }
    return context as Context;
  }

  /**
   * Request READ_PASTEBOARD permission (never permanently caches false so user can grant later)
   */
  static async ensureReadPermission(): Promise<boolean> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(
        ClipboardUtil.getAbilityContext(),
        ['ohos.permission.READ_PASTEBOARD']
      );
      return result.authResults.length > 0 && result.authResults[0] === 0;
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      if (message.includes('12100011')) {
        return true;
      }
      ClipboardUtil.log.warn('ClipboardUtil', `ensureReadPermission denied/error: ${message}`);
      return false;
    }
  }

  /**
   * Read both text and image in ONE single pasteboard.getData() call.
   * When skipPermissionCheck=true (inside HarmonyOS PasteButton.onClick), skips ACL check
   * so the temporary system authorization works immediately without READ_PASTEBOARD ACL.
   */
  static async readSnapshot(skipPermissionCheck: boolean): Promise<DirectClipboardSnapshot> {
    try {
      if (!skipPermissionCheck) {
        const hasPerm = await ClipboardUtil.ensureReadPermission();
        if (!hasPerm) {
          // Still try direct getData in case the system allows same-app or granted access
          ClipboardUtil.log.warn('ClipboardUtil', 'READ_PASTEBOARD not granted, attempting direct read');
        }
      }

      const systemPasteboard = pasteboard.getSystemPasteboard();
      const hasData = await systemPasteboard.hasData();
      if (!hasData) {
        return { kind: 'empty' };
      }

      const pasteData = await systemPasteboard.getData();
      const primaryMimeType = pasteData.getPrimaryMimeType();

      if (primaryMimeType === pasteboard.MIMETYPE_PIXELMAP) {
        const pm = pasteData.getPrimaryPixelMap();
        if (pm) {
          return { kind: 'image', pixelMap: pm };
        }
      }

      let text = '';
      if (primaryMimeType === pasteboard.MIMETYPE_TEXT_PLAIN) {
        text = pasteData.getPrimaryText() || '';
      } else if (primaryMimeType === pasteboard.MIMETYPE_TEXT_HTML) {
        text = pasteData.getPrimaryText() || pasteData.getPrimaryHtml() || '';
      } else if (primaryMimeType === pasteboard.MIMETYPE_TEXT_URI) {
        text = pasteData.getPrimaryUri() || '';
      } else if (pasteData.getRecordCount() > 0) {
        const rec = pasteData.getRecord(0);
        text = rec.toPlainText() || '';
      }

      if (text && text.length > 0) {
        return { kind: 'text', text: text };
      }
      return { kind: 'empty' };
    } catch (error) {
      const msg = error instanceof Error ? error.message : JSON.stringify(error);
      ClipboardUtil.log.warn('ClipboardUtil', `readSnapshot(skip=${skipPermissionCheck}) error: ${msg}`);
      return { kind: 'empty', errorMessage: msg };
    }
  }

  static async getClipboardText(): Promise<string> {
    const snap = await ClipboardUtil.readSnapshot(false);
    return snap.kind === 'text' ? (snap.text || '') : '';
  }

  static async getClipboardImage(): Promise<image.PixelMap | undefined> {
    const snap = await ClipboardUtil.readSnapshot(false);
    return snap.kind === 'image' ? snap.pixelMap : undefined;
  }

  static async setClipboardText(text: string): Promise<void> {
    try {
      const systemPasteboard = pasteboard.getSystemPasteboard();
      const pasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      await systemPasteboard.setData(pasteData);
    } catch (error) {
      ClipboardUtil.log.error('ClipboardUtil', `setClipboardText error: ${JSON.stringify(error)}`);
      throw new Error('Failed to set clipboard text');
    }
  }

  static async setClipboardImage(pixelMap: image.PixelMap): Promise<void> {
    try {
      const systemPasteboard = pasteboard.getSystemPasteboard();
      const pasteData = pasteboard.createData(pasteboard.MIMETYPE_PIXELMAP, pixelMap);
      await systemPasteboard.setData(pasteData);
    } catch (error) {
      ClipboardUtil.log.error('ClipboardUtil', `setClipboardImage error: ${JSON.stringify(error)}`);
      throw new Error('Failed to set clipboard image');
    }
  }

  static onUpdate(callback: () => void): void {
    try {
      pasteboard.getSystemPasteboard().on('update', callback);
    } catch (_e) {
      // ignore
    }
  }

  static offUpdate(callback?: () => void): void {
    try {
      pasteboard.getSystemPasteboard().off('update', callback);
    } catch (_e) {
      // ignore
    }
  }
}
