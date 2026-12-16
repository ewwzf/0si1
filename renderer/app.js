'use strict';

const api = window.installerStudio;
const $ = (sel) => document.querySelector(sel);
const $$ = (sel) => Array.from(document.querySelectorAll(sel));
const STORAGE_KEY = 'installer-studio.project.v1';
const RECENT_KEY = 'installer-studio.recent.v1';

const DEFAULT_EULA = `欢迎使用「云阙·星旅」。

在安装和使用本软件之前，请仔细阅读以下条款。你继续安装或使用本软件，即表示你已理解并同意本协议的全部内容。

一、许可范围
1. 本软件授予你在个人设备上安装、使用本软件的非独占许可。
2. 你可以为备份目的保留一份安装包副本，但不得删除其中的版权声明。
3. 未经书面许可，不得对本体进行反向工程、反编译、出租、转售或用于商业分发。

二、安装与卸载
1. 安装程序会在你选择的目录写入运行所需文件，并根据选项创建快捷方式。
2. 安装范围选择「所有用户」时，需要管理员权限，并会在系统级注册表写入卸载信息。
3. 你可以随时通过 Windows「设置 → 应用」或安装目录中的 uninstall.exe 完整卸载本软件。

三、隐私说明
1. 安装程序仅在本机执行文件释放与注册操作，不会收集或上传你的个人信息。
2. 软件运行过程中如需联网，会另行提示并遵循对应的隐私政策。

四、免责声明
本软件按现状提供。在法律允许的范围内，开发者不对因使用本软件造成的间接损失承担责任。

感谢你选择本产品。`;

const SECTIONS = {
  basics: { eyebrow: '01 / PROJECT', title: '基础信息', desc: '定义产品身份、安装位置与安装包命名方式。' },
  visual: { eyebrow: '02 / APPEARANCE', title: '外观素材', desc: '上传封面与品牌标志，调整安装界面的色彩与质感。' },
  flow: { eyebrow: '03 / FLOW', title: '页面与步骤', desc: '裁剪安装流程，编辑每一步的文案与选项。' },
  build: { eyebrow: '04 / BUILD', title: '构建发布', desc: '选择程序文件，生成可直接分发的 Windows 安装包。' }
};

const APPEARANCE_THEMES = {
  gold: { accent: '#D9B878', textColor: '#F4F1EA', panelColor: '#101115', coverDim: 0.22 },
  ice: { accent: '#6FB6FF', textColor: '#F5FAFF', panelColor: '#0B1A2B', coverDim: 0.18 },
  jade: { accent: '#74D3B2', textColor: '#F4FFFB', panelColor: '#0E1A18', coverDim: 0.20 },
  sand: { accent: '#E0866B', textColor: '#FFF7F3', panelColor: '#17191E', coverDim: 0.20 }
};

let state = null;
let defaults = {};
let coverData = '';
let logoData = '';
let stats = null;
let previewState = 'welcome';
let expandedPreview = false;
let licenseAcceptedPreview = false;
let simTimer = null;
let simProgress = 0;
let lastBuild = null;
let recent = [];
let toastTimer = null;
let currentNav = 'basics';

/* ------------------------------------------------------------------ */
/* utils                                                               */
/* ------------------------------------------------------------------ */
function deepMerge(base, extra) {
  if (Array.isArray(base)) return Array.isArray(extra) ? extra : base;
  if (base && typeof base === 'object') {
    const out = { ...base };
    if (extra && typeof extra === 'object') {
      for (const key of Object.keys(extra)) {
        out[key] = key in base ? deepMerge(base[key], extra[key]) : extra[key];
      }
    }
    return out;
  }
  return extra === undefined ? base : extra;
}

function getByPath(obj, path) {
  return path.split('.').reduce((acc, key) => (acc == null ? undefined : acc[key]), obj);
}

function setByPath(obj, path, value) {
  const keys = path.split('.');
  let cur = obj;
  for (let i = 0; i < keys.length - 1; i++) {
    if (typeof cur[keys[i]] !== 'object' || cur[keys[i]] === null) cur[keys[i]] = {};
    cur = cur[keys[i]];
  }
  cur[keys[keys.length - 1]] = value;
}

function formatBytes(bytes) {
  if (!bytes) return '0 MB';
  if (bytes >= 1024 ** 3) return (bytes / 1024 ** 3).toFixed(2) + ' GB';
  if (bytes >= 1024 ** 2) return (bytes / 1024 ** 2).toFixed(1) + ' MB';
  if (bytes >= 1024) return (bytes / 1024).toFixed(0) + ' KB';
  return bytes + ' B';
}

function formatSize(bytes) {
  if (!bytes) return '—';
  return (bytes / 1024 / 1024).toFixed(1) + ' MB';
}

function basename(p) {
  if (!p) return '';
  return p.split(/[\\/]/).filter(Boolean).pop() || p;
}

function slugify(value) {
  return String(value || '')
    .toLowerCase()
    .replace(/[^\w\u4e00-\u9fa5.-]+/g, '_')
    .replace(/_+/g, '_')
    .replace(/^_|_$/g, '') || 'app';
}

