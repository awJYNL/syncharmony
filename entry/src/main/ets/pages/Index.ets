import HomePage from './HomePage';
import HistoryPage from './HistoryPage';
import SettingsPage from './SettingsPage';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { ThemePalette, ThemeUtil } from '../utils/ThemeUtil';
import { FloatingTabBar } from '../components/FloatingTabBar';

/**
 * Main App Entry with Official SyncClipboard Mobile style Floating Glass Pill TabBar
 */
@Entry
@Component
struct Index {
  @State currentTabIndex: number = 0;
  @StorageLink('appTheme') appTheme: string = 'auto';
  @StorageLink('preferPureBlackInDark') preferPureBlackInDark: boolean = false;
  @StorageLink('appAccent') appAccent: string = 'blue';
  @StorageLink('appLanguage') appLanguage: string = 'auto';
  @StorageLink('systemColorMode') systemColorMode: number =
    ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  @StorageLink('safeAreaBottom') safeAreaBottom: number = 0;
  @StorageLink('hideFloatingTabBar') hideFloatingTabBar: boolean = false;
  @StorageLink('incomingShareToken') @Watch('onIncomingShare') incomingShareToken: number = 0;

  private onIncomingShare(): void {
    // Jump straight to Home tab when external content is shared into ClipLink
    this.currentTabIndex = 0;
  }

  private getPalette(): ThemePalette {
    return ThemeUtil.getPalette(
      this.appTheme as 'light' | 'dark' | 'auto',
      this.systemColorMode,
      this.preferPureBlackInDark,
      this.appAccent
    );
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // Main tab content area (extends underneath floating glass tab bar)
      Stack() {
        Column() {
          HomePage()
        }
        .width('100%')
        .height('100%')
        .visibility(this.currentTabIndex === 0 ? Visibility.Visible : Visibility.None)

        Column() {
          HistoryPage()
        }
        .width('100%')
        .height('100%')
        .visibility(this.currentTabIndex === 1 ? Visibility.Visible : Visibility.None)

        Column() {
          SettingsPage()
        }
        .width('100%')
        .height('100%')
        .visibility(this.currentTabIndex === 2 ? Visibility.Visible : Visibility.None)
      }
      .width('100%')
      .height('100%')

      // Floating glass pill tab bar (hidden when any modal or bottom sheet is open)
      if (!this.hideFloatingTabBar) {
        FloatingTabBar({
          currentIndex: this.currentTabIndex,
          palette: this.getPalette(),
          appLanguage: this.appLanguage,
          safeAreaBottom: this.safeAreaBottom,
          onSelect: (idx: number) => {
            this.currentTabIndex = idx;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.getPalette().pageBackground)
  }
}
