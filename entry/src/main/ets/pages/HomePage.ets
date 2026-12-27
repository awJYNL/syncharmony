import { ConfigurationConstant } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { ClipboardUtil } from '../utils/ClipboardUtil';
import { ConfigService } from '../services/ConfigService';
import { ClientFactory } from '../services/ClientFactory';
import { SignalRService } from '../services/SignalRService';
import { PollingController } from '../services/PollingController';
import { HistoryStorageService } from '../services/HistoryStorageService';
import { CacheService } from '../services/CacheService';
import { LogService } from '../services/LogService';
import { ThemePalette, ThemeUtil } from '../utils/ThemeUtil';
import { I18nUtil } from '../utils/I18nUtil';
import { ImageUtil } from '../utils/ImageUtil';
import { ShareUtil } from '../utils/ShareUtil';
import { HashUtil } from '../utils/HashUtil';
import {
  ClipboardContent,
  HistoryRecordDto,
  IncomingSharePayload,
  ProfileDto
} from '../types/ApiTypes';
import { AmbientBackground } from '../components/AmbientBackground';
import { ClipboardSectionCard } from '../components/ClipboardSectionCard';
import { WordPickerSheet } from '../components/WordPickerSheet';
import { ImageViewerModal } from '../components/ImageViewerModal';

/**
 * HarmonyOS Fluid Glass Home Page:
 * - Luminous ambient backdrop
 * - Top Brand Header + Live Server Status Capsule
 * - Exposed 4-pill Quick Actions Strip (Upload Image / Upload File / Pull Remote / Auto Sync)
 * - Independent Frosted Glass Remote & Local Clipboard Cards (zero overlapping FABs!)
 */
@Component
export default struct HomePage {
  @State remoteContent: ClipboardContent | null = null;
  @State remoteImage?: image.PixelMap = undefined;
  @State remoteRenderVersion: number = 0;

  @State localContent: ClipboardContent | null = null;
  @State localImage?: image.PixelMap = undefined;
  @State localRenderVersion: number = 0;

  @State activeServerName: string = '';
  @State activeServerTypeLabel: string = '';
  @State isRefreshing: boolean = false;
  @State isUploading: boolean = false;
  @State isCopyingRemote: boolean = false;
  @State statusMessage: string = '';
  @State statusIsError: boolean = false;

  @State wordPickerText: string = '';
  @State @Watch('syncTabBarVisibility') showWordPicker: boolean = false;
  @State viewerImage?: image.PixelMap = undefined;
  @State viewerTitle: string = '';
  @State viewerIsRemote: boolean = true;
  @State @Watch('syncTabBarVisibility') showImageViewer: boolean = false;

  @StorageLink('appTheme') appTheme: string = 'auto';
  @StorageLink('preferPureBlackInDark') preferPureBlackInDark: boolean = false;
  @StorageLink('appAccent') appAccent: string = 'blue';
  @StorageLink('appLanguage') appLanguage: string = 'auto';
  @StorageLink('systemColorMode') systemColorMode: number =
    ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  @StorageLink('safeAreaTop') safeAreaTop: number = 44;
  @StorageLink('safeAreaBottom') safeAreaBottom: number = 0;
  @StorageLink('signalRState') signalRState: string = 'disconnected';
  @StorageLink('isPollingEnabled') isPollingEnabled: boolean = false;
  @StorageLink('historyRefreshToken') historyRefreshToken: number = 0;
  @StorageLink('configVersion') @Watch('onConfigVersionChange') configVersion: number = 0;
  @StorageLink('foregroundToken') @Watch('onForegroundResume') foregroundToken: number = 0;
  @StorageLink('incomingShareToken') @Watch('onIncomingShareChange') incomingShareToken: number = 0;

  private readonly pollingController: PollingController = new PollingController();
  private readonly historyStorage: HistoryStorageService = HistoryStorageService.getInstance();
  private readonly cacheService: CacheService = CacheService.getInstance();
  private readonly log: LogService = LogService.getInstance();
  private remoteBinaryCache?: ArrayBuffer = undefined;
  private unsubProfile: (() => void) | null = null;
  private unsubHistory: (() => void) | null = null;
  private statusTimer: number = -1;
  private lastKnownLocalHash: string = '';
  private lastRemoteSignature: string = '';
  private isPullingRemote: boolean = false;
  private readonly clipboardUpdateHandler = (): void => {
    void this.loadLocalClipboard(true, false);
  };

  private getPalette(): ThemePalette {
    return ThemeUtil.getPalette(
      this.appTheme as 'light' | 'dark' | 'auto',
      this.systemColorMode,
      this.preferPureBlackInDark,
      this.appAccent
    );
  }

