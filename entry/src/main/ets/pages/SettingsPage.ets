import { ConfigurationConstant } from '@kit.AbilityKit';
import { ConfigService } from '../services/ConfigService';
import { ClientFactory } from '../services/ClientFactory';
import { CacheService } from '../services/CacheService';
import { HistoryStorageService } from '../services/HistoryStorageService';
import { NetworkAutoSwitchService } from '../services/NetworkAutoSwitchService';
import { LogService } from '../services/LogService';
import { ClipboardUtil } from '../utils/ClipboardUtil';
import {
  ACCENT_PRESETS,
  AccentPreset,
  resolveAccentHex,
  ThemePalette,
  ThemeUtil
} from '../utils/ThemeUtil';
import { I18nUtil } from '../utils/I18nUtil';
import { TimeUtil } from '../utils/TimeUtil';
import { AmbientBackground } from '../components/AmbientBackground';
import {
  AppConfig,
  LanguageMode,
  LogEntry,
  NetworkSwitchRule,
  ServerProfile,
  ServerType,
  ThemeMode
} from '../types/ApiTypes';

type SettingsSubSheet =
  | ''
  | 'serverEditor'
  | 'syncHistory'
  | 'networkSwitch'
  | 'permissions'
  | 'storage'
  | 'logs'
  | 'colorTheme';

/**
 * HarmonyOS Fluid Glass Settings Page:
 * - Ambient luminous backdrop + big editorial header with quick "+" server button
 * - Frosted glass multi-server cards with active accent rim
 * - Frosted glass grouped cards with colorful leading icon badges
 * - All sub-sheets implemented as 0-argument reactive @Builders
 */
@Component
export default struct SettingsPage {
  @State servers: ServerProfile[] = [];
  @State activeServerId: string = '';
  @State serversExpanded: boolean = true;

  @State @Watch('syncTabBarVisibility') activeSheet: SettingsSubSheet = '';

  // Server editor draft
  @State editServerId: string = '';
  @State editServerName: string = '';
  @State editServerType: ServerType = 'syncclipboard';
  @State editServerUrl: string = '';
  @State editUsername: string = '';
  @State editPassword: string = '';
  @State editS3Region: string = 'us-east-1';
  @State editS3Bucket: string = '';
  @State editS3Prefix: string = '';
  @State editS3PathStyle: boolean = true;
  @State testResultText: string = '';
  @State testResultOk: boolean = false;
  @State isTestingServer: boolean = false;

  // Sync & History states
  @State autoSync: boolean = false;
  @State syncOnStartup: boolean = true;
  @State enableSignalR: boolean = true;
  @State enableHistorySync: boolean = true;
  @State pollingInterval: number = 5;
  @State maxHistorySize: number = 200;
  @State autoDownloadMaxSizeMB: number = 10;
  @State protectStarred: boolean = true;
  @State protectTagged: boolean = true;

  // Network auto-switch states
  @State networkAutoSwitchEnabled: boolean = false;
  @State networkRules: NetworkSwitchRule[] = [];
  @State currentNetworkLabel: string = '...';
  @State newRuleNetworkType: 'wifi' | 'cellular' | 'any' = 'wifi';
  @State newRuleServerId: string = '';

  // Storage & Logs
  @State cacheSizeText: string = '0 B';
  @State logEntries: LogEntry[] = [];
  @State customAccentInput: string = '';

  @StorageLink('appTheme') appTheme: string = 'auto';
  @StorageLink('preferPureBlackInDark') preferPureBlackInDark: boolean = false;
  @StorageLink('appAccent') appAccent: string = 'blue';
  @StorageLink('appLanguage') appLanguage: string = 'auto';
  @StorageLink('systemColorMode') systemColorMode: number =
    ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  @StorageLink('safeAreaTop') safeAreaTop: number = 44;
  @StorageLink('safeAreaBottom') safeAreaBottom: number = 0;
  @StorageLink('signalRState') signalRState: string = 'disconnected';
  @StorageLink('historyRefreshToken') historyRefreshToken: number = 0;

  private readonly configService: ConfigService = ConfigService.getInstance();
  private readonly cacheService: CacheService = CacheService.getInstance();
  private readonly logService: LogService = LogService.getInstance();

  private getPalette(): ThemePalette {
    return ThemeUtil.getPalette(
      this.appTheme as ThemeMode,
      this.systemColorMode,
      this.preferPureBlackInDark,
      this.appAccent
    );
  }

