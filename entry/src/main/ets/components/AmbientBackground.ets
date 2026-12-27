import { ThemePalette } from '../utils/ThemeUtil';

/**
 * HarmonyOS Fluid Glass ambient luminous backdrop:
 * Soft layered ambient light orbs behind frosted glass cards.
 */
@Component
export struct AmbientBackground {
  @Prop palette: ThemePalette;

  build() {
    Stack() {
      // Base canvas
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.pageBackground)

      if (!this.palette.isPureBlack) {
        // Top-right luminous accent glow orb
        Column()
          .width(290)
          .height(290)
          .borderRadius(145)
          .backgroundColor(this.palette.ambientOrbTop)
          .blur(68)
          .position({ x: '48%', y: -60 })

        // Mid-left cool cyan/sky ambient orb
        Column()
          .width(250)
          .height(250)
          .borderRadius(125)
          .backgroundColor(this.palette.ambientOrbBottom)
          .blur(64)
          .position({ x: -70, y: '34%' })

        // Bottom-right subtle harmonic glow
        Column()
          .width(220)
          .height(220)
          .borderRadius(110)
          .backgroundColor(this.palette.ambientOrbTop)
          .blur(72)
          .position({ x: '52%', y: '74%' })
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }
}
