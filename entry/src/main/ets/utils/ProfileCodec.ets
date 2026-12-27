import { ClipboardContentType, ProfileDto } from '../types/ApiTypes';
import { HashUtil } from './HashUtil';

/**
 * Official SyncClipboard.json serializer/parser:
 * - Case-insensitive parsing (supports camelCase, PascalCase, and legacy v2 Type/Clipboard/File)
 * - Exact official hash rules:
 *   - Text: hash = SHA256(text).toUpperCase()
 *   - Image/File: transferDataHash = SHA256(fileBytes).toUpperCase(),
 *                 hash = SHA256(fileName + "|" + transferDataHash).toUpperCase()
 */
export class ProfileCodec {
  private static pick(obj: Record<string, Object>, keys: string[]): Object | undefined {
    for (let i = 0; i < keys.length; i++) {
      const val = obj[keys[i]];
      if (val !== undefined && val !== null) {
        return val;
      }
    }
    return undefined;
  }

  static parseProfileJson(rawJson: string): ProfileDto {
    const trimmed = (rawJson || '').trim();
    if (!trimmed) {
      return { type: 'Text', text: '', hasData: false };
    }
    const obj = JSON.parse(trimmed) as Record<string, Object>;
    const rawType = String(ProfileCodec.pick(obj, ['type', 'Type']) ?? 'Text');
    let type: ClipboardContentType = 'Text';
    if (rawType === 'Image' || rawType === 'File' || rawType === 'Group' || rawType === 'Text') {
      type = rawType as ClipboardContentType;
    }

    const rawText = ProfileCodec.pick(obj, ['text', 'Text', 'clipboard', 'Clipboard']);
    const rawDataName = ProfileCodec.pick(obj, ['dataName', 'DataName', 'file', 'File']);
    const rawHash = ProfileCodec.pick(obj, ['hash', 'Hash']);
    const rawTransferHash = ProfileCodec.pick(obj, ['transferDataHash', 'TransferDataHash']);
    const rawHasData = ProfileCodec.pick(obj, ['hasData', 'HasData']);
    const rawSize = ProfileCodec.pick(obj, ['size', 'Size']);

    const dataName = rawDataName !== undefined && String(rawDataName).length > 0
      ? String(rawDataName)
      : undefined;
    const text = rawText !== undefined ? String(rawText) : (dataName || '');
    const hasData = rawHasData !== undefined
      ? Boolean(rawHasData)
      : (type !== 'Text' && Boolean(dataName));

    return {
      type: type,
      text: text,
      hash: rawHash !== undefined && String(rawHash).length > 0 ? String(rawHash) : undefined,
      transferDataHash:
        rawTransferHash !== undefined && String(rawTransferHash).length > 0
          ? String(rawTransferHash)
          : undefined,
      hasData: hasData,
      dataName: dataName,
      size: rawSize !== undefined ? Number(rawSize) : undefined
    };
  }

  static normalizeSingleFileType(requestedType: 'Image' | 'File', fileName: string): 'Image' | 'File' {
    if (requestedType === 'Image' && /\.(jpg|jpeg|gif|bmp|png)$/i.test(fileName)) {
      return 'Image';
    }
    if (/\.(jpg|jpeg|gif|bmp|png)$/i.test(fileName)) {
      return 'Image';
    }
    return 'File';
  }

  static async buildBinaryProfile(
    requestedType: 'Image' | 'File',
    fileName: string,
    buffer: ArrayBuffer
  ): Promise<ProfileDto> {
    const hashes = await HashUtil.calculateFileProfileHashFromBuffer(fileName, buffer);
    const profileHash = hashes[0];
    const fileHash = hashes[1];
    const finalType = ProfileCodec.normalizeSingleFileType(requestedType, fileName);

    return {
      type: finalType,
      text: fileName,
      hash: profileHash,
      transferDataHash: fileHash,
      hasData: true,
      dataName: fileName,
      size: buffer.byteLength
    };
  }
}
