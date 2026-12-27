import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { common, Want } from '@kit.AbilityKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { picker, fileUri } from '@kit.CoreFileKit';
import fs from '@ohos.file.fs';
import { LogService } from '../services/LogService';

export interface PickedLocalFile {
  uri: string;
  localPath: string;
  fileName: string;
  fileSize: number;
  isImage: boolean;
}

export class ShareUtil {
  private static readonly log = LogService.getInstance();

  private static getUIAbilityContext(): common.UIAbilityContext {
    const ctx = AppStorage.get<Context>('abilityContext');
    if (!ctx) {
      throw new Error('Ability context is not initialized');
    }
    return ctx as common.UIAbilityContext;
  }

  /**
   * Share plain text using HarmonyOS Share Kit
   */
  static async shareText(text: string, title?: string): Promise<void> {
    const context = ShareUtil.getUIAbilityContext();
    const sharedData = new systemShare.SharedData({
      utd: utd.UniformDataType.PLAIN_TEXT,
      content: text,
      title: title || 'SyncClipboard'
    });
    const controller = new systemShare.ShareController(sharedData);
    await controller.show(context, {
      selectionMode: systemShare.SelectionMode.SINGLE,
      previewMode: systemShare.SharePreviewMode.DEFAULT
    });
  }

  /**
   * Share a local file or image via HarmonyOS Share Kit
   */
  static async shareLocalFile(filePath: string, fileName: string, isImage: boolean): Promise<void> {
    const context = ShareUtil.getUIAbilityContext();
    const uri = fileUri.getUriFromPath(filePath);
    const dataType = isImage ? utd.UniformDataType.IMAGE : utd.UniformDataType.FILE;
    const sharedData = new systemShare.SharedData({
      utd: dataType,
      uri: uri,
      title: fileName
    });
    const controller = new systemShare.ShareController(sharedData);
    await controller.show(context, {
      selectionMode: systemShare.SelectionMode.SINGLE,
      previewMode: systemShare.SharePreviewMode.DETAIL
    });
  }

  /**
   * Open an external HTTP/HTTPS link using system browser
   */
  static async openLink(url: string): Promise<void> {
    const context = ShareUtil.getUIAbilityContext();
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: url
    };
    await context.startAbility(want);
  }

  /**
   * Pick an image from Gallery and copy into app sandbox cache for upload
   */
  static async pickImage(): Promise<PickedLocalFile | null> {
    const photoPicker = new photoAccessHelper.PhotoViewPicker();
    const options = new photoAccessHelper.PhotoSelectOptions();
    options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
    options.maxSelectNumber = 1;
    const result = await photoPicker.select(options);
    if (!result || !result.photoUris || result.photoUris.length === 0) {
      return null;
    }
    return await ShareUtil.copyUriToSandbox(result.photoUris[0], true);
  }

  /**
   * Pick a document/file and copy into app sandbox cache for upload
   */
  static async pickFile(): Promise<PickedLocalFile | null> {
    const context = ShareUtil.getUIAbilityContext();
    const docPicker = new picker.DocumentViewPicker(context);
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    const uris = await docPicker.select(options);
    if (!uris || uris.length === 0) {
      return null;
    }
    const selectedUri = uris[0];
    const lower = selectedUri.toLowerCase();
    const isImage =
      lower.endsWith('.png') ||
      lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.gif') ||
      lower.endsWith('.bmp');
    return await ShareUtil.copyUriToSandbox(selectedUri, isImage);
  }

  /**
   * Copy a HarmonyOS picker/share URI into app cache directory so standard fs & http can read it
   */
  static async copyUriToSandbox(sourceUri: string, isImage: boolean): Promise<PickedLocalFile> {
    const context = ShareUtil.getUIAbilityContext();
    const uploadDir = `${context.cacheDir}/uploads`;
    try {
      if (!fs.accessSync(uploadDir)) {
        fs.mkdirSync(uploadDir, true);
      }
    } catch (e) {
      ShareUtil.log.warn('ShareUtil', `mkdir uploads warning: ${String(e)}`);
    }

    const decoded = decodeURIComponent(sourceUri);
    const segments = decoded.split('/');
    let rawName = segments.length > 0 ? segments[segments.length - 1] : '';
    if (!rawName || rawName.indexOf('.') < 0) {
      rawName = isImage ? `image_${Date.now()}.png` : `file_${Date.now()}.bin`;
    }
    const safeName = rawName.replace(/[\\/:*?"<>|]/g, '_');
    const targetPath = `${uploadDir}/${Date.now()}_${safeName}`;

    const srcFile = fs.openSync(sourceUri, fs.OpenMode.READ_ONLY);
    const dstFile = fs.openSync(
      targetPath,
      fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC
    );
    let totalBytes = 0;
    try {
      const buf = new ArrayBuffer(256 * 1024);
      while (true) {
        const readLen = fs.readSync(srcFile.fd, buf);
        if (readLen <= 0) {
          break;
        }
        fs.writeSync(dstFile.fd, buf, { length: readLen });
        totalBytes += readLen;
      }
    } finally {
      fs.closeSync(srcFile);
      fs.closeSync(dstFile);
    }

    return {
      uri: sourceUri,
      localPath: targetPath,
      fileName: safeName,
      fileSize: totalBytes,
      isImage: isImage
    };
  }
}
