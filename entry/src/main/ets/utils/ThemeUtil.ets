import window from '@ohos.window';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { getResolvedThemeVariant, getWindowChromeSpec, ResolvedThemeVariant } from './PageScaffoldUtil';
import { ThemeMode } from '../types/ApiTypes';

export interface AccentPreset {
  id: string;
  hex: string;
  labelZh: string;
  labelEn: string;
}

export const ACCENT_PRESETS: AccentPreset[] = [
  { id: 'blue', hex: '#0A7AFF', labelZh: '鸿蒙蓝', labelEn: 'Harmony Blue' },
  { id: 'teal', hex: '#00897B', labelZh: '青黛绿', labelEn: 'Teal' },
  { id: 'rose', hex: '#D83B74', labelZh: '莓果粉', labelEn: 'Rose' },
  { id: 'violet', hex: '#6D4AFF', labelZh: '星云紫', labelEn: 'Violet' },
  { id: 'amber', hex: '#E07A00', labelZh: '琥珀橙', labelEn: 'Amber' },
  { id: 'emerald', hex: '#0D9488', labelZh: '翡翠青', labelEn: 'Emerald' }
];

export interface ThemePalette {
  isDark: boolean;
  isPureBlack: boolean;
  pageBackground: string;
  pageSurface: string;
  cardBackground: string;
  cardGlassBackground: string;
  cardGlassBorder: string;
  previewBoxBackground: string;
  elevatedBackground: string;
  inputBackground: string;
  borderColor: string;
  dividerColor: string;
  shadowColor: string;
  glassBackground: string;
  glassBorder: string;
  glassActivePill: string;
  ambientOrbTop: string;
  ambientOrbBottom: string;
  accentGradientEnd: string;
  textPrimary: string;
  textSecondary: string;
  textMuted: string;
  accent: string;
  accentSoft: string;
  accentTextOnSoft: string;
  accentTextOnSolid: string;
  buttonPrimaryBackground: string;
  buttonPrimaryText: string;
  buttonSecondaryBackground: string;
  buttonSecondaryText: string;
  buttonDangerBackground: string;
  buttonDangerSoft: string;
  buttonDangerText: string;
  recordTagText: string;
  recordTagFill: string;
  recordLinkColor: string;
  recordImageColor: string;
  recordFileColor: string;
  recordFavoriteColor: string;
  success: string;
  successSoft: string;
  warning: string;
  warningSoft: string;
  danger: string;
}

function clampByte(v: number): number {
  if (v < 0) {
    return 0;
  }
  if (v > 255) {
    return 255;
  }
  return Math.round(v);
}

function normalizeHex(hex: string): string {
  const cleaned = hex.trim();
  if (/^#[0-9a-fA-F]{6}$/.test(cleaned)) {
    return cleaned.toUpperCase();
  }
  return '#0A7AFF';
}

function mixHex(fromHex: string, toHex: string, ratio: number): string {
  const from = normalizeHex(fromHex);
  const to = normalizeHex(toHex);
  const r1 = parseInt(from.slice(1, 3), 16);
  const g1 = parseInt(from.slice(3, 5), 16);
  const b1 = parseInt(from.slice(5, 7), 16);
  const r2 = parseInt(to.slice(1, 3), 16);
  const g2 = parseInt(to.slice(3, 5), 16);
  const b2 = parseInt(to.slice(5, 7), 16);
  const r = clampByte(r1 + (r2 - r1) * ratio).toString(16).padStart(2, '0');
  const g = clampByte(g1 + (g2 - g1) * ratio).toString(16).padStart(2, '0');
  const b = clampByte(b1 + (b2 - b1) * ratio).toString(16).padStart(2, '0');
  return `#${r}${g}${b}`.toUpperCase();
}

function withAlphaHex(hex6: string, alphaHex2: string): string {
  const clean = normalizeHex(hex6).slice(1);
  return `#${alphaHex2.toUpperCase()}${clean}`;
}

function relativeLuminance(hex: string): number {
  const c = normalizeHex(hex);
  const channels: number[] = [
    parseInt(c.slice(1, 3), 16) / 255,
    parseInt(c.slice(3, 5), 16) / 255,
    parseInt(c.slice(5, 7), 16) / 255
  ];
  const linear: number[] = channels.map((v: number) =>
    v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
  );
  return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2];
}

function pickContrastText(bgHex: string, preferredHex: string, minContrast: number = 4.2): string {
  const bg = relativeLuminance(bgHex) + 0.05;
  const fg = relativeLuminance(preferredHex) + 0.05;
  const ratio = Math.max(bg, fg) / Math.min(bg, fg);
  if (ratio >= minContrast) {
    return normalizeHex(preferredHex);
  }
  return bg / 0.05 >= 4.5 ? '#000000' : '#FFFFFF';
}

