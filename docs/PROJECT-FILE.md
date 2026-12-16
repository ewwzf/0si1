# 项目文件参考（`.installer.json`）

项目文件由客户端「保存」产生，顶层结构固定为 `schema: 1`。本文列出全部字段、默认值、取值说明，以及构建时写入安装器的 `installer.json`（`buildConfig()` 输出）。

## 1. 示例

```json
{
  "schema": 1,
  "basics": {
    "product": "云阙·星旅",
    "slug": "yunque",
    "tagline": "山河为卷，星海为途",
    "version": "1.9.70",
    "publisher": "NOVA Studio",
    "exeName": "AuroraDemo.exe"
  },
  "install": {
    "scope": "user",
    "dir": "%LOCALAPPDATA%\\Programs\\Yunque",
    "licenseEnabled": true,
    "licenseTitle": "用户协议与隐私政策",
    "licensePrefix": "我已阅读并认可",
    "licenseText": "欢迎使用……",
    "showPath": true,
    "pathLabel": "安装路径：",
    "customPanel": true,
    "options": {
      "desktop": true,
      "quick": false,
      "start": true,
      "auto": false,
      "desktopLabel": "创建桌面快捷方式",
      "quickLabel": "添加到快速启动栏",
      "startLabel": "创建开始菜单项",
      "autoLabel": "开机自动启动"
    }
  },
  "ui": {
    "accent": "#D9B878",
    "textColor": "#F4F1EA",
    "panelColor": "#101115",
    "windowScale": 1,
    "windowRadius": 10,
    "buttonRadius": 4,
    "logoSize": 42,
    "coverPath": "C:\\path\\to\\cover.jpg",
    "logoPath": "C:\\path\\to\\logo.png",
    "coverDim": 0.22,
    "font": "Microsoft YaHei UI",
    "buttonText": "立即安装",
    "installingText": "正在安装",
    "finishTitle": "安装完成",
    "finishDesc": "云阙·星旅 已成功安装到你的电脑，随时可以开始使用。",
    "finishPrimary": "立即启动",
    "finishSecondary": "打开安装目录",
    "showVersion": true
  },
  "build": {
    "sourceDir": "C:\\path\\to\\payload",
    "outputDir": "C:\\path\\to\\output",
    "pattern": "{date}_{slug}_{version}_{publisher}_setup",
    "iconPath": "C:\\path\\to\\icon.ico",
    "payloadMode": "auto",
    "partSizeMB": 1024
  },
  "sign": {
    "enabled": false,
    "pfxPath": "",
    "timestampUrl": "http://timestamp.digicert.com"
  },
  "update": {
    "enabled": false,
    "feedUrl": "",
    "baselineDir": "",
    "fromVersion": "",
    "channel": "stable",
    "notes": "",
    "patch": true,
    "mandatory": false
  }
}
```

## 2. `basics` — 产品信息

| 字段 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `product` | string | `云阙·星旅` | 产品显示名称 |
| `slug` | string | `yunque` | 应用标识，用于注册表键名、更新清单与文件名占位符 |
| `tagline` | string | `山河为卷，星海为途` | 欢迎页副标题 |
| `version` | string | `1.9.70` | 版本号，写入注册表、更新清单与界面显示 |
| `publisher` | string | `NOVA Studio` | 发布者，写入注册表 `Publisher` |
| `exeName` | string | `AuroraDemo.exe` | 主程序文件名，用于启动、快捷方式与开机启动 |

## 3. `install` — 安装范围与流程

| 字段 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `scope` | `"user"` \| `"all"` | `"user"` | 安装范围：当前用户（`asInvoker`，HKCU）或所有用户（`requireAdministrator`，HKLM） |
| `dir` | string | `%LOCALAPPDATA%\Programs\Yunque` | 默认安装目录，支持环境变量，安装时展开 |
| `licenseEnabled` | boolean | `true` | 是否显示用户协议勾选 |
| `licenseTitle` | string | `用户协议与隐私政策` | 协议弹窗标题 |
| `licensePrefix` | string | `我已阅读并认可` | 协议勾选前缀文案 |
| `licenseText` | string | 内置示例协议 | 协议正文（`\n` 分段） |
| `showPath` | boolean | `true` | 是否允许更换安装目录并检测磁盘空间 |
| `pathLabel` | string | `安装路径：` | 路径栏标签 |
| `customPanel` | boolean | `true` | 是否显示「自定义安装」展开面板 |

### 3.1 `install.options` — 附加任务

| 字段 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `desktop` / `quick` / `start` / `auto` | boolean | `true` / `false` / `true` / `false` | 桌面快捷方式 / 快速启动栏 / 开始菜单 / 开机启动的默认勾选状态 |
| `desktopLabel` / `quickLabel` / `startLabel` / `autoLabel` | string | 见界面 | 四项任务的显示文案 |

## 4. `ui` — 外观素材

