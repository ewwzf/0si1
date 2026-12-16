# 常见问题（FAQ）

## 基础

**0SI1 只适合打包 Electron 应用吗？**

不是。0SI1 打包的是任意一个 Windows 程序目录（目录内全部文件都会进入载荷），因此原生 Win32 / .NET / 脚本集合 / 游戏资源目录都可以打包；主程序文件名填你希望安装完成后启动的 exe 即可。Electron 应用只是其中一种常见用法。

**0SI1 和 NSIS、Inno Setup 有什么区别？**

NSIS / Inno Setup 通过脚本描述安装过程，灵活但需要学习脚本与自行调试界面；0SI1 提供可视化配置、实时预览和自绘安装界面，不需要安装额外编译器（只调用 Windows 自带的 .NET Framework `csc.exe`），并内置了分卷、签名与自动更新。需要文件关联、服务注册等高级安装器能力时，传统安装器仍然更成熟，见 [ROADMAP.md](ROADMAP.md)。

**为什么不需要安装 NSIS / Inno Setup / WiX？**

构建管线调用 `C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe` 编译 C# 模板生成安装器、卸载器与更新器，只需要 Windows 10 / 11 自带的 .NET Framework 4.x。

**0SI1 能生成 macOS 或 Linux 安装包吗？**

不能。生成的安装器基于 .NET Framework 4.x WinForms，只面向 Windows 10 / 11。客户端本身可以在其它系统阅读源码，但完整构建必须在 Windows 上进行。

## 构建

**构建时报错找不到 `csc.exe` 怎么办？**

确认系统已安装 .NET Framework 4.x（Windows 10 / 11 默认自带）。精简版系统或部分 Windows Server 可能需要手动安装 .NET Framework 4.8 运行时。

**输出目录应该选在哪里？**

任意可写目录，但**不要放在程序目录内部**，否则上一次生成的安装包可能被再次打进新安装包，导致体积膨胀。

**为什么生成的安装包无法直接在 7-Zip 里打开外置分卷？**

外置分卷是把 `payload.zip` 按字节切分的普通文件（`.payload.001`、`.payload.002`……），不是 ZIP spanned archive。安装器内部用 `ConcatStream` 顺序拼接后再读取。分发时保持原始文件名，并把 setup 与所有分卷放在同一目录即可。

**单文件超过 4 GB 能打包吗？**

可以。`lib/zip64.js` 是原生 ZIP64 写入器，支持单文件 / 归档超过 4 GB、条目数超过 65535。载荷模式为「自动」时，压缩包达到 1.8 GB 会自动改为外置分卷。

**安装器打包后界面错位或超出屏幕怎么办？**

安装器设计稿为 1080×690，会按系统 DPI 与 `windowScale` 等比缩放，并按桌面工作区自动收缩。若屏幕较小或缩放较高，可在「外观素材」把窗口尺寸调为「紧凑」或降低自定义缩放。

## 签名与 SmartScreen

**签名后为什么还会出现 SmartScreen「未知发布者」？**

SmartScreen 依据证书类型（EV / OV）、签名时间、下载量和信誉积累综合判断。自签名证书只能证明签名链路没有被篡改，无法建立信誉；正式分发请购买受信任的代码签名证书，EV 证书可以更快积累信誉。

**没有 `signtool.exe` 可以签名吗？**

可以。构建管线检测不到 `signtool.exe` 时会自动回退到 PowerShell 的 `Set-AuthenticodeSignature`，证书路径、密码与时间戳通过环境变量传入。为了稳定与兼容性，正式发布仍建议安装 Windows SDK。

**证书密码会被保存吗？**

不会。密码只在本次构建中通过 `build:run` 传入签名器，不写入 `.installer.json` 或 `localStorage`，也不会出现在 `.gitignore` 之外的任何文件中。

## 自动更新

**更新器显示「已是最新版本」但线上明明有新版本？**

检查：`update.json` 中的更新源地址是否正确、目标版本号是否大于当前版本、`channel` 是否一致、`latest.json` 是否可通过 HTTP(S) 正常访问。

**启用自动更新后需要上传哪些文件？**

把输出目录的 `latest.json`、`setup.exe`、全部分卷（若有）与增量包（若有）上传到同一目录，并保证 `update.json` 中的 `feedUrl` 指向该目录的 `latest.json`。

**增量更新和全量更新有什么区别？**

增量包是文件级 diff：对比基线目录，只打包新增与变更文件，并记录需要删除的文件（`_patch.json.delete`）。当 `patch.fromVersion` 与当前版本匹配时，更新器优先下载增量包；否则下载全量 setup 与分卷。改动了单个超大文件时，增量包体积仍接近该文件本身。

**`updater.exe /S` 执行后为什么立刻返回？**

更新器会先把自身复制到 `%TEMP%` 再重新启动，父进程立即退出。可通过轮询安装目录 `update.json` 的版本号，或查看 `%TEMP%\installer-studio-update.log` 判断更新结果。

## 项目与许可

**项目文件里的素材路径丢失了怎么办？**

项目文件只保存路径不内嵌图片。重新在「外观素材」中选择封面与标志即可，其余配置不受影响。

**0SI1 本身是免费的吗？可以商用吗？**

可以。项目以 GNU AGPL-3.0 开源，个人与商业用途均可使用。若分发修改后的 0SI1 或以网络服务形式提供，需要按 AGPL-3.0 公开对应源代码；用 0SI1 生成的安装包属于你的产品，不受此限制。

**生成的安装包带有 0SI1 的品牌或水印吗？**

不会。安装界面完全由你的封面、标志、配色与文案决定，生成的安装包只包含你的产品内容。

**如何参与开发或报告问题？**

阅读 [CONTRIBUTING.md](../CONTRIBUTING.md) 与 [SECURITY.md](../SECURITY.md)，然后通过 GitHub Issues 提交问题或建议。