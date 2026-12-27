import dataPreferences from '@ohos.data.preferences';
import {
  AppConfig,
  LanguageMode,
  NetworkSwitchRule,
  ServerConfig,
  ServerProfile,
  ServerType,
  ThemeMode
} from '../types/ApiTypes';
import { LogService } from './LogService';

/**
 * Config Service - manages multi-server profiles, sync settings, appearance, and network rules
 */
export class ConfigService {
  private static instance: ConfigService;
  private preferences: dataPreferences.Preferences | null = null;
  private config: AppConfig;
  private loadingPromise: Promise<AppConfig> | null = null;
  private readonly log = LogService.getInstance();

  private readonly PREFS_NAME = 'syncclipboard_config';
  private readonly KEY_FULL_CONFIG_JSON = 'app_config_v2_json';
  // Legacy keys for automatic migration
  private readonly KEY_SERVER_TYPE = 'server_type';
  private readonly KEY_SERVER_URL = 'server_url';
  private readonly KEY_USERNAME = 'username';
  private readonly KEY_PASSWORD = 'password';
  private readonly KEY_POLLING_INTERVAL = 'polling_interval';
  private readonly KEY_THEME = 'theme';
  private readonly KEY_PREFER_PURE_BLACK_IN_DARK = 'prefer_pure_black_in_dark';
  private readonly KEY_HISTORY_SIZE = 'history_size';

  private constructor() {
    this.config = this.getDefaultConfig();
  }

  static getInstance(): ConfigService {
    if (!ConfigService.instance) {
      ConfigService.instance = new ConfigService();
    }
    return ConfigService.instance;
  }

  private getDefaultConfig(): AppConfig {
    const defaultServer: ServerProfile = {
      id: 'default-server',
      name: '默认服务器',
      type: 'syncclipboard',
      url: 'http://localhost:5033',
      username: '',
      password: '',
      region: 'us-east-1',
      bucketName: '',
      objectPrefix: '',
      forcePathStyle: true,
      deletePreviousFilesOnPush: true
    };
    return {
      server: {
        type: defaultServer.type,
        url: defaultServer.url,
        username: defaultServer.username,
        password: defaultServer.password
      },
      servers: [defaultServer],
      activeServerId: defaultServer.id,
      networkAutoSwitchEnabled: false,
      networkRules: [],
      pollingInterval: 5,
      autoSync: false,
      syncOnStartup: true,
      enableSignalR: true,
      enableHistorySync: true,
      autoDownloadMaxSizeMB: 10,
      theme: 'auto',
      preferPureBlackInDark: false,
      accentColor: 'blue',
      language: 'auto',
      maxHistorySize: 200,
      protectStarred: true,
      protectTagged: true,
      widgetStyle: 'classic',
      debugMode: false
    };
  }

  private syncLegacyServerField(config: AppConfig): void {
    const active = this.findActiveServerIn(config);
    if (active) {
      config.server = {
        type: active.type,
        url: active.url,
        username: active.username ?? '',
        password: active.password ?? ''
      };
    } else if (config.servers.length > 0) {
      config.activeServerId = config.servers[0].id;
      config.server = {
        type: config.servers[0].type,
        url: config.servers[0].url,
        username: config.servers[0].username ?? '',
        password: config.servers[0].password ?? ''
      };
    }
  }

  private findActiveServerIn(config: AppConfig): ServerProfile | undefined {
    for (let i = 0; i < config.servers.length; i++) {
      if (config.servers[i].id === config.activeServerId) {
        return config.servers[i];
      }
    }
    return config.servers.length > 0 ? config.servers[0] : undefined;
  }

  private applyRuntimeConfig(config: AppConfig, bumpVersion: boolean): void {
    AppStorage.setOrCreate('appTheme', config.theme);
    AppStorage.setOrCreate('preferPureBlackInDark', config.preferPureBlackInDark);
    AppStorage.setOrCreate('appAccent', config.accentColor || 'blue');
    AppStorage.setOrCreate('appLanguage', config.language || 'auto');
    AppStorage.setOrCreate('maxHistorySize', config.maxHistorySize);
    AppStorage.setOrCreate('isPollingEnabled', config.autoSync);
    AppStorage.setOrCreate('activeServerId', config.activeServerId);
    if (bumpVersion) {
      AppStorage.setOrCreate('configVersion', (AppStorage.get<number>('configVersion') ?? 0) + 1);
    } else {
      AppStorage.setOrCreate('configVersion', AppStorage.get<number>('configVersion') ?? 0);
    }
  }

