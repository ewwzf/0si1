# 开发指南

面向参与 0SI1 开发、调试模板或发布版本的贡献者。

## 1. 环境准备

| 工具 | 版本 | 用途 |
| --- | --- | --- |
| Windows 10 / 11 x64 | — | 运行客户端与生成安装包 |
| Node.js | 18 及以上（推荐 22） | 运行客户端与构建管线 |
| npm | 9 及以上 | 安装依赖、执行脚本 |
| .NET Framework 4.x | Windows 自带 | `C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe` 编译安装器模板 |
| Windows SDK（可选） | — | 提供 `signtool.exe`；缺失时自动回退到 PowerShell 签名 |
| Git | — | 版本管理 |

```powershell
git clone https://github.com/ewwzf/0si1.git
cd 0si1
npm install
npm start
```

## 2. npm 脚本

| 命令 | 说明 |
| --- | --- |
| `npm start` | 启动 Electron 客户端 |
| `npm run shot` | 截取客户端界面到 `build/ui-shot.png`，用于开发期自检 |
| `npm run check` | 对 `main.js`、`preload.js`、`lib/`、`renderer/`、`scripts/` 下全部 JS 执行 `node --check` |
| `npm test` | 调用 `node scripts/test-build.js`，构建演示安装包到 `build/demo/` |
| `npm run demo` | 与 `npm test` 相同（保留的历史别名） |
| `npm run dist` | 使用 electron-builder 打包 0SI1 客户端自身，输出到 `dist/` |

## 3. 命令行构建脚本 `scripts/test-build.js`

`test-build.js` 用一份演示项目模型直接调用 `lib/build.js` 的 `buildInstaller()`，不需要 Electron。通过环境变量切换构建参数：

| 环境变量 | 作用 | 示例 |
| --- | --- | --- |
| `SOURCE` | 覆盖源程序目录 | `$env:SOURCE='dist\app'` |
| `OUT` | 覆盖输出目录 | `$env:OUT='build\ext-test'` |
| `VERSION` | 覆盖版本号 | `$env:VERSION='1.9.72'` |
| `NO_LICENSE=1` | 关闭用户协议步骤 | — |
| `NO_PATH=1` | 关闭更换安装目录 | — |
| `NO_CUSTOM=1` | 关闭自定义安装面板 | — |
| `SCOPE=all` | 所有用户安装（需要管理员） | — |
| `EXTERNAL=1` | 强制外置分卷 | — |
| `PART_MB` | 分卷大小（MB） | `0.15` |
| `UPDATE=1` | 启用自动更新 | — |
| `FEED` | 更新源 `latest.json` 地址 | `http://127.0.0.1:8765/latest.json` |
| `NOTES` | 更新说明 | — |
| `FROM` | 增量基线版本号 | `1.9.70` |
| `BASELINE` | 增量基线目录 | — |
| `SIGN=1` | 启用代码签名 | — |
| `PFX` / `TS` | 证书路径 / 时间戳地址 | — |
| `SIGN_PASS` | 证书密码（仅本次构建） | — |

示例：

```powershell
# 普通内置包
node scripts/test-build.js

# 强制外置 + 150 KB 分卷
$env:EXTERNAL='1'; $env:PART_MB='0.15'; $env:OUT='build\ext-test'; node scripts/test-build.js

# 启用自动更新（需要准备 latest.json 的 HTTP 源）
$env:UPDATE='1'; $env:FEED='http://127.0.0.1:8765/latest.json'; node scripts/test-build.js

# 本地更新源
node scripts/serve-update.js build\upd-v2 8765
```

> 更新器测试：`updater.exe /S` 会先复制自身到临时目录再执行，父进程立即返回；需要轮询安装目录 `update.json` 的版本号，或查看 `%TEMP%\installer-studio-update.log` 判断结果。

## 4. 其他脚本

| 脚本 | 说明 |
| --- | --- |
| `scripts/serve-update.js` | 以本地 HTTP 服务器托管更新目录：`node scripts/serve-update.js <目录> <端口>` |
| `scripts/winprobe.ps1` | PowerShell 界面探针：枚举窗口、发送消息、截图，供下列脚本复用 |
| `scripts/capture-setup.ps1` | 启动安装包并截图：`capture-setup.ps1 -Setup <setup.exe> -OutFile <png>` |
| `scripts/test-expanded.ps1` | 展开「自定义安装」面板并截图 |
| `scripts/test-runtime-ui.ps1` | 走一遍运行时安装 / 卸载流程并检查产物 |
| `scripts/test-uninstaller-ui.ps1` | 截取卸载器界面 |