function todayStamp() {
  const d = new Date();
  const p = (n) => String(n).padStart(2, '0');
  return {
    date: `${d.getFullYear()}_${p(d.getMonth() + 1)}_${p(d.getDate())}`,
    time: `${p(d.getHours())}_${p(d.getMinutes())}_${p(d.getSeconds())}`
  };
}

function buildFileName() {
  const t = todayStamp();
  const tokens = {
    date: t.date,
    time: t.time,
    slug: slugify(state.basics.slug || state.basics.product),
    version: String(state.basics.version || '1.0.0').replace(/[^\w.-]+/g, '_'),
    publisher: slugify(state.basics.publisher),
    product: String(state.basics.product || 'App').replace(/[\\/:*?"<>|]+/g, '_')
  };
  let name = String(state.build.pattern || '{date}_{slug}_{version}_{publisher}_setup').replace(/\{(\w+)\}/g, (m, k) => (k in tokens ? tokens[k] : m));
  name = name.replace(/[\\/:*?"<>|\u0000-\u001f]+/g, '_').replace(/\s+/g, '_').replace(/_+/g, '_');
  if (!/\.exe$/i.test(name)) name += '.exe';
  return name;
}

function resolvePath(p) {
  return String(p || '')
    .replace(/%LOCALAPPDATA%/ig, defaults.localAppData || 'C:\\Users\\Public\\AppData\\Local')
    .replace(/%PROGRAMFILES%/ig, defaults.programFiles || 'C:\\Program Files')
    .replace(/%USERPROFILE%/ig, defaults.userProfile || 'C:\\Users\\Public');
}

function showToast(text) {
  const el = $('#toast');
  el.textContent = text;
  el.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove('show'), 2600);
}

function markSaved(label) {
  const el = $('#saveState');
  el.classList.remove('dirty');
  el.querySelector('span').textContent = label || '已保存到本地';
}

function touch() {
  try { localStorage.setItem(STORAGE_KEY, JSON.stringify(state)); } catch { /* ignore */ }
  const el = $('#saveState');
  el.classList.add('dirty');
  el.querySelector('span').textContent = '正在保存…';
  clearTimeout(touch._timer);
  touch._timer = setTimeout(() => {
    try { localStorage.setItem(STORAGE_KEY, JSON.stringify(state)); } catch { /* ignore */ }
    const d = new Date();
    markSaved(`已自动保存 · ${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`);
  }, 380);
  renderPreview();
}

/* ------------------------------------------------------------------ */
/* state                                                               */
/* ------------------------------------------------------------------ */
function defaultProject() {
  return {
    schema: 1,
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
      licensePrefix: '我已阅读并认可',
      licenseText: DEFAULT_EULA,
      showPath: true,
      pathLabel: '安装路径：',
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
      panelColor: '#101115',
      windowScale: 1,
      windowRadius: 10,
      buttonRadius: 4,
      logoSize: 42,
      coverPath: defaults.coverPath || '',
      logoPath: defaults.logoPath || '',
      coverDim: 0.22,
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
      sourceDir: defaults.demoSource || '',
      outputDir: defaults.outputDir || '',
      pattern: '{date}_{slug}_{version}_{publisher}_setup',
      iconPath: defaults.iconPath || '',
      payloadMode: 'auto',
      partSizeMB: 1024
    },
    sign: {
      enabled: false,
      pfxPath: '',
      timestampUrl: 'http://timestamp.digicert.com'
    },
    update: {
      enabled: false,
      feedUrl: '',
      baselineDir: '',
      fromVersion: '',
      channel: 'stable',
      notes: '',
      patch: true,
      mandatory: false
    }
  };
}

async function hydrateImages() {
  coverData = '';
  logoData = '';
  if (state.ui.coverPath) {
    coverData = (await api.readImage(state.ui.coverPath)) || '';
  }
  if (!coverData && defaults.coverData) coverData = defaults.coverData;
  if (state.ui.logoPath) {
    logoData = (await api.readImage(state.ui.logoPath)) || '';
  }
  syncAmbient();
}

function syncAmbient() {
  const layer = $('#ambientCover');
  if (!layer) return;
  const src = coverData || '../assets/demo-cover.jpg';
  layer.style.backgroundImage = `url(${JSON.stringify(src)})`;
}

async function refreshStats() {
  if (state.build.sourceDir) {
    try { stats = await api.dirStats(state.build.sourceDir); } catch { stats = null; }
  } else {
    stats = null;
  }
  updateBuildStats();
}

/* ------------------------------------------------------------------ */
/* init                                                                */
/* ------------------------------------------------------------------ */
async function init() {
  defaults = await api.getDefaults();
  const saved = localStorage.getItem(STORAGE_KEY);
  let loaded = null;
  if (saved) {
    try { loaded = JSON.parse(saved); } catch { loaded = null; }
  }
  state = loaded ? deepMerge(defaultProject(), loaded) : defaultProject();
  if (!state.ui.coverPath) state.ui.coverPath = defaults.coverPath;
  if (!state.build.sourceDir) state.build.sourceDir = defaults.demoSource;
  if (!state.build.outputDir) state.build.outputDir = defaults.outputDir;
  if (!state.build.iconPath) state.build.iconPath = defaults.iconPath;
  recent = (() => { try { return JSON.parse(localStorage.getItem(RECENT_KEY) || '[]'); } catch { return []; } })();

  await hydrateImages();
  await refreshStats();
  bindEvents();
  syncInputs();
  renderAll();
  fitPreview();
  markSaved(loaded ? '已载入本地草稿' : '已加载演示项目');
  api.onBuildLog((line) => appendLog(line));
}

/* ------------------------------------------------------------------ */
/* render                                                              */
/* ------------------------------------------------------------------ */
function renderAll() {
  renderPreview();
  renderTopMeta();
  renderBuildPanel();
  updateSwitches();
  updateColorLabels();
  syncImageThumbs();
}

function renderTopMeta() {
  $('#topProjectName').textContent = state.basics.product || '未命名项目';
}

function getWindowScale() {
  const value = Number(state.ui.windowScale);
  if (!Number.isFinite(value)) return 1;
  return Math.min(1.2, Math.max(0.8, value));
}

function renderPreview() {
  const { basics, ui, install } = state;
  const installer = $('#installer');

  installer.style.setProperty('--accent', ui.accent || '#D9B878');
  installer.style.setProperty('--inst-text', ui.textColor || '#F4F1EA');
  installer.style.setProperty('--inst-dim', String(typeof ui.coverDim === 'number' ? ui.coverDim : 0.22));
  installer.style.setProperty('--inst-font', `"${ui.font || 'Microsoft YaHei UI'}", "Microsoft YaHei UI", sans-serif`);
  installer.style.setProperty('--win-radius', `${Number(ui.windowRadius ?? 10)}px`);
  installer.style.setProperty('--btn-radius', `${Number(ui.buttonRadius ?? 4)}px`);
  installer.style.setProperty('--logo-size', `${Number(ui.logoSize ?? 42)}px`);
  installer.style.setProperty('--panel', ui.panelColor || '#101115');

  const cover = $('#pvCover');
  if (coverData) { cover.src = coverData; cover.style.display = 'block'; }
  else { cover.removeAttribute('src'); cover.style.display = 'none'; }

  const logoWrap = $('#pvLogoWrap');
  const logoImg = $('#pvLogo');
  const fallback = $('#pvLogoFallback');
  if (logoData) {
    logoImg.src = logoData;
    logoImg.classList.add('show');
    fallback.classList.add('hide');
  } else {
    logoImg.removeAttribute('src');
    logoImg.classList.remove('show');
    fallback.classList.remove('hide');
    fallback.textContent = (basics.product || 'A').trim().slice(0, 1);
  }
  logoWrap.style.display = 'flex';

  $('#pvPublisher').textContent = (basics.publisher || 'INSTALLER').toUpperCase();
  $('#pvTitle').textContent = basics.product || '我的应用';
  $('#pvTagline').textContent = basics.tagline || '';
  $('#pvInstallBtn').textContent = ui.buttonText || '立即安装';

  $('#pvPathLabel').textContent = install.pathLabel || '安装路径：';
  $('#pvPath').textContent = resolvePath(install.dir);
  const requiredMB = stats ? Math.max(1, Math.ceil(stats.bytes / 1048576)) : 1;
  $('#pvSpace').textContent = `${requiredMB} MB / ${defaults.freeGB || 87.7} GB 可用`;
  $('#pvPathRow').classList.toggle('readonly', !install.showPath);
  $('#pvPathRow').classList.toggle('hide', false);

  const opt = install.options;
  $('#pvCheckDesktop').querySelector('span').textContent = opt.desktopLabel;
  $('#pvCheckQuick').querySelector('span').textContent = opt.quickLabel;
  $('#pvCheckStart').querySelector('span').textContent = opt.startLabel;
  $('#pvCheckAuto').querySelector('span').textContent = opt.autoLabel;
  $('#pvCheckDesktop').classList.toggle('checked', !!opt.desktop);
  $('#pvCheckQuick').classList.toggle('checked', !!opt.quick);
  $('#pvCheckStart').classList.toggle('checked', !!opt.start);
  $('#pvCheckAuto').classList.toggle('checked', !!opt.auto);

  $('#pvLicenseRow').classList.toggle('hide', false);
  $('#pvLicenseRow').classList.toggle('no-license', !install.licenseEnabled);
  $('#pvCheckLicense').classList.toggle('checked', !!licenseAcceptedPreview);
  $('#pvLicenseLink').textContent = `《${install.licenseTitle || '用户协议与隐私政策'}》`;
  $('#pvLicenseTitle').textContent = install.licenseTitle || '用户协议与隐私政策';
  $('#pvLicenseSub').textContent = `${basics.product || '应用'} · 请阅读以下条款`;
  $('#pvLicenseText').textContent = install.licenseText || '';
  $('#pvCustomToggle').classList.toggle('hide', !install.customPanel);
  $('#pvVersion').classList.toggle('hide', !ui.showVersion);
  $('#pvVersion').textContent = `版本号 ${basics.version || '1.0.0'}`;

  $('#pvInstallingText').textContent = ui.installingText || '正在安装';
  const percent = previewState === 'installing' && simProgress > 0 ? Math.round(simProgress) : 43;
  $('.installing-percent').textContent = `${percent}%`;
  $('.installing-track i').style.width = `${percent}%`;
  $('.installing-stage').textContent = percent > 65 ? '正在创建快捷方式…' : percent > 35 ? '正在解压文件…' : '正在准备安装…';

  $('#pvFinishTitle').textContent = ui.finishTitle || '安装完成';
  $('#pvFinishDesc').textContent = ui.finishDesc || '';
  $('#pvFinishPrimary').textContent = ui.finishPrimary || '立即启动';
  $('#pvFinishSecondary').textContent = ui.finishSecondary || '打开安装目录';
  $('#pvFinishMeta').textContent = `版本 ${basics.version || '1.0.0'}${basics.publisher ? '  ·  ' + basics.publisher : ''}`;

  const isWelcome = previewState === 'welcome';
  installer.classList.toggle('state-installing', previewState === 'installing');
  installer.classList.toggle('state-finish', previewState === 'finish');
  installer.classList.toggle('state-license', previewState === 'license');
  installer.classList.toggle('expanded', isWelcome && expandedPreview && state.install.customPanel);

  const height = isWelcome && expandedPreview && state.install.customPanel ? 800 : 690;
  const sizeScale = getWindowScale();
  $('#designSize').textContent = `${Math.round(1080 * sizeScale)} × ${Math.round(height * sizeScale)}`;
  $('#filenamePreview').textContent = buildFileName();
  $('#stageHint').textContent = previewState === 'welcome'
    ? '可点击预览中的「自定义安装」、协议链接或直接体验安装流程'
    : previewState === 'license'
      ? '协议弹窗展示完整条款，可滚动阅读'
      : previewState === 'installing'
        ? '安装进度界面会显示解压、快捷方式与注册表写入状态'
        : '完成页提供启动程序与打开安装目录两个动作';
  fitPreview();
}

function fitPreview() {
  const canvas = $('#stageCanvas');
  const installer = $('#installer');
  const scaleWrap = $('#installerScale');
  const expanded = installer.classList.contains('expanded');
  const h = expanded ? 800 : 690;
  const rect = canvas.getBoundingClientRect();
  const availW = Math.max(320, rect.width - 56);
  const availH = Math.max(220, rect.height - 46);
  const baseScale = Math.min(availW / 1080, availH / h, 1.06);
  const scale = Math.min(baseScale * getWindowScale(), availW / 1080, availH / h, 1.06);
  installer.style.height = h + 'px';
  installer.style.transform = `scale(${scale})`;
  scaleWrap.style.width = Math.round(1080 * scale) + 'px';
  scaleWrap.style.height = Math.round(h * scale) + 'px';
}

function renderBuildPanel() {
  const src = state.build.sourceDir;
  $('#sourceName').textContent = src ? basename(src) : '选择程序目录';
  $('#sourcePath').textContent = src || '例如 dist、release 或游戏根目录';
  $('#sourceStats').textContent = stats ? `${stats.files} 个文件` : '';
  $('#outputName').textContent = state.build.outputDir ? basename(state.build.outputDir) : 'build';
  $('#outputPath').textContent = state.build.outputDir || '选择输出目录';
  $('#buildName').textContent = buildFileName();
  $('#buildScope').textContent = state.install.scope === 'all' ? '所有用户（UAC）' : '仅当前用户';
  const payloadLabels = { auto: '自动 · 超 1.8 GB 外置', embedded: '始终嵌入', external: '外置分卷' };
  $('#buildPayload').textContent = payloadLabels[state.build.payloadMode] || '自动';
  $('#buildSign').textContent = state.sign && state.sign.enabled ? '已启用 · SHA-256' : '未启用';
  $('#buildUpdate').textContent = state.update && state.update.enabled
    ? (state.update.baselineDir ? '已启用 · 含增量包' : '已启用 · 全量更新')
    : '未启用';
  $('#statFiles').textContent = stats ? stats.files : '—';
  $('#statSize').textContent = stats ? formatBytes(stats.bytes) : '—';
  const requiredMB = stats ? Math.max(1, Math.ceil(stats.bytes / 1048576)) : 0;
  $('#statRequired').textContent = stats ? `${requiredMB} MB` : '—';
  $('#pvSpace').textContent = `${Math.max(1, requiredMB)} MB / ${defaults.freeGB || 87.7} GB 可用`;
}

function updateBuildStats() {
  renderBuildPanel();
}

function syncImageThumbs() {
  const coverThumb = $('#coverThumb');
  if (coverData) { coverThumb.src = coverData; coverThumb.style.display = 'block'; }
  else { coverThumb.removeAttribute('src'); coverThumb.style.display = 'none'; }
  const logoThumb = $('#logoThumb');
  if (logoData) {
    logoThumb.src = logoData;
    logoThumb.classList.add('show');
    $('#logoEmpty').style.display = 'none';
  } else {
    logoThumb.removeAttribute('src');
    logoThumb.classList.remove('show');
    $('#logoEmpty').style.display = 'grid';
  }
}

function updateSwitches() {
  $$('[data-switch]').forEach((btn) => {
    const value = !!getByPath(state, btn.dataset.switch);
    btn.classList.toggle('on', value);
    btn.setAttribute('aria-checked', value ? 'true' : 'false');
  });
}

function updateColorLabels() {
  $('#accentText').textContent = (state.ui.accent || '').toUpperCase();
  $('#textColorText').textContent = (state.ui.textColor || '').toUpperCase();
  $('#dimText').textContent = `${Math.round((state.ui.coverDim || 0) * 100)}%`;
  $('#windowScaleText').textContent = `${Math.round(getWindowScale() * 100)}%`;
  $('#windowRadiusText').textContent = `${Number(state.ui.windowRadius ?? 10)}px`;
  $('#buttonRadiusText').textContent = `${Number(state.ui.buttonRadius ?? 4)}px`;
  $('#logoSizeText').textContent = `${Number(state.ui.logoSize ?? 42)}px`;
  $$('#accentSwatches button').forEach((b) => b.classList.toggle('active', b.dataset.color.toLowerCase() === (state.ui.accent || '').toLowerCase()));
  $$('#sizePresets button').forEach((b) => b.classList.toggle('active', Number(b.dataset.scale) === getWindowScale()));
  $$('#themePresets button').forEach((b) => {
    const theme = APPEARANCE_THEMES[b.dataset.theme];
    b.classList.toggle('active', !!theme && theme.accent.toLowerCase() === (state.ui.accent || '').toLowerCase());
  });
}

function syncInputs() {
  $$('[data-bind]').forEach((el) => {
    let value = getByPath(state, el.dataset.bind);
    if (el.type === 'range') {
      value = typeof value === 'number' ? value : 0;
      el.value = String(el.dataset.unit === 'px' ? Math.round(value) : Math.round(value * 100));
    } else if (el.type === 'color') {
      el.value = value || '#000000';
    } else if (el.type === 'checkbox') {
      el.checked = !!value;
    } else {
      el.value = value == null ? '' : value;
    }
  });
  $$('[data-switch]').forEach((btn) => btn.classList.toggle('on', !!getByPath(state, btn.dataset.switch)));
  $('#filenamePreview').textContent = buildFileName();
  updateColorLabels();
  syncImageThumbs();
}

/* ------------------------------------------------------------------ */
/* events                                                              */
/* ------------------------------------------------------------------ */
function bindEvents() {
  $$('[data-nav]').forEach((btn) => btn.addEventListener('click', () => setNav(btn.dataset.nav)));

  $$('[data-bind]').forEach((el) => {
    const handler = () => {
      let value = el.value;
      if (el.type === 'range') {
        value = el.dataset.unit === 'px' ? Number(value) : Number(value) / 100;
      }
      if (el.dataset.bind === 'ui.coverDim') value = Number(el.value) / 100;
      setByPath(state, el.dataset.bind, value);
      if (el.dataset.bind === 'install.scope') adjustScopeDir(value);
      if (el.dataset.bind === 'basics.slug' && /[^\w\u4e00-\u9fa5.-]/.test(value)) {
        el.value = slugify(value);
        state.basics.slug = el.value;
      }
      updateColorLabels();
      touch();
      renderBuildPanel();
      if (el.dataset.bind === 'install.scope') syncInputs();
    };
    el.addEventListener('input', handler);
    el.addEventListener('change', handler);
  });

  $$('[data-switch]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const path = btn.dataset.switch;
      const next = !getByPath(state, path);
      setByPath(state, path, next);
      btn.classList.toggle('on', next);
      btn.setAttribute('aria-checked', next ? 'true' : 'false');
      if (path === 'install.customPanel' && !next) expandedPreview = false;
      updateSwitches();
      touch();
    });
  });

  $$('#accentSwatches button').forEach((btn) => {
    btn.addEventListener('click', () => {
      state.ui.accent = btn.dataset.color;
      state.ui.textColor = state.ui.textColor;
      const input = $('[data-bind="ui.accent"]');
      input.value = btn.dataset.color;
      updateColorLabels();
      touch();
    });
  });

  $$('#themePresets button').forEach((btn) => {
    btn.addEventListener('click', () => {
      const theme = APPEARANCE_THEMES[btn.dataset.theme];
      if (!theme) return;
      Object.assign(state.ui, theme);
      syncInputs();
      touch();
      showToast(`已切换「${btn.querySelector('b').textContent}」外观`);
    });
  });

  $$('#sizePresets button').forEach((btn) => {
    btn.addEventListener('click', () => {
      const scale = Number(btn.dataset.scale);
      state.ui.windowScale = Number.isFinite(scale) ? scale : 1;
      syncInputs();
      touch();
    });
  });

  $$('[data-textcolor]').forEach((btn) => {
    btn.addEventListener('click', () => {
      state.ui.textColor = btn.dataset.textcolor;
      $('[data-bind="ui.textColor"]').value = btn.dataset.textcolor;
      updateColorLabels();
      touch();
    });
  });

  $$('.token').forEach((btn) => {
    btn.addEventListener('click', () => {
      const input = $('[data-bind="build.pattern"]');
      const token = btn.dataset.token;
      const start = input.selectionStart ?? input.value.length;
      const end = input.selectionEnd ?? input.value.length;
      input.value = input.value.slice(0, start) + token + input.value.slice(end);
      input.focus();
      input.setSelectionRange(start + token.length, start + token.length);
      state.build.pattern = input.value;
      touch();
    });
  });

  $$('[data-pick]').forEach((zone) => zone.addEventListener('click', () => pickImage(zone.dataset.pick)));
  $$('[data-action]').forEach((btn) => btn.addEventListener('click', () => handleAction(btn.dataset.action)));

  $('#btnRemoveLogo').addEventListener('click', () => {
    state.ui.logoPath = '';
    logoData = '';
    syncImageThumbs();
    renderPreview();
    touch();
  });

  $('#btnResetLicense').addEventListener('click', () => {
    state.install.licenseText = DEFAULT_EULA;
    syncInputs();
    renderPreview();
    touch();
    showToast('已恢复示例协议文本');
  });

  $('#previewTabs').addEventListener('click', (e) => {
    const btn = e.target.closest('button[data-state]');
    if (!btn) return;
    setPreviewState(btn.dataset.state);
  });

  $('#pvCustomToggle').addEventListener('click', () => {
    if (previewState !== 'welcome' || !state.install.customPanel) return;
    expandedPreview = !expandedPreview;
    renderPreview();
  });

  $('#pvLicenseLink').addEventListener('click', () => setPreviewState('license'));
  $('#pvCheckLicense').addEventListener('click', (e) => {
    e.preventDefault();
    licenseAcceptedPreview = !licenseAcceptedPreview;
    renderPreview();
  });
  $$('.lm-close, .lm-reject').forEach((b) => b.addEventListener('click', () => setPreviewState('welcome')));
  $('.lm-accept').addEventListener('click', () => {
    licenseAcceptedPreview = true;
    setPreviewState('welcome');
    showToast('已同意协议，可以开始安装');
  });

  $('#pvInstallBtn').addEventListener('click', startPreviewInstall);
  $('#pvFinishPrimary').addEventListener('click', () => showToast('在真实安装包中会启动已安装的程序'));
  $('#pvFinishSecondary').addEventListener('click', () => showToast('在真实安装包中会打开安装目录'));

  $('#btnBuildTop').addEventListener('click', () => { setNav('build'); startBuild(); });
  $('#btnBuild').addEventListener('click', startBuild);
  $('#btnClearLog').addEventListener('click', () => { $('#logBody').innerHTML = ''; });
  $('#btnOpenOutput').addEventListener('click', () => {
    if (lastBuild && lastBuild.exePath) api.showItem(lastBuild.exePath);
    else if (state.build.outputDir) api.openPath(state.build.outputDir);
  });

  $('#btnSave').addEventListener('click', saveProject);
  $('#btnOpen').addEventListener('click', openProject);
  $('#btnNew').addEventListener('click', async () => {
    if (!window.confirm('新建项目会清空当前编辑内容（不会删除已生成的安装包），是否继续？')) return;
    localStorage.removeItem(STORAGE_KEY);
    state = defaultProject();
    previewState = 'welcome';
    expandedPreview = false;
    licenseAcceptedPreview = false;
    await hydrateImages();
    await refreshStats();
    syncInputs();
    renderAll();
    fitPreview();
    markSaved('已新建项目');
    showToast('已新建演示项目');
  });
  $('#btnFit').addEventListener('click', fitPreview);
  $('#btnShortcuts').addEventListener('click', () => { $('#shortcutsModal').hidden = false; });
  $('#shortcutsModal').addEventListener('click', (e) => {
    if (e.target.id === 'shortcutsModal' || e.target.closest('.shortcut-card .btn')) $('#shortcutsModal').hidden = true;
  });

  $('#winMin').addEventListener('click', () => api.windowControl('min'));
  $('#winMax').addEventListener('click', () => api.windowControl('max'));
  $('#winClose').addEventListener('click', () => api.windowControl('close'));

  $('#recentList').addEventListener('click', (e) => {
    const btn = e.target.closest('button[data-open]');
    if (btn) api.showItem(btn.dataset.open);
  });

  window.addEventListener('resize', fitPreview);
  document.addEventListener('keydown', (e) => {
    if (e.ctrlKey && e.key.toLowerCase() === 's') { e.preventDefault(); saveProject(); }
    if (e.ctrlKey && e.key.toLowerCase() === 'b') { e.preventDefault(); setNav('build'); startBuild(); }
    if (!e.ctrlKey && !['INPUT', 'TEXTAREA', 'SELECT'].includes(document.activeElement.tagName)) {
      if (['1', '2', '3', '4'].includes(e.key)) {
        setPreviewState(['welcome', 'license', 'installing', 'finish'][Number(e.key) - 1]);
      }
      if (e.key === 'Escape') {
        $('#shortcutsModal').hidden = true;
        if (previewState === 'license') setPreviewState('welcome');
      }
    }
  });

  $('.installing-cancel').addEventListener('click', () => { setPreviewState('welcome'); showToast('预览已取消，真实安装会清理已写入的文件'); });
}