  private getAbilityContext(): Context {
    const context = AppStorage.get<Context>('abilityContext');
    if (!context) {
      throw new Error('Ability context is not initialized');
    }
    return context as Context;
  }

  async loadConfig(): Promise<AppConfig> {
    if (this.loadingPromise) {
      return this.loadingPromise;
    }
    this.loadingPromise = this.loadConfigInternal();
    try {
      return await this.loadingPromise;
    } finally {
      this.loadingPromise = null;
    }
  }

  private async loadConfigInternal(): Promise<AppConfig> {
    try {
      if (!this.preferences) {
        this.preferences = await dataPreferences.getPreferences(
          this.getAbilityContext(),
          this.PREFS_NAME
        );
      }

      const rawV2 = await this.preferences.get(this.KEY_FULL_CONFIG_JSON, '') as string;
      if (rawV2 && rawV2.length > 2) {
        const parsed = JSON.parse(rawV2) as Partial<AppConfig>;
        const defaults = this.getDefaultConfig();
        const servers: ServerProfile[] =
          Array.isArray(parsed.servers) && parsed.servers.length > 0
            ? parsed.servers
            : defaults.servers;
        const rules: NetworkSwitchRule[] = Array.isArray(parsed.networkRules)
          ? parsed.networkRules
          : [];

        this.config = {
          server: defaults.server,
          servers: servers,
          activeServerId: parsed.activeServerId || servers[0].id,
          networkAutoSwitchEnabled: parsed.networkAutoSwitchEnabled ?? false,
          networkRules: rules,
          pollingInterval: parsed.pollingInterval ?? defaults.pollingInterval,
          autoSync: parsed.autoSync ?? defaults.autoSync,
          syncOnStartup: parsed.syncOnStartup ?? defaults.syncOnStartup,
          enableSignalR: parsed.enableSignalR ?? defaults.enableSignalR,
          enableHistorySync: parsed.enableHistorySync ?? defaults.enableHistorySync,
          autoDownloadMaxSizeMB: parsed.autoDownloadMaxSizeMB ?? defaults.autoDownloadMaxSizeMB,
          theme: (parsed.theme ?? defaults.theme) as ThemeMode,
          preferPureBlackInDark: parsed.preferPureBlackInDark ?? false,
          accentColor: parsed.accentColor || 'blue',
          language: (parsed.language ?? 'auto') as LanguageMode,
          maxHistorySize: parsed.maxHistorySize ?? defaults.maxHistorySize,
          protectStarred: parsed.protectStarred ?? true,
          protectTagged: parsed.protectTagged ?? true,
          widgetStyle: parsed.widgetStyle || 'classic',
          debugMode: parsed.debugMode ?? false
        };
        this.syncLegacyServerField(this.config);
        this.applyRuntimeConfig(this.config, false);
        return this.config;
      }

      // Migrate legacy v1 keys
      const serverType = await this.preferences.get(this.KEY_SERVER_TYPE, 'syncclipboard') as string;
      const serverUrl = await this.preferences.get(this.KEY_SERVER_URL, 'http://localhost:5033') as string;
      const username = await this.preferences.get(this.KEY_USERNAME, '') as string;
      const password = await this.preferences.get(this.KEY_PASSWORD, '') as string;
      const pollingInterval = await this.preferences.get(this.KEY_POLLING_INTERVAL, 5) as number;
      const theme = await this.preferences.get(this.KEY_THEME, 'auto') as string;
      const preferPureBlackInDark = await this.preferences.get(
        this.KEY_PREFER_PURE_BLACK_IN_DARK,
        false
      ) as boolean;
      const historySize = await this.preferences.get(this.KEY_HISTORY_SIZE, 200) as number;

      const defaults = this.getDefaultConfig();
      const migratedServer: ServerProfile = {
        id: 'default-server',
        name: 'SyncClipboard',
        type: (serverType as ServerType) || 'syncclipboard',
        url: serverUrl,
        username: username,
        password: password,
        region: 'us-east-1',
        bucketName: '',
        objectPrefix: '',
        forcePathStyle: true,
        deletePreviousFilesOnPush: true
      };
      this.config = {
        server: {
          type: migratedServer.type,
          url: migratedServer.url,
          username: migratedServer.username,
          password: migratedServer.password
        },
        servers: [migratedServer],
        activeServerId: migratedServer.id,
        networkAutoSwitchEnabled: defaults.networkAutoSwitchEnabled,
        networkRules: [],
        pollingInterval: pollingInterval,
        autoSync: defaults.autoSync,
        syncOnStartup: defaults.syncOnStartup,
        enableSignalR: defaults.enableSignalR,
        enableHistorySync: defaults.enableHistorySync,
        autoDownloadMaxSizeMB: defaults.autoDownloadMaxSizeMB,
        theme: theme as ThemeMode,
        preferPureBlackInDark: preferPureBlackInDark,
        accentColor: defaults.accentColor,
        language: defaults.language,
        maxHistorySize: historySize,
        protectStarred: defaults.protectStarred,
        protectTagged: defaults.protectTagged,
        widgetStyle: defaults.widgetStyle,
        debugMode: defaults.debugMode
      };
      this.applyRuntimeConfig(this.config, false);
      this.log.info('ConfigService', 'Loaded and migrated legacy config');
      return this.config;
    } catch (error) {
      this.log.error('ConfigService', `loadConfig error: ${String(error)}`);
      this.applyRuntimeConfig(this.config, false);
      return this.config;
    }
  }

