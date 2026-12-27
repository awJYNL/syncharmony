import UIAbility from '@ohos.app.ability.UIAbility';
import window from '@ohos.window';
import { AbilityConstant, Configuration, ConfigurationConstant, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ConfigService } from '../services/ConfigService';
import { PollingController } from '../services/PollingController';
import { SignalRService } from '../services/SignalRService';
import { NetworkAutoSwitchService } from '../services/NetworkAutoSwitchService';
import { LogService } from '../services/LogService';
import { ThemeUtil } from '../utils/ThemeUtil';
import { IncomingSharePayload } from '../types/ApiTypes';

export default class EntryAbility extends UIAbility {
  private readonly log = LogService.getInstance();

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.log.info('EntryAbility', 'onCreate');
    AppStorage.setOrCreate('abilityContext', this.context);
    AppStorage.setOrCreate('historyRefreshToken', 0);
    AppStorage.setOrCreate('incomingShareToken', 0);
    AppStorage.setOrCreate('foregroundToken', 0);
    AppStorage.setOrCreate('safeAreaTop', 44);
    AppStorage.setOrCreate('safeAreaBottom', 0);
    AppStorage.setOrCreate('hideFloatingTabBar', false);
    AppStorage.setOrCreate('signalRState', 'disconnected');

    this.syncSystemConfiguration(this.context?.config);
    void ConfigService.getInstance()
      .loadConfig()
      .then(() => ThemeUtil.applyStoredTheme())
      .then(() => NetworkAutoSwitchService.getInstance().evaluateAndSwitch())
      .catch((error: Error | Object | string) => {
        this.log.error('EntryAbility', `loadConfig error: ${String(error)}`);
      });

    this.handleIncomingWant(want);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.log.info('EntryAbility', 'onNewWant');
    this.handleIncomingWant(want);
  }

  onDestroy(): void {
    this.log.info('EntryAbility', 'onDestroy');
    SignalRService.getInstance().disconnect();
    PollingController.stopAll();
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.log.info('EntryAbility', 'onWindowStageCreate');
    AppStorage.setOrCreate('mainWindowStage', windowStage);

    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        this.log.error('EntryAbility', `Failed to load content: ${JSON.stringify(err)}`);
        return;
      }
      this.syncWindowAvoidAreas(windowStage);
      void ThemeUtil.applyStoredTheme();
    });
  }

  onWindowStageDestroy(): void {
    this.log.info('EntryAbility', 'onWindowStageDestroy');
  }

  onForeground(): void {
    this.log.info('EntryAbility', 'onForeground');
    this.syncSystemConfiguration(this.context?.config);
    void ThemeUtil.applyStoredTheme();
    void NetworkAutoSwitchService.getInstance().evaluateAndSwitch();
    const fg = AppStorage.get<number>('foregroundToken') ?? 0;
    AppStorage.setOrCreate('foregroundToken', fg + 1);
  }

  onBackground(): void {
    this.log.info('EntryAbility', 'onBackground');
    PollingController.stopAll();
    SignalRService.getInstance().disconnect();
  }

  onConfigurationUpdate(config: Configuration): void {
    this.syncSystemConfiguration(config);
    void ThemeUtil.applyStoredTheme();
  }

  private syncSystemConfiguration(config: Configuration | undefined): void {
    AppStorage.setOrCreate(
      'systemColorMode',
      config?.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET
    );
    if (config?.language) {
      AppStorage.setOrCreate('systemLanguage', config.language);
    }
  }

  private handleIncomingWant(want: Want | undefined): void {
    if (!want) {
      return;
    }
    const action = want.action || '';
    const params = want.parameters as Record<string, Object> | undefined;

    // Handle system Share intent (ohos.want.action.sendData)
    if (action === 'ohos.want.action.sendData' || action === 'ohos.want.action.sendMultipleData') {
      let payload: IncomingSharePayload | undefined = undefined;
      const uri = want.uri || (params && typeof params['ability.params.stream'] === 'string'
        ? String(params['ability.params.stream'])
        : '');
      const textParam = params
        ? String(params['ohos.extra.param.key.contentText'] ?? params['text'] ?? '')
        : '';

      if (uri && uri.length > 0) {
        const lower = uri.toLowerCase();
        const isImg =
          (want.type || '').startsWith('image/') ||
          lower.endsWith('.png') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.webp') ||
          lower.endsWith('.gif');
        payload = {
          type: isImg ? 'Image' : 'File',
          uri: uri,
          timestamp: Date.now()
        };
      } else if (textParam && textParam.length > 0) {
        payload = {
          type: 'Text',
          text: textParam,
          timestamp: Date.now()
        };
      }

      if (payload) {
        this.log.info('EntryAbility', `Received system share: ${payload.type}`);
        AppStorage.setOrCreate('incomingSharePayload', payload);
        const token = AppStorage.get<number>('incomingShareToken') ?? 0;
        AppStorage.setOrCreate('incomingShareToken', token + 1);
      }
    }
  }

  private syncWindowAvoidAreas(windowStage: window.WindowStage): void {
    try {
      const mainWindow = windowStage.getMainWindowSync();
      const uiContext = mainWindow.getUIContext();

      const updateInsets = (): void => {
        const systemArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
        const navigationArea = mainWindow.getWindowAvoidArea(
          window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR
        );
        const topInset = uiContext.px2vp(systemArea.topRect.height);
        const bottomInset = Math.max(
          uiContext.px2vp(systemArea.bottomRect.height),
          uiContext.px2vp(navigationArea.bottomRect.height)
        );

        AppStorage.setOrCreate('safeAreaTop', topInset > 0 ? topInset : 44);
        AppStorage.setOrCreate('safeAreaBottom', bottomInset > 0 ? bottomInset : 0);
      };

      updateInsets();
      mainWindow.on('avoidAreaChange', (avoidAreaOption) => {
        if (
          avoidAreaOption.type === window.AvoidAreaType.TYPE_SYSTEM ||
          avoidAreaOption.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR
        ) {
          updateInsets();
        }
      });
    } catch (error) {
      this.log.error('EntryAbility', `syncWindowAvoidAreas error: ${String(error)}`);
    }
  }
}