function adjustScopeDir(scope) {
  const programFiles = defaults.programFiles || 'C:\\Program Files';
  const local = '%LOCALAPPDATA%\\Programs';
  const dir = state.install.dir || '';
  const folder = basename(dir) || slugify(state.basics.slug || state.basics.product);
  if (scope === 'all' && /^%LOCALAPPDATA%/i.test(dir)) {
    state.install.dir = `%PROGRAMFILES%\\${folder}`;
  } else if (scope === 'user' && /^%PROGRAMFILES%/i.test(dir)) {
    state.install.dir = `${local}\\${folder}`;
  } else if (!dir) {
    state.install.dir = scope === 'all' ? `%PROGRAMFILES%\\${folder}` : `${local}\\${folder}`;
  }
  $('[data-bind="install.dir"]').value = state.install.dir;
}

function setNav(key) {
  currentNav = key;
  $$('[data-nav]').forEach((b) => b.classList.toggle('active', b.dataset.nav === key));
  $$('.pane').forEach((p) => p.classList.toggle('active', p.dataset.pane === key));
  const sec = SECTIONS[key];
  $('#sectionEyebrow').textContent = sec.eyebrow;
  $('#sectionTitle').textContent = sec.title;
  $('#sectionDesc').textContent = sec.desc;
  $('#configBody').scrollTop = 0;
}

