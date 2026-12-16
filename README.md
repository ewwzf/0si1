<div align="center">

# 0SI1 · Installer Studio

**把软件，装进一个 exe。** —— 面向独立开发者的可视化 Windows 安装包工坊

[![License: AGPL-3.0](https://img.shields.io/badge/License-AGPL--3.0-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011-0078D6.svg)](#)
[![Electron](https://img.shields.io/badge/Electron-33-47848F.svg?logo=electron&logoColor=white)](#)
[![.NET Framework](https://img.shields.io/badge/.NET%20Framework-4.x-512BD4.svg)](#)

配置产品信息、外观素材与安装步骤，实时预览安装界面，一键生成**真实可运行**的 `.exe` 安装包。无需安装 NSIS / Inno Setup，构建时调用 Windows 自带的 .NET Framework 编译器即可产出独立安装器。

<img src="docs/screenshots/appearance.png" alt="外观素材与实时预览" width="900" />

</div>

## 界面预览

外观素材：4 套外观预设、窗口尺寸预设（紧凑 / 标准 / 宽屏）、自定义缩放、圆角、标志尺寸与安装面板底色，安装器同步生效。

<img src="docs/screenshots/appearance-ice.png" alt="冰蓝预设 + 宽屏 110% 缩放" width="900" />

页面与步骤：裁剪安装流程，编辑每一步的文案与选项。

<img src="docs/screenshots/flow.png" alt="页面与步骤" width="900" />

构建发布：选择程序目录、输出位置、大文件分卷、代码签名与自动更新。

<img src="docs/screenshots/build.png" alt="构建发布" width="900" />

## 快速开始

双击 `启动.bat`，或在项目目录执行：

```powershell
npm install
npm start
```

首次启动自带演示项目「云阙·星旅」：封面、标志、示例程序和安装配置都已就绪，可直接点「生成安装包」查看完整流程。

## 能做什么

| 模块 | 能力 |
| --- | --- |
| 基础信息 | 产品名、版本、发布者、应用标识、主程序文件名、安装范围（当前用户 / 所有用户）、默认安装目录、安装包命名规则 |
| 视觉素材 | 全出血封面、透明品牌标志、强调色、文字色、封面压暗、界面字体；4 套外观预设、窗口尺寸预设、窗口/按钮圆角、标志尺寸与安装面板底色，安装器同步应用 |
| 安装步骤 | 用户协议、安装路径、自定义安装面板、版本号、快捷方式、开机启动、完成页文案 |
| 实时预览 | 欢迎页、协议弹窗、安装进度、完成页；可展开「自定义安装」，直接走一遍安装流程 |
| 真实构建 | 选择程序目录 → ZIP64 压缩 → 生成 C# 安装器 → 编译为独立 `.exe` |
| 大文件 | ZIP64 支持 > 4 GB 单文件/归档；超过阈值自动外置为 `.payload.001` 分卷 |
| 代码签名 | 构建后对卸载器、更新器、安装包依次做 Authenticode SHA-256 签名 |
| 自动更新 | 安装目录写入 `updater.exe` / `update.json`，输出 `latest.json`，可选生成文件级增量包 |
| 项目文件 | 保存/打开 `.installer.json`，自动保存本地草稿，记录最近生成 |

## 生成出来的安装包

- 单文件 `.exe`，内含封面、标志、程序载荷、卸载程序；启用自动更新时还内含更新器。
- 界面按 1080×690 设计稿等比缩放（可调 80%–120%），支持高 DPI；会按桌面工作区自动收缩，展开「自定义安装」也不会超出屏幕。
- 窗口圆角、按钮圆角、左上角标志尺寸、安装面板底色均可调，并同步写入真实安装器。
- 支持更换安装目录、磁盘空间检测、桌面/快速启动/开始菜单快捷方式、开机启动、注册表卸载项。
- 自带 `uninstall.exe`，可从 Windows「设置 → 应用」卸载，并清理快捷方式、更新快捷方式与注册表。
- 静默安装（适合企业分发）：

```powershell
"云阙·星旅_setup.exe" /S /D=C:\Apps\Yunque
```

- 静默卸载：`uninstall.exe /S`
- 静默检查并应用更新：`updater.exe /S`

## 大文件与分卷

- `lib/zip64.js` 是自研流式 ZIP 写入器，不依赖第三方包：使用 data descriptor，支持单文件/归档超过 4 GB、条目数超过 65535，以及 Zip64 EOCD/locator。
- 已压缩扩展名（图片、视频、zip、pak、bin 等）使用 store，其余文件使用 deflate。
- 构建页的「载荷模式」：
  - `自动`：ZIP ≥ 1.8 GB 时自动外置；
  - `始终嵌入`：所有内容都塞进 setup.exe；
  - `强制外置`：始终生成分卷。
- 外置文件命名为 `setup 文件名.payload.001`、`.002`……，默认每卷 1 GB，可在构建页调整。分发时必须与 setup 放在同一目录。
- 分卷是普通 ZIP 的任意字节切分，不是 ZIP spanned archive；安装器用 `ConcatStream` 顺序拼接后交给 `ZipArchive` 读取。
- 已验证：4.2 GB 单文件 ZIP64 写入、解压、SHA256；4.2 GB 外置包静默安装/卸载。

## 代码签名

在构建页启用「签名安装包与卸载器」，选择 `.pfx` 并输入证书密码。密码只通过本次构建参数传入，不写入项目 JSON 或 localStorage。

- 有 `signtool.exe` 时使用：
  `signtool sign /fd SHA256 /f cert.pfx /p *** /tr <timestamp> /td SHA256 /d <product> <file>`
- 没有 SignTool 时回退到 Windows PowerShell 的 `Set-AuthenticodeSignature`，PFX 路径、密码、时间戳通过环境变量传入，不出现在命令行参数中。
- 签名顺序：卸载器 → 更新器 → 安装器 → 最终 setup。更新器和最终 setup 使用同一张证书。
- **SmartScreen 不是代码能直接“关闭”的**。它依赖证书类型（EV/OV）、签名时间、下载量和信誉积累；自签名证书只能验证签名链路，不能消除“未知发布者”提示。正式分发请购买正规代码签名证书，最好使用 EV 证书。

未安装 Windows SDK 时，构建会走 PowerShell 回退路径；该路径已用自签名 PFX 实测通过。生产环境建议安装 Windows SDK，或把 `signtool.exe` 放进 PATH。

## 自动更新

启用后，安装目录会多出：

```
updater.exe       更新器
update.json       本机更新配置
```

构建输出目录会多出：

```
latest.json       更新清单
*.patch.zip       文件级增量包（提供基线目录时）
```

`update.json` 记录产品、版本、更新源、通道、主程序、安装目录和安装范围。`latest.json` 结构：

```json
{
  "schema": 1,
  "product": "云阙·星旅",
  "slug": "yunque",
  "version": "1.9.72",
  "channel": "stable",
  "publishedAt": "2026-12-12T04:37:18.070Z",
  "notes": "本次更新内容",
  "mandatory": false,
  "setup": { "name": "setup.exe", "size": 1119232, "sha256": "..." },
  "parts": [{ "name": "setup.payload.001", "size": 157286, "sha256": "..." }],
  "patch": { "name": "setup.patch.zip", "size": 650, "sha256": "...", "fromVersion": "1.9.70" }
}
```

更新器行为：

1. 从 `update.json` 读取更新源，拉取 `latest.json`；
2. 比较版本与通道，无更新则显示「已是最新版本」；
3. 有 `patch.fromVersion` 与当前版本匹配时优先下载增量包，否则下载 setup 与全部分卷；
4. 校验 SHA256；
5. 等待主程序退出；
6. 应用文件级增量，或静默运行新版 setup；
7. 更新 `update.json` 版本并重启应用（手动模式）。

增量包是**文件级增量**，不是二进制差分：对比基线目录，只打包新增/变更文件；删除列表写入 `_patch.json.delete`。它适合资源、配置、脚本和整文件替换；如果后续需要更小的补丁，可以再引入 bsdiff/zstd 之类的二进制差分。

更新器会先把自身复制到 `%TEMP%` 再运行，避免安装新版时 `updater.exe` 被自身占用。安装包改名后，安装器会先按 setup 文件名找分卷，找不到再回退扫描 `*.payload.*`。

## 安装范围说明

| 范围 | 默认目录 | 权限 | 注册表位置 |
| --- | --- | --- | --- |
| 仅当前用户 | `%LOCALAPPDATA%\Programs\<产品>` | 不需要管理员 | HKCU |
| 所有用户 | `%PROGRAMFILES%\<产品>` | 构建时写入 `requireAdministrator`，运行时弹 UAC | HKLM |

## 外观自定义

安装器窗口外观全部由「外观素材」页驱动，实时预览与最终安装器使用同一套参数：

| 参数 | 范围 / 可选值 | 说明 |
| --- | --- | --- |
| 外观预设 | 鎏金 / 冰蓝 / 青玉 / 赤砂 | 一键设置强调色、文字色、安装面板底色与封面压暗 |
| 窗口尺寸 | 紧凑 972×621 / 标准 1080×690 / 宽屏 1188×759 | 对应 90% / 100% / 110% 缩放 |
| 自定义缩放 | 80%–120% | 可拖动滑杆任意微调；尺寸按系统 DPI 等比缩放 |
| 窗口圆角 | 0–18 px | 作用于安装器窗口外轮廓 |
| 按钮圆角 | 0–12 px | 作用于主按钮与完成页按钮 |
| 左上角标志 | 28–56 px | 标志在标题栏的显示尺寸 |
| 安装面板底色 | 午夜黑 / 深海蓝 / 青黛 / 石墨灰 | 安装路径与选项面板的背景色 |

## 技术结构

```
main.js / preload.js          Electron 主进程与安全桥接
renderer/                     构建器界面（原生 HTML/CSS/JS，无框架）
lib/build.js                  构建管线：配置、压缩、签名、更新清单、输出
lib/zip64.js                  流式 ZIP64 写入器
lib/zip.js                    旧版一次性内存 ZIP 写入器（保留兼容，不再被 build 使用）
templates/Installer.cs.tpl    安装器运行时（WinForms 自绘 UI）
templates/Uninstaller.cs.tpl  卸载器运行时
templates/Updater.cs.tpl      更新器运行时
assets/                       演示封面、标志、图标
demo/                         示例程序与打包目录
scripts/                      开发期测试脚本与本地更新源
docs/screenshots/             README 截图
projects/                     本地项目草稿（已 gitignore）
```

构建时使用 `C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe`，产物只依赖 .NET Framework 4.8（Windows 10/11 自带）。

## 本地测试

```powershell
# 普通内置包
node scripts/test-build.js

# 强制外置 + 150 KB 分卷
$env:EXTERNAL='1'; $env:PART_MB='0.15'; $env:OUT='build\ext-test'; node scripts/test-build.js

# 启用自动更新（需要先准备 latest.json 的 HTTP 源）
$env:UPDATE='1'; $env:FEED='http://127.0.0.1:8765/latest.json'; node scripts/test-build.js

# 本地更新源
node scripts/serve-update.js build\upd-v2 8765
```

更新器测试时，`updater.exe /S` 会先复制自身到临时目录再执行；父进程会立即返回，需要轮询安装目录的 `update.json` 或查看 `%TEMP%\installer-studio-update.log` 判断结果。

## 使用建议

1. 先把程序整理到一个干净目录（例如 `dist/`），确认主程序文件名与配置一致。
2. 封面建议 1920×1080，主体偏向一侧，给标题留出暗部；标志用透明 PNG。
3. 安装范围选「仅当前用户」可免 UAC，适合大多数工具类产品；需要写 Program Files 时再选「所有用户」。
4. 输出目录不要放在程序目录内部，否则上一版生成的安装包可能被再次打进新安装包。
5. 正式分发前至少做一次代码签名；没有证书时，SmartScreen 提示属于预期行为。
6. 自动更新建议使用 HTTPS 源，并在 CDN 上保留旧版本安装包，方便回滚。

## 已知边界

- 代码签名依赖 `.pfx` 或证书存储；没有证书时只能生成未签名包。SmartScreen 信誉无法由代码保证。
- 增量更新是文件级，不是二进制 delta；对单个超大文件做小改动时，补丁体积仍接近该文件本身。
- 外置分卷不是标准 ZIP 分卷，必须使用本工具生成的 setup 与 `.payload.NNN` 配套分发；不能直接用 7-Zip 打开第一卷。
- 项目文件保存的是素材**路径**，移动或删除原图后需要重新选择。
- 暂不支持文件关联、服务注册、多语言安装界面。
- 参考图里的「资讯 / 资源档位」属于安装完成后的启动器界面，不在安装包生命周期内，当前版本未内置。
- 安装器与更新器为自绘 WinForms，不依赖 WebView2；如需更复杂的网页式页面，可在模板中扩展。

## 许可

本项目以 [GNU Affero General Public License v3.0](LICENSE) 开源，© ElvinWang。

你可以自由使用、修改和分发本项目，但需要遵守 AGPL-3.0 的义务：

- 分发修改后的版本，或以网络服务形式提供本工具时，必须以同样的 AGPL-3.0 协议公开对应源代码；
- 分发安装包或其他衍生作品时，保留原始版权声明与许可证文本；
- 本软件按「现状」提供，不附带任何明示或暗示的担保。

演示素材与示例程序均为本项目原创生成，可直接替换为你自己的产品内容。