  async saveConfig(config: AppConfig): Promise<void> {
    try {
      if (!this.preferences) {
        this.preferences = await dataPreferences.getPreferences(
          this.getAbilityContext(),
          this.PREFS_NAME
        );
      }
      this.syncLegacyServerField(config);
      await this.preferences.put(this.KEY_FULL_CONFIG_JSON, JSON.stringify(config));
      // Mirror legacy fields for backwards safety
      await this.preferences.put(this.KEY_SERVER_TYPE, config.server.type);
      await this.preferences.put(this.KEY_SERVER_URL, config.server.url);
      await this.preferences.put(this.KEY_USERNAME, config.server.username || '');
      await this.preferences.put(this.KEY_PASSWORD, config.server.password || '');
      await this.preferences.put(this.KEY_POLLING_INTERVAL, config.pollingInterval);
      await this.preferences.put(this.KEY_THEME, config.theme);
      await this.preferences.put(this.KEY_PREFER_PURE_BLACK_IN_DARK, config.preferPureBlackInDark);
      await this.preferences.put(this.KEY_HISTORY_SIZE, config.maxHistorySize);
      await this.preferences.flush();

      this.config = config;
      this.applyRuntimeConfig(this.config, true);
      this.log.info('ConfigService', `Config saved (activeServer=${config.activeServerId})`);
    } catch (error) {
      this.log.error('ConfigService', `saveConfig error: ${String(error)}`);
      throw new Error('Failed to save config');
    }
  }

  getConfig(): AppConfig {
    return this.config;
  }

  getActiveServer(): ServerProfile | undefined {
    return this.findActiveServerIn(this.config);
  }

  async setActiveServer(serverId: string): Promise<void> {
    this.config.activeServerId = serverId;
    await this.saveConfig(this.config);
  }

  async upsertServer(profile: ServerProfile): Promise<void> {
    const nextServers: ServerProfile[] = [];
    let replaced = false;
    for (let i = 0; i < this.config.servers.length; i++) {
      if (this.config.servers[i].id === profile.id) {
        nextServers.push(profile);
        replaced = true;
      } else {
        nextServers.push(this.config.servers[i]);
      }
    }
    if (!replaced) {
      nextServers.push(profile);
    }
    this.config.servers = nextServers;
    if (!this.config.activeServerId || nextServers.length === 1) {
      this.config.activeServerId = profile.id;
    }
    await this.saveConfig(this.config);
  }

  async deleteServer(serverId: string): Promise<void> {
    const remaining: ServerProfile[] = [];
    for (let i = 0; i < this.config.servers.length; i++) {
      if (this.config.servers[i].id !== serverId) {
        remaining.push(this.config.servers[i]);
      }
    }
    this.config.servers = remaining;
    if (this.config.activeServerId === serverId) {
      this.config.activeServerId = remaining.length > 0 ? remaining[0].id : '';
    }
    await this.saveConfig(this.config);
  }

  async updateServerConfig(server: ServerConfig): Promise<void> {
    const active = this.getActiveServer();
    if (active) {
      active.type = server.type;
      active.url = server.url;
      active.username = server.username;
      active.password = server.password;
      await this.upsertServer(active);
    } else {
      await this.upsertServer({
        id: `srv-${Date.now()}`,
        name: 'SyncClipboard',
        type: server.type,
        url: server.url,
        username: server.username,
        password: server.password
      });
    }
  }
}