function setPreviewState(next) {
  previewState = next;
  clearInterval(simTimer);
  simTimer = null;
  simProgress = 0;
  if (next !== 'welcome') expandedPreview = false;
  $$('#previewTabs button').forEach((b) => b.classList.toggle('active', b.dataset.state === next));
  renderPreview();
}

async function pickImage(kind) {
  const res = await api.pickImage(kind);
  if (!res) return;
  if (kind === 'cover') {
    state.ui.coverPath = res.path;
    coverData = res.dataUrl;
    syncAmbient();
  } else {
    state.ui.logoPath = res.path;
    logoData = res.dataUrl;
  }
  syncImageThumbs();
  touch();
  showToast(kind === 'cover' ? '封面已更新' : '品牌标志已更新');
}

async function handleAction(action) {
  if (action === 'browse-install') {
    const dir = await api.pickFolder({ title: '选择默认安装目录', defaultPath: resolvePath(state.install.dir) });
    if (dir) {
      state.install.dir = dir;
      $('[data-bind="install.dir"]').value = dir;
      touch();
    }
  }
  if (action === 'browse-source') {
    const dir = await api.pickFolder({ title: '选择需要打包的程序目录', defaultPath: state.build.sourceDir });
    if (dir) {
      state.build.sourceDir = dir;
      await refreshStats();
      renderBuildPanel();
      touch();
    }
  }
  if (action === 'browse-output') {
    const dir = await api.pickFolder({ title: '选择安装包输出目录', defaultPath: state.build.outputDir || defaults.outputDir });
    if (dir) {
      state.build.outputDir = dir;
      renderBuildPanel();
      touch();
    }
  }
  if (action === 'browse-icon') {
    const res = await api.pickIcon();
    if (res) {
      state.build.iconPath = res.path;
      $('[data-bind="build.iconPath"]').value = res.path;
      touch();
    }
  }
  if (action === 'browse-pfx') {
    const res = await api.pickFile({ title: '选择代码签名证书', filters: [{ name: 'PFX 证书', extensions: ['pfx'] }] });
    if (res) {
      state.sign.pfxPath = res.path;
      $('[data-bind="sign.pfxPath"]').value = res.path;
      touch();
    }
  }
  if (action === 'browse-baseline') {
    const dir = await api.pickFolder({ title: '选择上一版本的程序目录', defaultPath: state.update.baselineDir || state.build.sourceDir });
    if (dir) {
      state.update.baselineDir = dir;
      $('[data-bind="update.baselineDir"]').value = dir;
      renderBuildPanel();
      touch();
    }
  }
}