export function resolveAccentHex(accentKeyOrHex: string): string {
  const value = (accentKeyOrHex || 'blue').trim();
  if (/^#[0-9a-fA-F]{6}$/.test(value)) {
    return value.toUpperCase();
  }
  for (let i = 0; i < ACCENT_PRESETS.length; i++) {
    if (ACCENT_PRESETS[i].id === value) {
      return ACCENT_PRESETS[i].hex;
    }
  }
  return '#0A7AFF';
}

export class ThemeUtil {
  static getResolvedThemeVariant(
    appTheme: ThemeMode,
    systemColorMode: number,
    preferPureBlackInDark: boolean
  ): ResolvedThemeVariant {
    return getResolvedThemeVariant(appTheme, systemColorMode, preferPureBlackInDark);
  }

  static isDarkTheme(
    appTheme: ThemeMode,
    systemColorMode: number,
    preferPureBlackInDark: boolean = false
  ): boolean {
    return ThemeUtil.getResolvedThemeVariant(appTheme, systemColorMode, preferPureBlackInDark) !== 'light';
  }

  static getPalette(
    appTheme: ThemeMode,
    systemColorMode: number,
    preferPureBlackInDark: boolean = false,
    accentKeyOrHex?: string
  ): ThemePalette {
    const resolvedTheme = ThemeUtil.getResolvedThemeVariant(
      appTheme,
      systemColorMode,
      preferPureBlackInDark
    );
    const storedAccent = accentKeyOrHex ?? (AppStorage.get<string>('appAccent') ?? 'blue');
    const isClassicBlue = storedAccent === 'blue' || storedAccent.toUpperCase() === '#0A7AFF' || storedAccent.toUpperCase() === '#007AFF';
    const seed = resolveAccentHex(storedAccent);

    if (resolvedTheme === 'light') {
      const accent = isClassicBlue ? '#0A7AFF' : seed;
      const accentGradEnd = isClassicBlue ? '#00B4D8' : mixHex(accent, '#38BDF8', 0.42);
      const accentSoft = isClassicBlue ? '#E6F2FF' : mixHex('#FFFFFF', accent, 0.13);
      const accentTextOnSoft = isClassicBlue ? '#0062D6' : pickContrastText(accentSoft, accent, 4.2);
      const accentTextOnSolid = pickContrastText(accent, '#FFFFFF', 4.0);
      return {
        isDark: false,
        isPureBlack: false,
        pageBackground: '#EFF4FA',
        pageSurface: '#FFFFFF',
        cardBackground: '#FAFCFF',
        cardGlassBackground: '#D9FFFFFF',
        cardGlassBorder: '#E6FFFFFF',
        previewBoxBackground: '#EEF3F9',
        elevatedBackground: '#E9F0F8',
        inputBackground: '#EEF3F9',
        borderColor: '#DCE5F0',
        dividerColor: '#E6EDF5',
        shadowColor: '#161A3B66',
        glassBackground: '#CCFFFFFF',
        glassBorder: '#F2FFFFFF',
        glassActivePill: withAlphaHex(accent, '1F'),
        ambientOrbTop: withAlphaHex(accent, '24'),
        ambientOrbBottom: withAlphaHex(accentGradEnd, '1F'),
        accentGradientEnd: accentGradEnd,
        textPrimary: '#111827',
        textSecondary: '#526075',
        textMuted: '#8694A8',
        accent: accent,
        accentSoft: accentSoft,
        accentTextOnSoft: accentTextOnSoft,
        accentTextOnSolid: accentTextOnSolid,
        buttonPrimaryBackground: accent,
        buttonPrimaryText: accentTextOnSolid,
        buttonSecondaryBackground: '#EBF0F7',
        buttonSecondaryText: '#334155',
        buttonDangerBackground: '#F43F5E',
        buttonDangerSoft: '#FFE8EC',
        buttonDangerText: '#E11D48',
        recordTagText: accentTextOnSoft,
        recordTagFill: accentSoft,
        recordLinkColor: '#7C3AED',
        recordImageColor: '#0D9488',
        recordFileColor: '#EA580C',
        recordFavoriteColor: '#F59E0B',
        success: '#16A34A',
        successSoft: '#E2F7EA',
        warning: '#EA580C',
        warningSoft: '#FFF1E6',
        danger: '#E11D48'
      };
    }

    const isPureBlack = resolvedTheme === 'black';
    const accent = isClassicBlue ? '#2E9BFF' : mixHex(seed, '#FFFFFF', 0.18);
    const accentGradEnd = isClassicBlue ? '#22D3EE' : mixHex(accent, '#38BDF8', 0.4);
    const pageBg = isPureBlack ? '#000000' : '#0B0F17';
    const surfaceBg = isPureBlack ? '#09090C' : '#121824';
    const previewBg = isPureBlack ? '#131419' : '#192130';
    const accentSoft = isClassicBlue ? '#152C49' : mixHex(surfaceBg, accent, 0.28);
    const accentTextOnSoft = isClassicBlue ? '#7CC4FF' : pickContrastText(accentSoft, mixHex(accent, '#FFFFFF', 0.48), 4.2);
    const accentTextOnSolid = pickContrastText(accent, '#FFFFFF', 4.0);

    return {
      isDark: true,
      isPureBlack: isPureBlack,
      pageBackground: pageBg,
      pageSurface: surfaceBg,
      cardBackground: isPureBlack ? '#0E0F13' : '#151C2A',
      cardGlassBackground: isPureBlack ? '#CC111217' : '#BD161F30',
      cardGlassBorder: '#24FFFFFF',
      previewBoxBackground: previewBg,
      elevatedBackground: isPureBlack ? '#16181F' : '#1D2638',
      inputBackground: previewBg,
      borderColor: isPureBlack ? '#252730' : '#263247',
      dividerColor: isPureBlack ? '#1E2028' : '#222D40',
      shadowColor: '#48000000',
      glassBackground: isPureBlack ? '#D9121318' : '#CC192234',
      glassBorder: '#2BFFFFFF',
      glassActivePill: withAlphaHex(accent, '30'),
      ambientOrbTop: isPureBlack ? '#00000000' : withAlphaHex(accent, '26'),
      ambientOrbBottom: isPureBlack ? '#00000000' : withAlphaHex(accentGradEnd, '1F'),
      accentGradientEnd: accentGradEnd,
      textPrimary: '#F3F6FC',
      textSecondary: '#A8B3C7',
      textMuted: '#738099',
      accent: accent,
      accentSoft: accentSoft,
      accentTextOnSoft: accentTextOnSoft,
      accentTextOnSolid: accentTextOnSolid,
      buttonPrimaryBackground: accent,
      buttonPrimaryText: accentTextOnSolid,
      buttonSecondaryBackground: isPureBlack ? '#1C1E26' : '#222D40',
      buttonSecondaryText: '#E2E8F0',
      buttonDangerBackground: '#FB7185',
      buttonDangerSoft: '#3B1822',
      buttonDangerText: '#FDA4AF',
      recordTagText: accentTextOnSoft,
      recordTagFill: accentSoft,
      recordLinkColor: '#A78BFA',
      recordImageColor: '#2DD4BF',
      recordFileColor: '#FB923C',
      recordFavoriteColor: '#FBBF24',
      success: '#34D399',
      successSoft: '#123328',
      warning: '#FB923C',
      warningSoft: '#362314',
      danger: '#FB7185'
    };
  }