| 字段 | 类型 | 默认值 | 取值范围 / 说明 |
| --- | --- | --- | --- |
| `accent` | string | `#D9B878` | 强调色，十六进制颜色 |
| `textColor` | string | `#F4F1EA` | 文字色 |
| `panelColor` | string | `#101115` | 安装面板底色（预设：`#101115` 午夜黑 / `#0B1A2B` 深海蓝 / `#0E1A18` 青黛 / `#17191E` 石墨灰） |
| `windowScale` | number | `1` | 安装器窗口缩放，0.8–1.2（预设 0.9 紧凑 / 1 标准 / 1.1 宽屏） |
| `windowRadius` | number | `10` | 窗口圆角（px），0–18 |
| `buttonRadius` | number | `4` | 按钮圆角（px），0–12 |
| `logoSize` | number | `42` | 左上角标志尺寸（px），28–56 |
| `coverPath` | string | 演示封面路径 | 全出血封面图路径 |
| `logoPath` | string | 演示标志路径 | 透明品牌标志路径，可为空 |
| `coverDim` | number | `0.22` | 封面压暗系数，0–0.6 |
| `font` | string | `Microsoft YaHei UI` | 界面字体：`Microsoft YaHei UI` / `Microsoft YaHei` / `DengXian` / `SimHei` / `SimSun` |
| `buttonText` | string | `立即安装` | 欢迎页主按钮文案 |
| `installingText` | string | `正在安装` | 安装中标题文案 |
| `finishTitle` | string | `安装完成` | 完成页标题 |
| `finishDesc` | string | 示例文案 | 完成页描述 |
| `finishPrimary` | string | `立即启动` | 完成页主按钮 |
| `finishSecondary` | string | `打开安装目录` | 完成页次按钮 |
| `showVersion` | boolean | `true` | 是否在右下角显示版本号 |

## 5. `build` — 构建设置

| 字段 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `sourceDir` | string | 演示载荷目录 | 要打包的程序目录（必填，非空） |
| `outputDir` | string | `<workspace>/build` | 输出目录，不要放在程序目录内部 |
| `pattern` | string | `{date}_{slug}_{version}_{publisher}_setup` | 安装包文件名规则，支持 `{date}` `{time}` `{slug}` `{version}` `{publisher}` `{product}`，自动补 `.exe` |
| `iconPath` | string | 默认图标 | `.ico` 图标路径；为空或无效时使用 `assets/icon.ico` |
| `payloadMode` | `"auto"` \| `"embedded"` \| `"external"` | `"auto"` | `auto`：ZIP ≥ 1.8 GB 外置；`embedded`：始终内嵌；`external`：强制外置 |
| `partSizeMB` | number | `1024` | 外置分卷大小（MB），最小 0.1 |

## 6. `sign` — 代码签名

| 字段 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `enabled` | boolean | `false` | 是否启用签名；启用时 `pfxPath` 必填 |
| `pfxPath` | string | `""` | `.pfx` 证书路径 |
| `timestampUrl` | string | `http://timestamp.digicert.com` | RFC 3161 时间戳地址 |

证书密码**不保存在项目文件中**，构建时由界面输入并通过 `build:run` 的 `options.signPassword` 传入。

## 7. `update` — 自动更新

| 字段 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `enabled` | boolean | `false` | 是否生成更新器 `updater.exe`、`update.json` 与 `latest.json` |
| `feedUrl` | string | `""` | 线上 `latest.json` 地址，写入 `update.json` |
| `baselineDir` | string | `""` | 上一版本程序目录；填写且 `patch` 为真时生成文件级增量包 |
| `fromVersion` | string | `""` | 基线版本号，写入增量包 `patch.fromVersion` |
| `channel` | string | `stable` | 更新通道 |
| `notes` | string | `""` | 更新说明，写入 `latest.json` |
| `patch` | boolean | `true` | 是否生成增量包（提供基线时生效） |
| `mandatory` | boolean | `false` | 是否为强制更新，写入 `latest.json` |

## 8. 构建输出 `installer.json`

`buildConfig(project, requiredMB, extra)` 把项目模型转换为安装器内嵌的 `installer.json`（模板通过 `Cfg` 类读取）。除直接映射上述字段外，还包含以下计算字段：

| 字段 | 来源 | 说明 |
| --- | --- | --- |
| `windowTitle` | `<product> 安装程序` | 安装器窗口标题 |
| `requiredMB` | 程序目录总字节数向上取整（最小 1） | 磁盘空间检测阈值 |
| `payloadExternal` | `extra.payloadExternal` | 载荷是否为外置分卷 |
| `payloadParts` | `extra.payloadParts` | 外置分卷数量 |
| `updateEnabled` / `updateFeedUrl` / `updateChannel` / `updateNotes` / `updateMandatory` | `update.*` | 更新器读取的配置 |
| `optDesktop` / `optQuick` / `optStart` / `optAuto` 及对应 `*Label` | `install.options.*` | 附加任务默认状态与文案 |
| `scope` | `install.scope === "all" ? "all" : "user"` | 同时决定清单权限级别与注册表根键 |

`buildConfig()` 输出的完整字段列表（与 `lib/build.js` 保持同步）：

```text
product, slug, tagline, version, publisher, exeName, installDir, scope, requiredMB,
accent, textColor, panelColor, windowScale, windowRadius, buttonRadius, logoSize,
coverDim, font, licenseEnabled, licenseTitle, licensePrefix, licenseText,
buttonText, installingText, finishTitle, finishDesc, finishPrimary, finishSecondary,
windowTitle, showVersion, showPath, pathLabel, customPanel,
optDesktopLabel, optQuickLabel, optStartLabel, optAutoLabel,
optDesktop, optQuick, optStart, optAuto,
payloadExternal, payloadParts,
updateEnabled, updateFeedUrl, updateNotes, updateChannel, updateMandatory
```

> 修改 `buildConfig()` 字段时，请同步更新本节与 `templates/Installer.cs.tpl` 中的读取逻辑。