## 5. 代码结构速览

```text
main.js                Electron 主进程（窗口、IPC、工作区、构建调度）
preload.js             contextBridge 白名单
renderer/index.html    配置界面结构（data-bind / data-switch / data-pane）
renderer/app.js        状态、预览、交互、构建调用
renderer/styles.css    蓝白主题、预览区变量
lib/build.js           构建管线（纯 Node.js，无第三方依赖）
lib/zip64.js           流式 ZIP64 写入器
lib/fsutil.js          目录统计
templates/*.cs.tpl     C# 运行时模板（Installer / Uninstaller / Updater）
templates/app.manifest.tpl  清单模板
```

模块职责、IPC 列表、构建步骤、更新协议详见 [ARCHITECTURE.md](ARCHITECTURE.md)。

## 6. 调试约定

**界面调试**

- `electron . --shot=build/xxx.png` 可截取当前窗口；配合 `--nav=basics|visual|flow|build` 切换到指定分区。
- 预览区内部使用 `renderPreview()` 渲染，状态变量包括 `previewState`（`welcome` / `license` / `installing` / `finish`）、`expandedPreview`；修改界面后可用截图脚本自检。

**模板调试**

- 模板编译错误会以 `csc.exe` 报错信息形式出现在构建日志中；报错行号对应 `templates/*.cs.tpl` 复制到暂存目录后的行号。
- 构建暂存目录位于 `%TEMP%\installer-studio\build-<timestamp>`；成功构建后自动清理，失败时可到该目录查看生成的 `installer.json` 与中间 `.cs` 文件。
- 修改 `templates/Installer.cs.tpl` 后务必运行 `npm test` 并实际安装一次，验证界面缩放、圆角、分卷与静默流程。

**配置字段变更**

新增一个字段需要同步修改：`renderer/index.html`（控件）→ `renderer/app.js`（默认值 / 预览）→ `lib/build.js` 的 `buildConfig()` → `templates/*.cs.tpl`（读取）→ `docs/PROJECT-FILE.md` 与 `docs/USER-GUIDE.md`。

## 7. 测试

```powershell
npm run check      # 语法检查
npm test           # 构建演示安装包（验证 csc 编译与资源嵌入）
```

手动验证建议覆盖：

- 标准安装 / 自定义安装 / 静默安装（`/S /D=...`）
- 外置分卷（`EXTERNAL=1`）与分卷缺失时的提示
- 自动更新的全量更新与文件级增量更新
- 卸载器（界面与 `/S`）及注册表清理
- 高 DPI 与不同窗口缩放下界面是否超出工作区

CI（`.github/workflows/ci.yml`）在 `windows-latest` 上运行 `npm run check`、`npm test` 与客户端打包（`npm run dist`），并上传演示安装包与客户端安装包为构建产物。

## 8. 代码风格

- JavaScript：CommonJS，`'use strict'`，2 空格缩进，字符串优先单引号（与现有代码保持一致）。
- C# 模板：单文件、无外部依赖，只引用 .NET Framework 4.x 自带程序集（`System.dll`、`System.Core.dll`、`System.Windows.Forms.dll`、`System.Drawing.dll`、`System.Web.Extensions.dll`、`Microsoft.CSharp.dll`、`System.IO.Compression*.dll`）。
- 提交信息：建议遵循 Conventional Commits（`feat:`、`fix:`、`docs:`、`chore:`、`refactor:`），说明「为什么」而不只是「改了什么」。
- 文档与界面文案默认使用简体中文；英文 README 保持与中文 README 同步更新。

## 9. 发布版本

维护者发布流程：

1. 更新 `package.json` 的 `version` 与 `CHANGELOG.md`。
2. 提交并推送 `main`，确认 CI 通过。
3. 打标签并推送：`git tag v1.0.1; git push origin v1.0.1`。
4. `.github/workflows/release.yml` 会自动在 `windows-latest` 上执行 `npm ci`、`npm run dist`，并把 `dist/*.exe` 附加到对应标签的 GitHub Release。

发布前检查：

- [ ] `LICENSE`、`README.md` 与 `package.json` 的许可信息一致（AGPL-3.0-only）
- [ ] `CHANGELOG.md` 记录本次变更
- [ ] CI 工作流全部通过
- [ ] 安装包在干净的 Windows 10 / 11 环境实测通过