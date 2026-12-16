# 架构设计

本文档说明 0SI1（Installer Studio）的整体结构、模块职责、安全模型、构建管线、安装器运行时与自动更新协议，供二次开发与问题排查参考。

## 1. 设计目标

| 目标 | 实现方式 |
| --- | --- |
| 开箱即用 | 构建只依赖 Windows 自带的 .NET Framework 4.x `csc.exe`，不需要 NSIS / Inno Setup / WiX |
| 所见即所得 | 客户端预览与最终安装器共享同一份 `buildConfig()` 输出 |
| 单文件分发 | 安装器把封面、标志、配置、卸载器、更新器与载荷作为托管资源嵌入单个 `setup.exe` |
| 零第三方构建依赖 | `lib/` 下仅使用 Node.js 内置模块（`fs`、`path`、`os`、`crypto`、`zlib`、`stream`），ZIP64 写入器自研 |
| 离线优先 | 客户端与构建管线不访问网络；只有自动更新器按配置的更新源拉取清单 |
| 可定制 | 界面、流程、文案、形状、分卷策略、签名与更新全部由项目模型驱动，模板可改 |

## 2. 系统总览

```mermaid
flowchart TB
  subgraph Editor["0SI1 客户端（Electron 33）"]
    direction LR
    R["renderer/<br/>原生 HTML · CSS · JS"] <-->|"contextBridge (window.installerStudio)"| P["preload.js"]
    P <-->|"ipcMain.handle / webContents.send"| M["main.js<br/>窗口 · 对话框 · 工作区 · 构建调度"]
    M --> L["lib/build.js<br/>构建管线"]
  end
  L --> Z["lib/zip64.js<br/>流式 ZIP64 写入器"]
  L --> T["templates/*.cs.tpl<br/>C# 运行时模板"]
  L --> CSC["csc.exe<br/>.NET Framework 4.x"]
  CSC --> P1["uninstall.exe"]
  CSC --> P2["updater.exe（可选）"]
  CSC --> P3["setup.exe"]
  L --> O["输出目录<br/>setup.exe · *.payload.NNN · latest.json · *.patch.zip"]
  P3 -. 运行时释放 .-> P1
  P3 -. 运行时释放 .-> P2
  P2 -. "/S" .-> P3
```

- **客户端进程**：Electron 主进程负责窗口、系统对话框、文件系统访问与构建调度；渲染进程运行无框架的原生界面；两者通过 `preload.js` 暴露的 `window.installerStudio` 通信。
- **构建管线**：纯 Node.js 模块，既可被主进程 IPC 调用，也可由 `scripts/test-build.js` 在命令行直接调用（用于 CI 与自动化测试）。
- **产物**：`setup.exe`（+ 可选 `*.payload.NNN`、`latest.json`、`*.patch.zip`），安装后生成 `uninstall.exe`、`updater.exe`、`update.json`。

## 3. 进程与模块职责

### 3.1 Electron 主进程（`main.js`）

| 职责 | 说明 |
| --- | --- |
| 工作区准备 | 开发模式直接使用仓库目录；打包后把 `assets/`、`demo/payload` 复制到 `userData/workspace`，构建产物写入工作区 |
| 窗口创建 | 无边框窗口，按主屏工作区收缩（1000–1460 × 640–860），`contextIsolation: true`、`nodeIntegration: false` |
| IPC 接口 | 见下表 |
| 构建调度 | 接收项目模型与签名密码，调用 `buildInstaller()`，通过 `build:log` 事件把日志实时推送给渲染进程 |
| 截图 / 演示模式 | `--shot`、`--demo-build` 等命令行参数用于开发期界面自检，不影响正常启动路径 |

### 3.2 IPC 接口

| 通道 | 方向 | 作用 |
| --- | --- | --- |
| `defaults:get` | invoke | 返回默认素材路径、演示载荷路径、输出目录、系统目录与剩余磁盘空间 |
| `dialog:image` / `dialog:icon` / `dialog:file` / `dialog:folder` | invoke | 系统文件 / 目录选择对话框 |
| `fs:image` / `fs:stats` | invoke | 读取图片 DataURL；统计目录文件数与字节数 |
| `project:save` / `project:open` | invoke | 读写 `.installer.json` 项目文件 |
| `build:run` | invoke | 执行构建并返回结果摘要（exe 路径、体积、分卷、更新清单、增量包等） |
| `build:log` | event | 构建日志逐行推送 |
| `shell:showItem` / `shell:openPath` | invoke | 在资源管理器中定位文件或打开目录 |
| `window:control` | invoke | 无边框窗口的最小化 / 最大化 / 关闭 |

