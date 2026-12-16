'use strict';

const fs = require('fs');
const path = require('path');
const os = require('os');
const crypto = require('crypto');
const { spawnSync } = require('child_process');
const { zipDirectory } = require('./zip64');
const { dirStats } = require('./fsutil');

const ROOT = path.join(__dirname, '..');
const TEMPLATES = path.join(ROOT, 'templates');
const ASSETS = path.join(ROOT, 'assets');

function cscPath() {
  const candidates = [
    'C:\\Windows\\Microsoft.NET\\Framework64\\v4.0.30319\\csc.exe',
    'C:\\Windows\\Microsoft.NET\\Framework\\v4.0.30319\\csc.exe'
  ];
  for (const c of candidates) if (fs.existsSync(c)) return c;
  throw new Error('未找到 .NET Framework 编译器 csc.exe，无法生成安装包。');
}

function slugify(value, fallback) {
  const s = String(value || '')
    .toLowerCase()
    .replace(/[^\w\u4e00-\u9fa5.-]+/g, '_')
    .replace(/_+/g, '_')
    .replace(/^_|_$/g, '');
  return s || fallback || 'app';
}

function stamp(date) {
  const p = (n) => String(n).padStart(2, '0');
  return {
    date: `${date.getFullYear()}_${p(date.getMonth() + 1)}_${p(date.getDate())}`,
    time: `${p(date.getHours())}_${p(date.getMinutes())}_${p(date.getSeconds())}`
  };
}

