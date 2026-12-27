import { ConfigurationConstant } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { HistoryRecordDto } from '../types/ApiTypes';
import { HistoryStorageService } from '../services/HistoryStorageService';
import { ClientFactory } from '../services/ClientFactory';
import { SyncClipboardService } from '../services/SyncClipboardService';
import { ConfigService } from '../services/ConfigService';
import { CacheService } from '../services/CacheService';
import { LogService } from '../services/LogService';
import { ClipboardUtil } from '../utils/ClipboardUtil';
import { ImageUtil } from '../utils/ImageUtil';
import { ShareUtil } from '../utils/ShareUtil';
import { ThemePalette, ThemeUtil } from '../utils/ThemeUtil';
import { I18nUtil } from '../utils/I18nUtil';
import { TimeUtil } from '../utils/TimeUtil';
import { AmbientBackground } from '../components/AmbientBackground';
import { HistoryRowCard } from '../components/HistoryRowCard';
import { WordPickerSheet } from '../components/WordPickerSheet';
import { ImageViewerModal } from '../components/ImageViewerModal';
import { MetadataEditorSheet, MetadataEditResult } from '../components/MetadataEditorSheet';

interface HistoryGroupSection {
  groupKey: string;
  title: string;
  items: HistoryRecordDto[];
}

/**
 * HarmonyOS Fluid Glass History Page:
 * - Luminous ambient backdrop + big editorial header with Grid/List & Sync pills
 * - Date-grouped frosted glass containers
 * - Floating glass HistoryDock above TabBar
 */
@Component
export default struct HistoryPage {
  @State allRecords: HistoryRecordDto[] = [];
  @State groupedSections: HistoryGroupSection[] = [];
  @State availableTags: string[] = [];
  @State isRefreshing: boolean = false;
  @State isLoading: boolean = false;

  @State starredOnly: boolean = false;
  @State selectedTag: string = '';
  @State typeFilter: 'all' | 'Text' | 'Image' | 'File' = 'all';
  @State searchActive: boolean = false;
  @State searchText: string = '';
  @State multiSelectMode: boolean = false;
  @State selectedKeys: string[] = [];
  @State imageGridMode: boolean = false;

  @State @Watch('syncTabBarVisibility') showTagSheet: boolean = false;
  @State @Watch('syncTabBarVisibility') showMoreSheet: boolean = false;
  @State @Watch('syncTabBarVisibility') detailRecord: HistoryRecordDto | null = null;
  @State @Watch('syncTabBarVisibility') editingRecord: HistoryRecordDto | null = null;
  @State wordPickerText: string = '';
  @State @Watch('syncTabBarVisibility') showWordPicker: boolean = false;
  @State viewerPixelMap?: image.PixelMap = undefined;
  @State viewerTitle: string = '';
  @State viewerRecord: HistoryRecordDto | null = null;
  @State @Watch('syncTabBarVisibility') showImageViewer: boolean = false;

  @State thumbVersion: number = 0;

  @StorageLink('historyRefreshToken') @Watch('onRefreshTokenChange') historyRefreshToken: number = 0;
  @StorageLink('configVersion') @Watch('onConfigChanged') configVersion: number = 0;
  @StorageLink('appTheme') appTheme: string = 'auto';
  @StorageLink('preferPureBlackInDark') preferPureBlackInDark: boolean = false;
  @StorageLink('appAccent') appAccent: string = 'blue';
  @StorageLink('appLanguage') appLanguage: string = 'auto';
  @StorageLink('systemColorMode') systemColorMode: number =
    ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  @StorageLink('safeAreaTop') safeAreaTop: number = 44;
  @StorageLink('safeAreaBottom') safeAreaBottom: number = 0;

  private readonly storage: HistoryStorageService = HistoryStorageService.getInstance();
  private readonly cache: CacheService = CacheService.getInstance();
  private readonly log: LogService = LogService.getInstance();
  private thumbMap: Map<string, image.PixelMap> = new Map<string, image.PixelMap>();
  private loadingThumbs: Set<string> = new Set<string>();
  private loadSeq: number = 0;

