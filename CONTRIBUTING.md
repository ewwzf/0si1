# 贡献指南

感谢你愿意参与 0SI1（Installer Studio）！无论是报告问题、改进文档还是提交代码，都同样重要。

## 行为准则

参与本项目即表示同意遵守 [行为准则](CODE_OF_CONDUCT.md)。请保持友善、尊重与建设性。

## 报告问题

提交 Issue 前请先搜索是否已有相同问题。可以使用 [Issue 模板](https://github.com/ewwzf/0si1/issues/new/choose)：

- **Bug 报告**：请附上 Windows 版本、Node.js 版本、复现步骤、期望结果、实际结果，以及构建日志或截图（如有）。
- **功能请求**：请说明使用场景、希望解决的问题与你能接受的替代方案。
- **安全问题**：请**不要**公开提交 Issue，按 [SECURITY.md](SECURITY.md) 私下报告。

## 开发环境

```powershell
git clone https://github.com/ewwzf/0si1.git
cd 0si1
npm install
npm start
```

环境要求：Windows 10 / 11 x64、Node.js 18+；生成安装包只需系统自带的 .NET Framework 4.x。详见 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)。

## 提交代码

1. Fork 仓库并从 `main` 创建分支：`git checkout -b feat/short-name`。
2. 完成修改，保持与现有代码风格一致（CommonJS、2 空格缩进、单引号）。
3. 如涉及界面、配置字段或模板，请同步更新对应文档。
4. 本地验证：

   ```powershell
   npm run check    # 语法检查
   npm test         # 构建演示安装包
   ```

5. 提交信息建议遵循 Conventional Commits：`feat: ...`、`fix: ...`、`docs: ...`、`refactor: ...`、`chore: ...`，说明改动的原因。
6. 推送分支并创建 Pull Request，填写 PR 模板中的变更说明与验证方式。

## Pull Request 检查清单

- [ ] 变更范围清晰，未夹带无关修改
- [ ] `npm run check` 与 `npm test` 通过
- [ ] 修改安装器 / 卸载器 / 更新器模板时已实际构建并运行验证
- [ ] 新增或修改的配置字段已同步到 `docs/PROJECT-FILE.md` 与 `docs/USER-GUIDE.md`
- [ ] 用户可见的变化已更新 `CHANGELOG.md` 的 `[Unreleased]` 部分
- [ ] 截图 / 日志不包含个人路径、证书密码或其它敏感信息

## 文档贡献

文档位于 `docs/`，默认使用简体中文；`README.md` 与 `README.en.md` 互为对照。修正错别字、补充示例或翻译都欢迎直接提交 PR。

## 许可

提交贡献即表示你同意你的贡献以 [GNU AGPL-3.0](LICENSE) 协议发布。