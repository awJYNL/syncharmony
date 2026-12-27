import { ThemePalette } from '../utils/ThemeUtil';
import { I18nUtil } from '../utils/I18nUtil';

export interface MetadataEditResult {
  title: string;
  tags: string[];
  starred: boolean;
  pinned: boolean;
}

/**
 * Official SyncClipboard Mobile style History Metadata Editor Sheet (Title + Tags + Star/Pin)
 */
@Component
export struct MetadataEditorSheet {
  @Prop initialTitle: string = '';
  @Prop initialTags: string[] = [];
  @Prop initialStarred: boolean = false;
  @Prop initialPinned: boolean = false;
  @Prop availableTags: string[] = [];
  @Prop palette: ThemePalette;
  @Prop appLanguage: string = 'auto';
  @Prop safeAreaBottom: number = 0;

  @State titleInput: string = '';
  @State tags: string[] = [];
  @State newTagInput: string = '';
  @State starred: boolean = false;
  @State pinned: boolean = false;

  onClose: () => void = () => {};
  onSave: (result: MetadataEditResult) => void = () => {};

  aboutToAppear(): void {
    this.titleInput = this.initialTitle || '';
    this.tags = this.initialTags ? this.initialTags.slice() : [];
    this.starred = this.initialStarred;
    this.pinned = this.initialPinned;
  }

  private addTag(raw: string): void {
    const cleaned = raw.trim();
    if (!cleaned) {
      return;
    }
    if (this.tags.indexOf(cleaned) < 0) {
      const next = this.tags.slice();
      next.push(cleaned);
      this.tags = next;
    }
    this.newTagInput = '';
  }

  private removeTag(tag: string): void {
    const next: string[] = [];
    for (let i = 0; i < this.tags.length; i++) {
      if (this.tags[i] !== tag) {
        next.push(this.tags[i]);
      }
    }
    this.tags = next;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => this.onClose())

      Column({ space: 14 }) {
        Row() {
          Row()
            .width(38)
            .height(4)
            .borderRadius(2)
            .backgroundColor(this.palette.borderColor)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 6 })