  private refreshActiveServerSummary(): void {
    const active = ConfigService.getInstance().getActiveServer();
    if (!active) {
      this.activeServerName = '';
      this.activeServerTypeLabel = '';
      return;
    }
    this.activeServerName = active.name || 'Server';
    this.activeServerTypeLabel =
      active.type === 'webdav' ? 'WebDAV' : active.type === 's3' ? 'S3' : 'Sync';
  }

  private showToast(msg: string, isError: boolean = false): void {
    this.statusMessage = msg;
    this.statusIsError = isError;
    if (this.statusTimer !== -1) {
      clearTimeout(this.statusTimer);
    }
    this.statusTimer = setTimeout(() => {
      this.statusMessage = '';
      this.statusTimer = -1;
    }, 2600);
    try {
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1800 });
    } catch (_e) {
      // ignore
    }
  }

  aboutToAppear(): void {
    ClipboardUtil.onUpdate(this.clipboardUpdateHandler);
    this.unsubProfile = SignalRService.getInstance().onProfileChanged((profile: ProfileDto) => {
      void this.applyRemoteProfile(profile, true, true);
    });
    this.unsubHistory = SignalRService.getInstance().onHistoryChanged((record: HistoryRecordDto) => {
      void this.historyStorage.upsertRecord(record).then(() => {
        this.historyRefreshToken = this.historyRefreshToken + 1;
      });
    });
    void this.initializeHome();
  }

  aboutToDisappear(): void {
    AppStorage.setOrCreate('hideFloatingTabBar', false);
    ClipboardUtil.offUpdate(this.clipboardUpdateHandler);
    if (this.unsubProfile) {
      this.unsubProfile();
      this.unsubProfile = null;
    }
    if (this.unsubHistory) {
      this.unsubHistory();
      this.unsubHistory = null;
    }
    if (this.statusTimer !== -1) {
      clearTimeout(this.statusTimer);
      this.statusTimer = -1;
    }
    this.pollingController.dispose();
    this.releaseRemoteImage();
    this.releaseLocalImage();
  }

  private syncTabBarVisibility(): void {
    AppStorage.setOrCreate('hideFloatingTabBar', this.showWordPicker || this.showImageViewer);
  }

  private releaseRemoteImage(): void {
    if (this.remoteImage) {
      try {
        void this.remoteImage.release();
      } catch (_e) {
        // ignore
      }
      this.remoteImage = undefined;
    }
  }

  private releaseLocalImage(): void {
    if (this.localImage) {
      try {
        void this.localImage.release();
      } catch (_e) {
        // ignore
      }
      this.localImage = undefined;
    }
  }

  private onConfigVersionChange(): void {
    this.lastRemoteSignature = '';
    this.refreshActiveServerSummary();
    void this.setupRealtimeAndPolling();
    void this.pullRemoteClipboard(false, true);
  }

  private onForegroundResume(): void {
    this.refreshActiveServerSummary();
    void this.setupRealtimeAndPolling();
    void this.pullRemoteClipboard(true, false);
    void this.loadLocalClipboard(false, false);
  }

  private onIncomingShareChange(): void {
    const payload = AppStorage.get<IncomingSharePayload>('incomingSharePayload');
    if (payload) {
      AppStorage.setOrCreate('incomingSharePayload', undefined);
      void this.handleIncomingShare(payload);
    }
  }

  private async initializeHome(): Promise<void> {
    const config = await ConfigService.getInstance().loadConfig();
    this.refreshActiveServerSummary();
    await this.loadLocalClipboard(false, false);
    if (config.syncOnStartup) {
      await this.pullRemoteClipboard(true, true);
    }
    await this.setupRealtimeAndPolling();
    this.onIncomingShareChange();
  }

  private async setupRealtimeAndPolling(): Promise<void> {
    const config = ConfigService.getInstance().getConfig();
    const active = ConfigService.getInstance().getActiveServer();
    this.pollingController.stop();

    if (!active || !active.url) {
      SignalRService.getInstance().disconnect();
      return;
    }

    if (config.enableSignalR && active.type === 'syncclipboard') {
      void SignalRService.getInstance().connect(active);
    } else {
      SignalRService.getInstance().disconnect();
    }

    if (config.autoSync) {
      const intervalSec = Math.max(2, config.pollingInterval || 5);
      this.pollingController.start(intervalSec, () => {
        if (SignalRService.getInstance().getState() !== 'connected') {
          void this.pullRemoteClipboard(true, false);
        }
      });
    }
  }

  private async loadLocalClipboard(
    autoUploadIfEnabled: boolean,
    skipPermissionCheck: boolean = false
  ): Promise<void> {
    try {
      const snap = await ClipboardUtil.readSnapshot(skipPermissionCheck);
      if (snap.kind === 'image' && snap.pixelMap) {
        this.releaseLocalImage();
        this.localImage = snap.pixelMap;
        const hash = `local-img-${Date.now()}`;
        this.localContent = {
          type: 'Image',
          text: '[图片]',
          profileHash: hash,
          timestamp: Date.now(),
          hasData: true
        };
        this.localRenderVersion = this.localRenderVersion + 1;
        if (skipPermissionCheck) {
          this.showToast(I18nUtil.t('common.success', this.appLanguage));
        }
        return;
      }

      if (snap.kind === 'text' && snap.text && snap.text.length > 0) {
        this.releaseLocalImage();
        const hash = await HashUtil.calculateTextHash(snap.text);
        const changed = hash !== this.lastKnownLocalHash;
        this.lastKnownLocalHash = hash;
        this.localContent = {
          type: 'Text',
          text: snap.text,
          profileHash: hash,
          timestamp: Date.now(),
          hasData: false,
          fileSize: snap.text.length
        };
        this.localRenderVersion = this.localRenderVersion + 1;
        const config = ConfigService.getInstance().getConfig();
        if (autoUploadIfEnabled && changed && config.autoSync) {
          if (this.remoteContent?.profileHash !== hash) {
            await this.uploadLocalClipboard(true);
          }
        }
        return;
      }

      if (skipPermissionCheck) {
        this.releaseLocalImage();
        this.localContent = null;
        this.localRenderVersion = this.localRenderVersion + 1;
        if (snap.errorMessage) {
          this.showToast(snap.errorMessage, true);
        } else {
          this.showToast(I18nUtil.t('home.emptyLocal', this.appLanguage));
        }
      }
    } catch (err) {
      this.log.warn('HomePage', `loadLocalClipboard failed: ${String(err)}`);
    }
  }

  private async pullRemoteClipboard(silent: boolean, force: boolean): Promise<void> {
    if (this.isPullingRemote) {
      return;
    }
    const backend = ClientFactory.createActive();
    if (!backend) {
      if (!silent) {
        this.showToast(I18nUtil.t('home.noServer', this.appLanguage), true);
      }
      return;
    }
    this.isPullingRemote = true;
    try {
      const profile = await backend.getProfile();
      await this.applyRemoteProfile(profile, false, force);
    } catch (err) {
      const msg = err instanceof Error ? err.message : String(err);
      this.log.error('HomePage', `pullRemoteClipboard error: ${msg}`);
      if (!silent) {
        this.showToast(`${I18nUtil.t('home.syncError', this.appLanguage)}: ${msg}`, true);
      }
    } finally {
      this.isPullingRemote = false;
    }
  }

  private buildProfileSignature(profile: ProfileDto): string {
    return `${profile.type}|${profile.hash || ''}|${profile.transferDataHash || ''}|${profile.dataName || ''}|${profile.text || ''}|${profile.size || 0}`;
  }

  private async applyRemoteProfile(
    profile: ProfileDto,
    fromSignalR: boolean,
    forceReload: boolean
  ): Promise<void> {
    const signature = this.buildProfileSignature(profile);
    if (!forceReload && signature === this.lastRemoteSignature && this.remoteContent !== null) {
      return;
    }

    const backend = ClientFactory.createActive();
    let displayText = profile.text || '';
    if (profile.type === 'Text' && profile.hasData && backend) {
      try {
        displayText = await backend.downloadProfileText(profile);
      } catch (_e) {
        // fallback to profile.text
      }
    }

    const isEmpty = !displayText && !profile.hasData && !profile.dataName;
    if (isEmpty) {
      this.lastRemoteSignature = signature;
      this.releaseRemoteImage();
      this.remoteBinaryCache = undefined;
      this.remoteContent = null;
      this.remoteRenderVersion = this.remoteRenderVersion + 1;
      return;
    }

    this.lastRemoteSignature = signature;

    const content: ClipboardContent = {
      type: profile.type,
      text: displayText,
      profileHash: profile.hash,
      timestamp: Date.now(),
      hasData: profile.hasData,
      fileName: profile.dataName || (profile.type !== 'Text' ? profile.text : undefined),
      fileSize: profile.size || displayText.length
    };
    this.remoteContent = content;
    this.remoteRenderVersion = this.remoteRenderVersion + 1;

    let cachedLocalPath = '';
    const maxBytes = (ConfigService.getInstance().getConfig().autoDownloadMaxSizeMB || 10) * 1024 * 1024;
    if (profile.type === 'Image' && backend && (!profile.size || profile.size <= maxBytes)) {
      try {
        let buffer: ArrayBuffer | undefined = undefined;
        const cacheKey = profile.hash ? `${profile.type}-${profile.hash}` : '';
        if (cacheKey) {
          const existingPath = this.cacheService.getCachedAttachmentPath(cacheKey);
          if (existingPath) {
            cachedLocalPath = existingPath;
            buffer = this.cacheService.readFileAsArrayBuffer(existingPath);
          }
        }
        if (!buffer) {
          buffer = await backend.downloadProfileBinary(profile);
          if (cacheKey && buffer.byteLength > 0) {
            const ext = ImageUtil.guessImageExtension(buffer);
            cachedLocalPath = this.cacheService.saveAttachment(cacheKey, buffer, ext);
          }
        }
        this.remoteBinaryCache = buffer;
        const pm = await ImageUtil.createPixelMapFromBuffer(buffer);
        this.releaseRemoteImage();
        this.remoteImage = pm;
        this.remoteRenderVersion = this.remoteRenderVersion + 1;
      } catch (imgErr) {
        this.log.warn('HomePage', `Remote image preview failed: ${String(imgErr)}`);
      }
    } else if (profile.type !== 'Image') {
      this.releaseRemoteImage();
      this.remoteBinaryCache = undefined;
      this.remoteRenderVersion = this.remoteRenderVersion + 1;
    }

    let recordHash = profile.hash || '';
    if (!recordHash && displayText.length > 0) {
      recordHash = await HashUtil.calculateTextHash(displayText);
    }
    if (recordHash) {
      const nowIso = new Date().toISOString();
      await this.historyStorage.upsertRecord({
        hash: recordHash,
        type: profile.type,
        text: displayText,
        hasData: profile.hasData,
        dataName: profile.dataName || (profile.type !== 'Text' ? profile.text : undefined),
        localFilePath: cachedLocalPath || undefined,
        size: profile.size || displayText.length,
        createTime: nowIso,
        lastModified: nowIso,
        lastAccessed: nowIso
      });
      this.historyRefreshToken = this.historyRefreshToken + 1;
    }

    if (fromSignalR) {
      const config = ConfigService.getInstance().getConfig();
      if (config.autoSync && profile.type === 'Text' && displayText.length > 0) {
        if (this.localContent?.text !== displayText) {
          await ClipboardUtil.setClipboardText(displayText);
          await this.loadLocalClipboard(false, false);
        }
      }
    }
  }

  private async handleCopyRemote(): Promise<void> {
    if (!this.remoteContent || this.isCopyingRemote) {
      return;
    }
    this.isCopyingRemote = true;
    try {
      if (this.remoteContent.type === 'Text') {
        await ClipboardUtil.setClipboardText(this.remoteContent.text || '');
        this.showToast(I18nUtil.t('home.copySuccess', this.appLanguage));
        await this.loadLocalClipboard(false, true);
      } else if (this.remoteContent.type === 'Image') {
        if (this.remoteImage) {
          await ClipboardUtil.setClipboardImage(this.remoteImage);
          this.showToast(I18nUtil.t('home.copySuccess', this.appLanguage));
          await this.loadLocalClipboard(false, true);
        } else {
          await this.handleSaveRemoteAttachment();
        }
      } else {
        await this.handleSaveRemoteAttachment();
      }
    } catch (err) {
      this.showToast(`${I18nUtil.t('common.failed', this.appLanguage)}: ${String(err)}`, true);
    } finally {
      this.isCopyingRemote = false;
    }
  }

  private async handleSaveRemoteAttachment(): Promise<void> {
    if (!this.remoteContent) {
      return;
    }
    const backend = ClientFactory.createActive();
    if (!backend) {
      return;
    }
    try {
      let buffer = this.remoteBinaryCache;
      if (!buffer) {
        const profile: ProfileDto = {
          type: this.remoteContent.type,
          hash: this.remoteContent.profileHash,
          text: this.remoteContent.text || '',
          hasData: true,
          dataName: this.remoteContent.fileName,
          size: this.remoteContent.fileSize
        };
        buffer = await backend.downloadProfileBinary(profile);
        this.remoteBinaryCache = buffer;
      }
      const rawName = this.remoteContent.fileName || this.remoteContent.text || 'attachment';
      const dotIdx = rawName.lastIndexOf('.');
      const base = dotIdx > 0 ? rawName.slice(0, dotIdx) : rawName;
      const ext = dotIdx > 0 ? rawName.slice(dotIdx) : undefined;
      const savedPath = await ImageUtil.saveBufferToDownloadFile(buffer, base, ext);
      this.log.info('HomePage', `Saved remote attachment to ${savedPath}`);
      this.showToast(I18nUtil.t('home.saveSuccess', this.appLanguage));
    } catch (err) {
      this.showToast(`${I18nUtil.t('common.failed', this.appLanguage)}: ${String(err)}`, true);
    }
  }

  private async uploadLocalClipboard(silent: boolean = false): Promise<void> {
    if (this.isUploading) {
      return;
    }
    const backend = ClientFactory.createActive();
    if (!backend) {
      this.showToast(I18nUtil.t('home.noServer', this.appLanguage), true);
      return;
    }
    if (!this.localContent) {
      await this.loadLocalClipboard(false, false);
    }
    if (!this.localContent) {
      this.showToast(I18nUtil.t('home.emptyLocal', this.appLanguage), true);
      return;
    }

    this.isUploading = true;
    try {
      let uploadedProfile: ProfileDto;
      if (this.localContent.type === 'Image' && this.localImage) {
        const pngBuffer = await ImageUtil.packPixelMapToPngBuffer(this.localImage);
        const fileName = `clipboard_${Date.now()}.png`;
        uploadedProfile = await backend.uploadBinaryContent('Image', fileName, pngBuffer);
        if (uploadedProfile.hash) {
          this.cacheService.saveAttachment(`Image-${uploadedProfile.hash}`, pngBuffer, '.png');
        }
        this.remoteBinaryCache = pngBuffer;
      } else {
        uploadedProfile = await backend.uploadTextContent(this.localContent.text || '');
      }
      await this.applyRemoteProfile(uploadedProfile, false, true);
      if (!silent) {
        this.showToast(I18nUtil.t('home.uploadSuccess', this.appLanguage));
      }
    } catch (err) {
      const msg = err instanceof Error ? err.message : String(err);
      this.log.error('HomePage', `uploadLocalClipboard error: ${msg}`);
      if (!silent) {
        this.showToast(`${I18nUtil.t('home.syncError', this.appLanguage)}: ${msg}`, true);
      }
    } finally {
      this.isUploading = false;
    }
  }

  private async handlePickAndUpload(isImage: boolean): Promise<void> {
    const backend = ClientFactory.createActive();
    if (!backend) {
      this.showToast(I18nUtil.t('home.noServer', this.appLanguage), true);
      return;
    }
    try {
      const picked = isImage ? await ShareUtil.pickImage() : await ShareUtil.pickFile();
      if (!picked) {
        return;
      }
      this.isUploading = true;
      const buffer = this.cacheService.readFileAsArrayBuffer(picked.localPath);
      const profile = await backend.uploadBinaryContent(
        picked.isImage ? 'Image' : 'File',
        picked.fileName,
        buffer
      );
      if (profile.hash) {
        const ext = profile.type === 'Image' ? ImageUtil.guessImageExtension(buffer) : '.bin';
        this.cacheService.saveAttachment(`${profile.type}-${profile.hash}`, buffer, ext);
      }
      this.remoteBinaryCache = buffer;
      await this.applyRemoteProfile(profile, false, true);
      this.showToast(I18nUtil.t('home.uploadSuccess', this.appLanguage));
    } catch (err) {
      this.showToast(`${I18nUtil.t('common.failed', this.appLanguage)}: ${String(err)}`, true);
    } finally {
      this.isUploading = false;
    }
  }

  private async handleIncomingShare(payload: IncomingSharePayload): Promise<void> {
    const backend = ClientFactory.createActive();
    if (!backend) {
      this.showToast(I18nUtil.t('home.noServer', this.appLanguage), true);
      return;
    }
    this.isUploading = true;
    this.showToast(I18nUtil.t('home.uploadingShared', this.appLanguage));
    try {
      if (payload.type === 'Text' && payload.text) {
        const profile = await backend.uploadTextContent(payload.text);
        await this.applyRemoteProfile(profile, false, true);
        this.showToast(I18nUtil.t('home.uploadSuccess', this.appLanguage));
      } else if (payload.uri) {
        const picked = await ShareUtil.copyUriToSandbox(payload.uri, payload.type === 'Image');
        const buffer = this.cacheService.readFileAsArrayBuffer(picked.localPath);
        const profile = await backend.uploadBinaryContent(
          picked.isImage ? 'Image' : 'File',
          payload.fileName || picked.fileName,
          buffer
        );
        if (profile.hash) {
          const ext = profile.type === 'Image' ? ImageUtil.guessImageExtension(buffer) : '.bin';
          this.cacheService.saveAttachment(`${profile.type}-${profile.hash}`, buffer, ext);
        }
        this.remoteBinaryCache = buffer;
        await this.applyRemoteProfile(profile, false, true);
        this.showToast(I18nUtil.t('home.uploadSuccess', this.appLanguage));
      }
    } catch (err) {
      this.showToast(`${I18nUtil.t('home.syncError', this.appLanguage)}: ${String(err)}`, true);
    } finally {
      this.isUploading = false;
    }
  }

  private async handleShareContent(content: ClipboardContent | null, isRemote: boolean): Promise<void> {
    if (!content) {
      return;
    }
    try {
      if (content.type === 'Text' && content.text) {
        await ShareUtil.shareText(content.text);
        return;
      }
      if (isRemote && this.remoteBinaryCache) {
        const ext = content.type === 'Image'
          ? ImageUtil.guessImageExtension(this.remoteBinaryCache)
          : '.bin';
        const saved = this.cacheService.saveAttachment(`share_${Date.now()}`, this.remoteBinaryCache, ext);
        await ShareUtil.shareLocalFile(saved, content.fileName || `share${ext}`, content.type === 'Image');
      } else if (!isRemote && this.localImage) {
        const png = await ImageUtil.packPixelMapToPngBuffer(this.localImage);
        const saved = this.cacheService.saveAttachment(`share_local_${Date.now()}`, png, '.png');
        await ShareUtil.shareLocalFile(saved, 'clipboard.png', true);
      }
    } catch (err) {
      this.showToast(`${I18nUtil.t('common.failed', this.appLanguage)}: ${String(err)}`, true);
    }
  }

  private toggleAutoSync(): void {
    const cfg = ConfigService.getInstance().getConfig();
    cfg.autoSync = !cfg.autoSync;
    void ConfigService.getInstance().saveConfig(cfg).then(() => {
      void this.setupRealtimeAndPolling();
      this.showToast(
        `${I18nUtil.t('home.toggleAutoSync', this.appLanguage)}: ${cfg.autoSync ? 'ON' : 'OFF'}`
      );
    });
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Fluid Glass luminous ambient backdrop
      AmbientBackground({ palette: this.getPalette() })

      Refresh({ refreshing: $$this.isRefreshing }) {
        Scroll() {
          Column() {
            // Top Header: Brand Title + Live Server Status Capsule
            Row({ space: 10 }) {
              Text('syncharmony')
                .fontSize(26)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.getPalette().textPrimary)
                .letterSpacing(-0.5)

              Blank()

              // Live Server Status Glass Pill
              Row({ space: 6 }) {
                Row()
                  .width(7)
                  .height(7)
                  .borderRadius(3.5)
                  .backgroundColor(
                    this.activeServerName
                      ? (this.signalRState === 'connected' || this.isPollingEnabled
                          ? this.getPalette().success
                          : this.getPalette().accent)
                      : this.getPalette().warning
                  )
                Text(
                  this.activeServerName
                    ? `${this.activeServerName} · ${this.activeServerTypeLabel}`
                    : I18nUtil.t('settings.addServer', this.appLanguage)
                )
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.getPalette().textPrimary)
                  .maxLines(1)
                  .constraintSize({ maxWidth: 150 })
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .padding({ left: 10, right: 12, top: 7, bottom: 7 })
              .borderRadius(18)
              .backgroundColor(this.getPalette().cardGlassBackground)
              .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
              .border({ width: 0.9, color: this.getPalette().cardGlassBorder })
              .onClick(() => {
                void this.pullRemoteClipboard(false, true);
              })
            }
            .width('100%')
            .padding({ top: this.safeAreaTop + 14, left: 4, right: 4, bottom: 6 })

            // Vertically centered main content stack (scrolls smoothly if taller than viewport)
            Column({ space: 16 }) {
              // Inline status banner
            if (this.statusMessage.length > 0) {
              Row({ space: 8 }) {
                SymbolGlyph(
                  this.statusIsError
                    ? $r('sys.symbol.exclamationmark_triangle_fill')
                    : $r('sys.symbol.checkmark_circle_fill')
                )
                  .fontSize(15)
                  .fontColor([
                    this.statusIsError ? this.getPalette().danger : this.getPalette().success
                  ])
                Text(this.statusMessage)
                  .fontSize(13)
                  .fontColor(
                    this.statusIsError ? this.getPalette().danger : this.getPalette().textPrimary
                  )
                  .layoutWeight(1)
                  .maxLines(2)
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .borderRadius(16)
              .backgroundColor(
                this.statusIsError
                  ? this.getPalette().buttonDangerSoft
                  : this.getPalette().cardGlassBackground
              )
              .border({ width: 0.8, color: this.getPalette().cardGlassBorder })
            }

            // Independent Frosted Glass Remote Clipboard Card
            ClipboardSectionCard({
              isRemote: true,
              content: this.remoteContent,
              hasPreviewImage: this.remoteImage !== undefined,
              getPreviewImage: () => this.remoteImage,
              isBusy: this.isCopyingRemote,
              signalRConnected: this.signalRState === 'connected',
              palette: this.getPalette(),
              appLanguage: this.appLanguage,
              renderVersion: this.remoteRenderVersion,
              onPrimaryAction: () => {
                void this.handleCopyRemote();
              },
              onShare: () => {
                void this.handleShareContent(this.remoteContent, true);
              },
              onWordPick: () => {
                if (this.remoteContent?.text) {
                  this.wordPickerText = this.remoteContent.text;
                  this.showWordPicker = true;
                }
              },
              onOpenLink: (url: string) => {
                void ShareUtil.openLink(url);
              },
              onSaveAttachment: () => {
                void this.handleSaveRemoteAttachment();
              },
              onPreviewImage: () => {
                if (this.remoteImage) {
                  this.viewerImage = this.remoteImage;
                  this.viewerTitle =
                    this.remoteContent?.fileName || I18nUtil.t('common.typeImage', this.appLanguage);
                  this.viewerIsRemote = true;
                  this.showImageViewer = true;
                }
              }
            })

            // Independent Frosted Glass Local Clipboard Card
            ClipboardSectionCard({
              isRemote: false,
              content: this.localContent,
              hasPreviewImage: this.localImage !== undefined,
              getPreviewImage: () => this.localImage,
              isBusy: this.isUploading,
              signalRConnected: false,
              palette: this.getPalette(),
              appLanguage: this.appLanguage,
              renderVersion: this.localRenderVersion,
              onPasteRead: () => {
                void this.loadLocalClipboard(false, true);
              },
              onPrimaryAction: () => {
                void this.uploadLocalClipboard(false);
              },
              onShare: () => {
                void this.handleShareContent(this.localContent, false);
              },
              onWordPick: () => {
                if (this.localContent?.text) {
                  this.wordPickerText = this.localContent.text;
                  this.showWordPicker = true;
                }
              },
              onOpenLink: (url: string) => {
                void ShareUtil.openLink(url);
              },
              onPreviewImage: () => {
                if (this.localImage) {
                  this.viewerImage = this.localImage;
                  this.viewerTitle = I18nUtil.t('common.typeImage', this.appLanguage);
                  this.viewerIsRemote = false;
                  this.showImageViewer = true;
                }
              }
            })

            // Exposed Quick Actions Strip below Local Clipboard (Thumb-friendly zone)
            Row({ space: 10 }) {
              // 1. Upload Image
              Column({ space: 5 }) {
                Row() {
                  SymbolGlyph($r('sys.symbol.picture'))
                    .fontSize(18)
                    .fontColor([this.getPalette().recordImageColor])
                }
                .width(36)
                .height(36)
                .borderRadius(12)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(this.getPalette().successSoft)

                Text(I18nUtil.t('home.uploadImage', this.appLanguage))
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.getPalette().textSecondary)
                  .maxLines(1)
              }
              .layoutWeight(1)
              .padding({ top: 10, bottom: 10 })
              .borderRadius(20)
              .backgroundColor(this.getPalette().cardGlassBackground)
              .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
              .border({ width: 0.9, color: this.getPalette().cardGlassBorder })
              .onClick(() => {
                void this.handlePickAndUpload(true);
              })

              // 2. Upload File
              Column({ space: 5 }) {
                Row() {
                  SymbolGlyph($r('sys.symbol.folder'))
                    .fontSize(18)
                    .fontColor([this.getPalette().recordFileColor])
                }
                .width(36)
                .height(36)
                .borderRadius(12)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(this.getPalette().warningSoft)

                Text(I18nUtil.t('home.uploadFile', this.appLanguage))
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.getPalette().textSecondary)
                  .maxLines(1)
              }
              .layoutWeight(1)
              .padding({ top: 10, bottom: 10 })
              .borderRadius(20)
              .backgroundColor(this.getPalette().cardGlassBackground)
              .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
              .border({ width: 0.9, color: this.getPalette().cardGlassBorder })
              .onClick(() => {
                void this.handlePickAndUpload(false);
              })

              // 3. Pull Remote
              Column({ space: 5 }) {
                Row() {
                  SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                    .fontSize(18)
                    .fontColor([this.getPalette().accent])
                }
                .width(36)
                .height(36)
                .borderRadius(12)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(this.getPalette().accentSoft)

                Text(I18nUtil.t('home.refreshRemote', this.appLanguage))
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.getPalette().textSecondary)
                  .maxLines(1)
              }
              .layoutWeight(1)
              .padding({ top: 10, bottom: 10 })
              .borderRadius(20)
              .backgroundColor(this.getPalette().cardGlassBackground)
              .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
              .border({ width: 0.9, color: this.getPalette().cardGlassBorder })
              .onClick(() => {
                void this.pullRemoteClipboard(false, true);
              })

              // 4. Auto Sync Toggle
              Column({ space: 5 }) {
                Row() {
                  SymbolGlyph(
                    this.isPollingEnabled
                      ? $r('sys.symbol.pause_circle')
                      : $r('sys.symbol.play_circle')
                  )
                    .fontSize(18)
                    .fontColor([
                      this.isPollingEnabled
                        ? this.getPalette().accentTextOnSolid
                        : this.getPalette().recordLinkColor
                    ])
                }
                .width(36)
                .height(36)
                .borderRadius(12)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(
                  this.isPollingEnabled
                    ? this.getPalette().accent
                    : this.getPalette().previewBoxBackground
                )

                Text(this.isPollingEnabled ? '同步中' : '自动同步')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(
                    this.isPollingEnabled
                      ? this.getPalette().accent
                      : this.getPalette().textSecondary
                  )
                  .maxLines(1)
              }
              .layoutWeight(1)
              .padding({ top: 10, bottom: 10 })
              .borderRadius(20)
              .backgroundColor(this.getPalette().cardGlassBackground)
              .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
              .border({
                width: this.isPollingEnabled ? 1.2 : 0.9,
                color: this.isPollingEnabled
                  ? this.getPalette().accent
                  : this.getPalette().cardGlassBorder
              })
              .onClick(() => this.toggleAutoSync())
            }
            .width('100%')
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })

            // Bottom scroll clearance for floating pill TabBar
            Column().height(Math.max(this.safeAreaBottom, 12) + 84)
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .constraintSize({ minHeight: '100%' })
          .justifyContent(FlexAlign.SpaceBetween)
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
      }
      .onRefreshing(() => {
        void (async () => {
          await this.loadLocalClipboard(false, false);
          await this.pullRemoteClipboard(false, true);
          this.isRefreshing = false;
        })();
      })
      .width('100%')
      .height('100%')

      if (this.showWordPicker) {
        WordPickerSheet({
          sourceText: this.wordPickerText,
          palette: this.getPalette(),
          appLanguage: this.appLanguage,
          safeAreaBottom: this.safeAreaBottom,
          onClose: () => {
            this.showWordPicker = false;
          },
          onCopy: (selected: string) => {
            this.showWordPicker = false;
            void ClipboardUtil.setClipboardText(selected).then(() => {
              this.showToast(I18nUtil.t('home.copySuccess', this.appLanguage));
              void this.loadLocalClipboard(false, true);
            });
          },
          onUpload: (selected: string) => {
            this.showWordPicker = false;
            const backend = ClientFactory.createActive();
            if (backend) {
              void backend.uploadTextContent(selected).then((profile: ProfileDto) => {
                void this.applyRemoteProfile(profile, false, true);
                this.showToast(I18nUtil.t('home.uploadSuccess', this.appLanguage));
              });
            }
          }
        })
      }

      if (this.showImageViewer) {
        ImageViewerModal({
          getPixelMap: () => this.viewerImage,
          title: this.viewerTitle,
          appLanguage: this.appLanguage,
          safeAreaTop: this.safeAreaTop,
          safeAreaBottom: this.safeAreaBottom,
          onClose: () => {
            this.showImageViewer = false;
          },
          onCopy: () => {
            if (this.viewerImage) {
              void ClipboardUtil.setClipboardImage(this.viewerImage).then(() => {
                this.showToast(I18nUtil.t('home.copySuccess', this.appLanguage));
              });
            }
          },
          onSave: () => {
            if (this.viewerIsRemote) {
              void this.handleSaveRemoteAttachment();
            } else if (this.viewerImage) {
              void ImageUtil.packPixelMapToPngBuffer(this.viewerImage).then((buf: ArrayBuffer) => {
                return ImageUtil.saveBufferToDownloadFile(buf, 'clipboard', '.png');
              }).then(() => {
                this.showToast(I18nUtil.t('home.saveSuccess', this.appLanguage));
              });
            }
          },
          onShare: () => {
            void this.handleShareContent(
              this.viewerIsRemote ? this.remoteContent : this.localContent,
              this.viewerIsRemote
            );
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