/* ------------------------------------------------------------------ */
/* preview install                                                     */
/* ------------------------------------------------------------------ */
function startPreviewInstall() {
  if (state.install.licenseEnabled && !licenseAcceptedPreview) {
    showToast('请先在预览中勾选「我已阅读并认可」');
    return;
  }
  previewState = 'installing';
  simProgress = 3;
  $$('#previewTabs button').forEach((b) => b.classList.toggle('active', b.dataset.state === 'installing'));
  renderPreview();
  clearInterval(simTimer);
  simTimer = setInterval(() => {
    simProgress = Math.min(100, simProgress + 4 + Math.random() * 7);
    renderPreview();
    if (simProgress >= 100) {
      clearInterval(simTimer);
      simTimer = null;
      setTimeout(() => {
        previewState = 'finish';
        $$('#previewTabs button').forEach((b) => b.classList.toggle('active', b.dataset.state === 'finish'));
        renderPreview();
      }, 420);
    }
  }, 90);
}

/* ------------------------------------------------------------------ */
/* build                                                               */
/* ------------------------------------------------------------------ */
function appendLog(line, cls) {
  const panel = $('#logPanel');
  panel.hidden = false;
  const body = $('#logBody');
  const div = document.createElement('div');
  div.textContent = line;
  if (cls) div.classList.add(cls);
  else if (/成功|完成/.test(line)) div.classList.add('ok');
  else if (/失败|error|错误/i.test(line)) div.classList.add('err');
  body.appendChild(div);
  body.scrollTop = body.scrollHeight;
}

