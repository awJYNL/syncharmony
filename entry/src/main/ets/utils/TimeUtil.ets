import { I18nUtil } from './I18nUtil';

export class TimeUtil {
  static formatRelativeTime(timestampMs?: number, langMode?: string): string {
    if (!timestampMs || timestampMs <= 0) {
      return I18nUtil.t('common.justNow', langMode);
    }
    const now = Date.now();
    const diffMs = Math.max(0, now - timestampMs);
    const diffSec = Math.floor(diffMs / 1000);
    const isEn = I18nUtil.resolveLocale(langMode) === 'en';

    if (diffSec < 60) {
      return I18nUtil.t('common.justNow', langMode);
    }
    const diffMin = Math.floor(diffSec / 60);
    if (diffMin < 60) {
      return isEn ? `${diffMin}m ago` : `${diffMin} 分钟前`;
    }
    const date = new Date(timestampMs);
    const today = new Date(now);
    const hh = date.getHours().toString().padStart(2, '0');
    const mm = date.getMinutes().toString().padStart(2, '0');
    if (
      date.getFullYear() === today.getFullYear() &&
      date.getMonth() === today.getMonth() &&
      date.getDate() === today.getDate()
    ) {
      return `${hh}:${mm}`;
    }
    const month = (date.getMonth() + 1).toString().padStart(2, '0');
    const day = date.getDate().toString().padStart(2, '0');
    if (date.getFullYear() === today.getFullYear()) {
      return `${month}-${day} ${hh}:${mm}`;
    }
    return `${date.getFullYear()}-${month}-${day}`;
  }

  static formatDateGroupTitle(isoOrMs?: string | number, langMode?: string): string {
    const ts = typeof isoOrMs === 'number'
      ? isoOrMs
      : (isoOrMs ? Date.parse(isoOrMs) : Date.now());
    const validTs = Number.isNaN(ts) ? Date.now() : ts;
    const date = new Date(validTs);
    const now = new Date();
    const startOfToday = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const startOfTarget = new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime();
    const dayDiff = Math.round((startOfToday - startOfTarget) / 86400000);

    if (dayDiff === 0) {
      return I18nUtil.t('common.today', langMode);
    }
    if (dayDiff === 1) {
      return I18nUtil.t('common.yesterday', langMode);
    }
    const isEn = I18nUtil.resolveLocale(langMode) === 'en';
    const y = date.getFullYear();
    const m = date.getMonth() + 1;
    const d = date.getDate();
    if (y === now.getFullYear()) {
      return isEn ? `${m}/${d}` : `${m}月${d}日`;
    }
    return isEn ? `${y}/${m}/${d}` : `${y}年${m}月${d}日`;
  }

  static formatFileSize(bytes?: number): string {
    if (!bytes || bytes <= 0) {
      return '0 B';
    }
    if (bytes < 1024) {
      return `${bytes} B`;
    }
    if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(1)} KB`;
    }
    if (bytes < 1024 * 1024 * 1024) {
      return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
    }
    return `${(bytes / (1024 * 1024 * 1024)).toFixed(2)} GB`;
  }

  static extractUrl(text?: string): string {
    if (!text) {
      return '';
    }
    const match = text.match(/https?:\/\/[^\s"'<>]+/i);
    return match ? match[0] : '';
  }

  static extractDomain(url: string): string {
    const match = url.match(/^https?:\/\/([^\/\s:?#]+)/i);
    return match ? match[1] : '';
  }

  static parseTimestamp(iso?: string): number {
    if (!iso) {
      return 0;
    }
    const parsed = Date.parse(iso);
    return Number.isNaN(parsed) ? 0 : parsed;
  }
}
