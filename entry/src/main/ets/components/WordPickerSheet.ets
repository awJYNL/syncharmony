import { ThemePalette } from '../utils/ThemeUtil';
import { I18nUtil } from '../utils/I18nUtil';
import { TextSegmentUtil } from '../utils/TextSegmentUtil';

/**
 * Official SyncClipboard Mobile style WordPicker Bottom Sheet
 */
@Component
export struct WordPickerSheet {
  @Prop sourceText: string = '';
  @Prop palette: ThemePalette;
  @Prop appLanguage: string = 'auto';
  @Prop safeAreaBottom: number = 0;
  @State splitByChar: boolean = false;
  @State tokens: string[] = [];
  @State selectedIndices: number[] = [];

  onClose: () => void = () => {};
  onCopy: (selectedText: string) => void = () => {};
  onUpload: (selectedText: string) => void = () => {};

  aboutToAppear(): void {
    this.rebuildTokens(false);
  }

  private rebuildTokens(byChar: boolean): void {
    this.splitByChar = byChar;
    this.tokens = byChar
      ? TextSegmentUtil.tokenizeByChar(this.sourceText)
      : TextSegmentUtil.tokenizeByWord(this.sourceText);
    this.selectedIndices = [];
  }

  private isSelected(index: number): boolean {
    return this.selectedIndices.indexOf(index) >= 0;
  }

  private toggleToken(index: number): void {
    const pos = this.selectedIndices.indexOf(index);
    if (pos >= 0) {
      const next: number[] = [];
      for (let i = 0; i < this.selectedIndices.length; i++) {
        if (this.selectedIndices[i] !== index) {
          next.push(this.selectedIndices[i]);
        }
      }
      this.selectedIndices = next;
    } else {
      const next = this.selectedIndices.slice();
      next.push(index);
      next.sort((a: number, b: number) => a - b);
      this.selectedIndices = next;
    }
  }

  private selectAll(): void {
    const all: number[] = [];
    for (let i = 0; i < this.tokens.length; i++) {
      all.push(i);
    }
    this.selectedIndices = all;
  }

  private clearAll(): void {
    this.selectedIndices = [];
  }

  private getComposedText(): string {
    if (this.selectedIndices.length === 0) {
      return '';
    }
    const parts: string[] = [];
    for (let i = 0; i < this.selectedIndices.length; i++) {
      const idx = this.selectedIndices[i];
      if (idx >= 0 && idx < this.tokens.length) {
        parts.push(this.tokens[idx]);
      }
    }
    return parts.join('');
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // Backdrop
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => this.onClose())

      // Sheet panel
      Column({ space: 12 }) {
        // Drag handle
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

        // Header
        Row() {
          Text(I18nUtil.t('wordPicker.title', this.appLanguage))
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.palette.textPrimary)
          Blank()
          Row({ space: 6 }) {
            Text(
              this.splitByChar
                ? I18nUtil.t('wordPicker.splitByChar', this.appLanguage)
                : I18nUtil.t('wordPicker.splitByWord', this.appLanguage)
            )
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.accentTextOnSoft)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(14)
              .backgroundColor(this.palette.accentSoft)
              .onClick(() => this.rebuildTokens(!this.splitByChar))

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
        }
        .width('100%')

        // Preview Box
        Column({ space: 6 }) {
          Row() {
            Text(
              I18nUtil.tCount('wordPicker.selectedCount', this.selectedIndices.length, this.appLanguage)
            )
              .fontSize(12)
              .fontColor(this.palette.textSecondary)
            Blank()
            Row({ space: 12 }) {
              Text(I18nUtil.t('wordPicker.selectAll', this.appLanguage))
                .fontSize(12)
                .fontColor(this.palette.accent)
                .onClick(() => this.selectAll())
              Text(I18nUtil.t('wordPicker.clear', this.appLanguage))
                .fontSize(12)
                .fontColor(this.palette.textMuted)
                .onClick(() => this.clearAll())
            }
          }
          .width('100%')

          Scroll() {
            Text(
              this.selectedIndices.length > 0
                ? this.getComposedText()
                : I18nUtil.t('wordPicker.selectionHint', this.appLanguage)
            )
              .fontSize(14)
              .lineHeight(20)
              .fontColor(
                this.selectedIndices.length > 0
                  ? this.palette.textPrimary
                  : this.palette.textMuted
              )
              .width('100%')
          }
          .constraintSize({ minHeight: 38, maxHeight: 88 })
          .width('100%')
        }
        .width('100%')
        .padding(12)
        .borderRadius(14)
        .backgroundColor(this.palette.previewBoxBackground)

        // Token wrap list
        Scroll() {
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            ForEach(this.tokens, (token: string, index: number) => {
              Text(token)
                .fontSize(14)
                .fontColor(
                  this.isSelected(index)
                    ? this.palette.accentTextOnSolid
                    : this.palette.textPrimary
                )
                .padding({ left: 11, right: 11, top: 7, bottom: 7 })
                .margin({ right: 8, bottom: 8 })
                .borderRadius(10)
                .backgroundColor(
                  this.isSelected(index)
                    ? this.palette.accent
                    : this.palette.previewBoxBackground
                )
                .border({
                  width: 1,
                  color: this.isSelected(index) ? this.palette.accent : this.palette.borderColor
                })
                .onClick(() => this.toggleToken(index))
            }, (token: string, index: number) => `${this.splitByChar ? 'c' : 'w'}_${index}_${token}`)
          }
          .width('100%')
        }
        .layoutWeight(1)
        .width('100%')

        // Bottom Actions
        Row({ space: 10 }) {
          Button(I18nUtil.t('wordPicker.uploadSelected', this.appLanguage))
            .layoutWeight(1)
            .height(42)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.accentTextOnSoft)
            .backgroundColor(this.palette.accentSoft)
            .borderRadius(21)
            .enabled(this.selectedIndices.length > 0)
            .opacity(this.selectedIndices.length > 0 ? 1 : 0.45)
            .onClick(() => {
              const txt = this.getComposedText();
              if (txt.length > 0) {
                this.onUpload(txt);
              }
            })

          Button(I18nUtil.t('wordPicker.copySelected', this.appLanguage))
            .layoutWeight(1)
            .height(42)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.buttonPrimaryText)
            .backgroundColor(this.palette.buttonPrimaryBackground)
            .borderRadius(21)
            .enabled(this.selectedIndices.length > 0)
            .opacity(this.selectedIndices.length > 0 ? 1 : 0.45)
            .onClick(() => {
              const txt = this.getComposedText();
              if (txt.length > 0) {
                this.onCopy(txt);
              }
            })
        }
        .width('100%')
        .padding({ bottom: Math.max(this.safeAreaBottom, 12) })
      }
      .width('100%')
      .height('78%')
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