### 3.3 渲染进程（`renderer/`）

- `index.html`：四个配置分区（基础信息、外观素材、页面与步骤、构建发布）与预览区的结构，控件通过 `data-bind="section.field"` 绑定到项目模型。
- `app.js`：状态管理（`defaultProject()` 项目模型、`localStorage` 草稿与最近记录）、实时预览渲染（欢迎页 / 协议弹窗 / 安装中 / 完成页 / 自定义安装展开态）、外观预设与尺寸预设、模拟安装流程、构建调用与日志展示。
- `styles.css`：蓝白主题、毛玻璃与环境光视觉，以及预览区内部变量（`--win-radius`、`--btn-radius`、`--logo-size`、`--panel` 等）。

### 3.4 构建管线（`lib/`）

| 文件 | 职责 |
| --- | --- |
| `lib/build.js` | 构建编排：`buildFileName()` 命名模板、`buildConfig()` 生成安装器内嵌配置、`buildInstaller()` 执行完整管线 |
| `lib/zip64.js` | 流式 ZIP / ZIP64 写入器：使用 data descriptor，对已压缩扩展名（图片、视频、zip、pak、bin 等）store，其余 deflate |
| `lib/zip.js` | 旧版一次性内存 ZIP 写入器，保留兼容，不再被 `lib/build.js` 使用 |
| `lib/fsutil.js` | 递归统计目录文件数与字节数（`dirStats`） |

### 3.5 运行时模板（`templates/`）

| 模板 | 源码规模 | 职责 |
| --- | --- | --- |
| `Installer.cs.tpl` | ~1240 行 C# | 安装器：自绘 WinForms 界面、DPI 缩放、窗口圆角、协议弹窗、安装进度、解压与写入、快捷方式、开机启动、注册表卸载项、静默安装 |
| `Uninstaller.cs.tpl` | ~410 行 C# | 卸载器：确认界面、结束进程、删除文件与快捷方式、清理更新器与注册表、静默卸载 |
| `Updater.cs.tpl` | ~580 行 C# | 更新器：读取 `update.json`、拉取 `latest.json`、版本与通道比较、下载与 SHA-256 校验、文件级增量或静默安装、重启应用 |
| `app.manifest.tpl` | ~20 行 XML | 模板生成的应用清单：`asInvoker`（当前用户）或 `requireAdministrator`（所有用户） |

模板在构建时被复制到临时暂存目录并交给 `csc.exe` 编译，产物依赖 .NET Framework 4.8 运行时（Windows 10 / 11 自带）。

## 4. 安全模型

**客户端隔离**

- 渲染进程禁用 Node.js 集成（`nodeIntegration: false`），启用上下文隔离（`contextIsolation: true`）。
- 仅通过 `preload.js` 暴露白名单方法，所有文件系统访问、对话框与构建都在主进程完成。
- 禁止页面内导航与新窗口（`will-navigate` / `setWindowOpenHandler` 被拦截），预览区外部链接被限制。

**证书与密码**

- `.pfx` 密码只随本次 `build:run` 调用传入主进程内的签名器，不写入项目 JSON 或 `localStorage`。
- 使用 `signtool.exe` 时通过参数传入：`sign /fd SHA256 /f cert.pfx /p <password> /tr <timestamp> /td SHA256 /d <product> <file>`。
- 未找到 `signtool.exe` 时回退到 PowerShell `Set-AuthenticodeSignature`，PFX 路径、密码与时间戳通过子进程环境变量传入，不出现在命令行参数中。
- `.gitignore` 默认忽略 `*.pfx`、`*.p12`、`*.pvk`、`*.key`、`*.pem`，避免证书私钥误提交。

**构建产物**

- 安装器校验更新包与分卷的 SHA-256；增量包由 `updater.exe` 解压到安装目录并删除 `_patch.json.delete` 列出的文件。
- 静默参数只接受 `/S`（安装、卸载、更新）与 `/D=`（安装目录），不做任意命令执行。

**边界**

- 未签名的安装包会触发 SmartScreen / Defender 提示，这属于证书与信誉问题，不是代码缺陷。
- 模板为自绘 WinForms，不加载远程页面，不依赖 WebView2。

## 5. 构建管线

入口：`buildInstaller(project, onLog, { signPassword })`，返回：

```js
{
  ok, exePath, fileName, size, requiredMB,
  payloadFiles, payloadBytes, durationMs,
  outputDir, external, parts, updatePath, patch, zip64
}
```

