import { image } from '@kit.ImageKit';
import { I18nUtil } from '../utils/I18nUtil';

/**
 * Fullscreen Image Viewer Modal with Pinch Zoom, Double-Tap Reset, Rotation, Copy, Save & Share
 */
@Component
export struct ImageViewerModal {
  @Prop title: string = '';
  @Prop appLanguage: string = 'auto';
  @Prop safeAreaTop: number = 44;
  @Prop safeAreaBottom: number = 12;

  @State scaleValue: number = 1;
  @State baseScale: number = 1;
  @State rotateAngle: number = 0;

  getPixelMap: () => image.PixelMap | undefined = () => undefined;
  onClose: () => void = () => {};
  onCopy: () => void = () => {};
  onSave: () => void = () => {};
  onShare: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#F0000000')
        .onClick(() => this.onClose())

      if (this.getPixelMap() !== undefined) {
        Image(this.getPixelMap())
          .width('100%')
          .height('75%')
          .objectFit(ImageFit.Contain)
          .scale({ x: this.scaleValue, y: this.scaleValue })
          .rotate({ angle: this.rotateAngle })
          .gesture(
            GestureGroup(
              GestureMode.Exclusive,
              TapGesture({ count: 2 }).onAction(() => {
                this.scaleValue = this.scaleValue > 1.2 ? 1 : 2.2;
                this.baseScale = this.scaleValue;
              }),
              PinchGesture({ fingers: 2 })
                .onActionUpdate((event: GestureEvent) => {
                  const next = this.baseScale * event.scale;
                  this.scaleValue = Math.max(0.6, Math.min(4.5, next));
                })
                .onActionEnd(() => {
                  this.baseScale = this.scaleValue;
                })
            )
          )
      }

      // Top bar
      Row() {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(18)
            .fontColor(['#FFFFFF'])
        }
        .width(38)
        .height(38)
        .backgroundColor('#55000000')
        .onClick(() => this.onClose())

        Text(this.title || I18nUtil.t('common.typeImage', this.appLanguage))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .margin({ left: 12, right: 12 })

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(18)
            .fontColor(['#FFFFFF'])
        }
        .width(38)
        .height(38)
        .backgroundColor('#55000000')
        .onClick(() => {
          this.rotateAngle = (this.rotateAngle + 90) % 360;
        })
      }
      .width('100%')
      .padding({
        left: 16,
        right: 16,
        top: this.safeAreaTop + 8
      })
      .position({ x: 0, y: 0 })

      // Bottom action bar
      Row({ space: 12 }) {
        Button(I18nUtil.t('common.copy', this.appLanguage))
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor('#44FFFFFF')
          .borderRadius(21)
          .onClick(() => this.onCopy())

        Button(I18nUtil.t('home.saveToDevice', this.appLanguage))
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor('#44FFFFFF')
          .borderRadius(21)
          .onClick(() => this.onSave())

        Button(I18nUtil.t('common.share', this.appLanguage))
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor('#0A84FF')
          .borderRadius(21)
          .onClick(() => this.onShare())
      }
      .width('100%')
      .padding({
        left: 20,
        right: 20,
        bottom: Math.max(this.safeAreaBottom, 16) + 8
      })
      .position({ x: 0, y: '100%' })
      .translate({ y: -74 })
    }
    .width('100%')
    .height('100%')
  }
}