async function startBuild() {
  if (!state.build.sourceDir) { showToast('请先选择程序文件目录'); setNav('build'); return; }
  if (!coverData && !state.ui.coverPath) { showToast('请先上传安装界面封面图'); setNav('visual'); return; }
  if (!state.basics.product) { showToast('请填写产品名称'); setNav('basics'); return; }
  if (state.sign && state.sign.enabled && !state.sign.pfxPath) { showToast('请选择用于签名的 .pfx 证书'); setNav('build'); return; }
  if (state.update && state.update.enabled && !state.update.feedUrl) { showToast('请填写更新清单地址'); setNav('build'); return; }

  const signPassword = $('#signPassword') ? $('#signPassword').value : '';

  const btn = $('#btnBuild');
  const topBtn = $('#btnBuildTop');
  btn.disabled = true;
  topBtn.disabled = true;
  btn.querySelector('span').textContent = '正在生成…';
  $('#buildResult').hidden = true;
  $('#logBody').innerHTML = '';
  $('#logPanel').hidden = false;
  appendLog('开始生成安装包…');

  try {
    const res = await api.build(JSON.parse(JSON.stringify(state)), { signPassword });
    lastBuild = res;
    appendLog(`安装需要 ${res.requiredMB} MB`, 'ok');
    $('#resultName').textContent = res.fileName;
    const extras = [];
    if (res.parts && res.parts.length) extras.push(`${res.parts.length} 个分卷`);
    if (res.patch) extras.push('已生成增量包');
    if (res.updatePath) extras.push('latest.json');
    if (state.sign && state.sign.enabled) extras.push('已签名');
    $('#resultMeta').textContent = `${(res.size / 1024 / 1024).toFixed(1)} MB · 用时 ${(res.durationMs / 1000).toFixed(1)} 秒${extras.length ? ' · ' + extras.join(' · ') : ''}`;
    $('#buildResult').hidden = false;
    $('#buildResult').scrollIntoView({ block: 'nearest', behavior: 'smooth' });
    recent = recent.filter((item) => item.path !== res.exePath);
    recent.unshift({
      name: res.fileName,
      path: res.exePath,
      size: res.size,
      date: new Date().toLocaleString('zh-CN', { hour12: false })
    });
    recent = recent.slice(0, 6);
    localStorage.setItem(RECENT_KEY, JSON.stringify(recent));
    renderRecent();
    showToast('安装包已生成');
  } catch (err) {
    const msg = String(err && err.message ? err.message : err);
    appendLog(msg, 'err');
    showToast('生成失败，请查看构建日志');
    $('#buildResult').hidden = true;
  } finally {
    btn.disabled = false;
    topBtn.disabled = false;
    btn.querySelector('span').textContent = '生成安装包';
  }
}