  static async applyTheme(
    appTheme: ThemeMode,
    systemColorMode: number,
    preferPureBlackInDark: boolean = false,
    accentKeyOrHex?: string
  ): Promise<void> {
    const windowStage = AppStorage.get<window.WindowStage>('mainWindowStage');
    if (!windowStage) {
      return;
    }
    const palette = ThemeUtil.getPalette(
      appTheme,
      systemColorMode,
      preferPureBlackInDark,
      accentKeyOrHex
    );
    const systemBarContentColor = palette.isDark ? '#FFFFFF' : '#000000';
    const windowChrome = getWindowChromeSpec();
    try {
      const mainWindow = windowStage.getMainWindowSync();
      mainWindow.setWindowBackgroundColor(palette.pageBackground);
      await mainWindow.setWindowLayoutFullScreen(windowChrome.usesFullscreenLayout);
      if (windowChrome.managesNavigationBar) {
        await mainWindow.setWindowSystemBarEnable(['status', 'navigation']);
        await mainWindow.setWindowSystemBarProperties({
          statusBarColor: windowChrome.usesTransparentSystemBars ? '#00000000' : palette.pageBackground,
          navigationBarColor: windowChrome.usesTransparentSystemBars ? '#00000000' : palette.pageSurface,
          statusBarContentColor: systemBarContentColor,
          navigationBarContentColor: systemBarContentColor
        });
      } else {
        await mainWindow.setWindowSystemBarEnable(['status']);
        await mainWindow.setWindowSystemBarProperties({
          statusBarColor: windowChrome.usesTransparentSystemBars ? '#00000000' : palette.pageBackground,
          statusBarContentColor: systemBarContentColor
        });
      }
    } catch (error) {
      console.error('[ThemeUtil] applyTheme error:', JSON.stringify(error));
    }
  }

  static async applyStoredTheme(): Promise<void> {
    const appTheme = (AppStorage.get<string>('appTheme') ?? 'auto') as ThemeMode;
    const systemColorMode =
      AppStorage.get<number>('systemColorMode') ??
      ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    const preferPureBlackInDark = AppStorage.get<boolean>('preferPureBlackInDark') ?? false;
    const appAccent = AppStorage.get<string>('appAccent') ?? 'blue';
    await ThemeUtil.applyTheme(appTheme, systemColorMode, preferPureBlackInDark, appAccent);
  }
}
