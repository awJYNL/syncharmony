import { image } from '@kit.ImageKit';
import { ClipboardContent } from '../types/ApiTypes';
import { ThemePalette } from '../utils/ThemeUtil';
import { I18nUtil } from '../utils/I18nUtil';
import { TimeUtil } from '../utils/TimeUtil';

/**
 * HarmonyOS Fluid Glass Card for Remote & Local Clipboard on HomePage.
 * Preserves reference-passed PixelMap + keyed ForEach for instant live image refresh.
 */
@Component
export struct ClipboardSectionCard {
  @Prop isRemote: boolean = true;
  @Prop content: ClipboardContent | null = null;
  @Prop hasPreviewImage: boolean = false;
  @Prop isBusy: boolean = false;
  @Prop signalRConnected: boolean = false;
  @Prop palette: ThemePalette;
  @Prop appLanguage: string = 'auto';
  @Prop renderVersion: number = 0;

  getPreviewImage: () => image.PixelMap | undefined = () => undefined;
  onPasteRead: () => void = () => {};
  onPrimaryAction: () => void = () => {};
  onShare: () => void = () => {};
  onWordPick: () => void = () => {};
  onOpenLink: (url: string) => void = () => {};
  onSaveAttachment: () => void = () => {};
  onPreviewImage: () => void = () => {};

  private getTypeLabel(): string {
    if (!this.content) {
      return I18nUtil.t('common.empty', this.appLanguage);
    }
    if (this.content.type === 'Image') {
      return I18nUtil.t('common.typeImage', this.appLanguage);
    }
    if (this.content.type === 'File' || this.content.type === 'Group') {
      return I18nUtil.t('common.typeFile', this.appLanguage);
    }
    if (TimeUtil.extractUrl(this.content.text).length > 0) {
      return I18nUtil.t('common.typeLink', this.appLanguage);
    }
    return I18nUtil.t('common.typeText', this.appLanguage);
  }

  private getMetaText(): string {
    if (!this.content) {
      return '';
    }
    const typeLabel = this.getTypeLabel();
    const relTime = TimeUtil.formatRelativeTime(this.content.timestamp, this.appLanguage);
    if (this.content.type === 'Text' && this.content.text) {
      return `${typeLabel} · ${this.content.text.length} ${I18nUtil.t('common.charsUnit', this.appLanguage)} · ${relTime}`;
    }
    if (this.content.fileSize && this.content.fileSize > 0) {
      return `${typeLabel} · ${TimeUtil.formatFileSize(this.content.fileSize)} · ${relTime}`;
    }
    return `${typeLabel} · ${relTime}`;
  }