  private showToast(msg: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1800 });
    } catch (_e) {
      // ignore
    }
  }

  aboutToAppear(): void {
    void this.syncFromConfig();
  }

  aboutToDisappear(): void {
    AppStorage.setOrCreate('hideFloatingTabBar', false);
  }

  private syncTabBarVisibility(): void {
    AppStorage.setOrCreate('hideFloatingTabBar', this.activeSheet !== '');
  }

  private async syncFromConfig(): Promise<void> {
    const cfg = await this.configService.loadConfig();
    this.applyConfigToState(cfg);
  }

  private applyConfigToState(cfg: AppConfig): void {
    this.servers = cfg.servers.slice();
    this.activeServerId = cfg.activeServerId;
    this.autoSync = cfg.autoSync;
    this.syncOnStartup = cfg.syncOnStartup;
    this.enableSignalR = cfg.enableSignalR;
    this.enableHistorySync = cfg.enableHistorySync;
    this.pollingInterval = cfg.pollingInterval;
    this.maxHistorySize = cfg.maxHistorySize;
    this.autoDownloadMaxSizeMB = cfg.autoDownloadMaxSizeMB;
    this.protectStarred = cfg.protectStarred;
    this.protectTagged = cfg.protectTagged;
    this.networkAutoSwitchEnabled = cfg.networkAutoSwitchEnabled;
    this.networkRules = cfg.networkRules.slice();
    if (!this.newRuleServerId && cfg.servers.length > 0) {
      this.newRuleServerId = cfg.servers[0].id;
    }
  }

  private async persistCurrentConfig(): Promise<void> {
    const cfg = this.configService.getConfig();
    cfg.autoSync = this.autoSync;
    cfg.syncOnStartup = this.syncOnStartup;
    cfg.enableSignalR = this.enableSignalR;
    cfg.enableHistorySync = this.enableHistorySync;
    cfg.pollingInterval = Math.max(2, Math.min(300, this.pollingInterval));
    cfg.maxHistorySize = Math.max(20, Math.min(2000, this.maxHistorySize));
    cfg.autoDownloadMaxSizeMB = Math.max(1, Math.min(200, this.autoDownloadMaxSizeMB));
    cfg.protectStarred = this.protectStarred;
    cfg.protectTagged = this.protectTagged;
    cfg.networkAutoSwitchEnabled = this.networkAutoSwitchEnabled;
    cfg.networkRules = this.networkRules.slice();
    cfg.theme = this.appTheme as ThemeMode;
    cfg.preferPureBlackInDark = this.preferPureBlackInDark;
    cfg.accentColor = this.appAccent;
    cfg.language = this.appLanguage as LanguageMode;
    await this.configService.saveConfig(cfg);
    this.applyConfigToState(this.configService.getConfig());
  }

  private openAddServer(): void {
    this.editServerId = '';
    this.editServerName = '';
    this.editServerType = 'syncclipboard';
    this.editServerUrl = 'http://';
    this.editUsername = '';
    this.editPassword = '';
    this.editS3Region = 'us-east-1';
    this.editS3Bucket = '';
    this.editS3Prefix = '';
    this.editS3PathStyle = true;
    this.testResultText = '';
    this.activeSheet = 'serverEditor';
  }

  private openEditServer(profile: ServerProfile): void {
    this.editServerId = profile.id;
    this.editServerName = profile.name;
    this.editServerType = profile.type;
    this.editServerUrl = profile.url;
    this.editUsername = profile.username || '';
    this.editPassword = profile.password || '';
    this.editS3Region = profile.region || 'us-east-1';
    this.editS3Bucket = profile.bucketName || '';
    this.editS3Prefix = profile.objectPrefix || '';
    this.editS3PathStyle = profile.forcePathStyle !== false;
    this.testResultText = '';
    this.activeSheet = 'serverEditor';
  }

  private buildDraftServer(): ServerProfile {
    const id = this.editServerId || `srv_${Date.now()}`;
    const defaultName =
      this.editServerType === 'webdav'
        ? 'WebDAV'
        : this.editServerType === 's3'
          ? 'S3 Storage'
          : 'SyncClipboard';
    return {
      id: id,
      name: this.editServerName.trim() || defaultName,
      type: this.editServerType,
      url: this.editServerUrl.trim(),
      username: this.editUsername.trim(),
      password: this.editPassword,
      region: this.editS3Region.trim() || 'us-east-1',
      bucketName: this.editS3Bucket.trim(),
      objectPrefix: this.editS3Prefix.trim(),
      forcePathStyle: this.editS3PathStyle,
      deletePreviousFilesOnPush: true
    };
  }

  private async handleTestDraftServer(): Promise<void> {
    if (this.isTestingServer) {
      return;
    }
    this.isTestingServer = true;
    this.testResultText = '';
    try {
      const draft = this.buildDraftServer();
      const backend = ClientFactory.create(draft);
      const info = await backend.testConnection();
      this.testResultOk = true;
      this.testResultText = `${I18nUtil.t('settings.testSuccess', this.appLanguage)} · ${info}`;
    } catch (err) {
      this.testResultOk = false;
      this.testResultText = `${I18nUtil.t('settings.testFailed', this.appLanguage)}: ${
        err instanceof Error ? err.message : String(err)
      }`;
    } finally {
      this.isTestingServer = false;
    }
  }

  private async handleSaveDraftServer(): Promise<void> {
    const draft = this.buildDraftServer();
    await this.configService.upsertServer(draft);
    await this.configService.setActiveServer(draft.id);
    this.applyConfigToState(this.configService.getConfig());
    this.activeSheet = '';
    this.showToast(I18nUtil.t('common.save', this.appLanguage));
  }

  private async handleSelectServer(serverId: string): Promise<void> {
    if (serverId === this.activeServerId) {
      return;
    }
    await this.configService.setActiveServer(serverId);
    this.applyConfigToState(this.configService.getConfig());
    this.showToast(I18nUtil.t('settings.activeServer', this.appLanguage));
  }

  private async handleDeleteServer(serverId: string): Promise<void> {
    await this.configService.deleteServer(serverId);
    this.applyConfigToState(this.configService.getConfig());
    this.showToast(I18nUtil.t('common.delete', this.appLanguage));
  }

  private getServerTypeBadge(type: ServerType): string {
    if (type === 'webdav') {
      return 'WebDAV';
    }
    if (type === 's3') {
      return 'S3';
    }
    return 'SyncClipboard';
  }

  private getThemeModeLabel(): string {
    if (this.appTheme === 'light') {
      return I18nUtil.t('settings.themeLight', this.appLanguage);
    }
    if (this.appTheme === 'dark') {
      return I18nUtil.t('settings.themeDark', this.appLanguage);
    }
    return I18nUtil.t('settings.themeAuto', this.appLanguage);
  }

  private getLanguageLabel(): string {
    if (this.appLanguage === 'zh') {
      return I18nUtil.t('settings.langZh', this.appLanguage);
    }
    if (this.appLanguage === 'en') {
      return I18nUtil.t('settings.langEn', this.appLanguage);
    }
    return I18nUtil.t('settings.langAuto', this.appLanguage);
  }

  private getAccentLabel(): string {
    const isEn = I18nUtil.resolveLocale(this.appLanguage) === 'en';
    for (let i = 0; i < ACCENT_PRESETS.length; i++) {
      if (ACCENT_PRESETS[i].id === this.appAccent) {
        return isEn ? ACCENT_PRESETS[i].labelEn : ACCENT_PRESETS[i].labelZh;
      }
    }
    return this.appAccent.toUpperCase();
  }

  private async cycleThemeMode(): Promise<void> {
    const next: ThemeMode =
      this.appTheme === 'auto' ? 'light' : this.appTheme === 'light' ? 'dark' : 'auto';
    this.appTheme = next;
    await this.persistCurrentConfig();
    await ThemeUtil.applyStoredTheme();
  }

  private async cycleLanguage(): Promise<void> {
    const next: LanguageMode =
      this.appLanguage === 'auto' ? 'zh' : this.appLanguage === 'zh' ? 'en' : 'auto';
    this.appLanguage = next;
    await this.persistCurrentConfig();
  }

  private async selectAccent(accentIdOrHex: string): Promise<void> {
    this.appAccent = accentIdOrHex;
    await this.persistCurrentConfig();
    await ThemeUtil.applyStoredTheme();
  }

  private findServerName(serverId: string): string {
    for (let i = 0; i < this.servers.length; i++) {
      if (this.servers[i].id === serverId) {
        return this.servers[i].name;
      }
    }
    return serverId;
  }

  @Builder
  ServerCard(profile: ServerProfile, palette: ThemePalette) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Row() {
          SymbolGlyph($r('sys.symbol.icloud'))
            .fontSize(17)
            .fontColor([
              profile.id === this.activeServerId ? palette.accentTextOnSolid : palette.accent
            ])
        }
        .width(34)
        .height(34)
        .borderRadius(12)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(
          profile.id === this.activeServerId ? palette.accent : palette.accentSoft
        )

        Column({ space: 2 }) {
          Text(profile.name || this.getServerTypeBadge(profile.type))
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(palette.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(
            profile.type === 's3'
              ? `${profile.bucketName || ''} · ${profile.url || 'AWS S3'}`
              : profile.url
          )
            .fontSize(12)
            .fontColor(palette.textMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text(this.getServerTypeBadge(profile.type))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(palette.success)
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .borderRadius(10)
          .backgroundColor(palette.successSoft)
      }
      .width('100%')

      if (profile.username && profile.username.length > 0) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.person'))
            .fontSize(13)
            .fontColor([palette.accent])
          Text(profile.username)
            .fontSize(12)
            .fontColor(palette.textSecondary)
        }
        .width('100%')
        .padding({ left: 4 })
      }

      Row({ space: 10 }) {
        Button(I18nUtil.t('common.edit', this.appLanguage))
          .layoutWeight(1)
          .height(36)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(palette.accentTextOnSoft)
          .backgroundColor(palette.accentSoft)
          .borderRadius(14)
          .onClick(() => this.openEditServer(profile))

        Button(I18nUtil.t('common.delete', this.appLanguage))
          .layoutWeight(1)
          .height(36)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(palette.buttonDangerText)
          .backgroundColor(palette.buttonDangerSoft)
          .borderRadius(14)
          .onClick(() => {
            void this.handleDeleteServer(profile.id);
          })
      }
      .width('100%')
      .margin({ top: 2 })
    }
    .width('100%')
    .padding(16)
    .borderRadius(24)
    .backgroundColor(palette.cardGlassBackground)
    .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
    .border({
      width: profile.id === this.activeServerId ? 1.8 : 1,
      color: profile.id === this.activeServerId ? palette.accent : palette.cardGlassBorder
    })
    .shadow({
      radius: 22,
      color: palette.shadowColor,
      offsetX: 0,
      offsetY: 8
    })
    .onClick(() => {
      void this.handleSelectServer(profile.id);
    })
  }

  @Builder
  SettingsIconRow(
    icon: Resource,
    iconColor: string,
    iconBg: string,
    title: string,
    trailing: string,
    palette: ThemePalette,
    action: () => void,
    showDivider: boolean = true,
    accentDotHex?: string
  ) {
    Column() {
      Row({ space: 12 }) {
        Row() {
          SymbolGlyph(icon)
            .fontSize(16)
            .fontColor([iconColor])
        }
        .width(32)
        .height(32)
        .borderRadius(10)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(iconBg)

        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(palette.textPrimary)
          .layoutWeight(1)

        if (accentDotHex) {
          Row()
            .width(14)
            .height(14)
            .borderRadius(7)
            .backgroundColor(accentDotHex)
        }

        if (trailing.length > 0) {
          Text(trailing)
            .fontSize(13)
            .fontColor(palette.textMuted)
        }

        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(13)
          .fontColor([palette.textMuted])
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 13, bottom: 13 })
      .onClick(action)

      if (showDivider) {
        Divider()
          .color(palette.dividerColor)
          .margin({ left: 58, right: 14 })
      }
    }
  }

  @Builder
  LabeledInput(
    label: string,
    value: string,
    placeholder: string,
    isPassword: boolean,
    palette: ThemePalette,
    onChange: (val: string) => void
  ) {
    Column({ space: 4 }) {
      Text(label)
        .fontSize(12)
        .fontColor(palette.textSecondary)
        .width('100%')
      TextInput({ text: value, placeholder: placeholder })
        .height(42)
        .fontSize(14)
        .type(isPassword ? InputType.Password : InputType.Normal)
        .fontColor(palette.textPrimary)
        .placeholderColor(palette.textMuted)
        .backgroundColor(palette.inputBackground)
        .borderRadius(14)
        .onChange(onChange)
    }
    .width('100%')
  }

  @Builder
  ToggleRow(label: string, isOn: boolean, palette: ThemePalette, onChange: (val: boolean) => void) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor(palette.textPrimary)
        .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor(palette.accent)
        .onChange(onChange)
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  ServerEditorSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.activeSheet = '';
        })

      Scroll() {
        Column({ space: 12 }) {
          Row() {
            Row().width(40).height(4).borderRadius(2).backgroundColor(this.getPalette().borderColor)
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)

          Row() {
            Text(
              this.editServerId
                ? I18nUtil.t('settings.editServer', this.appLanguage)
                : I18nUtil.t('settings.addServer', this.appLanguage)
            )
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.getPalette().textPrimary)
            Blank()
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(15)
                .fontColor([this.getPalette().textSecondary])
            }
            .width(30)
            .height(30)
            .backgroundColor(this.getPalette().buttonSecondaryBackground)
            .onClick(() => {
              this.activeSheet = '';
            })
          }
          .width('100%')

          Row({ space: 8 }) {
            ForEach(['syncclipboard', 'webdav', 's3'], (t: string) => {
              Text(this.getServerTypeBadge(t as ServerType))
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(
                  this.editServerType === t
                    ? this.getPalette().accentTextOnSolid
                    : this.getPalette().textPrimary
                )
                .padding({ top: 10, bottom: 10 })
                .borderRadius(14)
                .backgroundColor(
                  this.editServerType === t
                    ? this.getPalette().accent
                    : this.getPalette().previewBoxBackground
                )
                .onClick(() => {
                  this.editServerType = t as ServerType;
                })
            }, (t: string) => `${t}_${this.editServerType}`)
          }
          .width('100%')

          this.LabeledInput(
            I18nUtil.t('settings.serverName', this.appLanguage),
            this.editServerName,
            '家里的电脑 / WebDAV',
            false,
            this.getPalette(),
            (v: string) => {
              this.editServerName = v;
            }
          )

          this.LabeledInput(
            I18nUtil.t('settings.serverUrl', this.appLanguage),
            this.editServerUrl,
            this.editServerType === 's3' ? 'https://s3.example.com' : 'http://192.168.1.20:5033',
            false,
            this.getPalette(),
            (v: string) => {
              this.editServerUrl = v;
            }
          )

          this.LabeledInput(
            I18nUtil.t('settings.username', this.appLanguage),
            this.editUsername,
            'demo',
            false,
            this.getPalette(),
            (v: string) => {
              this.editUsername = v;
            }
          )

          this.LabeledInput(
            I18nUtil.t('settings.password', this.appLanguage),
            this.editPassword,
            '••••••',
            true,
            this.getPalette(),
            (v: string) => {
              this.editPassword = v;
            }
          )

          if (this.editServerType === 's3') {
            this.LabeledInput(
              I18nUtil.t('settings.s3Bucket', this.appLanguage),
              this.editS3Bucket,
              'my-clipboard-bucket',
              false,
              this.getPalette(),
              (v: string) => {
                this.editS3Bucket = v;
              }
            )
            this.LabeledInput(
              I18nUtil.t('settings.s3Region', this.appLanguage),
              this.editS3Region,
              'us-east-1',
              false,
              this.getPalette(),
              (v: string) => {
                this.editS3Region = v;
              }
            )
            this.LabeledInput(
              I18nUtil.t('settings.s3Prefix', this.appLanguage),
              this.editS3Prefix,
              'syncclipboard',
              false,
              this.getPalette(),
              (v: string) => {
                this.editS3Prefix = v;
              }
            )
            this.ToggleRow(
              I18nUtil.t('settings.s3PathStyle', this.appLanguage),
              this.editS3PathStyle,
              this.getPalette(),
              (isOn: boolean) => {
                this.editS3PathStyle = isOn;
              }
            )
          }

          if (this.testResultText.length > 0) {
            Text(this.testResultText)
              .fontSize(13)
              .fontColor(this.testResultOk ? this.getPalette().success : this.getPalette().danger)
              .width('100%')
              .padding(10)
              .borderRadius(12)
              .backgroundColor(
                this.testResultOk
                  ? this.getPalette().successSoft
                  : this.getPalette().buttonDangerSoft
              )
          }

          Row({ space: 10 }) {
            Button(
              this.isTestingServer
                ? I18nUtil.t('common.loading', this.appLanguage)
                : I18nUtil.t('settings.testConnection', this.appLanguage)
            )
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getPalette().accentTextOnSoft)
              .backgroundColor(this.getPalette().accentSoft)
              .borderRadius(22)
              .onClick(() => {
                void this.handleTestDraftServer();
              })

            Button(I18nUtil.t('common.save', this.appLanguage))
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getPalette().buttonPrimaryText)
              .backgroundColor(this.getPalette().accent)
              .borderRadius(22)
              .onClick(() => {
                void this.handleSaveDraftServer();
              })
          }
          .width('100%')
          .padding({ top: 6, bottom: Math.max(this.safeAreaBottom, 24) + 12 })
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 10 })
      }
      .constraintSize({ maxHeight: '86%' })
      .width('100%')
      .borderRadius({ topLeft: 28, topRight: 28 })
      .backgroundColor(this.getPalette().cardBackground)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
      .border({ width: { top: 1 }, color: this.getPalette().cardGlassBorder })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  SyncHistorySheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.activeSheet = '';
        })

      Scroll() {
        Column({ space: 12 }) {
          Row() {
            Text(I18nUtil.t('settings.syncAndHistory', this.appLanguage))
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.getPalette().textPrimary)
            Blank()
            Text(I18nUtil.t('common.close', this.appLanguage))
              .fontSize(14)
              .fontColor(this.getPalette().accent)
              .onClick(() => {
                this.activeSheet = '';
              })
          }
          .width('100%')

          this.ToggleRow(I18nUtil.t('settings.autoSync', this.appLanguage), this.autoSync, this.getPalette(), (v: boolean) => {
            this.autoSync = v;
            void this.persistCurrentConfig();
          })
          this.ToggleRow(I18nUtil.t('settings.syncOnStartup', this.appLanguage), this.syncOnStartup, this.getPalette(), (v: boolean) => {
            this.syncOnStartup = v;
            void this.persistCurrentConfig();
          })
          this.ToggleRow(I18nUtil.t('settings.enableSignalR', this.appLanguage), this.enableSignalR, this.getPalette(), (v: boolean) => {
            this.enableSignalR = v;
            void this.persistCurrentConfig();
          })
          this.ToggleRow(I18nUtil.t('settings.enableHistorySync', this.appLanguage), this.enableHistorySync, this.getPalette(), (v: boolean) => {
            this.enableHistorySync = v;
            void this.persistCurrentConfig();
          })
          this.ToggleRow(I18nUtil.t('settings.protectStarred', this.appLanguage), this.protectStarred, this.getPalette(), (v: boolean) => {
            this.protectStarred = v;
            void this.persistCurrentConfig();
          })
          this.ToggleRow(I18nUtil.t('settings.protectTagged', this.appLanguage), this.protectTagged, this.getPalette(), (v: boolean) => {
            this.protectTagged = v;
            void this.persistCurrentConfig();
          })

          Row() {
            Text(I18nUtil.t('settings.pollingInterval', this.appLanguage))
              .fontSize(14)
              .fontColor(this.getPalette().textPrimary)
              .layoutWeight(1)
            TextInput({ text: this.pollingInterval.toString() })
              .width(80)
              .height(36)
              .type(InputType.Number)
              .textAlign(TextAlign.Center)
              .fontColor(this.getPalette().textPrimary)
              .backgroundColor(this.getPalette().inputBackground)
              .borderRadius(12)
              .onChange((val: string) => {
                const n = parseInt(val, 10);
                if (!Number.isNaN(n) && n >= 2) {
                  this.pollingInterval = n;
                }
              })
          }
          .width('100%')

          Row() {
            Text(I18nUtil.t('settings.maxHistory', this.appLanguage))
              .fontSize(14)
              .fontColor(this.getPalette().textPrimary)
              .layoutWeight(1)
            TextInput({ text: this.maxHistorySize.toString() })
              .width(80)
              .height(36)
              .type(InputType.Number)
              .textAlign(TextAlign.Center)
              .fontColor(this.getPalette().textPrimary)
              .backgroundColor(this.getPalette().inputBackground)
              .borderRadius(12)
              .onChange((val: string) => {
                const n = parseInt(val, 10);
                if (!Number.isNaN(n) && n >= 20) {
                  this.maxHistorySize = n;
                }
              })
          }
          .width('100%')

          Row() {
            Text(I18nUtil.t('settings.autoDownloadMax', this.appLanguage))
              .fontSize(14)
              .fontColor(this.getPalette().textPrimary)
              .layoutWeight(1)
            TextInput({ text: this.autoDownloadMaxSizeMB.toString() })
              .width(80)
              .height(36)
              .type(InputType.Number)
              .textAlign(TextAlign.Center)
              .fontColor(this.getPalette().textPrimary)
              .backgroundColor(this.getPalette().inputBackground)
              .borderRadius(12)
              .onChange((val: string) => {
                const n = parseInt(val, 10);
                if (!Number.isNaN(n) && n >= 1) {
                  this.autoDownloadMaxSizeMB = n;
                }
              })
          }
          .width('100%')

          Button(I18nUtil.t('common.save', this.appLanguage))
            .width('100%')
            .height(44)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.getPalette().buttonPrimaryText)
            .backgroundColor(this.getPalette().accent)
            .borderRadius(22)
            .margin({ top: 6, bottom: Math.max(this.safeAreaBottom, 24) + 8 })
            .onClick(() => {
              void this.persistCurrentConfig().then(() => {
                this.activeSheet = '';
                this.showToast(I18nUtil.t('common.save', this.appLanguage));
              });
            })
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 18 })
      }
      .constraintSize({ maxHeight: '84%' })
      .width('100%')
      .borderRadius({ topLeft: 28, topRight: 28 })
      .backgroundColor(this.getPalette().cardBackground)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
      .border({ width: { top: 1 }, color: this.getPalette().cardGlassBorder })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  NetworkSwitchSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.activeSheet = '';
        })

      Column({ space: 12 }) {
        Row() {
          Text(I18nUtil.t('settings.networkAutoSwitch', this.appLanguage))
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getPalette().textPrimary)
          Blank()
          Text(I18nUtil.t('common.close', this.appLanguage))
            .fontSize(14)
            .fontColor(this.getPalette().accent)
            .onClick(() => {
              this.activeSheet = '';
            })
        }
        .width('100%')

        Row() {
          Text(I18nUtil.t('settings.currentNetwork', this.appLanguage))
            .fontSize(13)
            .fontColor(this.getPalette().textSecondary)
          Blank()
          Text(this.currentNetworkLabel)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.getPalette().accent)
        }
        .width('100%')
        .padding(12)
        .borderRadius(14)
        .backgroundColor(this.getPalette().previewBoxBackground)

        this.ToggleRow(
          I18nUtil.t('settings.enableAutoSwitch', this.appLanguage),
          this.networkAutoSwitchEnabled,
          this.getPalette(),
          (v: boolean) => {
            this.networkAutoSwitchEnabled = v;
            void this.persistCurrentConfig();
          }
        )

        ForEach(this.networkRules, (rule: NetworkSwitchRule) => {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text(rule.name)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getPalette().textPrimary)
              Text(`${rule.networkType.toUpperCase()} → ${this.findServerName(rule.serverId)}`)
                .fontSize(12)
                .fontColor(this.getPalette().textMuted)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button(I18nUtil.t('common.delete', this.appLanguage))
              .height(30)
              .fontSize(12)
              .fontColor(this.getPalette().buttonDangerText)
              .backgroundColor(this.getPalette().buttonDangerSoft)
              .borderRadius(15)
              .onClick(() => {
                this.networkRules = this.networkRules.filter(
                  (r: NetworkSwitchRule) => r.id !== rule.id
                );
                void this.persistCurrentConfig();
              })
          }
          .width('100%')
          .padding(10)
          .borderRadius(14)
          .backgroundColor(this.getPalette().previewBoxBackground)
        }, (rule: NetworkSwitchRule) => rule.id)

        if (this.servers.length > 0) {
          Row({ space: 8 }) {
            Button(this.newRuleNetworkType === 'wifi' ? 'Wi-Fi' : '蜂窝网络')
              .height(36)
              .fontSize(12)
              .fontColor(this.getPalette().accentTextOnSoft)
              .backgroundColor(this.getPalette().accentSoft)
              .borderRadius(12)
              .onClick(() => {
                this.newRuleNetworkType = this.newRuleNetworkType === 'wifi' ? 'cellular' : 'wifi';
              })

            Button(this.findServerName(this.newRuleServerId || this.servers[0].id))
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor(this.getPalette().textPrimary)
              .backgroundColor(this.getPalette().previewBoxBackground)
              .borderRadius(12)
              .onClick(() => {
                const idx = this.servers.findIndex((s: ServerProfile) => s.id === this.newRuleServerId);
                const nextIdx = (idx + 1) % this.servers.length;
                this.newRuleServerId = this.servers[nextIdx].id;
              })

            Button(I18nUtil.t('common.add', this.appLanguage))
              .height(36)
              .fontSize(12)
              .fontColor(this.getPalette().buttonPrimaryText)
              .backgroundColor(this.getPalette().accent)
              .borderRadius(12)
              .onClick(() => {
                const targetId = this.newRuleServerId || this.servers[0].id;
                const next = this.networkRules.slice();
                next.push({
                  id: `rule_${Date.now()}`,
                  name: this.newRuleNetworkType === 'wifi' ? 'Wi-Fi 规则' : '蜂窝规则',
                  networkType: this.newRuleNetworkType,
                  serverId: targetId,
                  enabled: true
                });
                this.networkRules = next;
                void this.persistCurrentConfig();
              })
          }
          .width('100%')
        }

        Column().height(Math.max(this.safeAreaBottom, 20))
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 18 })
      .borderRadius({ topLeft: 28, topRight: 28 })
      .backgroundColor(this.getPalette().cardBackground)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
      .border({ width: { top: 1 }, color: this.getPalette().cardGlassBorder })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ColorThemeSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.activeSheet = '';
        })

      Column({ space: 14 }) {
        Row() {
          Text(I18nUtil.t('settings.colorTheme', this.appLanguage))
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getPalette().textPrimary)
          Blank()
          Text(I18nUtil.t('common.close', this.appLanguage))
            .fontSize(14)
            .fontColor(this.getPalette().accent)
            .onClick(() => {
              this.activeSheet = '';
            })
        }
        .width('100%')

        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(ACCENT_PRESETS, (preset: AccentPreset) => {
            Row({ space: 8 }) {
              Row().width(18).height(18).borderRadius(9).backgroundColor(preset.hex)
              Text(
                I18nUtil.resolveLocale(this.appLanguage) === 'en'
                  ? preset.labelEn
                  : preset.labelZh
              )
                .fontSize(13)
                .fontColor(this.getPalette().textPrimary)
            }
            .padding({ left: 12, right: 14, top: 9, bottom: 9 })
            .margin({ right: 8, bottom: 8 })
            .borderRadius(16)
            .backgroundColor(this.getPalette().previewBoxBackground)
            .border({
              width: this.appAccent === preset.id ? 2 : 0.8,
              color: this.appAccent === preset.id ? preset.hex : this.getPalette().borderColor
            })
            .onClick(() => {
              void this.selectAccent(preset.id);
            })
          }, (preset: AccentPreset) => `${preset.id}_${this.appAccent}`)
        }
        .width('100%')

        Row({ space: 8 }) {
          TextInput({
            text: this.customAccentInput,
            placeholder: I18nUtil.t('settings.customHex', this.appLanguage)
          })
            .layoutWeight(1)
            .height(42)
            .fontSize(14)
            .fontColor(this.getPalette().textPrimary)
            .placeholderColor(this.getPalette().textMuted)
            .backgroundColor(this.getPalette().inputBackground)
            .borderRadius(14)
            .onChange((val: string) => {
              this.customAccentInput = val;
            })

          Button(I18nUtil.t('common.confirm', this.appLanguage))
            .height(42)
            .fontSize(13)
            .fontColor(this.getPalette().buttonPrimaryText)
            .backgroundColor(this.getPalette().accent)
            .borderRadius(14)
            .onClick(() => {
              const cleaned = this.customAccentInput.trim();
              if (/^#[0-9a-fA-F]{6}$/.test(cleaned)) {
                void this.selectAccent(cleaned.toUpperCase());
                this.showToast(I18nUtil.t('common.success', this.appLanguage));
              } else {
                this.showToast('请输入 #RRGGBB 格式，例如 #FF6B00');
              }
            })
        }
        .width('100%')

        this.ToggleRow(
          I18nUtil.t('settings.pureBlack', this.appLanguage),
          this.preferPureBlackInDark,
          this.getPalette(),
          (v: boolean) => {
            this.preferPureBlackInDark = v;
            void this.persistCurrentConfig().then(() => ThemeUtil.applyStoredTheme());
          }
        )

        Column().height(Math.max(this.safeAreaBottom, 20))
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 18 })
      .borderRadius({ topLeft: 28, topRight: 28 })
      .backgroundColor(this.getPalette().cardBackground)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
      .border({ width: { top: 1 }, color: this.getPalette().cardGlassBorder })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  StorageSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.activeSheet = '';
        })

      Column({ space: 14 }) {
        Row() {
          Text(I18nUtil.t('settings.storage', this.appLanguage))
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getPalette().textPrimary)
          Blank()
          Text(I18nUtil.t('common.close', this.appLanguage))
            .fontSize(14)
            .fontColor(this.getPalette().accent)
            .onClick(() => {
              this.activeSheet = '';
            })
        }
        .width('100%')

        Row() {
          Text(I18nUtil.t('settings.cacheSize', this.appLanguage))
            .fontSize(14)
            .fontColor(this.getPalette().textSecondary)
          Blank()
          Text(this.cacheSizeText)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.getPalette().textPrimary)
        }
        .width('100%')
        .padding(14)
        .borderRadius(16)
        .backgroundColor(this.getPalette().previewBoxBackground)

        Button(I18nUtil.t('settings.clearCache', this.appLanguage))
          .width('100%')
          .height(44)
          .fontSize(14)
          .fontColor(this.getPalette().accentTextOnSoft)
          .backgroundColor(this.getPalette().accentSoft)
          .borderRadius(22)
          .onClick(() => {
            this.cacheService.clearAllCache();
            this.cacheSizeText = TimeUtil.formatFileSize(this.cacheService.getTotalCacheBytes());
            this.showToast(I18nUtil.t('common.success', this.appLanguage));
          })

        Button(I18nUtil.t('settings.clearHistoryDb', this.appLanguage))
          .width('100%')
          .height(44)
          .fontSize(14)
          .fontColor(this.getPalette().buttonDangerText)
          .backgroundColor(this.getPalette().buttonDangerSoft)
          .borderRadius(22)
          .margin({ bottom: Math.max(this.safeAreaBottom, 24) })
          .onClick(() => {
            void HistoryStorageService.getInstance().clearAll().then(() => {
              this.historyRefreshToken = this.historyRefreshToken + 1;
              this.showToast(I18nUtil.t('common.success', this.appLanguage));
            });
          })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 18 })
      .borderRadius({ topLeft: 28, topRight: 28 })
      .backgroundColor(this.getPalette().cardBackground)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
      .border({ width: { top: 1 }, color: this.getPalette().cardGlassBorder })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  PermissionsSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.activeSheet = '';
        })

      Column({ space: 12 }) {
        Row() {
          Text(I18nUtil.t('settings.permissions', this.appLanguage))
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getPalette().textPrimary)
          Blank()
          Text(I18nUtil.t('common.close', this.appLanguage))
            .fontSize(14)
            .fontColor(this.getPalette().accent)
            .onClick(() => {
              this.activeSheet = '';
            })
        }
        .width('100%')

        Text(
          '1. 安全粘贴控件（PasteButton）：无需特殊权限，首页点击「粘贴」即可一键读取本地文字或图片。\n' +
          '2. 下载目录权限：用于保存远程图片与文件到系统下载目录。\n' +
          '3. 系统分享接收：可从微信、图库、文件管理直接点“分享 → syncharmony”上传内容。'
        )
          .fontSize(13)
          .lineHeight(21)
          .fontColor(this.getPalette().textSecondary)
          .width('100%')
          .padding(14)
          .borderRadius(16)
          .backgroundColor(this.getPalette().previewBoxBackground)

        Button('检查/申请剪贴板读取权限')
          .width('100%')
          .height(44)
          .fontSize(14)
          .fontColor(this.getPalette().buttonPrimaryText)
          .backgroundColor(this.getPalette().accent)
          .borderRadius(22)
          .margin({ top: 4, bottom: Math.max(this.safeAreaBottom, 24) })
          .onClick(() => {
            void ClipboardUtil.ensureReadPermission().then((ok: boolean) => {
              this.showToast(ok ? '已授予剪贴板权限' : '系统未开放自动读取，可使用首页安全粘贴');
            });
          })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 18 })
      .borderRadius({ topLeft: 28, topRight: 28 })
      .backgroundColor(this.getPalette().cardBackground)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
      .border({ width: { top: 1 }, color: this.getPalette().cardGlassBorder })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  LogsSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.activeSheet = '';
        })

      Column({ space: 12 }) {
        Row() {
          Text(I18nUtil.t('settings.logsAndDebug', this.appLanguage))
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getPalette().textPrimary)
          Blank()
          Text(I18nUtil.t('common.close', this.appLanguage))
            .fontSize(14)
            .fontColor(this.getPalette().accent)
            .onClick(() => {
              this.activeSheet = '';
            })
        }
        .width('100%')

        Row() {
          Text(`SignalR: ${this.signalRState}`)
            .fontSize(12)
            .fontColor(this.getPalette().accent)
          Blank()
          Row({ space: 12 }) {
            Text(I18nUtil.t('settings.copyLogs', this.appLanguage))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getPalette().accent)
              .onClick(() => {
                void ClipboardUtil.setClipboardText(this.logService.exportText()).then(() => {
                  this.showToast(I18nUtil.t('common.copied', this.appLanguage));
                });
              })
            Text(I18nUtil.t('settings.clearLogs', this.appLanguage))
              .fontSize(13)
              .fontColor(this.getPalette().buttonDangerText)
              .onClick(() => {
                this.logService.clear();
                this.logEntries = [];
              })
          }
        }
        .width('100%')

        List({ space: 6 }) {
          ForEach(this.logEntries, (entry: LogEntry, idx: number) => {
            ListItem() {
              Text(`[${entry.level}][${entry.tag}] ${entry.message}`)
                .fontSize(11)
                .fontColor(
                  entry.level === 'ERROR'
                    ? this.getPalette().danger
                    : entry.level === 'WARN'
                      ? this.getPalette().warning
                      : this.getPalette().textSecondary
                )
                .width('100%')
            }
          }, (entry: LogEntry, idx: number) => `${entry.timestamp}_${idx}`)
        }
        .width('100%')
        .height(290)
        .padding(12)
        .borderRadius(16)
        .backgroundColor(this.getPalette().previewBoxBackground)
        .margin({ bottom: Math.max(this.safeAreaBottom, 24) })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 18 })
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

      Scroll() {
        Column({ space: 14 }) {
          // Big Editorial Fluid Glass Header
          Row() {
            Text(I18nUtil.t('settings.title', this.appLanguage))
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.getPalette().textPrimary)
              .letterSpacing(-0.4)

            Blank()

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.plus'))
                .fontSize(19)
                .fontColor([this.getPalette().accent])
            }
            .width(38)
            .height(38)
            .backgroundColor(this.getPalette().cardGlassBackground)
            .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
            .border({ width: 0.9, color: this.getPalette().cardGlassBorder })
            .onClick(() => this.openAddServer())
          }
          .width('100%')
          .padding({ top: this.safeAreaTop + 10, left: 4, right: 2 })

          // Servers section header
          Row() {
            Row({ space: 6 }) {
              Text(I18nUtil.t('settings.serverConfig', this.appLanguage))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getPalette().textSecondary)
              SymbolGlyph(
                this.serversExpanded
                  ? $r('sys.symbol.chevron_down')
                  : $r('sys.symbol.chevron_right')
              )
                .fontSize(13)
                .fontColor([this.getPalette().textMuted])
            }
            .onClick(() => {
              this.serversExpanded = !this.serversExpanded;
            })
          }
          .width('100%')
          .padding({ left: 6 })

          if (this.serversExpanded) {
            Column({ space: 12 }) {
              ForEach(this.servers, (srv: ServerProfile) => {
                this.ServerCard(srv, this.getPalette())
              }, (srv: ServerProfile) => `${srv.id}_${srv.name}_${srv.url}_${srv.type}_${this.activeServerId}`)
            }
            .width('100%')
          }

          // General Section
          Text(I18nUtil.t('settings.general', this.appLanguage))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.getPalette().textSecondary)
            .width('100%')
            .padding({ left: 6, top: 4 })

          Column() {
            this.SettingsIconRow(
              $r('sys.symbol.arrow_clockwise'),
              this.getPalette().accent,
              this.getPalette().accentSoft,
              I18nUtil.t('settings.syncAndHistory', this.appLanguage),
              '',
              this.getPalette(),
              () => {
                this.activeSheet = 'syncHistory';
              }
            )
            this.SettingsIconRow(
              $r('sys.symbol.icloud'),
              this.getPalette().recordImageColor,
              this.getPalette().successSoft,
              I18nUtil.t('settings.networkAutoSwitch', this.appLanguage),
              this.networkAutoSwitchEnabled ? 'ON' : '',
              this.getPalette(),
              () => {
                this.activeSheet = 'networkSwitch';
                void NetworkAutoSwitchService.getInstance()
                  .getCurrentNetworkInfo()
                  .then((info) => {
                    this.currentNetworkLabel = info.label;
                  });
              }
            )
            this.SettingsIconRow(
              $r('sys.symbol.checkmark_square'),
              this.getPalette().recordLinkColor,
              this.getPalette().accentSoft,
              I18nUtil.t('settings.permissions', this.appLanguage),
              '',
              this.getPalette(),
              () => {
                this.activeSheet = 'permissions';
              }
            )
            this.SettingsIconRow(
              $r('sys.symbol.folder'),
              this.getPalette().recordFileColor,
              this.getPalette().warningSoft,
              I18nUtil.t('settings.storage', this.appLanguage),
              '',
              this.getPalette(),
              () => {
                this.cacheSizeText = TimeUtil.formatFileSize(this.cacheService.getTotalCacheBytes());
                this.activeSheet = 'storage';
              }
            )
            this.SettingsIconRow(
              $r('sys.symbol.doc_plaintext'),
              this.getPalette().textSecondary,
              this.getPalette().previewBoxBackground,
              I18nUtil.t('settings.logsAndDebug', this.appLanguage),
              this.signalRState === 'connected' ? 'Live' : '',
              this.getPalette(),
              () => {
                this.logEntries = this.logService.getEntries();
                this.activeSheet = 'logs';
              },
              false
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

          // Appearance Section
          Text(I18nUtil.t('settings.appearance', this.appLanguage))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.getPalette().textSecondary)
            .width('100%')
            .padding({ left: 6, top: 4 })

          Column() {
            this.SettingsIconRow(
              $r('sys.symbol.doc_text'),
              this.getPalette().accent,
              this.getPalette().accentSoft,
              I18nUtil.t('settings.language', this.appLanguage),
              this.getLanguageLabel(),
              this.getPalette(),
              () => {
                void this.cycleLanguage();
              }
            )
            this.SettingsIconRow(
              $r('sys.symbol.star_fill'),
              this.getPalette().recordFavoriteColor,
              this.getPalette().warningSoft,
              I18nUtil.t('settings.themeMode', this.appLanguage),
              this.getThemeModeLabel(),
              this.getPalette(),
              () => {
                void this.cycleThemeMode();
              }
            )
            this.SettingsIconRow(
              $r('sys.symbol.picture'),
              resolveAccentHex(this.appAccent),
              this.getPalette().accentSoft,
              I18nUtil.t('settings.colorTheme', this.appLanguage),
              this.getAccentLabel(),
              this.getPalette(),
              () => {
                this.customAccentInput = resolveAccentHex(this.appAccent);
                this.activeSheet = 'colorTheme';
              },
              true,
              resolveAccentHex(this.appAccent)
            )
            this.SettingsIconRow(
              $r('sys.symbol.square_grid_2x2'),
              this.getPalette().recordLinkColor,
              this.getPalette().accentSoft,
              I18nUtil.t('settings.widgetStyle', this.appLanguage),
              '系统分享已支持',
              this.getPalette(),
              () => {
                this.showToast('支持从微信/相册/文件管理直接分享上传到 syncharmony');
              },
              false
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

          // About Frosted Card
          Column({ space: 6 }) {
            Row({ space: 8 }) {
              Text('syncharmony')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.getPalette().textPrimary)
              Text('Fluid Glass')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getPalette().accentTextOnSoft)
                .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                .borderRadius(8)
                .backgroundColor(this.getPalette().accentSoft)
            }
            Text('HarmonyOS NEXT 跨端剪贴板同步 · 支持 SyncClipboard / WebDAV / S3 / SignalR 实时推送 · MIT License')
              .fontSize(12)
              .lineHeight(18)
              .fontColor(this.getPalette().textMuted)
              .width('100%')
          }
          .width('100%')
          .padding(16)
          .borderRadius(22)
          .backgroundColor(this.getPalette().cardGlassBackground)
          .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
          .border({ width: 1, color: this.getPalette().cardGlassBorder })

          Column().height(Math.max(this.safeAreaBottom, 12) + 88)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)

      if (this.activeSheet === 'serverEditor') {
        this.ServerEditorSheet()
      } else if (this.activeSheet === 'syncHistory') {
        this.SyncHistorySheet()
      } else if (this.activeSheet === 'networkSwitch') {
        this.NetworkSwitchSheet()
      } else if (this.activeSheet === 'colorTheme') {
        this.ColorThemeSheet()
      } else if (this.activeSheet === 'storage') {
        this.StorageSheet()
      } else if (this.activeSheet === 'permissions') {
        this.PermissionsSheet()
      } else if (this.activeSheet === 'logs') {
        this.LogsSheet()
      }
    }
    .width('100%')
    .height('100%')
  }
}
