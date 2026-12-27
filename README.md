# syncharmony（原 ClipLink / 云剪 鸿蒙增强版）

> **Fork / 上游来源声明**
> - 本项目 Fork 自 HarmonyOS 开源客户端 [**`xiebaiyuan/ClipLink`**](https://github.com/xiebaiyuan/ClipLink)，在此基础上深度重构并扩展为 **`syncharmony`**。
> - 多后端与交互功能参考 [**`Jeric-X/syncclipboard-mobile`**](https://github.com/Jeric-X/syncclipboard-mobile)。
> - 剪贴板同步协议、服务端部署与整体生态基于上游主项目 [**`Jeric-X/SyncClipboard`**](https://github.com/Jeric-X/SyncClipboard)。

`syncharmony` 是 **SyncClipboard 生态的 HarmonyOS NEXT (API 20) 原生 ArkTS / ArkUI 客户端**，专注鸿蒙端体验与完整同步能力适配。

## 项目定位与上游关系

- **直接 Fork 来源**：[`xiebaiyuan/ClipLink`](https://github.com/xiebaiyuan/ClipLink)
- **移动端功能参考**：[`Jeric-X/syncclipboard-mobile`](https://github.com/Jeric-X/syncclipboard-mobile)
- **核心协议与服务端主项目**：[`Jeric-X/SyncClipboard`](https://github.com/Jeric-X/SyncClipboard)
- **本项目**：`syncharmony`（HarmonyOS NEXT 原生增强客户端）

## 现有能力

- HarmonyOS Fluid Glass 风格三页签结构：Home / History / Settings，支持自定义主题色与浅色 / 深色 / 跟随系统主题
- **多服务器与多后端支持**：支持 `SyncClipboard` 官方服务端、`WebDAV`、`S3` 兼容对象存储与多配置切换
- **实时与自动同步**：支持 SignalR 实时推送、前台 Auto Sync、启动同步、网络自动切换规则
- **剪贴板与历史管理**：文字 / 图片剪贴板预览、上传下载、分词选词、系统分享接入、历史记录同步与星标/标签保护、本地缓存与诊断日志
- 本地配置持久化与中英文多语言切换

## 使用前提

本项目 **不能脱离上游主项目单独完成服务端能力**。  
使用前，请先参考主项目 README 部署服务端：

- 上游主项目：<https://github.com/Jeric-X/SyncClipboard?tab=readme-ov-file>
- 其中服务器部署、Docker、配置说明，皆以主项目文档为准

建议阅读上游 README 中如下部分：

1. **服务器**
2. **客户端配置说明**
3. **API**

## 构建与运行

### 环境

- HarmonyOS / OpenHarmony SDK API 20
- DevEco Studio 5.x
- 已配置本地签名

> `build-profile.json5` 已改为公开仓库安全模板；构建前请先替换为你本地的签名材料。

### 本地私有签名配置

- 提交到仓库的是：`build-profile.template.json5`
- 你本地私有使用：`build-profile.local.json5`
- 实际构建读取的：`build-profile.json5`（由脚本自动生成，已加入 `.gitignore`）

首次配置可执行：

```bash
cp build-profile.template.json5 build-profile.local.json5
```

然后把 `build-profile.local.json5` 改成你机器上的真实签名材料即可。  
之后提交代码时，不再需要反复改回模板。

### CLI

推荐使用仓库内包装脚本，它会优先采用 `build-profile.local.json5`，否则回退到模板配置：

```bash
./scripts/hvigorw-local.sh assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug
```

### 安装与启动

```bash
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
hdc shell aa start -a EntryAbility -b com.xiebaiyuan.syncclipboard.harmony
```

## 项目结构

```text
AppScope/                        应用级资源
entry/src/main/ets/entryability  HarmonyOS 入口能力
entry/src/main/ets/pages/        Home / History / Settings
entry/src/main/ets/services/     服务端通信、本地存储、轮询
entry/src/main/ets/utils/        主题、剪贴板、图片等工具
entry/src/main/resources/        模块资源与本地化文案
```

## 协议与兼容性说明

本项目与上游 `SyncClipboard` 服务端接口保持兼容，主要依赖：

- `GET /SyncClipboard.json`
- `PUT /SyncClipboard.json`
- `POST /api/history/query`
- `POST /api/history`
- `GET /api/history/{profileId}`

接口字段、哈希规则、历史记录模型，以主项目文档与实现为准。  
若上游协议升级，本客户端亦需同步适配。

## 致谢与引用

本项目 Fork 并衍生自以下开源项目，感谢原仓库作者与社区维护者：

- **ClipLink（直接 Fork 原版仓库）**：<https://github.com/xiebaiyuan/ClipLink>
- **syncclipboard-mobile（移动端功能参考）**：<https://github.com/Jeric-X/syncclipboard-mobile>
- **SyncClipboard（上游协议与服务端主项目）**：<https://github.com/Jeric-X/SyncClipboard>

特别感谢上游作者与社区维护者提供：

- 服务端实现
- Docker / 独立部署方案
- 协议与 API 说明
- 多平台客户端生态

若你因本项目受益，也请同时关注并支持上游主项目。

## License

本项目采用 **MIT License**。详见 [LICENSE](./LICENSE)。

上游主项目 `SyncClipboard` 同样采用 MIT License；本项目 README 中已明确引用并致谢其来源。

## 图标权利声明

本项目的应用图标及相关视觉标识，其权利归本项目作者所有。  
未经明确授权，不得转载、复制、分发、修改或用于其他项目、产品、宣传材料及再发布场景。