  build() {
    Column({ space: 14 }) {
      // Card Header: Glowing Icon Badge + Title + Meta / PasteButton
      Row({ space: 10 }) {
        // Frosted Icon Badge
        Row() {
          SymbolGlyph(this.isRemote ? $r('sys.symbol.icloud') : $r('sys.symbol.phone'))
            .fontSize(18)
            .fontColor([this.isRemote ? this.palette.accent : this.palette.recordImageColor])
        }
        .width(34)
        .height(34)
        .borderRadius(12)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.isRemote ? this.palette.accentSoft : this.palette.successSoft)

        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text(
              I18nUtil.t(
                this.isRemote ? 'home.remoteClipboard' : 'home.localClipboard',
                this.appLanguage
              )
            )
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.textPrimary)

            if (this.isRemote && this.signalRConnected) {
              Row({ space: 4 }) {
                Row()
                  .width(6)
                  .height(6)
                  .borderRadius(3)
                  .backgroundColor(this.palette.success)
                Text(I18nUtil.t('home.signalrConnected', this.appLanguage))
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.success)
              }
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(8)
              .backgroundColor(this.palette.successSoft)
            }
          }

          if (this.content) {
            Text(this.getMetaText())
              .fontSize(11)
              .fontColor(this.palette.textMuted)
              .maxLines(1)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (!this.isRemote) {
          PasteButton({
            icon: PasteIconStyle.LINES,
            text: PasteDescription.PASTE,
            buttonType: ButtonType.Capsule
          })
            .fontColor(this.palette.accentTextOnSoft)
            .iconColor(this.palette.accentTextOnSoft)
            .backgroundColor(this.palette.accentSoft)
            .height(30)
            .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
              if (result === PasteButtonOnClickResult.SUCCESS) {
                this.onPasteRead();
              }
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // Inner Preview Well
      Column() {
        if (!this.content) {
          Column({ space: 10 }) {
            Text(
              I18nUtil.t(
                this.isRemote ? 'home.emptyRemote' : 'home.emptyLocal',
                this.appLanguage
              )
            )
              .fontSize(13)
              .fontColor(this.palette.textMuted)
              .textAlign(TextAlign.Center)

            if (!this.isRemote) {
              PasteButton({
                icon: PasteIconStyle.LINES,
                text: PasteDescription.PASTE,
                buttonType: ButtonType.Capsule
              })
                .fontColor(this.palette.accentTextOnSoft)
                .iconColor(this.palette.accentTextOnSoft)
                .backgroundColor(this.palette.accentSoft)
                .height(34)
                .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
                  if (result === PasteButtonOnClickResult.SUCCESS) {
                    this.onPasteRead();
                  }
                })
            }
          }
          .width('100%')
          .padding({ top: 18, bottom: 18 })
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else if (
          this.content.type === 'Image' &&
          this.hasPreviewImage &&
          this.renderVersion >= 0 &&
          this.getPreviewImage() !== undefined
        ) {
          ForEach(
            [this.renderVersion],
            (_ver: number) => {
              Image(this.getPreviewImage())
                .width('100%')
                .constraintSize({ minHeight: 112, maxHeight: 188 })
                .objectFit(ImageFit.Contain)
                .borderRadius(14)
                .onClick(() => this.onPreviewImage())
            },
            (ver: number) => `preview_${this.isRemote ? 'r' : 'l'}_${ver}`
          )
        } else if (
          this.content.type === 'Image' ||
          this.content.type === 'File' ||
          this.content.type === 'Group'
        ) {
          Row({ space: 12 }) {
            Row() {
              SymbolGlyph(
                this.content.type === 'Image'
                  ? $r('sys.symbol.picture')
                  : $r('sys.symbol.doc_text_fill')
              )
                .fontSize(24)
                .fontColor([
                  this.content.type === 'Image'
                    ? this.palette.recordImageColor
                    : this.palette.recordFileColor
                ])
            }
            .width(46)
            .height(46)
            .borderRadius(14)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.palette.cardBackground)

            Column({ space: 3 }) {
              Text(
                this.content.fileName ||
                  this.content.text ||
                  I18nUtil.t('common.typeFile', this.appLanguage)
              )
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.textPrimary)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (this.content.fileSize) {
                Text(TimeUtil.formatFileSize(this.content.fileSize))
                  .fontSize(12)
                  .fontColor(this.palette.textMuted)
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding({ top: 6, bottom: 6 })
        } else {
          Text(this.content.text || '')
            .fontSize(15)
            .lineHeight(23)
            .fontColor(this.palette.textPrimary)
            .maxLines(6)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .width('100%')
      .constraintSize({ minHeight: 90 })
      .justifyContent(FlexAlign.Center)
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .borderRadius(18)
      .backgroundColor(this.palette.previewBoxBackground)

      // Bottom Action Footer
      Row({ space: 8 }) {
        Row({ space: 6 }) {
          if (this.content) {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.share'))
                .fontSize(15)
                .fontColor([this.palette.textSecondary])
              Text(I18nUtil.t('common.share', this.appLanguage))
                .fontSize(13)
                .fontColor(this.palette.textSecondary)
            }
            .padding({ left: 10, right: 10, top: 7, bottom: 7 })
            .borderRadius(14)
            .backgroundColor(this.palette.previewBoxBackground)
            .onClick(() => this.onShare())
          }

          if (this.content && this.content.type === 'Text' && this.content.text && this.content.text.length > 0) {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.cut'))
                .fontSize(15)
                .fontColor([this.palette.textSecondary])
              Text(I18nUtil.t('home.wordPick', this.appLanguage))
                .fontSize(13)
                .fontColor(this.palette.textSecondary)
            }
            .padding({ left: 10, right: 10, top: 7, bottom: 7 })
            .borderRadius(14)
            .backgroundColor(this.palette.previewBoxBackground)
            .onClick(() => this.onWordPick())

            if (TimeUtil.extractUrl(this.content.text).length > 0) {
              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.link'))
                  .fontSize(15)
                  .fontColor([this.palette.accent])
              }
              .padding({ left: 9, right: 9, top: 7, bottom: 7 })
              .borderRadius(14)
              .backgroundColor(this.palette.accentSoft)
              .onClick(() => {
                const url = TimeUtil.extractUrl(this.content?.text);
                if (url) {
                  this.onOpenLink(url);
                }
              })
            }
          } else if (
            this.isRemote &&
            this.content &&
            (this.content.type === 'Image' || this.content.type === 'File')
          ) {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
                .fontSize(15)
                .fontColor([this.palette.textSecondary])
              Text(I18nUtil.t('home.saveToDevice', this.appLanguage))
                .fontSize(13)
                .fontColor(this.palette.textSecondary)
            }
            .padding({ left: 10, right: 10, top: 7, bottom: 7 })
            .borderRadius(14)
            .backgroundColor(this.palette.previewBoxBackground)
            .onClick(() => this.onSaveAttachment())
          }
        }
        .layoutWeight(1)

        // Primary luminous pill button (Copy / Upload)
        Row({ space: 6 }) {
          if (this.isRemote) {
            SymbolGlyph($r('sys.symbol.doc_text_on_doc_text'))
              .fontSize(15)
              .fontColor([this.palette.accentTextOnSoft])
            Text(
              this.isBusy
                ? I18nUtil.t('common.loading', this.appLanguage)
                : I18nUtil.t('common.copy', this.appLanguage)
            )
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.accentTextOnSoft)
          } else {
            SymbolGlyph($r('sys.symbol.upload'))
              .fontSize(15)
              .fontColor([this.palette.accentTextOnSolid])
            Text(
              this.isBusy
                ? I18nUtil.t('common.uploading', this.appLanguage)
                : I18nUtil.t('common.upload', this.appLanguage)
            )
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.accentTextOnSolid)
          }
        }
        .height(36)
        .padding({ left: 16, right: 18 })
        .borderRadius(18)
        .backgroundColor(this.isRemote ? this.palette.accentSoft : this.palette.accent)
        .linearGradient(
          this.isRemote
            ? undefined
            : {
                angle: 135,
                colors: [
                  [this.palette.accent, 0.0],
                  [this.palette.accentGradientEnd, 1.0]
                ]
              }
        )
        .opacity(this.content !== null ? 1 : 0.45)
        .onClick(() => this.onPrimaryAction())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(16)
    .borderRadius(26)
    .backgroundColor(this.palette.cardGlassBackground)
    .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
    .border({ width: 1, color: this.palette.cardGlassBorder })
    .shadow({
      radius: 24,
      color: this.palette.shadowColor,
      offsetX: 0,
      offsetY: 8
    })
  }
}
