import { image } from '@kit.ImageKit';
import { HistoryRecordDto } from '../types/ApiTypes';
import { ThemePalette } from '../utils/ThemeUtil';
import { I18nUtil } from '../utils/I18nUtil';
import { TimeUtil } from '../utils/TimeUtil';

/**
 * HarmonyOS Fluid Glass History Row Card with reactive keyed image thumbnails.
 */
@Component
export struct HistoryRowCard {
  @Prop rec: HistoryRecordDto;
  @Prop hasThumb: boolean = false;
  @Prop thumbVersion: number = 0;
  @Prop palette: ThemePalette;
  @Prop appLanguage: string = 'auto';
  @Prop multiSelectMode: boolean = false;
  @Prop isSelected: boolean = false;

  getThumbPixelMap: () => image.PixelMap | undefined = () => undefined;
  onRowClick: () => void = () => {};
  onThumbClick: () => void = () => {};
  onCopyClick: () => void = () => {};

  private getTypeIcon(): Resource {
    if (this.rec.type === 'Image') {
      return $r('sys.symbol.picture');
    }
    if (this.rec.type === 'File' || this.rec.type === 'Group') {
      return $r('sys.symbol.folder');
    }
    if (TimeUtil.extractUrl(this.rec.text).length > 0) {
      return $r('sys.symbol.link');
    }
    return $r('sys.symbol.doc_plaintext');
  }

  private getTypeColor(): string {
    if (this.rec.type === 'Image') {
      return this.palette.recordImageColor;
    }
    if (this.rec.type === 'File' || this.rec.type === 'Group') {
      return this.palette.recordFileColor;
    }
    if (TimeUtil.extractUrl(this.rec.text).length > 0) {
      return this.palette.recordLinkColor;
    }
    return this.palette.accent;
  }

  private getTypeBadgeBg(): string {
    if (this.rec.type === 'Image') {
      return this.palette.successSoft;
    }
    if (this.rec.type === 'File' || this.rec.type === 'Group') {
      return this.palette.warningSoft;
    }
    return this.palette.accentSoft;
  }

  private getHeadline(): string {
    if (this.rec.title && this.rec.title.trim().length > 0) {
      return this.rec.title.trim();
    }
    const raw = (this.rec.text || this.rec.dataName || '').trim();
    if (!raw) {
      return I18nUtil.t(`common.type${this.rec.type}`, this.appLanguage);
    }
    const firstLine = raw.split('\n')[0].trim();
    return firstLine.length > 34 ? `${firstLine.slice(0, 34)}...` : firstLine;
  }

  private hasCustomTitle(): boolean {
    return Boolean(this.rec.title && this.rec.title.trim().length > 0);
  }

  private getMetaText(): string {
    const ts = TimeUtil.parseTimestamp(
      this.rec.lastAccessed || this.rec.lastModified || this.rec.createTime
    );
    const rel = TimeUtil.formatRelativeTime(ts, this.appLanguage);
    if (this.rec.type === 'Text') {
      const url = TimeUtil.extractUrl(this.rec.text);
      if (url.length > 0) {
        const domain = TimeUtil.extractDomain(url);
        if (domain.length > 0) {
          return `${rel} · ${domain}`;
        }
      }
      const len = (this.rec.text || '').length;
      return `${rel} · ${len} ${I18nUtil.t('common.charsUnit', this.appLanguage)}`;
    }
    if (this.rec.size && this.rec.size > 0) {
      return `${rel} · ${TimeUtil.formatFileSize(this.rec.size)}`;
    }
    return rel;
  }

  build() {
    Row({ space: 12 }) {
      if (this.multiSelectMode) {
        SymbolGlyph(
          this.isSelected
            ? $r('sys.symbol.checkmark_circle_fill')
            : $r('sys.symbol.circle')
        )
          .fontSize(22)
          .fontColor([this.isSelected ? this.palette.accent : this.palette.textMuted])
      } else if (
        this.rec.type === 'Image' &&
        this.hasThumb &&
        this.thumbVersion >= 0 &&
        this.getThumbPixelMap() !== undefined
      ) {
        ForEach(
          [this.thumbVersion],
          (_ver: number) => {
            Image(this.getThumbPixelMap())
              .width(50)
              .height(50)
              .borderRadius(14)
              .objectFit(ImageFit.Cover)
              .backgroundColor(this.palette.previewBoxBackground)
              .border({ width: 0.6, color: this.palette.cardGlassBorder })
              .onClick(() => this.onThumbClick())
          },
          (ver: number) => `thumb_${this.rec.hash}_${ver}`
        )
      } else {
        Row() {
          SymbolGlyph(this.getTypeIcon())
            .fontSize(20)
            .fontColor([this.getTypeColor()])
        }
        .width(46)
        .height(46)
        .borderRadius(14)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.getTypeBadgeBg())
      }

      Column({ space: 4 }) {
        Row({ space: 6 }) {
          if (this.rec.pinned) {
            SymbolGlyph($r('sys.symbol.pin_fill'))
              .fontSize(12)
              .fontColor([this.palette.accent])
          }
          Text(this.getHeadline())
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          if (this.rec.starred) {
            SymbolGlyph($r('sys.symbol.star_fill'))
              .fontSize(14)
              .fontColor([this.palette.recordFavoriteColor])
          }
        }
        .width('100%')

        if (this.hasCustomTitle() && this.rec.text && this.rec.text.trim().length > 0) {
          Text(this.rec.text.trim())
            .fontSize(13)
            .fontColor(this.palette.textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        } else if (!this.hasCustomTitle() && this.rec.text && this.rec.text.includes('\n')) {
          Text(this.rec.text.split('\n').slice(1).join(' ').trim())
            .fontSize(13)
            .fontColor(this.palette.textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }

        Text(this.getMetaText())
          .fontSize(11)
          .fontColor(this.palette.textMuted)
          .maxLines(1)
          .width('100%')

        if (this.rec.tags && this.rec.tags.length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.rec.tags, (tag: string) => {
              Text(tag)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.recordTagText)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .margin({ right: 6, top: 3 })
                .borderRadius(9)
                .backgroundColor(this.palette.recordTagFill)
            }, (tag: string) => `${this.rec.hash}_${tag}`)
          }
          .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (!this.multiSelectMode) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.doc_text_on_doc_text'))
            .fontSize(15)
            .fontColor([this.palette.accentTextOnSoft])
        }
        .width(34)
        .height(34)
        .backgroundColor(this.palette.previewBoxBackground)
        .onClick(() => this.onCopyClick())
      }
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => this.onRowClick())
  }
}