执行步骤：

1. **校验输入**：源目录存在且非空；统计文件数与字节数，计算 `requiredMB`；输出文件名按 `build.pattern` 展开 `{date}`、`{slug}`、`{version}`、`{publisher}`、`{product}`。
2. **准备暂存目录**：`%TEMP%\installer-studio\build-<timestamp>`，复制封面（`cover.png`）、标志（`logo.png`），确定图标（默认 `assets/icon.ico`）。
3. **压缩载荷**：`zipDirectory()` 流式写入 `payload.zip`；超过 4 GB 自动切换 ZIP64（Zip64 EOCD / locator、data descriptor）。
4. **载荷模式**：
   - `embedded`：始终内嵌；
   - `external`：始终外置；
   - `auto`：`payload.zip ≥ 1.8 GB` 时外置。
   外置时用 `splitFile()` 按 `partSizeMB`（最小 0.1 MB）切片为 `<outputBase>.payload.001…`，逐片计算 SHA-256，并清理输出目录中旧的同名分卷。
5. **生成配置**：`buildConfig()` 产出 `installer.json`（字段见 [PROJECT-FILE.md](PROJECT-FILE.md)），写入暂存目录。
6. **生成清单**：根据 `scope` 选择 `asInvoker` 或 `requireAdministrator`，由 `app.manifest.tpl` 生成 `app.manifest`。
7. **编译卸载器**：`csc /target:winexe /platform:anycpu /optimize+ /codepage:65001 /win32icon:... /win32manifest:...`，嵌入 `installer.json` 资源，输出 `uninstall.exe`，按需签名。
8. **编译更新器（可选）**：仅当 `update.enabled` 为真；额外引用 `System.IO.Compression` 与 `System.IO.Compression.FileSystem`，输出 `updater.exe`，按需签名。
9. **编译安装器**：把 `installer.json`、`cover.png`、`logo.png`、`uninstall.exe`、`payload.zip`（内嵌模式）与 `updater.exe`（可选）作为托管资源嵌入，输出 `setup.exe`。
10. **产出与收尾**：复制为最终文件名并签名；若启用更新，生成 `latest.json`（含 setup、分卷、patch 的体积与 SHA-256），提供基线目录时生成文件级增量包；清理暂存目录。

```mermaid
sequenceDiagram
  participant UI as 渲染进程
  participant Main as main.js
  participant Build as lib/build.js
  participant Zip as lib/zip64.js
  participant CSC as csc.exe
  UI->>Main: invoke build:run(project, {signPassword})
  Main->>Build: buildInstaller(project, onLog, options)
  Build->>Zip: zipDirectory(sourceDir → payload.zip)
  Zip-->>Build: { zipBytes, zip64 }
  Build->>Build: buildConfig() + splitFile(外置模式)
  Build->>CSC: 编译 Uninstaller → uninstall.exe
  Build->>CSC: 编译 Updater → updater.exe（可选）
  Build->>CSC: 编译 Installer → setup.exe
  Build-->>Main: onLog(逐行日志)
  Main-->>UI: build:log 事件
  Build-->>Main: 结果摘要
  Main-->>UI: invoke 返回
```

## 6. 安装器运行时

**界面**

- WinForms 自绘、双缓冲，避免闪烁；设计稿基准 1080×690，按系统 DPI × `windowScale` 等比缩放，并按桌面工作区自动收缩。
- 窗口外轮廓使用 `CreateRoundRectRgn`（`windowRadius`）裁剪，按钮与完成页按钮使用 `buttonRadius`，左上角标志使用 `logoSize`，安装面板底色使用 `panelColor`。
- 主界面包含全出血封面、淡出遮罩、标题与副标题、主按钮、安装路径栏、附加选项（桌面快捷方式 / 快速启动栏 / 开始菜单 / 开机启动）、协议勾选与「自定义安装」展开面板；版本号按 `showVersion` 显示。

**安装流程**

1. 解析 `/S`、`/D=` 参数；展开环境变量得到最终安装目录；检查磁盘空间。
2. 读取内嵌的 `installer.json`；内嵌模式从资源流读取 `payload.zip`，外置模式按 setup 文件名查找 `.payload.NNN`，找不到时回退扫描同目录 `*.payload.*`，通过 `ConcatStream` 顺序拼接为可寻址流。
3. 使用 `ZipArchive` 解压释放文件到安装目录，写入 `uninstall.exe`、`update.json`，按需释放 `updater.exe`。
4. 按选项创建快捷方式（桌面、快速启动栏、开始菜单、检查更新快捷方式）；开机启动写入当前用户 `Run` 注册表项。
5. 写入卸载信息：当前用户写 `HKCU`，所有用户写 `HKLM`，路径 `Software\Microsoft\Windows\CurrentVersion\Uninstall\<slug>_<version>`，包含 `DisplayName`、`DisplayVersion`、`Publisher`、`InstallLocation`、`UninstallString`、`QuietUninstallString` 等。
6. 进入完成页：可启动主程序或打开安装目录；静默模式直接结束进程。

