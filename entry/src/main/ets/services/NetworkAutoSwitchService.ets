import { connection } from '@kit.NetworkKit';
import { NetworkSwitchRule, ServerProfile } from '../types/ApiTypes';
import { ConfigService } from './ConfigService';
import { LogService } from './LogService';

export interface CurrentNetworkInfo {
  networkType: 'wifi' | 'cellular' | 'other' | 'none';
  label: string;
}

/**
 * Evaluates network auto-switch rules based on active HarmonyOS network bearer
 */
export class NetworkAutoSwitchService {
  private static instance: NetworkAutoSwitchService;
  private readonly log = LogService.getInstance();

  private constructor() {}

  static getInstance(): NetworkAutoSwitchService {
    if (!NetworkAutoSwitchService.instance) {
      NetworkAutoSwitchService.instance = new NetworkAutoSwitchService();
    }
    return NetworkAutoSwitchService.instance;
  }

  async getCurrentNetworkInfo(): Promise<CurrentNetworkInfo> {
    try {
      const defaultNet = await connection.getDefaultNet();
      if (!defaultNet || defaultNet.netId === 0) {
        return { networkType: 'none', label: '无网络连接' };
      }
      const caps = await connection.getNetCapabilities(defaultNet);
      const bearers = caps.bearerTypes || [];
      for (let i = 0; i < bearers.length; i++) {
        if (bearers[i] === connection.NetBearType.BEARER_WIFI) {
          return { networkType: 'wifi', label: 'Wi-Fi' };
        }
      }
      for (let i = 0; i < bearers.length; i++) {
        if (bearers[i] === connection.NetBearType.BEARER_CELLULAR) {
          return { networkType: 'cellular', label: '蜂窝移动网络' };
        }
      }
      return { networkType: 'other', label: '其他网络' };
    } catch (e) {
      this.log.warn('NetworkAutoSwitch', `getCurrentNetworkInfo failed: ${String(e)}`);
      return { networkType: 'other', label: '未知网络' };
    }
  }

  async evaluateAndSwitch(): Promise<ServerProfile | null> {
    const configService = ConfigService.getInstance();
    const config = configService.getConfig();
    if (!config.networkAutoSwitchEnabled || config.networkRules.length === 0) {
      return null;
    }

    const net = await this.getCurrentNetworkInfo();
    if (net.networkType === 'none') {
      return null;
    }

    for (let i = 0; i < config.networkRules.length; i++) {
      const rule: NetworkSwitchRule = config.networkRules[i];
      if (!rule.enabled) {
        continue;
      }
      const matched =
        rule.networkType === 'any' ||
        (rule.networkType === 'wifi' && net.networkType === 'wifi') ||
        (rule.networkType === 'cellular' && net.networkType === 'cellular');
      if (matched && rule.serverId && rule.serverId !== config.activeServerId) {
        const exists = config.servers.find((s: ServerProfile) => s.id === rule.serverId);
        if (exists) {
          this.log.info(
            'NetworkAutoSwitch',
            `Rule "${rule.name}" matched (${net.label}), switching to "${exists.name}"`
          );
          await configService.setActiveServer(exists.id);
          return exists;
        }
      }
    }
    return null;
  }
}
