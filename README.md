<div align="center">

<img src="docs/assets/banner.svg" alt="0SI1 · Installer Studio" width="100%" />

# 0SI1 · Installer Studio

**把软件，装进一个 exe。** —— 面向独立开发者的可视化 Windows 安装包工坊

[![CI](https://github.com/ewwzf/0si1/actions/workflows/ci.yml/badge.svg)](https://github.com/ewwzf/0si1/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/ewwzf/0si1?sort=semver&color=3B82F6)](https://github.com/ewwzf/0si1/releases)
[![License: AGPL-3.0](https://img.shields.io/badge/License-AGPL--3.0-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011-0078D6.svg)](#)
[![Electron](https://img.shields.io/badge/Electron-33-47848F.svg?logo=electron&logoColor=white)](#)
[![.NET Framework](https://img.shields.io/badge/.NET%20Framework-4.x-512BD4.svg)](#)

**简体中文** · [English](README.en.md)

</div>

---

<a id="intro"></a>
## 项目简介

0SI1（Installer Studio）是一个面向 Windows 的可视化安装包制作工具：在桌面客户端里配置产品信息、外观素材与安装步骤，实时预览安装界面，一键生成**真实可运行**的 `.exe` 安装包。

它不依赖 NSIS、Inno Setup 或 WiX，构建时直接调用 Windows 自带的 .NET Framework 编译器（`csc.exe`），把程序目录、封面、标志、卸载器、可选更新器打包成一个独立安装程序。生成的安装器使用 WinForms 自绘界面，支持高 DPI、窗口圆角、静默安装、ZIP64 超大文件、外置分卷、Authenticode 代码签名与自动更新。

> 适合独立开发者、小团队和内部工具分发：想要一个「看起来不像默认向导」的 Windows 安装包，又不想写一行脚本。

<a id="screenshots"></a>
## 界面预览

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/appearance.png" alt="外观素材与实时预览" /></td>
    <td width="50%"><img src="docs/screenshots/appearance-ice.png" alt="冰蓝预设与宽屏缩放" /></td>
  </tr>
  <tr>
    <td align="center">外观素材：4 套预设、窗口尺寸与形状、自定义缩放、实时预览</td>
    <td align="center">冰蓝预设 + 宽屏 110% 缩放：窗口圆角、按钮圆角、标志尺寸同步生效</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/flow.png" alt="页面与步骤" /></td>
    <td width="50%"><img src="docs/screenshots/build.png" alt="构建发布" /></td>
  </tr>
  <tr>
    <td align="center">页面与步骤：按需开关用户协议、更换目录、附加任务，编辑每步文案</td>
    <td align="center">构建发布：程序目录、图标、分卷策略、代码签名、自动更新</td>
  </tr>
</table>

<a id="why"></a>
## 为什么选择 0SI1

| 能力 | 0SI1 | 传统脚本安装器（NSIS / Inno Setup） | electron-builder NSIS |
| --- | --- | --- | --- |
| 配置方式 | 可视化面板 + 实时预览 + `.installer.json` 项目文件 | 编写脚本，自行调试 | `package.json` / `electron-builder.yml` |
| 安装界面 | WinForms 自绘，封面、标志、配色、圆角、尺寸均可调 | 易显得像默认向导，深度定制成本高 | 模板有限，改 UI 需要写 NSIS |
| 工具链依赖 | 仅需系统自带的 .NET Framework 4.x `csc.exe` | 需安装对应编译器 | 需 Node.js、NSIS 及额外下载组件 |
| 可打包内容 | 任意 Windows 程序目录（Electron、原生应用、脚本集合…） | 任意 | 以 Electron 应用为主 |
| 超大文件 | 原生 ZIP64，超过阈值自动外置分卷（> 4 GB 单文件可用） | 需插件或额外处理 | 受 NSIS 限制，依赖插件 |
| 自动更新 | 安装器内置更新器，支持全量 / 外置分卷 / 文件级增量 | 需自行实现 | 仅 Electron 应用，依赖 electron-updater |
| 静默安装 | `/S`、`/D=目录`，卸载与更新同样支持 | 支持 | 支持 |
| 开源许可 | GNU AGPL-3.0 | zlib / 专有 | MIT |

**适合**：需要品牌化安装界面、要打包非 Electron 原生程序、机器上没有 NSIS / Inno Setup、想一条命令产出带签名和更新的安装包。

**不适合**：需要文件关联、Windows 服务注册、多语言切换等高级安装器特性的场景——这些目前尚未内置，见 [已知边界](#boundaries)。

<a id="features"></a>
## 功能特性

**可视化配置与实时预览**

- 四个配置分区：基础信息、外观素材、页面与步骤、构建发布。
- 预览区包含欢迎页、协议弹窗、安装进度、完成页四种状态；可展开「自定义安装」，在客户端内直接走一遍安装流程。
- 预览与最终生成的安装器使用同一套配置（`buildConfig()` 输出），所见即所得。
- 项目保存为 `.installer.json`，自动保存本地草稿并保留最近生成记录。

**外观自定义**

- 4 套外观预设：鎏金、冰蓝、青玉、赤砂（一键设置强调色、文字色、安装面板底色、封面压暗）。
- 窗口尺寸预设：紧凑 972×621、标准 1080×690、宽屏 1188×759，另支持 80%–120% 任意缩放。
- 窗口圆角（0–18 px）、按钮圆角（0–12 px）、左上角标志尺寸（28–56 px）、安装面板底色（午夜黑 / 深海蓝 / 青黛 / 石墨灰）。
- 全出血封面、透明品牌标志、界面字体、按钮与完成页文案、版本号显示开关。

**安装流程**

- 用户协议（可关闭，支持自定义标题与正文）、更换安装目录、自定义安装面板（桌面快捷方式、快速启动栏、开始菜单、开机启动，文案均可改）。
- 安装范围二选一：仅当前用户（免 UAC，写 HKCU）或所有用户（`requireAdministrator`，写 HKLM）。
- 自动生成 `uninstall.exe`，接入 Windows「设置 → 应用」卸载列表，清理快捷方式、更新快捷方式与注册表项。

**真实构建管线**

- 流式 ZIP64 压缩（自研写入器，零第三方依赖），支持 > 4 GB 单文件与 > 65535 个条目。
- 载荷模式：自动（ZIP ≥ 1.8 GB 外置）、始终嵌入、强制外置；外置分卷默认 1 GB/卷，可调。
- 构建后可用 `signtool.exe` 或 PowerShell `Set-AuthenticodeSignature` 做 SHA-256 代码签名，顺序：卸载器 → 更新器 → 安装器 → 最终 setup。
- 可选启用自动更新：生成 `updater.exe`、`update.json`、`latest.json`，提供基线目录时输出文件级增量包 `*.patch.zip`。

**静默与自动化**

- 静默安装：`setup.exe /S /D=C:\Apps\MyApp`；静默卸载：`uninstall.exe /S`；静默更新：`updater.exe /S`。
- 构建管线可通过 `node scripts/test-build.js` 直接调用，配合环境变量切换外置分卷、签名、更新、版本号等参数，便于接入 CI。

<a id="how"></a>
## 工作原理

```mermaid
flowchart LR
  subgraph Client["0SI1 客户端（Electron）"]
    UI["可视化配置 + 实时预览"] --> CFG["项目模型 project"]
  end
  CFG --> PIPE["lib/build.js 构建管线"]
  PIPE --> ZIP["ZIP64 流式压缩 payload.zip"]
  ZIP --> MODE{"载荷模式"}
  MODE -->|"内嵌"| CSC["csc.exe 编译 setup.exe"]
  MODE -->|"外置分卷"| PARTS["*.payload.001 …"]
  PARTS --> CSC
  CSC --> SIGN["Authenticode SHA-256 签名"]
  SIGN --> OUT["setup.exe + latest.json + 增量包"]
```

1. 客户端把界面配置整理为项目模型，交给 `lib/build.js`。
2. 源程序目录经 `lib/zip64.js` 流式压缩为 `payload.zip`（超过 4 GB 自动启用 ZIP64）。
3. 载荷按模式内嵌进安装器资源，或切分为 `.payload.NNN` 外置分卷。
4. `csc.exe` 依次编译 `uninstall.exe`、可选的 `updater.exe` 和 `setup.exe`，把配置、封面、标志、载荷作为托管资源嵌入。
5. 按需签名，并在启用自动更新时输出 `latest.json` 与文件级增量包。

更详细的模块职责、安全模型、运行时流程与更新协议见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

<a id="quickstart"></a>
## 快速开始

**环境要求**

| 用途 | 要求 |
| --- | --- |
| 运行客户端 | Windows 10 / 11 x64，[Node.js](https://nodejs.org/) 18 及以上 |
| 生成安装包 | .NET Framework 4.x（Windows 10/11 自带，无需额外安装） |
| 可选：代码签名 | Windows SDK 的 `signtool.exe`，没有时自动回退到 PowerShell |

**启动客户端**

```powershell
git clone https://github.com/ewwzf/0si1.git
cd 0si1
npm install
npm start
```

也可以双击 `启动.bat`。首次启动自带演示项目「云阙·星旅」，直接点「生成安装包」即可体验完整流程。

**命令行构建演示安装包**

```powershell
npm test          # 等价于 node scripts/test-build.js，产物输出到 build/demo/
npm run check     # 对全部 JS 做 node --check 语法检查
npm run dist      # 用 electron-builder 打包 0SI1 客户端自身（输出到 dist/）
```

**静默安装示例**

```powershell
"2026_12_16_yunque_1.9.70_nova_studio_setup.exe" /S /D=C:\Apps\Yunque
```

<a id="structure"></a>
## 项目结构

```text
0si1/
├─ main.js                    Electron 主进程：窗口、对话框、IPC、工作区
├─ preload.js                 contextBridge 安全桥接
├─ renderer/                  客户端界面（原生 HTML / CSS / JS，无框架）
│  ├─ index.html              四个配置分区的页面结构
│  ├─ styles.css              蓝白主题与毛玻璃视觉
│  └─ app.js                  状态管理、实时预览、交互与构建调用
├─ lib/
│  ├─ build.js                构建管线：配置、压缩、分卷、编译、签名、更新清单
│  ├─ zip64.js                流式 ZIP64 写入器（零依赖）
│  ├─ zip.js                  旧版内存 ZIP 写入器（保留兼容）
│  └─ fsutil.js               目录统计等文件工具
├─ templates/
│  ├─ Installer.cs.tpl        安装器运行时（WinForms 自绘 UI）
│  ├─ Uninstaller.cs.tpl      卸载器运行时
│  ├─ Updater.cs.tpl          更新器运行时
│  └─ app.manifest.tpl        UAC 清单模板
├─ scripts/                   开发与测试脚本（CLI 构建、本地更新源、UI 探针）
├─ assets/                    演示封面、标志、图标与图标生成脚本
├─ demo/                      示例程序源码与打包载荷
├─ docs/                      架构、使用、开发文档与截图
└─ .github/                   CI / Release 工作流、Issue 与 PR 模板
```

<a id="docs"></a>
## 文档导航

| 文档 | 内容 |
| --- | --- |
| [用户指南](docs/USER-GUIDE.md) | 从新建项目到分发安装包的完整操作说明，含签名、自动更新、静默参数与常见问题排查 |
| [架构设计](docs/ARCHITECTURE.md) | 进程与模块职责、安全模型、构建管线、安装器运行时、更新协议、扩展指南 |
| [项目文件参考](docs/PROJECT-FILE.md) | `.installer.json` 全部字段、默认值、取值范围与 `buildConfig` 输出映射 |
| [开发指南](docs/DEVELOPMENT.md) | 本地环境、脚本说明、测试方法、模板调试、如何新增配置项与发布版本 |
| [路线图](docs/ROADMAP.md) | 已交付能力与后续计划 |
| [常见问题](docs/FAQ.md) | SmartScreen、分卷分发、增量更新、wine / 跨平台边界等 |
| [更新日志](CHANGELOG.md) | 版本变更记录（Keep a Changelog 格式） |
| [贡献指南](CONTRIBUTING.md) | 提交 Issue / PR 的约定与开发流程 |
| [安全策略](SECURITY.md) | 漏洞报告方式、签名密码处理与安全边界 |

<a id="roadmap"></a>
## 路线图

- [x] 可视化配置、实时预览与项目文件（`.installer.json`）
- [x] 自绘 WinForms 安装器 / 卸载器，高 DPI 与窗口圆角
- [x] 外观预设、窗口尺寸预设、自定义缩放与形状参数
- [x] ZIP64 压缩与外置分卷（> 4 GB）
- [x] Authenticode SHA-256 代码签名
- [x] 自动更新器、更新清单与文件级增量包
- [x] 静默安装 / 卸载 / 更新
- [x] GitHub Actions CI 与自动发布
- [ ] 文件关联与右键菜单注册
- [ ] 多语言安装界面
- [ ] 二进制差分补丁（bsdiff / zstd）
- [ ] 命令行独立构建工具（不依赖 Electron 界面）

完整计划与优先级见 [docs/ROADMAP.md](docs/ROADMAP.md)。

<a id="contributing"></a>
## 贡献

欢迎提交 Issue 和 Pull Request：

- 发现 Bug 或想要新功能，请先搜索已有 Issue，再使用 [Issue 模板](https://github.com/ewwzf/0si1/issues/new/choose) 提交。
- 提交代码前请阅读 [CONTRIBUTING.md](CONTRIBUTING.md)，并确保 `npm run check` 与 `npm test` 通过。
- 修改安装器界面或构建管线时，建议同时更新对应的模板 / 文档与测试脚本。

<a id="security"></a>
## 安全

- 代码签名证书密码只通过本次构建参数传入，不写入项目文件或浏览器存储。
- 回退到 PowerShell 签名时，PFX 路径、密码与时间戳通过环境变量传递，不出现在命令行参数中。
- 如发现安全问题，请按 [SECURITY.md](SECURITY.md) 私下报告，不要直接公开 Issue。

<a id="boundaries"></a>
## 已知边界

- SmartScreen 信誉无法由代码保证；自签名证书只能验证签名链路，不能消除「未知发布者」提示。
- 增量更新是文件级 diff，不是二进制 delta；单个超大文件的小改动补丁体积仍接近文件本身。
- 外置分卷是 ZIP 的字节切分，必须使用配套的 `setup.exe` 与 `.payload.NNN` 分发，不能直接用 7-Zip 打开第一卷。
- 项目文件保存的是素材**路径**，移动或删除原图后需要重新选择。
- 暂不支持文件关联、服务注册、多语言安装界面。
- 构建依赖 Windows 自带的 .NET Framework 编译器，Linux / macOS 上只能阅读源码，无法生成安装包。

<a id="license"></a>
## 许可证

本项目以 [GNU Affero General Public License v3.0](LICENSE) 开源，© ElvinWang。

你可以自由使用、修改和分发本项目，但需要遵守 AGPL-3.0 的义务：

- 分发修改后的版本，或以网络服务形式提供本工具时，必须以同样的 AGPL-3.0 协议公开对应源代码；
- 分发安装包或其他衍生作品时，保留原始版权声明与许可证文本；
- 本软件按「现状」提供，不附带任何明示或暗示的担保。

---

<div align="center">
<sub>0SI1 · Installer Studio — 把软件，装进一个 exe。</sub>
</div>