import { ThemePalette } from '../utils/ThemeUtil';
import { I18nUtil } from '../utils/I18nUtil';

export interface FloatingTabItem {
  key: 'home' | 'history' | 'settings';
  labelKey: string;
  activeIcon: Resource;
  inactiveIcon: Resource;
}

const TAB_ITEMS: FloatingTabItem[] = [
  {
    key: 'home',
    labelKey: 'tab.home',
    activeIcon: $r('sys.symbol.house_fill'),
    inactiveIcon: $r('sys.symbol.house')
  },
  {
    key: 'history',
    labelKey: 'tab.history',
    activeIcon: $r('sys.symbol.clock_fill'),
    inactiveIcon: $r('sys.symbol.clock')
  },
  {
    key: 'settings',
    labelKey: 'tab.settings',
    activeIcon: $r('sys.symbol.gearshape_fill'),
    inactiveIcon: $r('sys.symbol.gearshape')
  }
];

/**
 * HarmonyOS Fluid Glass Floating Pill TabBar v2
 */
@Component
export struct FloatingTabBar {
  @Prop currentIndex: number = 0;
  @Prop palette: ThemePalette;
  @Prop appLanguage: string = 'auto';
  @Prop safeAreaBottom: number = 0;
  onSelect: (index: number) => void = () => {};

  build() {
    Row() {
      Row({ space: 6 }) {
        ForEach(TAB_ITEMS, (item: FloatingTabItem, index: number) => {
          Row({ space: 6 }) {
            SymbolGlyph(this.currentIndex === index ? item.activeIcon : item.inactiveIcon)
              .fontSize(20)
              .fontColor([
                this.currentIndex === index ? this.palette.accent : this.palette.textSecondary
              ])

            if (this.currentIndex === index) {
              Text(I18nUtil.t(item.labelKey, this.appLanguage))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.accent)
                .maxLines(1)
            }
          }
          .layoutWeight(this.currentIndex === index ? 1.45 : 1)
          .height(48)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .borderRadius(24)
          .backgroundColor(
            this.currentIndex === index ? this.palette.glassActivePill : Color.Transparent
          )
          .animation({ duration: 220, curve: Curve.FastOutSlowIn })
          .onClick(() => {
            if (this.currentIndex !== index) {
              this.onSelect(index);
            }
          })
        }, (item: FloatingTabItem) => item.key)
      }
      .width('78%')
      .constraintSize({ minWidth: 256, maxWidth: 344 })
      .height(60)
      .padding({ left: 6, right: 6 })
      .borderRadius(30)
      .backgroundColor(this.palette.glassBackground)
      .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
      .border({ width: 1, color: this.palette.glassBorder })
      .shadow({
        radius: 28,
        color: this.palette.shadowColor,
        offsetX: 0,
        offsetY: 10
      })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ bottom: Math.max(this.safeAreaBottom, 12) + 4 })
    .hitTestBehavior(HitTestMode.Transparent)
  }
}
