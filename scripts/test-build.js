'use strict';
// Quick CLI harness used during development to build the demo setup.
const path = require('path');
const { buildInstaller } = require('../lib/build');

const root = path.join(__dirname, '..');
const project = {
  basics: {
    product: '云阙·星旅',
    slug: 'yunque',
    tagline: '山河为卷，星海为途',
    version: '1.9.70',
    publisher: 'NOVA Studio',
    exeName: 'AuroraDemo.exe'
  },
  install: {
    scope: 'user',
    dir: '%LOCALAPPDATA%\\Programs\\Yunque',
    licenseEnabled: true,
    licenseTitle: '用户协议与隐私政策',
    licenseText: '欢迎使用云阙·星旅。\n\n1. 本安装程序仅用于安装云阙·星旅示例程序。\n2. 安装过程会在你选择的目录写入程序文件，并创建快捷方式。\n3. 卸载时可在 Windows 设置 - 应用中移除本程序。\n\n请确认你已阅读并同意以上条款。',
    showPath: true,
    customPanel: true,
    options: {
      desktop: true,
      quick: false,
      start: true,
      auto: false,
      desktopLabel: '创建桌面快捷方式',
      quickLabel: '添加到快速启动栏',
      startLabel: '创建开始菜单项',
      autoLabel: '开机自动启动'
    }
  },
  ui: {
    accent: '#D9B878',
    textColor: '#F4F1EA',
    coverPath: path.join(root, 'assets', 'demo-cover.jpg'),
    logoPath: path.join(root, 'assets', 'demo-logo.png'),
    coverDim: 0.2,
    font: 'Microsoft YaHei UI',
    buttonText: '立即安装',
    installingText: '正在安装',
    finishTitle: '安装完成',
    finishDesc: '云阙·星旅 已成功安装到你的电脑，随时可以开始使用。',
    finishPrimary: '立即启动',
    finishSecondary: '打开安装目录',
    showVersion: true
  },
  build: {
    sourceDir: path.join(root, 'demo', 'payload'),
    outputDir: path.join(root, 'build', 'demo'),
    pattern: '{date}_{slug}_{version}_{publisher}_setup'
  }
};

if (process.env.NO_LICENSE === '1') project.install.licenseEnabled = false;
if (process.env.SOURCE) project.build.sourceDir = process.env.SOURCE;
if (process.env.VERSION) project.basics.version = process.env.VERSION;
if (process.env.NO_PATH === '1') project.install.showPath = false;
if (process.env.NO_CUSTOM === '1') project.install.customPanel = false;
if (process.env.SCOPE) project.install.scope = process.env.SCOPE;
if (process.env.OUT) project.build.outputDir = process.env.OUT;
if (process.env.EXTERNAL === '1') project.build.payloadMode = 'external';
if (process.env.PART_MB) project.build.partSizeMB = Number(process.env.PART_MB);
if (process.env.UPDATE === '1') {
  project.update = {
    enabled: true,
    feedUrl: process.env.FEED || '',
    notes: process.env.NOTES || '本次更新优化了安装体验。',
    fromVersion: process.env.FROM || '',
    baselineDir: process.env.BASELINE || '',
    patch: true
  };
}
if (process.env.SIGN === '1') {
  project.sign = { enabled: true, pfxPath: process.env.PFX || '', timestampUrl: process.env.TS || '' };
}

buildInstaller(project, (line) => console.log('[build]', line), { signPassword: process.env.SIGN_PASS || '' })
  .then((r) => { console.log(JSON.stringify(r, null, 2)); })
  .catch((e) => { console.error(e.message); process.exit(1); });