  private getPalette(): ThemePalette {
    return ThemeUtil.getPalette(
      this.appTheme as 'light' | 'dark' | 'auto',
      this.systemColorMode,
      this.preferPureBlackInDark,
      this.appAccent
    );
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 1600 });
    } catch (_e) {
      // ignore
    }
  }

  aboutToAppear(): void {
    void this.loadHistory(true);
  }

  aboutToDisappear(): void {
    AppStorage.setOrCreate('hideFloatingTabBar', false);
    this.releaseAllThumbs();
  }

  private syncTabBarVisibility(): void {
    const hasOverlay =
      this.showTagSheet ||
      this.showMoreSheet ||
      this.detailRecord !== null ||
      this.editingRecord !== null ||
      this.showWordPicker ||
      this.showImageViewer;
    AppStorage.setOrCreate('hideFloatingTabBar', hasOverlay);
  }

  private releaseAllThumbs(): void {
    this.thumbMap.forEach((pm: image.PixelMap) => {
      try {
        void pm.release();
      } catch (_e) {
        // ignore
      }
    });
    this.thumbMap.clear();
    this.loadingThumbs.clear();
  }

  private onRefreshTokenChange(): void {
    void this.loadHistory(false);
  }

  private onConfigChanged(): void {
    void this.loadHistory(true);
  }

  private recordKey(rec: HistoryRecordDto): string {
    return `${rec.type}-${rec.hash}`;
  }

  private async loadHistory(syncServer: boolean): Promise<void> {
    const seq = ++this.loadSeq;
    if (!this.isRefreshing) {
      this.isLoading = true;
    }

    try {
      await this.reloadFromLocalDb(seq);

      const cfg = ConfigService.getInstance().getConfig();
      const syncClient = ClientFactory.createActiveSyncClipboard();
      if (syncServer && cfg.enableHistorySync && syncClient) {
        try {
          const page1 = await syncClient.queryHistoryPage(1);
          if (seq !== this.loadSeq) {
            return;
          }
          for (let i = 0; i < page1.length; i++) {
            await this.storage.upsertRecord(page1[i]);
          }
          await this.storage.enforceMaxHistory(
            cfg.maxHistorySize || 200,
            cfg.protectStarred,
            cfg.protectTagged
          );
          await this.reloadFromLocalDb(seq);
        } catch (netErr) {
          this.log.warn('HistoryPage', `Remote history sync skipped: ${String(netErr)}`);
        }
      }
    } finally {
      if (seq === this.loadSeq) {
        this.isLoading = false;
        this.isRefreshing = false;
      }
    }
  }

  private async reloadFromLocalDb(seq: number): Promise<void> {
    const records = await this.storage.queryFiltered({
      limit: 500,
      starredOnly: this.starredOnly,
      tag: this.selectedTag,
      searchText: this.searchText,
      typeFilter: this.imageGridMode ? 'Image' : this.typeFilter
    });
    const tags = await this.storage.getAllTags();
    if (seq !== this.loadSeq) {
      return;
    }
    this.allRecords = records;
    this.availableTags = tags;
    this.groupedSections = this.buildDateGroups(records);
    void this.prefetchImageThumbnails(records);
  }

  private buildDateGroups(records: HistoryRecordDto[]): HistoryGroupSection[] {
    const groups: HistoryGroupSection[] = [];
    const groupMap = new Map<string, HistoryGroupSection>();

    for (let i = 0; i < records.length; i++) {
      const rec = records[i];
      const ts = rec.lastAccessed || rec.lastModified || rec.createTime;
      const title = TimeUtil.formatDateGroupTitle(ts, this.appLanguage);
      let section = groupMap.get(title);
      if (!section) {
        section = {
          groupKey: `${title}_${groups.length}`,
          title: title,
          items: []
        };
        groupMap.set(title, section);
        groups.push(section);
      }
      section.items.push(rec);
    }
    return groups;
  }

  private async prefetchImageThumbnails(records: HistoryRecordDto[]): Promise<void> {
    const syncClient = ClientFactory.createActiveSyncClipboard();
    let fetched = 0;
    for (let i = 0; i < records.length && fetched < 20; i++) {
      const rec = records[i];
      if (rec.type !== 'Image') {
        continue;
      }
      const key = this.recordKey(rec);
      if (this.thumbMap.has(key) || this.loadingThumbs.has(key)) {
        continue;
      }
      this.loadingThumbs.add(key);
      fetched += 1;
      void this.loadSingleThumbnail(rec, syncClient);
    }
  }

  private async loadSingleThumbnail(
    rec: HistoryRecordDto,
    syncClient: SyncClipboardService | null
  ): Promise<void> {
    const key = this.recordKey(rec);
    try {
      let buffer: ArrayBuffer | null = null;
      if (rec.localFilePath) {
        try {
          buffer = this.cache.readFileAsArrayBuffer(rec.localFilePath);
        } catch (_e) {
          buffer = null;
        }
      }
      if (!buffer) {
        const cachedPath = this.cache.getCachedAttachmentPath(key);
        if (cachedPath) {
          buffer = this.cache.readFileAsArrayBuffer(cachedPath);
        }
      }
      if (!buffer && syncClient) {
        buffer = await syncClient.downloadHistoryBinary(key);
        const ext = ImageUtil.guessImageExtension(buffer);
        this.cache.saveAttachment(key, buffer, ext);
      }
      if (!buffer) {
        const backend = ClientFactory.createActive();
        const fileName = rec.dataName || rec.text;
        if (backend && fileName) {
          buffer = await backend.downloadProfileBinary({
            type: 'Image',
            hash: rec.hash,
            text: fileName,
            hasData: true,
            dataName: fileName,
            size: rec.size
          });
          if (buffer.byteLength > 0) {
            const ext = ImageUtil.guessImageExtension(buffer);
            this.cache.saveAttachment(key, buffer, ext);
          }
        }
      }
      if (buffer && buffer.byteLength > 0) {
        const pm = await ImageUtil.createPixelMapFromBuffer(buffer);
        this.thumbMap.set(key, pm);
        this.thumbVersion = this.thumbVersion + 1;
      }
    } catch (err) {
      this.log.warn('HistoryPage', `loadSingleThumbnail(${key}) skipped: ${String(err)}`);
    } finally {
      this.loadingThumbs.delete(key);
    }
  }

  private async handleCopyRecord(rec: HistoryRecordDto): Promise<void> {
    const key = this.recordKey(rec);
    try {
      if (rec.type === 'Text') {
        let fullText = rec.text || '';
        if (rec.hasData) {
          const syncClient = ClientFactory.createActiveSyncClipboard();
          if (syncClient) {
            try {
              fullText = await syncClient.downloadHistoryText(key);
            } catch (_e) {
              // fallback
            }
          }
        }
        await ClipboardUtil.setClipboardText(fullText);
        this.showToast(I18nUtil.t('home.copySuccess', this.appLanguage));
        return;
      }

      if (rec.type === 'Image') {
        let pm = this.thumbMap.get(key);
        if (!pm) {
          await this.loadSingleThumbnail(rec, ClientFactory.createActiveSyncClipboard());
          pm = this.thumbMap.get(key);
        }
        if (pm) {
          await ClipboardUtil.setClipboardImage(pm);
          this.showToast(I18nUtil.t('home.copySuccess', this.appLanguage));
          return;
        }
      }

      await this.handleSaveRecordAttachment(rec);
    } catch (err) {
      this.showToast(`${I18nUtil.t('common.failed', this.appLanguage)}: ${String(err)}`);
    }
  }

  private async handleSaveRecordAttachment(rec: HistoryRecordDto): Promise<void> {
    const key = this.recordKey(rec);
    try {
      let buffer: ArrayBuffer | null = null;
      const cachedPath = this.cache.getCachedAttachmentPath(key);
      if (cachedPath) {
        buffer = this.cache.readFileAsArrayBuffer(cachedPath);
      } else {
        const syncClient = ClientFactory.createActiveSyncClipboard();
        if (syncClient) {
          buffer = await syncClient.downloadHistoryBinary(key);
        } else {
          const backend = ClientFactory.createActive();
          const fileName = rec.dataName || rec.text;
          if (backend && fileName) {
            buffer = await backend.downloadProfileBinary({
              type: rec.type,
              hash: rec.hash,
              text: fileName,
              hasData: true,
              dataName: fileName,
              size: rec.size
            });
          }
        }
      }
      if (!buffer) {
        this.showToast(I18nUtil.t('common.failed', this.appLanguage));
        return;
      }
      const rawName = rec.dataName || rec.text || `history_${rec.hash.slice(0, 8)}`;
      const dotIdx = rawName.lastIndexOf('.');
      const base = dotIdx > 0 ? rawName.slice(0, dotIdx) : rawName;
      const ext = dotIdx > 0 ? rawName.slice(dotIdx) : undefined;
      await ImageUtil.saveBufferToDownloadFile(buffer, base, ext);
      this.showToast(I18nUtil.t('home.saveSuccess', this.appLanguage));
    } catch (err) {
      this.showToast(`${I18nUtil.t('common.failed', this.appLanguage)}: ${String(err)}`);
    }
  }

  private async handlePushRecordToRemote(rec: HistoryRecordDto): Promise<void> {
    const backend = ClientFactory.createActive();
    if (!backend) {
      this.showToast(I18nUtil.t('home.noServer', this.appLanguage));
      return;
    }
    try {
      const key = this.recordKey(rec);
      if (rec.type === 'Image' || rec.type === 'File') {
        const cachedPath = this.cache.getCachedAttachmentPath(key);
        if (cachedPath) {
          const buf = this.cache.readFileAsArrayBuffer(cachedPath);
          await backend.uploadBinaryContent(
            rec.type === 'Image' ? 'Image' : 'File',
            rec.dataName || rec.text || `file_${Date.now()}`,
            buf
          );
          this.showToast(I18nUtil.t('home.uploadSuccess', this.appLanguage));
          return;
        }
      }
      await backend.putProfile({
        type: rec.type,
        hash: rec.hash,
        text: rec.text || '',
        hasData: rec.hasData || false,
        dataName: rec.dataName || (rec.type !== 'Text' ? rec.text : undefined),
        size: rec.size || 0
      });
      this.showToast(I18nUtil.t('home.uploadSuccess', this.appLanguage));
    } catch (err) {
      this.showToast(`${I18nUtil.t('common.failed', this.appLanguage)}: ${String(err)}`);
    }
  }

  private async handleToggleStar(rec: HistoryRecordDto): Promise<void> {
    const nextStar = !rec.starred;
    const nowIso = new Date().toISOString();
    rec.starred = nextStar;
    rec.lastModified = nowIso;
    await this.storage.upsertRecord(rec);
    await this.reloadFromLocalDb(this.loadSeq);

    const syncClient = ClientFactory.createActiveSyncClipboard();
    if (syncClient) {
      try {
        await syncClient.updateHistoryRecord(rec.type, rec.hash, {
          starred: nextStar,
          version: (rec.version || 0) + 1,
          lastModified: nowIso
        });
      } catch (e) {
        this.log.warn('HistoryPage', `Remote star PATCH failed: ${String(e)}`);
      }
    }
  }

  private async handleSaveMetadata(rec: HistoryRecordDto, edit: MetadataEditResult): Promise<void> {
    const nowIso = new Date().toISOString();
    rec.title = edit.title;
    rec.tags = edit.tags;
    rec.starred = edit.starred;
    rec.pinned = edit.pinned;
    rec.lastModified = nowIso;
    await this.storage.upsertRecord(rec);
    this.editingRecord = null;
    if (this.detailRecord && this.recordKey(this.detailRecord) === this.recordKey(rec)) {
      this.detailRecord = rec;
    }
    await this.reloadFromLocalDb(this.loadSeq);
    this.showToast(I18nUtil.t('common.success', this.appLanguage));

    const syncClient = ClientFactory.createActiveSyncClipboard();
    if (syncClient) {
      try {
        await syncClient.updateHistoryRecord(rec.type, rec.hash, {
          title: edit.title,
          tags: edit.tags,
          starred: edit.starred,
          pinned: edit.pinned,
          version: (rec.version || 0) + 1,
          lastModified: nowIso
        });
      } catch (e) {
        this.log.warn('HistoryPage', `Remote metadata PATCH failed: ${String(e)}`);
      }
    }
  }

  private async handleDeleteRecords(records: HistoryRecordDto[]): Promise<void> {
    const syncClient = ClientFactory.createActiveSyncClipboard();
    const nowIso = new Date().toISOString();
    for (let i = 0; i < records.length; i++) {
      const rec = records[i];
      await this.storage.softDeleteRecord(this.recordKey(rec));
      if (syncClient) {
        try {
          await syncClient.updateHistoryRecord(rec.type, rec.hash, {
            isDelete: true,
            version: (rec.version || 0) + 1,
            lastModified: nowIso
          });
        } catch (_e) {
          // ignore
        }
      }
    }
    this.selectedKeys = [];
    this.multiSelectMode = false;
    this.detailRecord = null;
    await this.reloadFromLocalDb(this.loadSeq);
    this.showToast(I18nUtil.t('common.delete', this.appLanguage));
  }

  private toggleSelection(key: string): void {
    const idx = this.selectedKeys.indexOf(key);
    if (idx >= 0) {
      this.selectedKeys = this.selectedKeys.filter((k: string) => k !== key);
    } else {
      const next = this.selectedKeys.slice();
      next.push(key);
      this.selectedKeys = next;
    }
  }

  private getDisplayHeadline(rec: HistoryRecordDto): string {
    if (rec.title && rec.title.trim().length > 0) {
      return rec.title.trim();
    }
    const raw = (rec.text || rec.dataName || '').trim();
    if (!raw) {
      return I18nUtil.t(`common.type${rec.type}`, this.appLanguage);
    }
    const firstLine = raw.split('\n')[0].trim();
    return firstLine.length > 36 ? `${firstLine.slice(0, 36)}...` : firstLine;
  }

  private getRecordSubtitleMeta(rec: HistoryRecordDto): string {
    const ts = TimeUtil.parseTimestamp(rec.lastAccessed || rec.lastModified || rec.createTime);
    const rel = TimeUtil.formatRelativeTime(ts, this.appLanguage);
    if (rec.type === 'Text') {
      const url = TimeUtil.extractUrl(rec.text);
      if (url.length > 0) {
        const domain = TimeUtil.extractDomain(url);
        if (domain.length > 0) {
          return `${rel} · ${domain}`;
        }
      }
      const len = (rec.text || '').length;
      return `${rel} · ${len} ${I18nUtil.t('common.charsUnit', this.appLanguage)}`;
    }
    if (rec.size && rec.size > 0) {
      return `${rel} · ${TimeUtil.formatFileSize(rec.size)}`;
    }
    return rel;
  }

  @Builder
  HistoryDockBar() {
    Row() {
      if (this.multiSelectMode) {
        Row({ space: 10 }) {
          Text(
            I18nUtil.tCount('history.selectedItems', this.selectedKeys.length, this.appLanguage)
          )
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.getPalette().textPrimary)
            .margin({ left: 10 })
          Blank()
          Button(I18nUtil.t('common.delete', this.appLanguage))
            .height(32)
            .fontSize(12)
            .fontColor(this.getPalette().buttonDangerText)
            .backgroundColor(this.getPalette().buttonDangerSoft)
            .borderRadius(16)
            .enabled(this.selectedKeys.length > 0)
            .onClick(() => {
              const toDelete = this.allRecords.filter(
                (r: HistoryRecordDto) => this.selectedKeys.indexOf(this.recordKey(r)) >= 0
              );
              void this.handleDeleteRecords(toDelete);
            })
          Button(I18nUtil.t('common.cancel', this.appLanguage))
            .height(32)
            .fontSize(12)
            .fontColor(this.getPalette().textSecondary)
            .backgroundColor(this.getPalette().buttonSecondaryBackground)
            .borderRadius(16)
            .onClick(() => {
              this.multiSelectMode = false;
              this.selectedKeys = [];
            })
        }
        .width('86%')
        .height(48)
        .padding({ left: 8, right: 8 })
        .borderRadius(24)
        .backgroundColor(this.getPalette().glassBackground)
        .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
        .border({ width: 1, color: this.getPalette().glassBorder })
        .shadow({ radius: 22, color: this.getPalette().shadowColor, offsetY: 6 })
      } else {
        Row({ space: 4 }) {
          Text(
            this.selectedTag.length > 0
              ? this.selectedTag
              : this.typeFilter !== 'all'
                ? I18nUtil.t(`common.type${this.typeFilter}`, this.appLanguage)
                : I18nUtil.t('history.all', this.appLanguage)
          )
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(
              !this.starredOnly && !this.selectedTag && this.typeFilter === 'all' && !this.imageGridMode
                ? this.getPalette().accent
                : this.getPalette().textPrimary
            )
            .padding({ left: 12, right: 12, top: 7, bottom: 7 })
            .borderRadius(16)
            .backgroundColor(
              !this.starredOnly && !this.selectedTag && this.typeFilter === 'all' && !this.imageGridMode
                ? this.getPalette().glassActivePill
                : Color.Transparent
            )
            .maxLines(1)
            .onClick(() => {
              this.starredOnly = false;
              this.selectedTag = '';
              this.typeFilter = 'all';
              this.imageGridMode = false;
              void this.reloadFromLocalDb(this.loadSeq);
            })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph(this.starredOnly ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
              .fontSize(17)
              .fontColor([
                this.starredOnly
                  ? this.getPalette().recordFavoriteColor
                  : this.getPalette().textSecondary
              ])
          }
          .width(36)
          .height(36)
          .backgroundColor(this.starredOnly ? this.getPalette().glassActivePill : Color.Transparent)
          .onClick(() => {
            this.starredOnly = !this.starredOnly;
            void this.reloadFromLocalDb(this.loadSeq);
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.bookmark'))
              .fontSize(17)
              .fontColor([
                this.selectedTag.length > 0 || this.typeFilter !== 'all'
                  ? this.getPalette().accent
                  : this.getPalette().textSecondary
              ])
          }
          .width(36)
          .height(36)
          .backgroundColor(
            this.selectedTag.length > 0 || this.typeFilter !== 'all'
              ? this.getPalette().glassActivePill
              : Color.Transparent
          )
          .onClick(() => {
            this.showTagSheet = true;
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(17)
              .fontColor([
                this.searchActive ? this.getPalette().accent : this.getPalette().textSecondary
              ])
          }
          .width(36)
          .height(36)
          .backgroundColor(this.searchActive ? this.getPalette().glassActivePill : Color.Transparent)
          .onClick(() => {
            this.searchActive = !this.searchActive;
            if (!this.searchActive) {
              this.searchText = '';
              void this.reloadFromLocalDb(this.loadSeq);
            }
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.checkmark_square'))
              .fontSize(17)
              .fontColor([this.getPalette().textSecondary])
          }
          .width(36)
          .height(36)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.multiSelectMode = true;
            this.selectedKeys = [];
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.dot_grid_1x2'))
              .fontSize(17)
              .fontColor([this.getPalette().textSecondary])
          }
          .width(36)
          .height(36)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.showMoreSheet = true;
          })
        }
        .height(48)
        .padding({ left: 8, right: 8 })
        .borderRadius(24)
        .backgroundColor(this.getPalette().glassBackground)
        .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
        .border({ width: 1, color: this.getPalette().glassBorder })
        .shadow({ radius: 22, color: this.getPalette().shadowColor, offsetY: 6 })
      }
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .margin({ bottom: Math.max(this.safeAreaBottom, 12) + 74 })
    .hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  DetailBottomSheet() {
    if (this.detailRecord) {
      Stack({ alignContent: Alignment.Bottom }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .onClick(() => {
            this.detailRecord = null;
          })

        Column({ space: 12 }) {
          Row() {
            Row().width(40).height(4).borderRadius(2).backgroundColor(this.getPalette().borderColor)
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding({ top: 6 })

          Row({ space: 8 }) {
            Text(this.getDisplayHeadline(this.detailRecord))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.getPalette().textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph(
                this.detailRecord.starred ? $r('sys.symbol.star_fill') : $r('sys.symbol.star')
              )
                .fontSize(17)
                .fontColor([
                  this.detailRecord.starred
                    ? this.getPalette().recordFavoriteColor
                    : this.getPalette().textSecondary
                ])
            }
            .width(34)
            .height(34)
            .backgroundColor(this.getPalette().previewBoxBackground)
            .onClick(() => {
              if (this.detailRecord) {
                void this.handleToggleStar(this.detailRecord);
              }
            })

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(15)
                .fontColor([this.getPalette().textSecondary])
            }
            .width(34)
            .height(34)
            .backgroundColor(this.getPalette().previewBoxBackground)
            .onClick(() => {
              this.detailRecord = null;
            })
          }
          .width('100%')

          Text(this.getRecordSubtitleMeta(this.detailRecord))
            .fontSize(12)
            .fontColor(this.getPalette().textMuted)
            .width('100%')

          if (
            this.detailRecord.type === 'Image' &&
            this.thumbVersion >= 0 &&
            this.thumbMap.has(this.recordKey(this.detailRecord))
          ) {
            Image(this.thumbMap.get(this.recordKey(this.detailRecord)))
              .width('100%')
              .constraintSize({ minHeight: 140, maxHeight: 240 })
              .objectFit(ImageFit.Contain)
              .borderRadius(16)
              .backgroundColor(this.getPalette().previewBoxBackground)
              .onClick(() => {
                if (this.detailRecord) {
                  this.viewerPixelMap = this.thumbMap.get(this.recordKey(this.detailRecord));
                  this.viewerTitle = this.getDisplayHeadline(this.detailRecord);
                  this.viewerRecord = this.detailRecord;
                  this.detailRecord = null;
                  this.showImageViewer = true;
                }
              })
          } else {
            Scroll() {
              Text(this.detailRecord.text || this.detailRecord.dataName || '')
                .fontSize(14)
                .lineHeight(22)
                .fontColor(this.getPalette().textPrimary)
                .width('100%')
                .copyOption(CopyOptions.LocalDevice)
            }
            .constraintSize({ minHeight: 60, maxHeight: 200 })
            .width('100%')
            .padding(14)
            .borderRadius(16)
            .backgroundColor(this.getPalette().previewBoxBackground)
          }

          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            Text(I18nUtil.t('common.copy', this.appLanguage))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getPalette().buttonPrimaryText)
              .padding({ left: 16, right: 16, top: 9, bottom: 9 })
              .margin({ right: 8, bottom: 8 })
              .borderRadius(18)
              .backgroundColor(this.getPalette().accent)
              .onClick(() => {
                if (this.detailRecord) {
                  void this.handleCopyRecord(this.detailRecord);
                }
                this.detailRecord = null;
              })

            Text(I18nUtil.t('history.setAsRemote', this.appLanguage))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getPalette().accentTextOnSoft)
              .padding({ left: 14, right: 14, top: 9, bottom: 9 })
              .margin({ right: 8, bottom: 8 })
              .borderRadius(18)
              .backgroundColor(this.getPalette().accentSoft)
              .onClick(() => {
                if (this.detailRecord) {
                  void this.handlePushRecordToRemote(this.detailRecord);
                }
                this.detailRecord = null;
              })

            Text(I18nUtil.t('history.editMetadata', this.appLanguage))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getPalette().accentTextOnSoft)
              .padding({ left: 14, right: 14, top: 9, bottom: 9 })
              .margin({ right: 8, bottom: 8 })
              .borderRadius(18)
              .backgroundColor(this.getPalette().accentSoft)
              .onClick(() => {
                this.editingRecord = this.detailRecord;
                this.detailRecord = null;
              })

            if (this.detailRecord.type === 'Text' && this.detailRecord.text) {
              Text(I18nUtil.t('home.wordPick', this.appLanguage))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getPalette().accentTextOnSoft)
                .padding({ left: 14, right: 14, top: 9, bottom: 9 })
                .margin({ right: 8, bottom: 8 })
                .borderRadius(18)
                .backgroundColor(this.getPalette().accentSoft)
                .onClick(() => {
                  this.wordPickerText = this.detailRecord?.text || '';
                  this.detailRecord = null;
                  this.showWordPicker = true;
                })
            }

            if (this.detailRecord.type !== 'Text') {
              Text(I18nUtil.t('home.saveToDevice', this.appLanguage))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getPalette().accentTextOnSoft)
                .padding({ left: 14, right: 14, top: 9, bottom: 9 })
                .margin({ right: 8, bottom: 8 })
                .borderRadius(18)
                .backgroundColor(this.getPalette().accentSoft)
                .onClick(() => {
                  if (this.detailRecord) {
                    void this.handleSaveRecordAttachment(this.detailRecord);
                  }
                  this.detailRecord = null;
                })
            }

            Text(I18nUtil.t('common.share', this.appLanguage))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getPalette().accentTextOnSoft)
              .padding({ left: 14, right: 14, top: 9, bottom: 9 })
              .margin({ right: 8, bottom: 8 })
              .borderRadius(18)
              .backgroundColor(this.getPalette().accentSoft)
              .onClick(() => {
                if (this.detailRecord?.type === 'Text' && this.detailRecord.text) {
                  void ShareUtil.shareText(this.detailRecord.text, this.detailRecord.title);
                }
                this.detailRecord = null;
              })

            Text(I18nUtil.t('common.delete', this.appLanguage))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getPalette().buttonDangerText)
              .padding({ left: 14, right: 14, top: 9, bottom: 9 })
              .margin({ right: 8, bottom: 8 })
              .borderRadius(18)
              .backgroundColor(this.getPalette().buttonDangerSoft)
              .onClick(() => {
                if (this.detailRecord) {
                  void this.handleDeleteRecords([this.detailRecord]);
                }
              })
          }
          .width('100%')
          .padding({ bottom: Math.max(this.safeAreaBottom, 20) + 10 })
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 6 })
        .borderRadius({ topLeft: 28, topRight: 28 })
        .backgroundColor(this.getPalette().cardBackground)
        .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
        .border({ width: { top: 1 }, color: this.getPalette().cardGlassBorder })
      }
      .width('100%')
      .height('100%')
    }
  }

  @Builder
  TagAndTypeFilterSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.showTagSheet = false;
        })

      Column({ space: 14 }) {
        Row() {
          Text(I18nUtil.t('history.categories', this.appLanguage))
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getPalette().textPrimary)
          Blank()
          Text(I18nUtil.t('common.close', this.appLanguage))
            .fontSize(14)
            .fontColor(this.getPalette().accent)
            .onClick(() => {
              this.showTagSheet = false;
            })
        }
        .width('100%')

        Row({ space: 8 }) {
          ForEach(['all', 'Text', 'Image', 'File'], (tf: string) => {
            Text(
              tf === 'all'
                ? I18nUtil.t('history.all', this.appLanguage)
                : I18nUtil.t(`common.type${tf}`, this.appLanguage)
            )
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(
                this.typeFilter === tf
                  ? this.getPalette().accentTextOnSolid
                  : this.getPalette().textPrimary
              )
              .padding({ left: 14, right: 14, top: 8, bottom: 8 })
              .borderRadius(16)
              .backgroundColor(
                this.typeFilter === tf
                  ? this.getPalette().accent
                  : this.getPalette().previewBoxBackground
              )
              .onClick(() => {
                this.typeFilter = tf as 'all' | 'Text' | 'Image' | 'File';
                this.imageGridMode = false;
                this.showTagSheet = false;
                void this.reloadFromLocalDb(this.loadSeq);
              })
          }, (tf: string) => tf)
        }
        .width('100%')

        if (this.availableTags.length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.availableTags, (tag: string) => {
              Text(tag)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(
                  this.selectedTag === tag
                    ? this.getPalette().accentTextOnSolid
                    : this.getPalette().recordTagText
                )
                .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                .margin({ right: 8, bottom: 8 })
                .borderRadius(14)
                .backgroundColor(
                  this.selectedTag === tag
                    ? this.getPalette().accent
                    : this.getPalette().recordTagFill
                )
                .onClick(() => {
                  this.selectedTag = this.selectedTag === tag ? '' : tag;
                  this.showTagSheet = false;
                  void this.reloadFromLocalDb(this.loadSeq);
                })
            }, (tag: string) => `filter_${tag}`)
          }
          .width('100%')
        } else {
          Text(I18nUtil.t('common.empty', this.appLanguage))
            .fontSize(13)
            .fontColor(this.getPalette().textMuted)
            .padding({ top: 8, bottom: 8 })
        }
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 18, bottom: Math.max(this.safeAreaBottom, 20) + 10 })
      .borderRadius({ topLeft: 28, topRight: 28 })
      .backgroundColor(this.getPalette().cardBackground)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
      .border({ width: { top: 1 }, color: this.getPalette().cardGlassBorder })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  MoreOptionsSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.showMoreSheet = false;
        })

      Column({ space: 6 }) {
        Row({ space: 10 }) {
          SymbolGlyph(
            this.imageGridMode ? $r('sys.symbol.list_bullet') : $r('sys.symbol.square_grid_2x2')
          )
            .fontSize(18)
            .fontColor([this.getPalette().accent])
          Text(
            this.imageGridMode
              ? I18nUtil.t('history.listView', this.appLanguage)
              : I18nUtil.t('history.imageGrid', this.appLanguage)
          )
            .fontSize(15)
            .fontColor(this.getPalette().textPrimary)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 13, bottom: 13 })
        .borderRadius(14)
        .onClick(() => {
          this.imageGridMode = !this.imageGridMode;
          this.showMoreSheet = false;
          void this.reloadFromLocalDb(this.loadSeq);
        })

        Row({ space: 10 }) {
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(18)
            .fontColor([this.getPalette().accent])
          Text(I18nUtil.t('history.syncNow', this.appLanguage))
            .fontSize(15)
            .fontColor(this.getPalette().textPrimary)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 13, bottom: 13 })
        .borderRadius(14)
        .onClick(() => {
          this.showMoreSheet = false;
          void this.loadHistory(true);
        })

        Row({ space: 10 }) {
          SymbolGlyph($r('sys.symbol.trash'))
            .fontSize(18)
            .fontColor([this.getPalette().buttonDangerText])
          Text(I18nUtil.t('history.clearLocal', this.appLanguage))
            .fontSize(15)
            .fontColor(this.getPalette().buttonDangerText)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 13, bottom: 13 })
        .borderRadius(14)
        .onClick(() => {
          this.showMoreSheet = false;
          void this.storage.clearAll().then(() => {
            this.releaseAllThumbs();
            void this.reloadFromLocalDb(this.loadSeq);
            this.showToast(I18nUtil.t('common.success', this.appLanguage));
          });
        })
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 14, bottom: Math.max(this.safeAreaBottom, 20) + 10 })
      .borderRadius({ topLeft: 28, topRight: 28 })
      .backgroundColor(this.getPalette().cardBackground)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
      .border({ width: { top: 1 }, color: this.getPalette().cardGlassBorder })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      AmbientBackground({ palette: this.getPalette() })

      Column() {
        // Editorial Fluid Glass Header
        Row({ space: 10 }) {
          Row({ space: 8 }) {
            Text(I18nUtil.t('history.title', this.appLanguage))
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.getPalette().textPrimary)
              .letterSpacing(-0.4)

            if (this.allRecords.length > 0) {
              Text(`${this.allRecords.length}`)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getPalette().accentTextOnSoft)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(10)
                .backgroundColor(this.getPalette().accentSoft)
            }
          }

          Blank()

          // Quick Image Grid / List Toggle Pill
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph(
              this.imageGridMode ? $r('sys.symbol.list_bullet') : $r('sys.symbol.square_grid_2x2')
            )
              .fontSize(17)
              .fontColor([
                this.imageGridMode ? this.getPalette().accent : this.getPalette().textSecondary
              ])
          }
          .width(36)
          .height(36)
          .backgroundColor(this.getPalette().cardGlassBackground)
          .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
          .border({ width: 0.9, color: this.getPalette().cardGlassBorder })
          .onClick(() => {
            this.imageGridMode = !this.imageGridMode;
            void this.reloadFromLocalDb(this.loadSeq);
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(17)
              .fontColor([this.getPalette().accent])
          }
          .width(36)
          .height(36)
          .backgroundColor(this.getPalette().cardGlassBackground)
          .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
          .border({ width: 0.9, color: this.getPalette().cardGlassBorder })
          .onClick(() => {
            void this.loadHistory(true);
          })
        }
        .width('100%')
        .padding({ left: 20, right: 16, top: this.safeAreaTop + 10, bottom: 10 })
        .alignItems(VerticalAlign.Center)

        if (this.searchActive) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(16)
              .fontColor([this.getPalette().accent])
            TextInput({
              text: this.searchText,
              placeholder: I18nUtil.t('history.searchPlaceholder', this.appLanguage)
            })
              .layoutWeight(1)
              .height(38)
              .fontSize(14)
              .fontColor(this.getPalette().textPrimary)
              .placeholderColor(this.getPalette().textMuted)
              .backgroundColor(Color.Transparent)
              .onChange((val: string) => {
                this.searchText = val;
                void this.reloadFromLocalDb(this.loadSeq);
              })
            if (this.searchText.length > 0) {
              SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
                .fontSize(16)
                .fontColor([this.getPalette().textMuted])
                .onClick(() => {
                  this.searchText = '';
                  void this.reloadFromLocalDb(this.loadSeq);
                })
            }
          }
          .width('92%')
          .height(44)
          .padding({ left: 14, right: 12 })
          .margin({ bottom: 10 })
          .borderRadius(16)
          .backgroundColor(this.getPalette().cardGlassBackground)
          .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
          .border({ width: 0.9, color: this.getPalette().cardGlassBorder })
        }

        Refresh({ refreshing: $$this.isRefreshing }) {
          if (this.allRecords.length === 0 && !this.isLoading) {
            Column({ space: 12 }) {
              Row() {
                SymbolGlyph($r('sys.symbol.clock'))
                  .fontSize(30)
                  .fontColor([this.getPalette().accent])
              }
              .width(64)
              .height(64)
              .borderRadius(20)
              .justifyContent(FlexAlign.Center)
              .backgroundColor(this.getPalette().cardGlassBackground)
              .border({ width: 0.9, color: this.getPalette().cardGlassBorder })

              Text(
                this.searchText || this.selectedTag || this.starredOnly || this.typeFilter !== 'all'
                  ? I18nUtil.t('history.emptyFiltered', this.appLanguage)
                  : I18nUtil.t('history.empty', this.appLanguage)
              )
                .fontSize(14)
                .fontColor(this.getPalette().textMuted)
            }
            .width('100%')
            .height('65%')
            .justifyContent(FlexAlign.Center)
          } else if (this.imageGridMode) {
            Grid() {
              ForEach(this.allRecords, (rec: HistoryRecordDto) => {
                GridItem() {
                  Stack({ alignContent: Alignment.TopEnd }) {
                    if (this.thumbVersion >= 0 && this.thumbMap.has(this.recordKey(rec))) {
                      Image(this.thumbMap.get(this.recordKey(rec)))
                        .width('100%')
                        .aspectRatio(1)
                        .borderRadius(16)
                        .objectFit(ImageFit.Cover)
                        .border({ width: 0.8, color: this.getPalette().cardGlassBorder })
                    } else {
                      Column() {
                        SymbolGlyph($r('sys.symbol.picture'))
                          .fontSize(26)
                          .fontColor([this.getPalette().textMuted])
                      }
                      .width('100%')
                      .aspectRatio(1)
                      .borderRadius(16)
                      .justifyContent(FlexAlign.Center)
                      .backgroundColor(this.getPalette().cardGlassBackground)
                      .border({ width: 0.8, color: this.getPalette().cardGlassBorder })
                    }
                    if (rec.starred) {
                      SymbolGlyph($r('sys.symbol.star_fill'))
                        .fontSize(14)
                        .fontColor(['#FBBF24'])
                        .margin(7)
                    }
                  }
                  .onClick(() => {
                    if (this.thumbMap.has(this.recordKey(rec))) {
                      this.viewerPixelMap = this.thumbMap.get(this.recordKey(rec));
                      this.viewerTitle = this.getDisplayHeadline(rec);
                      this.viewerRecord = rec;
                      this.showImageViewer = true;
                    } else {
                      this.detailRecord = rec;
                    }
                  })
                }
              }, (rec: HistoryRecordDto) => `grid_${this.recordKey(rec)}_${this.thumbVersion}`)
            }
            .columnsTemplate('1fr 1fr 1fr')
            .columnsGap(10)
            .rowsGap(10)
            .padding({
              left: 16,
              right: 16,
              top: 4,
              bottom: Math.max(this.safeAreaBottom, 12) + 144
            })
            .width('100%')
            .height('100%')
          } else {
            List({ space: 14 }) {
              ForEach(this.groupedSections, (section: HistoryGroupSection) => {
                ListItem() {
                  Column({ space: 8 }) {
                    // Date Group Header
                    Row() {
                      Text(section.title)
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.getPalette().textSecondary)
                      Blank()
                      Text(`${section.items.length}`)
                        .fontSize(12)
                        .fontColor(this.getPalette().textMuted)
                    }
                    .width('100%')
                    .padding({ left: 6, right: 6 })

                    // Frosted Glass Container Card for Date Group
                    Column() {
                      ForEach(section.items, (rec: HistoryRecordDto, idx: number) => {
                        Column() {
                          HistoryRowCard({
                            rec: rec,
                            hasThumb:
                              this.thumbVersion >= 0 && this.thumbMap.has(this.recordKey(rec)),
                            thumbVersion: this.thumbVersion,
                            getThumbPixelMap: () => this.thumbMap.get(this.recordKey(rec)),
                            palette: this.getPalette(),
                            appLanguage: this.appLanguage,
                            multiSelectMode: this.multiSelectMode,
                            isSelected: this.selectedKeys.indexOf(this.recordKey(rec)) >= 0,
                            onRowClick: () => {
                              if (this.multiSelectMode) {
                                this.toggleSelection(this.recordKey(rec));
                              } else {
                                this.detailRecord = rec;
                              }
                            },
                            onThumbClick: () => {
                              const pm = this.thumbMap.get(this.recordKey(rec));
                              if (pm) {
                                this.viewerPixelMap = pm;
                                this.viewerTitle = this.getDisplayHeadline(rec);
                                this.viewerRecord = rec;
                                this.showImageViewer = true;
                              }
                            },
                            onCopyClick: () => {
                              void this.handleCopyRecord(rec);
                            }
                          })
                          if (idx < section.items.length - 1) {
                            Divider()
                              .color(this.getPalette().dividerColor)
                              .margin({ left: 72, right: 14 })
                          }
                        }
                      }, (rec: HistoryRecordDto) =>
                        `${this.recordKey(rec)}_${rec.title || ''}_${(rec.tags || []).join(',')}_${rec.starred ? 1 : 0}_${this.thumbVersion}_${this.selectedKeys.length}_${this.multiSelectMode ? 1 : 0}`
                      )
                    }
                    .width('100%')
                    .borderRadius(24)
                    .backgroundColor(this.getPalette().cardGlassBackground)
                    .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
                    .border({ width: 1, color: this.getPalette().cardGlassBorder })
                    .shadow({
                      radius: 20,
                      color: this.getPalette().shadowColor,
                      offsetX: 0,
                      offsetY: 6
                    })
                  }
                  .width('100%')
                }
              }, (section: HistoryGroupSection) => `${section.groupKey}_${section.items.length}_${this.thumbVersion}_${this.selectedKeys.length}_${this.multiSelectMode ? 1 : 0}`)

              ListItem() {
                Column().height(Math.max(this.safeAreaBottom, 12) + 146)
              }
            }
            .padding({ left: 16, right: 16 })
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off)
          }
        }
        .onRefreshing(() => {
          void this.loadHistory(true);
        })
        .layoutWeight(1)
        .width('100%')
      }
      .width('100%')
      .height('100%')

      this.HistoryDockBar()

      if (this.showTagSheet) {
        this.TagAndTypeFilterSheet()
      }

      if (this.showMoreSheet) {
        this.MoreOptionsSheet()
      }

      if (this.detailRecord) {
        this.DetailBottomSheet()
      }

      if (this.editingRecord) {
        MetadataEditorSheet({
          initialTitle: this.editingRecord.title || '',
          initialTags: this.editingRecord.tags || [],
          initialStarred: this.editingRecord.starred || false,
          initialPinned: this.editingRecord.pinned || false,
          availableTags: this.availableTags,
          palette: this.getPalette(),
          appLanguage: this.appLanguage,
          safeAreaBottom: this.safeAreaBottom,
          onClose: () => {
            this.editingRecord = null;
          },
          onSave: (edit: MetadataEditResult) => {
            if (this.editingRecord) {
              void this.handleSaveMetadata(this.editingRecord, edit);
            }
          }
        })
      }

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
            });
          },
          onUpload: (selected: string) => {
            this.showWordPicker = false;
            const backend = ClientFactory.createActive();
            if (backend) {
              void backend.uploadTextContent(selected).then(() => {
                this.showToast(I18nUtil.t('home.uploadSuccess', this.appLanguage));
              });
            }
          }
        })
      }

      if (this.showImageViewer) {
        ImageViewerModal({
          getPixelMap: () => this.viewerPixelMap,
          title: this.viewerTitle,
          appLanguage: this.appLanguage,
          safeAreaTop: this.safeAreaTop,
          safeAreaBottom: this.safeAreaBottom,
          onClose: () => {
            this.showImageViewer = false;
          },
          onCopy: () => {
            if (this.viewerPixelMap) {
              void ClipboardUtil.setClipboardImage(this.viewerPixelMap).then(() => {
                this.showToast(I18nUtil.t('home.copySuccess', this.appLanguage));
              });
            }
          },
          onSave: () => {
            if (this.viewerRecord) {
              void this.handleSaveRecordAttachment(this.viewerRecord);
            }
          },
          onShare: () => {
            if (this.viewerRecord) {
              const cached = this.cache.getCachedAttachmentPath(this.recordKey(this.viewerRecord));
              if (cached) {
                void ShareUtil.shareLocalFile(cached, this.viewerTitle || 'image.png', true);
              }
            }
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