function buildFileName(pattern, project) {
  const now = stamp(new Date());
  const tokens = {
    date: now.date,
    time: now.time,
    slug: slugify(project.basics.slug || project.basics.product),
    version: String(project.basics.version || '1.0.0').replace(/[^\w.-]+/g, '_'),
    publisher: slugify(project.basics.publisher),
    product: String(project.basics.product || 'App').replace(/[\\/:*?"<>|]+/g, '_')
  };
  let name = String(pattern || '{date}_{slug}_{version}_{publisher}_setup').replace(/\{(\w+)\}/g, (m, key) =>
    Object.prototype.hasOwnProperty.call(tokens, key) ? tokens[key] : m
  );
  name = name.replace(/[\\/:*?"<>|\u0000-\u001f]+/g, '_').replace(/\s+/g, '_').replace(/_+/g, '_');
  if (!/\.exe$/i.test(name)) name += '.exe';
  return name;
}

function execCsc(args, label) {
  const res = spawnSync(cscPath(), args, { encoding: 'utf8', windowsHide: true, maxBuffer: 16 * 1024 * 1024 });
  if (res.status !== 0) {
    const detail = ((res.stdout || '') + '\n' + (res.stderr || '')).trim();
    throw new Error(`${label}编译失败（csc 退出码 ${res.status}）\n${detail.slice(0, 4000)}`);
  }
  return res.stdout || '';
}

function writeManifest(target, level) {
  const tpl = fs.readFileSync(path.join(TEMPLATES, 'app.manifest.tpl'), 'utf8');
  fs.writeFileSync(target, tpl.replace(/\{\{LEVEL\}\}/g, level), 'utf8');
}

function findSignTool() {
  const direct = spawnSync('where.exe', ['signtool.exe'], { encoding: 'utf8', windowsHide: true });
  if (direct.status === 0) {
    const line = String(direct.stdout || '').split(/\r?\n/).map((s) => s.trim()).filter(Boolean)[0];
    if (line && fs.existsSync(line)) return line;
  }
  const roots = [
    'C:\\Program Files (x86)\\Windows Kits\\10\\bin',
    'C:\\Program Files\\Windows Kits\\10\\bin'
  ];
  const found = [];
  for (const root of roots) {
    if (!fs.existsSync(root)) continue;
    for (const ver of fs.readdirSync(root)) {
      for (const arch of ['x64', 'x86', 'arm64']) {
        const p = path.join(root, ver, arch, 'signtool.exe');
        if (fs.existsSync(p)) found.push(p);
      }
    }
  }
  found.sort().reverse();
  return found[0] || null;
}

function createSigner(project, password, log) {
  const sign = project.sign || {};
  if (!sign.enabled) return { enabled: false, async sign() {} };
  const pfx = sign.pfxPath;
  if (!pfx || !fs.existsSync(pfx)) throw new Error('代码签名已启用，但没有找到 .pfx 证书文件。');
  const tool = findSignTool();
  const timestamp = String(sign.timestampUrl || '').trim();
  const product = String((project.basics && project.basics.product) || '应用程序');
  log(tool ? '已检测到 SignTool，构建后将进行代码签名。' : '未检测到 SignTool，将使用 Windows 内置 Authenticode 签名（建议安装 Windows SDK）。');
  return {
    enabled: true,
    async sign(file, label) {
      log(`正在签名${label}…`);
      if (tool) {
        const args = ['sign', '/fd', 'SHA256', '/f', pfx];
        if (password) args.push('/p', password);
        if (timestamp) args.push('/tr', timestamp, '/td', 'SHA256');
        args.push('/d', product, file);
        const res = spawnSync(tool, args, { encoding: 'utf8', windowsHide: true, maxBuffer: 16 * 1024 * 1024 });
        if (res.status !== 0) {
          const detail = ((res.stdout || '') + '\n' + (res.stderr || '')).trim();
          throw new Error(`SignTool 签名失败（${label}）\n${detail.slice(0, 3000)}`);
        }
      } else {
        const script = [
          '$ErrorActionPreference = "Stop"',
          '$env:PSModulePath = "$env:SystemRoot\\System32\\WindowsPowerShell\\v1.0\\Modules"',
          'Import-Module "$env:SystemRoot\\System32\\WindowsPowerShell\\v1.0\\Modules\\Microsoft.PowerShell.Security\\Microsoft.PowerShell.Security.psd1" -Force',
          '$cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($env:IS_PFX, $env:IS_PFX_PASS)',
          '$args = @{ FilePath = $env:IS_FILE; Certificate = $cert; HashAlgorithm = "SHA256" }',
          'if ($env:IS_TS) { $args.TimestampServer = $env:IS_TS }',
          '$sig = Set-AuthenticodeSignature @args',
          'if ($sig.Status -eq "NotSigned") { throw $sig.StatusMessage }',
          'Write-Output $sig.Status'
        ].join('; ');
        const res = spawnSync('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', script], {
          encoding: 'utf8',
          windowsHide: true,
          env: { ...process.env, IS_PFX: pfx, IS_PFX_PASS: password || '', IS_TS: timestamp, IS_FILE: file },
          maxBuffer: 16 * 1024 * 1024
        });
        if (res.status !== 0) {
          const detail = ((res.stdout || '') + '\n' + (res.stderr || '')).trim();
          throw new Error(`Authenticode 签名失败（${label}）\n${detail.slice(0, 3000)}`);
        }
      }
      log(`${label}签名完成`);
    }
  };
}

function sha256File(file) {
  return new Promise((resolve, reject) => {
    const hash = crypto.createHash('sha256');
    const stream = fs.createReadStream(file);
    stream.on('data', (chunk) => hash.update(chunk));
    stream.on('error', reject);
    stream.on('end', () => resolve(hash.digest('hex')));
  });
}

function collectFileMap(root) {
  const map = new Map();
  const walk = (dir, rel) => {
    for (const item of fs.readdirSync(dir, { withFileTypes: true })) {
      const abs = path.join(dir, item.name);
      const relPath = rel ? rel + '/' + item.name : item.name;
      if (item.isDirectory()) walk(abs, relPath);
      else if (item.isFile()) map.set(relPath.replace(/\\/g, '/'), abs);
    }
  };
  walk(root, '');
  return map;
}

async function splitFile(file, basePath, partSize) {
  const total = fs.statSync(file).size;
  const count = Math.max(1, Math.ceil(total / partSize));
  const parts = [];
  const input = fs.createReadStream(file, { highWaterMark: 8 * 1024 * 1024 });
  let index = 0;
  let written = 0;
  let hash = null;
  let out = null;
  const open = () => {
    const partPath = `${basePath}.${String(index + 1).padStart(3, '0')}`;
    out = fs.createWriteStream(partPath);
    hash = crypto.createHash('sha256');
    written = 0;
    parts[index] = { path: partPath, name: path.basename(partPath), size: 0, sha256: '' };
  };
  open();
  for await (const chunk of input) {
    let offset = 0;
    while (offset < chunk.length) {
      const room = partSize - written;
      const take = Math.min(room, chunk.length - offset);
      const slice = chunk.subarray(offset, offset + take);
      await new Promise((resolve) => {
        if (out.write(slice)) resolve();
        else out.once('drain', resolve);
      });
      hash.update(slice);
      written += take;
      offset += take;
      if (written >= partSize && (offset < chunk.length || index < count - 1)) {
        await new Promise((resolve) => out.end(resolve));
        parts[index].size = written;
        parts[index].sha256 = hash.digest('hex');
        index++;
        open();
      }
    }
  }
  await new Promise((resolve) => out.end(resolve));
  parts[index].size = written;
  parts[index].sha256 = hash.digest('hex');
  return parts.filter(Boolean);
}

async function makePatch(sourceDir, baselineDir, stage, project, baseName) {
  const fromVersion = (project.update && project.update.fromVersion) || '';
  if (!fromVersion) throw new Error('启用增量更新时需要填写「基线版本」。');
  const current = collectFileMap(sourceDir);
  const baseline = collectFileMap(baselineDir);
  const patchRoot = path.join(stage, 'patch');
  fs.mkdirSync(patchRoot, { recursive: true });
  const changed = [];
  const deleted = [];
  for (const [rel, abs] of current) {
    const old = baseline.get(rel);
    if (!old || (await sha256File(abs)) !== (await sha256File(old))) {
      const target = path.join(patchRoot, rel);
      fs.mkdirSync(path.dirname(target), { recursive: true });
      fs.copyFileSync(abs, target);
      changed.push(rel);
    }
  }
  for (const rel of baseline.keys()) if (!current.has(rel)) deleted.push(rel);
  fs.writeFileSync(path.join(patchRoot, '_patch.json'), JSON.stringify({
    fromVersion,
    toVersion: String(project.basics.version || '1.0.0'),
    delete: deleted,
    changed: changed.length
  }, null, 2), 'utf8');
  const patchPath = path.join(stage, 'patch.zip');
  const zip = await require('./zip64').zipDirectory(patchRoot, patchPath);
  const finalPath = path.join(path.dirname(baseName), path.basename(baseName) + '.patch.zip');
  fs.copyFileSync(patchPath, finalPath);
  return {
    path: finalPath,
    name: path.basename(finalPath),
    size: fs.statSync(finalPath).size,
    sha256: await sha256File(finalPath),
    fromVersion,
    changed: changed.length,
    deleted: deleted.length
  };
}

function buildConfig(project, requiredMB, extra = {}) {
  const b = project.basics || {};
  const ui = project.ui || {};
  const install = project.install || {};
  const options = install.options || {};
  const update = project.update || {};
  return {
    product: b.product || '我的应用',
    slug: slugify(b.slug || b.product),
    tagline: b.tagline || '',
    version: b.version || '1.0.0',
    publisher: b.publisher || '',
    exeName: b.exeName || 'app.exe',
    installDir: install.dir || '%LOCALAPPDATA%\\Programs\\App',
    scope: install.scope === 'all' ? 'all' : 'user',
    requiredMB: Math.max(1, requiredMB),
    accent: ui.accent || '#D9B878',
    textColor: ui.textColor || '#F4F1EA',
    panelColor: ui.panelColor || '#101115',
    windowScale: typeof ui.windowScale === 'number' ? ui.windowScale : 1,
    windowRadius: typeof ui.windowRadius === 'number' ? ui.windowRadius : 10,
    buttonRadius: typeof ui.buttonRadius === 'number' ? ui.buttonRadius : 4,
    logoSize: typeof ui.logoSize === 'number' ? ui.logoSize : 42,
    coverDim: typeof ui.coverDim === 'number' ? ui.coverDim : 0.22,
    font: ui.font || 'Microsoft YaHei UI',
    licenseEnabled: install.licenseEnabled !== false,
    licenseTitle: install.licenseTitle || '用户协议与隐私政策',
    licensePrefix: install.licensePrefix || '我已阅读并认可',
    licenseText: install.licenseText || '',
    buttonText: ui.buttonText || '立即安装',
    installingText: ui.installingText || '正在安装',
    finishTitle: ui.finishTitle || '安装完成',
    finishDesc: ui.finishDesc || '感谢使用，祝你使用愉快。',
    finishPrimary: ui.finishPrimary || '立即启动',
    finishSecondary: ui.finishSecondary || '打开安装目录',
    windowTitle: `${b.product || '我的应用'} 安装程序`,
    showVersion: ui.showVersion !== false,
    showPath: install.showPath !== false,
    pathLabel: install.pathLabel || '安装路径：',
    customPanel: install.customPanel !== false,
    optDesktopLabel: options.desktopLabel || '创建桌面快捷方式',
    optQuickLabel: options.quickLabel || '添加到快速启动栏',
    optStartLabel: options.startLabel || '创建开始菜单项',
    optAutoLabel: options.autoLabel || '开机自动启动',
    optDesktop: options.desktop !== false,
    optQuick: options.quick === true,
    optStart: options.start !== false,
    optAuto: options.auto === true,
    payloadExternal: extra.payloadExternal === true,
    payloadParts: extra.payloadParts || 0,
    updateEnabled: update.enabled === true,
    updateFeedUrl: update.feedUrl || '',
    updateNotes: update.notes || '',
    updateChannel: update.channel || 'stable',
    updateMandatory: update.mandatory === true
  };
}

/**
 * Build a real Windows setup executable from the project model.
 * @param {object} project
 * @param {(line:string)=>void} onLog
 */
async function buildInstaller(project, onLog, options = {}) {
  const log = (line) => { if (typeof onLog === 'function') onLog(line); };
  const started = Date.now();

  const sourceDir = project.build && project.build.sourceDir;
  if (!sourceDir || !fs.existsSync(sourceDir)) throw new Error('请选择有效的程序文件目录。');
  const stats = dirStats(sourceDir);
  if (stats.files === 0) throw new Error('程序目录为空，请先放入需要打包的文件。');
  const requiredMB = Math.max(1, Math.ceil(stats.bytes / 1024 / 1024));

  const outputDir = (project.build && project.build.outputDir) || path.join(ROOT, 'build');
  fs.mkdirSync(outputDir, { recursive: true });
  const fileName = buildFileName(project.build && project.build.pattern, project);
  const finalPath = path.join(outputDir, fileName);
  const outputBase = path.join(outputDir, fileName.replace(/\.exe$/i, ''));

  const stage = path.join(os.tmpdir(), 'installer-studio', 'build-' + Date.now());
  fs.mkdirSync(stage, { recursive: true });
  log(`源文件 ${stats.files} 个，共 ${(stats.bytes / 1024 / 1024).toFixed(1)} MB`);

  const coverSrc = project.ui && project.ui.coverPath;
  if (!coverSrc || !fs.existsSync(coverSrc)) throw new Error('缺少安装界面封面图。');
  const coverPath = path.join(stage, 'cover.png');
  fs.copyFileSync(coverSrc, coverPath);

  let logoPath = null;
  if (project.ui && project.ui.logoPath && fs.existsSync(project.ui.logoPath)) {
    logoPath = path.join(stage, 'logo.png');
    fs.copyFileSync(project.ui.logoPath, logoPath);
  }

  let iconPath = project.build && project.build.iconPath;
  if (!iconPath || !fs.existsSync(iconPath) || !/\.ico$/i.test(iconPath)) {
    iconPath = path.join(ASSETS, 'icon.ico');
  }
  if (!fs.existsSync(iconPath)) throw new Error('缺少安装包图标（icon.ico）。');

  log('正在压缩程序文件…');
  const zip = await zipDirectory(sourceDir, path.join(stage, 'payload.zip'));
  log(`压缩完成 ${(zip.zipBytes / 1024 / 1024).toFixed(1)} MB${zip.zip64 ? ' · ZIP64' : ''}`);

  const payloadMode = (project.build && project.build.payloadMode) || 'auto';
  const external = payloadMode === 'external' || (payloadMode === 'auto' && zip.zipBytes >= 1.8 * 1024 * 1024 * 1024);
  let parts = [];
  if (external) {
    const partMB = Math.max(0.1, Number(project.build && project.build.partSizeMB) || 1024);
    for (const f of fs.readdirSync(outputDir)) {
      if (f.startsWith(path.basename(outputBase) + '.payload.')) fs.unlinkSync(path.join(outputDir, f));
    }
    log(`压缩包超过内置阈值，按 ${partMB} MB 生成外置分卷…`);
    parts = await splitFile(zip.path, outputBase + '.payload', Math.floor(partMB * 1024 * 1024));
    log(`已生成 ${parts.length} 个外置分卷，分发时需与 setup.exe 放在同一目录。`);
  }

  const config = buildConfig(project, requiredMB, { payloadExternal: external, payloadParts: parts.length });
  const configPath = path.join(stage, 'installer.json');
  fs.writeFileSync(configPath, JSON.stringify(config, null, 2), 'utf8');

  const level = config.scope === 'all' ? 'requireAdministrator' : 'asInvoker';
  const manifestPath = path.join(stage, 'app.manifest');
  writeManifest(manifestPath, level);

  const signer = createSigner(project, options.signPassword || '', log);
  const frameworkRefs = [
    '/r:System.dll',
    '/r:System.Core.dll',
    '/r:System.Windows.Forms.dll',
    '/r:System.Drawing.dll'
  ];

  // 1. Uninstaller
  log('正在编译卸载程序…');
  const uninstallerPath = path.join(stage, 'uninstall.exe');
  const uniCs = path.join(stage, 'Uninstaller.cs');
  fs.writeFileSync(uniCs, fs.readFileSync(path.join(TEMPLATES, 'Uninstaller.cs.tpl'), 'utf8'), 'utf8');
  execCsc([
    '/nologo', '/target:winexe', '/platform:anycpu', '/optimize+', '/codepage:65001',
    `/win32icon:${iconPath}`, `/win32manifest:${manifestPath}`,
    ...frameworkRefs, '/r:System.Web.Extensions.dll', '/r:Microsoft.CSharp.dll',
    `/resource:${configPath},installer.json`,
    `/out:${uninstallerPath}`, uniCs
  ], '卸载程序');
  await signer.sign(uninstallerPath, '卸载程序');

  // 2. Updater (only when auto-update is enabled)
  let updaterPath = null;
  if (config.updateEnabled) {
    log('正在编译更新程序…');
    updaterPath = path.join(stage, 'updater.exe');
    const updCs = path.join(stage, 'Updater.cs');
    fs.writeFileSync(updCs, fs.readFileSync(path.join(TEMPLATES, 'Updater.cs.tpl'), 'utf8'), 'utf8');
    execCsc([
      '/nologo', '/target:winexe', '/platform:anycpu', '/optimize+', '/codepage:65001',
      `/win32icon:${iconPath}`, `/win32manifest:${manifestPath}`,
      ...frameworkRefs,
      '/r:System.IO.Compression.dll', '/r:System.IO.Compression.FileSystem.dll',
      '/r:System.Web.Extensions.dll', '/r:Microsoft.CSharp.dll',
      `/resource:${configPath},installer.json`,
      `/out:${updaterPath}`, updCs
    ], '更新程序');
    await signer.sign(updaterPath, '更新程序');
  }

  // 3. Installer
  log('正在编译安装程序…');
  const installerPath = path.join(stage, 'setup.exe');
  const instCs = path.join(stage, 'Installer.cs');
  fs.writeFileSync(instCs, fs.readFileSync(path.join(TEMPLATES, 'Installer.cs.tpl'), 'utf8'), 'utf8');
  const resources = [
    `/resource:${configPath},installer.json`,
    `/resource:${coverPath},cover.png`,
    `/resource:${uninstallerPath},uninstall.exe`
  ];
  if (!external) resources.push(`/resource:${zip.path},payload.zip`);
  if (logoPath) resources.push(`/resource:${logoPath},logo.png`);
  if (updaterPath) resources.push(`/resource:${updaterPath},updater.exe`);
  execCsc([
    '/nologo', '/target:winexe', '/platform:anycpu', '/optimize+', '/codepage:65001',
    `/win32icon:${iconPath}`, `/win32manifest:${manifestPath}`,
    ...frameworkRefs,
    '/r:System.IO.Compression.dll', '/r:System.IO.Compression.FileSystem.dll',
    '/r:System.Web.Extensions.dll', '/r:Microsoft.CSharp.dll',
    ...resources,
    `/out:${installerPath}`, instCs
  ], '安装程序');

  fs.copyFileSync(installerPath, finalPath);
  await signer.sign(finalPath, '安装包');
  const size = fs.statSync(finalPath).size;

  let updatePath = null;
  let patch = null;
  if (config.updateEnabled) {
    const baselineDir = project.update && project.update.baselineDir;
    if (baselineDir && project.update.patch !== false) {
      if (!fs.existsSync(baselineDir)) throw new Error('增量基线的程序目录不存在，请重新选择上一版本的 payload 目录。');
      log('正在对比基线并生成文件级增量包…');
      patch = await makePatch(sourceDir, baselineDir, stage, project, outputBase);
      log(`增量包：${patch.changed} 个变更文件，${patch.deleted} 个删除，${(patch.size / 1024 / 1024).toFixed(1)} MB`);
    } else {
      log('未设置增量基线，更新时将使用全量安装包。');
    }
    const manifest = {
      schema: 1,
      product: config.product,
      slug: config.slug,
      version: config.version,
      channel: config.updateChannel,
      publishedAt: new Date().toISOString(),
      notes: config.updateNotes,
      mandatory: !!(project.update && project.update.mandatory),
      setup: { name: fileName, size, sha256: await sha256File(finalPath) },
      parts: parts.map((p) => ({ name: p.name, size: p.size, sha256: p.sha256 })),
      patch: patch ? {
        name: patch.name,
        size: patch.size,
        sha256: patch.sha256,
        fromVersion: patch.fromVersion
      } : null
    };
    updatePath = path.join(outputDir, 'latest.json');
    fs.writeFileSync(updatePath, JSON.stringify(manifest, null, 2), 'utf8');
    log(`更新清单已生成：${path.basename(updatePath)}${config.updateFeedUrl ? '' : '（尚未填写更新地址）'}`);
  }

  log('安装包生成成功');
  log(`体积 ${(size / 1024 / 1024).toFixed(1)} MB · 用时 ${((Date.now() - started) / 1000).toFixed(1)} 秒`);

  try { fs.rmSync(stage, { recursive: true, force: true }); } catch { /* ignore */ }

  return {
    ok: true,
    exePath: finalPath,
    fileName,
    size,
    requiredMB,
    payloadFiles: stats.files,
    payloadBytes: stats.bytes,
    durationMs: Date.now() - started,
    outputDir,
    external,
    parts,
    updatePath,
    patch,
    zip64: zip.zip64
  };
}

module.exports = { buildInstaller, buildFileName, buildConfig };