        Row() {
          Text(I18nUtil.t('history.editMetadata', this.appLanguage))
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.palette.textPrimary)
          Blank()
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(15)
              .fontColor([this.palette.textSecondary])
          }
          .width(30)
          .height(30)
          .backgroundColor(this.palette.buttonSecondaryBackground)
          .onClick(() => this.onClose())
        }
        .width('100%')

        // Title input
        Column({ space: 6 }) {
          Text(I18nUtil.t('history.recordTitle', this.appLanguage))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.textSecondary)
            .width('100%')
          TextInput({
            text: this.titleInput,
            placeholder: I18nUtil.t('history.recordTitlePlaceholder', this.appLanguage)
          })
            .height(42)
            .fontSize(14)
            .fontColor(this.palette.textPrimary)
            .placeholderColor(this.palette.textMuted)
            .backgroundColor(this.palette.inputBackground)
            .borderRadius(12)
            .onChange((val: string) => {
              this.titleInput = val;
            })
        }
        .width('100%')

        // Tags section
        Column({ space: 8 }) {
          Text(I18nUtil.t('history.recordTags', this.appLanguage))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.textSecondary)
            .width('100%')

          Row({ space: 8 }) {
            TextInput({
              text: this.newTagInput,
              placeholder: I18nUtil.t('history.recordTagPlaceholder', this.appLanguage)
            })
              .layoutWeight(1)
              .height(40)
              .fontSize(14)
              .fontColor(this.palette.textPrimary)
              .placeholderColor(this.palette.textMuted)
              .backgroundColor(this.palette.inputBackground)
              .borderRadius(12)
              .onChange((val: string) => {
                this.newTagInput = val;
              })
              .onSubmit(() => this.addTag(this.newTagInput))

            Button(I18nUtil.t('common.add', this.appLanguage))
              .height(40)
              .fontSize(13)
              .fontColor(this.palette.accentTextOnSoft)
              .backgroundColor(this.palette.accentSoft)
              .borderRadius(12)
              .onClick(() => this.addTag(this.newTagInput))
          }
          .width('100%')

          if (this.tags.length > 0) {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.tags, (tag: string) => {
                Row({ space: 4 }) {
                  Text(tag)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.recordTagText)
                  SymbolGlyph($r('sys.symbol.xmark'))
                    .fontSize(10)
                    .fontColor([this.palette.recordTagText])
                }
                .padding({ left: 10, right: 8, top: 5, bottom: 5 })
                .margin({ right: 6, bottom: 6 })
                .borderRadius(12)
                .backgroundColor(this.palette.recordTagFill)
                .onClick(() => this.removeTag(tag))
              }, (tag: string) => tag)
            }
            .width('100%')
          }

          if (this.availableTags.length > 0) {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.availableTags, (tag: string) => {
                if (this.tags.indexOf(tag) < 0) {
                  Text(`+ ${tag}`)
                    .fontSize(12)
                    .fontColor(this.palette.textSecondary)
                    .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                    .margin({ right: 6, bottom: 6 })
                    .borderRadius(10)
                    .backgroundColor(this.palette.previewBoxBackground)
                    .onClick(() => this.addTag(tag))
                }
              }, (tag: string) => `avail_${tag}`)
            }
            .width('100%')
          }
        }
        .width('100%')

        // Quick star & pin toggles
        Row({ space: 10 }) {
          Row({ space: 6 }) {
            SymbolGlyph(this.starred ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
              .fontSize(16)
              .fontColor([this.starred ? this.palette.recordFavoriteColor : this.palette.textSecondary])
            Text(I18nUtil.t('history.favorite', this.appLanguage))
              .fontSize(13)
              .fontColor(this.starred ? this.palette.accent : this.palette.textPrimary)
          }
          .layoutWeight(1)
          .height(40)
          .justifyContent(FlexAlign.Center)
          .borderRadius(12)
          .backgroundColor(this.starred ? this.palette.accentSoft : this.palette.previewBoxBackground)
          .onClick(() => {
            this.starred = !this.starred;
          })

          Row({ space: 6 }) {
            SymbolGlyph(this.pinned ? $r('sys.symbol.pin_fill') : $r('sys.symbol.pin'))
              .fontSize(16)
              .fontColor([this.pinned ? this.palette.accent : this.palette.textSecondary])
            Text(I18nUtil.t('history.pin', this.appLanguage))
              .fontSize(13)
              .fontColor(this.pinned ? this.palette.accent : this.palette.textPrimary)
          }
          .layoutWeight(1)
          .height(40)
          .justifyContent(FlexAlign.Center)
          .borderRadius(12)
          .backgroundColor(this.pinned ? this.palette.accentSoft : this.palette.previewBoxBackground)
          .onClick(() => {
            this.pinned = !this.pinned;
          })
        }
        .width('100%')

        // Save button
        Button(I18nUtil.t('common.save', this.appLanguage))
          .width('100%')
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.buttonPrimaryText)
          .backgroundColor(this.palette.buttonPrimaryBackground)
          .borderRadius(22)
          .margin({ bottom: Math.max(this.safeAreaBottom, 12) })
          .onClick(() => {
            if (this.newTagInput.trim().length > 0) {
              this.addTag(this.newTagInput);
            }
            this.onSave({
              title: this.titleInput.trim(),
              tags: this.tags.slice(),
              starred: this.starred,
              pinned: this.pinned
            });
          })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 6 })
      .borderRadius({ topLeft: 28, topRight: 28 })
      .backgroundColor(this.palette.cardBackground)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
      .border({ width: { top: 1 }, color: this.palette.cardGlassBorder })
    }
    .width('100%')
    .height('100%')
  }
}
