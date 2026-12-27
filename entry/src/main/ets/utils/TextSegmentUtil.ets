/**
 * Smart text tokenizer for WordPicker (supports URLs, emails, English words, numbers, CJK phrases/chars)
 */
const COMMON_ZH_WORDS: Set<string> = new Set<string>([
  '剪贴板', '验证码', '手机号', '身份证', '快递单', '微信号', '支付宝', '客户端', '服务器', '数据库',
  '美术馆', '学生证', '工作日', '周末', '今天', '明天', '昨天', '上午', '下午', '晚上',
  '时间', '地点', '集合', '记得', '确认', '完成', '取消', '下载', '上传', '分享',
  '复制', '粘贴', '搜索', '收藏', '历史', '记录', '设置', '网络', '自动', '切换',
  '同步', '连接', '密码', '账号', '地址', '文件', '图片', '文本', '链接', '标签',
  '咖啡', '牛奶', '蓝莓', '燕麦', '购物', '清单', '车次', '出发', '提前', '分钟',
  '进站', '安排', '计划', '项目', '代码', '系统', '鸿蒙', '手机', '电脑', '设备',
  '会议', '通知', '提醒', '备注', '说明', '文档', '版本', '更新', '安装', '配置',
  '登录', '注册', '安全', '权限', '缓存', '清理', '存储', '外观', '主题', '语言',
  '可以', '需要', '已经', '正在', '应该', '如果', '因为', '所以', '但是', '然后',
  '我们', '你们', '他们', '自己', '大家', '这里', '那里', '什么', '怎么', '为什么'
]);

function isCjk(code: number): boolean {
  return (code >= 0x4E00 && code <= 0x9FFF) || (code >= 0x3400 && code <= 0x4DBF);
}

function isAsciiWordChar(ch: string): boolean {
  return /[A-Za-z0-9_.\-:@/+]/.test(ch);
}

export class TextSegmentUtil {
  /**
   * Smart word-level segmentation
   */
  static tokenizeByWord(text: string): string[] {
    if (!text) {
      return [];
    }
    const tokens: string[] = [];
    const urlRegex = /https?:\/\/[^\s"'<>]+/g;
    let lastIndex = 0;
    let match: RegExpExecArray | null = urlRegex.exec(text);

    while (match !== null) {
      if (match.index > lastIndex) {
        TextSegmentUtil.segmentPlainSpan(text.slice(lastIndex, match.index), tokens);
      }
      tokens.push(match[0]);
      lastIndex = match.index + match[0].length;
      match = urlRegex.exec(text);
    }

    if (lastIndex < text.length) {
      TextSegmentUtil.segmentPlainSpan(text.slice(lastIndex), tokens);
    }
    return tokens;
  }

  private static segmentPlainSpan(span: string, out: string[]): void {
    let i = 0;
    const n = span.length;
    while (i < n) {
      const ch = span.charAt(i);
      if (/\s/.test(ch)) {
        i += 1;
        continue;
      }
      const code = span.charCodeAt(i);
      if (isCjk(code)) {
        // Greedy forward max match (3 -> 2 -> 1)
        let matched = false;
        if (i + 3 <= n && COMMON_ZH_WORDS.has(span.slice(i, i + 3))) {
          out.push(span.slice(i, i + 3));
          i += 3;
          matched = true;
        } else if (i + 2 <= n && COMMON_ZH_WORDS.has(span.slice(i, i + 2))) {
          out.push(span.slice(i, i + 2));
          i += 2;
          matched = true;
        }
        if (!matched) {
          // Group pairs of consecutive CJK characters into natural 2-char chunks if not single punctuation
          if (i + 1 < n && isCjk(span.charCodeAt(i + 1))) {
            // Check if next two form a dictionary word so we don't split it
            const nextIsDict =
              (i + 3 <= n && COMMON_ZH_WORDS.has(span.slice(i + 1, i + 3))) ||
              (i + 4 <= n && COMMON_ZH_WORDS.has(span.slice(i + 1, i + 4)));
            if (nextIsDict) {
              out.push(ch);
              i += 1;
            } else {
              out.push(span.slice(i, i + 2));
              i += 2;
            }
          } else {
            out.push(ch);
            i += 1;
          }
        }
      } else if (/[A-Za-z0-9]/.test(ch)) {
        let j = i + 1;
        while (j < n && isAsciiWordChar(span.charAt(j))) {
          j += 1;
        }
        // Trim trailing punctuation from word token
        while (j > i + 1 && /[.,:;!?)]/.test(span.charAt(j - 1))) {
          j -= 1;
        }
        out.push(span.slice(i, j));
        i = j;
      } else {
        out.push(ch);
        i += 1;
      }
    }
  }

  /**
   * Single-character segmentation (excluding whitespace)
   */
  static tokenizeByChar(text: string): string[] {
    if (!text) {
      return [];
    }
    const chars: string[] = [];
    for (let i = 0; i < text.length; i++) {
      const ch = text.charAt(i);
      if (ch.trim().length > 0) {
        chars.push(ch);
      }
    }
    return chars;
  }
}
