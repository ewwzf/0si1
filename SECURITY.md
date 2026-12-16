# 安全策略

## 支持的版本

| 版本 | 是否接收安全更新 |
| --- | --- |
| 1.0.x | 是 |
| < 1.0 | 否 |

## 报告漏洞

请**不要**通过公开 Issue 报告安全问题。

请通过以下方式私下联系维护者：

- 在 GitHub 上通过 [ewwzf](https://github.com/ewwzf) 的主页所列联系方式联系；
- 或使用 GitHub 的 [私密漏洞报告](https://github.com/ewwzf/0si1/security/advisories/new) 功能。

报告时请尽量包含：

- 受影响的版本与 Windows 版本；
- 漏洞类型与影响范围；
- 复现步骤或概念验证（PoC）；
- 你认为可能的修复方向（如有）。

维护者会在收到报告后尽快确认并评估，修复发布后会在 `CHANGELOG.md` 中致谢（如你愿意）。

## 安全边界

**设计内的安全措施**

- 客户端渲染进程禁用 Node.js 集成（`nodeIntegration: false`）并启用上下文隔离（`contextIsolation: true`），仅通过 `preload.js` 白名单与主进程通信。
- 禁止页面内导航与新窗口打开。
- `.pfx` 证书密码只随本次构建传入，不写入项目文件与浏览器存储；PowerShell 签名回退路径通过环境变量传递敏感参数。
- `.gitignore` 默认忽略 `*.pfx`、`*.p12`、`*.pvk`、`*.key`、`*.pem` 等证书与私钥文件。
- 更新器校验下载内容与分卷的 SHA-256。

**不在范围内的内容**

- 由未签名或使用自签名证书的安装包触发的 SmartScreen / 杀毒软件提示；
- 用户自行提供并签名的证书、私钥或更新源的安全配置；
- 已获得本机管理员权限的攻击者行为；
- 第三方依赖（Electron、electron-builder）自身的漏洞，请同时向其上游报告。

## 依赖更新

项目通过 Dependabot 监控 npm 依赖与 GitHub Actions 版本，欢迎通过 PR 协助升级依赖。