# 更新日志

本项目的所有重要变更都会记录在此文件。

格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循 [语义化版本](https://semver.org/lang/zh-CN/)。

## [Unreleased]

### 计划中

- 见 [docs/ROADMAP.md](docs/ROADMAP.md)。

## [1.0.0] - 2026-12-16

首个公开版本，以 GNU AGPL-3.0 开源。

### Added

- **客户端**
  - 蓝白主题 Electron 客户端，四个配置分区：基础信息、外观素材、页面与步骤、构建发布。
  - 实时预览：欢迎页、用户协议弹窗、安装中、完成页，并可在客户端内模拟安装流程与展开「自定义安装」。
  - 项目文件 `.installer.json` 保存 / 打开、自动草稿与最近构建记录。
  - 外观预设 4 套：鎏金、冰蓝、青玉、赤砂。
  - 窗口尺寸预设：紧凑 972×621、标准 1080×690、宽屏 1188×759，以及 80%–120% 自定义缩放。
  - 窗口圆角（0–18 px）、按钮圆角（0–12 px）、左上角标志尺寸（28–56 px）、安装面板底色（午夜黑 / 深海蓝 / 青黛 / 石墨灰）。
  - 封面、标志、图标、界面字体、按钮与完成页文案、版本号显示开关。
- **安装器与卸载器**
  - 自绘 WinForms 安装器：全出血封面、品牌标志、深浅遮罩、高 DPI 缩放、窗口圆角。
  - 用户协议弹窗、更换安装目录、磁盘空间检测、自定义安装面板（桌面快捷方式 / 快速启动栏 / 开始菜单 / 开机启动）。
  - 仅当前用户（免 UAC，HKCU）与所有用户（`requireAdministrator`，HKLM）两种安装范围。
  - 自动生成 `uninstall.exe`，注册 Windows「设置 → 应用」卸载项并清理快捷方式与注册表。
  - 静默安装 `/S`、`/D=`，静默卸载 `/S`。
- **构建管线**
  - 自研流式 ZIP64 写入器，支持 > 4 GB 单文件与 > 65535 条目，零第三方依赖。
  - 载荷模式：自动（≥ 1.8 GB 外置）、始终嵌入、强制外置；分卷大小可调。
  - Authenticode SHA-256 代码签名：优先 `signtool.exe`，回退 PowerShell `Set-AuthenticodeSignature`。
  - 自动生成 `latest.json` 更新清单与文件级增量包 `*.patch.zip`。
- **更新器**
  - 读取 `update.json` 与 `latest.json`，按版本与通道比较。
  - 支持增量包优先、全量 setup 与分卷下载、SHA-256 校验、等待主程序退出、静默安装与重启。
  - 自动复制自身到 `%TEMP%` 后运行，日志写入 `%TEMP%\installer-studio-update.log`。
- **工程与社区**
  - 命令行构建脚本 `scripts/test-build.js`（支持环境变量切换版本、分卷、签名、更新等参数）与本地更新源 `scripts/serve-update.js`。
  - GitHub Actions：CI（语法检查、演示构建、客户端打包）与标签触发的 Release 工作流。
  - 完整文档：用户指南、架构设计、项目文件参考、开发指南、路线图、FAQ、贡献指南与安全策略。
  - Issue 模板、Pull Request 模板、Dependabot 配置与 `.editorconfig`。

### Security

- 渲染进程禁用 Node.js 集成并启用上下文隔离，文件系统与构建操作仅在主进程执行。
- 代码签名密码仅随本次构建传入，不写入项目文件或 `localStorage`。
- PowerShell 签名回退路径通过环境变量传递证书路径、密码与时间戳，不出现在命令行参数中。

## 版本说明

- **主版本号**：不兼容的配置或产物格式变更。
- **次版本号**：向后兼容的新功能。
- **修订号**：向后兼容的问题修复。

[Unreleased]: https://github.com/ewwzf/0si1/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/ewwzf/0si1/releases/tag/v1.0.0