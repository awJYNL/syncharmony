import { LogEntry } from '../types/ApiTypes';

const MAX_LOG_ENTRIES = 300;

export class LogService {
  private static instance: LogService;
  private entries: LogEntry[] = [];

  private constructor() {}

  static getInstance(): LogService {
    if (!LogService.instance) {
      LogService.instance = new LogService();
    }
    return LogService.instance;
  }

  info(tag: string, message: string): void {
    console.info(`[${tag}] ${message}`);
    this.append('INFO', tag, message);
  }

  warn(tag: string, message: string): void {
    console.warn(`[${tag}] ${message}`);
    this.append('WARN', tag, message);
  }

  error(tag: string, message: string): void {
    console.error(`[${tag}] ${message}`);
    this.append('ERROR', tag, message);
  }

  private append(level: 'INFO' | 'WARN' | 'ERROR', tag: string, message: string): void {
    this.entries.push({
      timestamp: Date.now(),
      level: level,
      tag: tag,
      message: message
    });
    if (this.entries.length > MAX_LOG_ENTRIES) {
      this.entries.splice(0, this.entries.length - MAX_LOG_ENTRIES);
    }
  }

  getEntries(): LogEntry[] {
    return this.entries.slice().reverse();
  }

  clear(): void {
    this.entries = [];
  }

  exportText(): string {
    return this.entries.map((entry: LogEntry) => {
      const d = new Date(entry.timestamp);
      const t =
        `${d.getHours().toString().padStart(2, '0')}:` +
        `${d.getMinutes().toString().padStart(2, '0')}:` +
        `${d.getSeconds().toString().padStart(2, '0')}`;
      return `[${t}][${entry.level}][${entry.tag}] ${entry.message}`;
    }).join('\n');
  }
}