**卸载器**

- 展示安装位置与提示文案；确认后结束主程序进程，删除程序文件、快捷方式、更新器与注册表卸载项，不删除用户个人文件。
- 支持 `/S` 静默卸载。

## 7. 自动更新协议

启用 `update.enabled` 后：

- 安装目录写入 `update.json`（产品、版本、更新源、通道、主程序、安装目录、安装范围）；
- 输出目录生成 `latest.json`：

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

**更新器流程**

1. 启动时若不在 `%TEMP%` 中，先把自身复制到临时目录并以 `--relocated` 重新启动，避免安装新版时 `updater.exe` 被自身占用；日志写入 `%TEMP%\installer-studio-update.log`。
2. 读取 `update.json`，拉取更新源 `latest.json`，比较版本与通道。
3. 若 `patch.fromVersion` 与当前版本匹配则优先下载增量包，否则下载 setup 与全部分卷。
4. 校验 SHA-256。
5. 等待主程序退出。
6. 应用文件级增量，或用 `/S /D=<安装目录>` 静默运行新版 setup。
7. 更新 `update.json` 版本并重启应用（手动模式）。

**文件级增量包**

- 由 `makePatch()` 对比当前源目录与基线目录生成：只打包新增或变更的文件，删除列表写入 `_patch.json.delete`，元数据写入 `_patch.json`。
- 适用于资源、配置、脚本与整文件替换；不是二进制差分，单个超大文件的小改动体积仍接近原文件。

## 8. 数据与持久化

| 数据 | 位置 | 说明 |
| --- | --- | --- |
| 项目文件 | 用户选择的 `.installer.json` | `schema: 1`，字段见 [PROJECT-FILE.md](PROJECT-FILE.md) |
| 本地草稿 | `localStorage["installer-studio.project.v1"]` | 自动保存，下次启动恢复 |
| 最近生成 | `localStorage["installer-studio.recent.v1"]` | 保留最近构建记录 |
| 打包后工作区 | `userData/workspace/` | `assets/`、`demo/`、`build/`、`projects/` |
| 构建暂存 | `%TEMP%\installer-studio\build-<ts>/` | 构建结束自动清理 |

## 9. 扩展指南

**新增一个外观 / 安装参数（示例路径）**

1. `renderer/index.html`：在对应分区加入控件，使用 `data-bind="ui.xxx"` 或 `data-bind="install.xxx"`。
2. `renderer/app.js`：在 `defaultProject()` 中补默认值；必要时在 `renderProject()` / `syncInputs()` / `renderPreview()` 中同步预览效果。
3. `lib/build.js`：在 `buildConfig()` 中把字段写入 `installer.json`。
4. `templates/Installer.cs.tpl`：在 `Cfg` 中读取（`cfg.S / cfg.I / cfg.D / cfg.B`），应用到绘制或流程逻辑。
5. 更新 `docs/PROJECT-FILE.md` 与 `docs/USER-GUIDE.md`。
6. 运行 `npm run check`、`npm test`，并用 `node scripts/test-build.js` 产出安装包实测。

**新增模板资源**

在 `lib/build.js` 的 `resources` 列表加入 `/resource:<path>,<name>`，模板内用 `Assembly.GetExecutingAssembly().GetManifestResourceStream("<name>")` 读取。

**新增载荷模式**

在 `renderer/index.html` 增加选项，`lib/build.js` 的 `payloadMode` 判定中处理新取值，并同步 `Installer.cs.tpl` 的解包逻辑。

## 10. 已知边界

- 构建依赖 Windows 自带的 .NET Framework 4.x 编译器，非 Windows 环境无法执行完整构建。
- 外置分卷是 ZIP 字节切分，不是 ZIP spanned archive；不能直接用 7-Zip 打开第一卷。
- 暂不支持文件关联、Windows 服务注册、多语言安装界面。
- 增量更新为文件级 diff，不是二进制 delta。
- 安装器与更新器为自绘 WinForms，界面复杂度受限于 GDI+ 绘制能力。