function renderRecent() {
  const list = $('#recentList');
  if (!recent.length) {
    list.innerHTML = '<p class="empty-text">还没有生成记录</p>';
    return;
  }
  list.innerHTML = '';
  recent.forEach((item) => {
    const row = document.createElement('div');
    row.className = 'recent-item';
    row.innerHTML = `
      <span class="ri-icon"><svg viewBox="0 0 20 20"><path d="M3 5.5h5l1.5 1.7h7.5v8.3H3V5.5Z"/><path d="m3 8 7 3.4L17 8"/></svg></span>
      <div class="ri-copy"><b></b><span></span></div>
      <button data-open="">打开</button>`;
    row.querySelector('b').textContent = item.name;
    row.querySelector('span:last-child').textContent = `${(item.size / 1024 / 1024).toFixed(1)} MB · ${item.date}`;
    row.querySelector('button').dataset.open = item.path;
    list.appendChild(row);
  });
}

/* ------------------------------------------------------------------ */
/* project io                                                          */
/* ------------------------------------------------------------------ */
async function saveProject() {
  try {
    const res = await api.saveProject(JSON.parse(JSON.stringify(state)), slugify(state.basics.slug || state.basics.product));
    if (res && res.path) {
      markSaved(`已保存 · ${basename(res.path)}`);
      showToast('项目已保存');
    }
  } catch (e) {
    showToast('保存失败：' + (e.message || e));
  }
}

async function openProject() {
  try {
    const res = await api.openProject();
    if (!res || !res.project) return;
    state = deepMerge(defaultProject(), res.project);
    licenseAcceptedPreview = false;
    expandedPreview = false;
    previewState = 'welcome';
    await hydrateImages();
    await refreshStats();
    syncInputs();
    renderAll();
    fitPreview();
    markSaved(`已打开 · ${basename(res.path)}`);
    showToast('项目已载入');
  } catch (e) {
    showToast('打开失败：' + (e.message || e));
  }
}

/* ------------------------------------------------------------------ */
init().catch((e) => {
  console.error(e);
  showToast('初始化失败：' + (e.message || e));
});
