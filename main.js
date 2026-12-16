'use strict';

const { app, BrowserWindow, ipcMain, dialog, shell, screen } = require('electron');
const path = require('path');
const fs = require('fs');
const os = require('os');
const { buildInstaller } = require('./lib/build');
const { dirStats } = require('./lib/fsutil');

const ROOT = __dirname;
const ASSETS = path.join(ROOT, 'assets');
let WORKSPACE = ROOT;
let win = null;

const MIME = {
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.gif': 'image/gif',
  '.bmp': 'image/bmp',
  '.ico': 'image/x-icon'
};

function dataUrl(file) {
  try {
    const ext = path.extname(file).toLowerCase();
    const mime = MIME[ext] || 'application/octet-stream';
    return `data:${mime};base64,${fs.readFileSync(file).toString('base64')}`;
  } catch {
    return null;
  }
}

function freeGB(dir) {
  try {
    const s = fs.statfsSync(dir || os.homedir());
    return Math.round((s.bavail * s.bsize / 1024 ** 3) * 10) / 10;
  } catch {
    return 0;
  }
}

function copyFileIfMissing(from, to) {
  if (!fs.existsSync(to)) fs.writeFileSync(to, fs.readFileSync(from));
}

function copyDirContents(from, to) {
  fs.mkdirSync(to, { recursive: true });
  for (const entry of fs.readdirSync(from, { withFileTypes: true })) {
    const source = path.join(from, entry.name);
    const target = path.join(to, entry.name);
    if (entry.isDirectory()) copyDirContents(source, target);
    else if (!fs.existsSync(target)) fs.writeFileSync(target, fs.readFileSync(source));
  }
}

function prepareWorkspace() {
  if (!app.isPackaged) return;
  const base = path.join(app.getPath('userData'), 'workspace');
  const assetsDir = path.join(base, 'assets');
  fs.mkdirSync(assetsDir, { recursive: true });
  fs.mkdirSync(path.join(base, 'build'), { recursive: true });
  fs.mkdirSync(path.join(base, 'projects'), { recursive: true });
  fs.mkdirSync(path.join(base, 'demo'), { recursive: true });

  for (const name of ['icon.ico', 'demo-cover.jpg', 'demo-logo.png']) {
    copyFileIfMissing(path.join(ROOT, 'assets', name), path.join(assetsDir, name));
  }
  copyDirContents(path.join(ROOT, 'demo', 'payload'), path.join(base, 'demo', 'payload'));
  WORKSPACE = base;
}

function createWindow() {
  const workArea = screen.getPrimaryDisplay().workAreaSize;
  const winWidth = Math.max(1000, Math.min(1460, workArea.width - 24));
  const winHeight = Math.max(640, Math.min(860, workArea.height - 24));
  win = new BrowserWindow({
    width: winWidth,
    height: winHeight,
    minWidth: Math.min(1100, winWidth),
    minHeight: Math.min(680, winHeight),
    frame: false,
    roundedCorners: true,
    show: false,
    backgroundColor: '#eef5ff',
    icon: path.join(WORKSPACE, 'assets', 'icon.ico'),
    webPreferences: {
      preload: path.join(ROOT, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: false,
      spellcheck: false
    }
  });

  win.loadFile(path.join(ROOT, 'renderer', 'index.html'));
  win.once('ready-to-show', () => {
    win.show();
    const shotArg = process.argv.find((a) => a.startsWith('--shot'));
    if (shotArg) {
      const shotPath = shotArg.includes('=') ? shotArg.split('=').slice(1).join('=') : path.join(ROOT, 'build', 'ui-shot.png');
      setTimeout(async () => {
        try {
          const stateArg = process.argv.find((a) => a.startsWith('--state='));
          if (stateArg) {
            const value = stateArg.split('=').slice(1).join('=');
            await win.webContents.executeJavaScript(`setPreviewState(${JSON.stringify(value)});`);
            if (process.argv.includes('--expanded')) {
              await win.webContents.executeJavaScript(`expandedPreview = true; renderPreview();`);
            }
            await new Promise((r) => setTimeout(r, 300));
          }
          const navArg = process.argv.find((a) => a.startsWith('--nav='));
          if (navArg) {
            const value = navArg.split('=').slice(1).join('=');
            await win.webContents.executeJavaScript(`setNav(${JSON.stringify(value)});`);
            await new Promise((r) => setTimeout(r, 400));
          }
          if (process.argv.includes('--demo-build')) {
            await win.webContents.executeJavaScript("setNav('build');");
            await win.webContents.executeJavaScript("document.querySelector('#btnBuild').click();");
            for (let i = 0; i < 30; i += 1) {
              await new Promise((r) => setTimeout(r, 500));
              const done = await win.webContents.executeJavaScript("(!document.querySelector('#buildResult').hidden) || document.querySelector('#logBody').innerText.includes('失败')");
              if (done) break;
            }
            await new Promise((r) => setTimeout(r, 500));
            await win.webContents.executeJavaScript("document.querySelector('#btnBuild').closest('.card').scrollIntoView({block:'start'});");
            await new Promise((r) => setTimeout(r, 600));
          }
          if (process.argv.includes('--shot-build-top')) {
            await win.webContents.executeJavaScript("setNav('build');");
            await win.webContents.executeJavaScript("document.querySelector('[data-pane=\"build\"]').scrollTop = 0;");
            await new Promise((r) => setTimeout(r, 500));
          }
          if (process.argv.includes('--shot-build-advanced')) {
            await win.webContents.executeJavaScript("setNav('build');");
            await win.webContents.executeJavaScript("document.querySelector('[data-switch=\"sign.enabled\"]').closest('.card').scrollIntoView({block:'start'});");
            await new Promise((r) => setTimeout(r, 500));
          }
          fs.mkdirSync(path.dirname(shotPath), { recursive: true });
          const image = await win.webContents.capturePage();
          fs.writeFileSync(shotPath, image.toPNG());
          console.log('screenshot saved', shotPath);
        } catch (e) {
          console.error('screenshot failed', e);
        }
        app.quit();
      }, 1800);
    }
  });

  win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  win.webContents.on('will-navigate', (event) => event.preventDefault());
  win.on('closed', () => { win = null; });
}

app.whenReady().then(() => {
  prepareWorkspace();
  app.setAppUserModelId('com.novastudio.installerstudio');
  createWindow();
  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});

/* ------------------------------------------------------------------ */
/* IPC                                                                 */
/* ------------------------------------------------------------------ */
ipcMain.handle('defaults:get', async () => {
  const demoSource = path.join(WORKSPACE, 'demo', 'payload');
  const userAssets = path.join(WORKSPACE, 'assets');
  return {
    coverPath: path.join(userAssets, 'demo-cover.jpg'),
    logoPath: path.join(userAssets, 'demo-logo.png'),
    iconPath: path.join(userAssets, 'icon.ico'),
    demoSource,
    outputDir: path.join(WORKSPACE, 'build'),
    localAppData: process.env.LOCALAPPDATA || path.join(os.homedir(), 'AppData', 'Local'),
    programFiles: process.env.ProgramFiles || 'C:\\Program Files',
    userProfile: os.homedir(),
    freeGB: freeGB(demoSource)
  };
});

ipcMain.handle('dialog:image', async (event, kind) => {
  const res = await dialog.showOpenDialog(win, {
    title: kind === 'cover' ? '选择安装界面封面图' : '选择品牌标志',
    defaultPath: ASSETS,
    filters: [{ name: '图片', extensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp'] }],
    properties: ['openFile']
  });
  if (res.canceled || !res.filePaths[0]) return null;
  const file = res.filePaths[0];
  return { path: file, dataUrl: dataUrl(file) };
});

ipcMain.handle('dialog:icon', async () => {
  const res = await dialog.showOpenDialog(win, {
    title: '选择安装包图标',
    defaultPath: ASSETS,
    filters: [{ name: 'Windows 图标', extensions: ['ico'] }],
    properties: ['openFile']
  });
  if (res.canceled || !res.filePaths[0]) return null;
  return { path: res.filePaths[0] };
});

ipcMain.handle('dialog:file', async (event, options = {}) => {
  const res = await dialog.showOpenDialog(win, {
    title: options.title || '选择文件',
    defaultPath: options.defaultPath || undefined,
    filters: options.filters || undefined,
    properties: ['openFile']
  });
  if (res.canceled || !res.filePaths[0]) return null;
  return { path: res.filePaths[0] };
});

ipcMain.handle('dialog:folder', async (event, options = {}) => {
  const res = await dialog.showOpenDialog(win, {
    title: options.title || '选择文件夹',
    defaultPath: options.defaultPath || undefined,
    properties: ['openDirectory', 'createDirectory']
  });
  if (res.canceled || !res.filePaths[0]) return null;
  return res.filePaths[0];
});

ipcMain.handle('fs:image', async (event, file) => {
  if (!file || !fs.existsSync(file)) return null;
  return dataUrl(file);
});

ipcMain.handle('fs:stats', async (event, dir) => {
  if (!dir || !fs.existsSync(dir)) return null;
  return dirStats(dir);
});

ipcMain.handle('project:save', async (event, project, suggested) => {
  const res = await dialog.showSaveDialog(win, {
    title: '保存安装包项目',
    defaultPath: path.join(WORKSPACE, 'projects', `${suggested || 'project'}.installer.json`),
    filters: [{ name: 'Installer Studio 项目', extensions: ['json'] }]
  });
  if (res.canceled || !res.filePath) return null;
  fs.mkdirSync(path.dirname(res.filePath), { recursive: true });
  fs.writeFileSync(res.filePath, JSON.stringify(project, null, 2), 'utf8');
  return { path: res.filePath };
});

ipcMain.handle('project:open', async () => {
  const res = await dialog.showOpenDialog(win, {
    title: '打开安装包项目',
    defaultPath: path.join(WORKSPACE, 'projects'),
    filters: [{ name: 'Installer Studio 项目', extensions: ['json'] }],
    properties: ['openFile']
  });
  if (res.canceled || !res.filePaths[0]) return null;
  const file = res.filePaths[0];
  const project = JSON.parse(fs.readFileSync(file, 'utf8'));
  return { path: file, project };
});

ipcMain.handle('build:run', async (event, project, options = {}) => {
  return buildInstaller(project, (line) => {
    if (win && !win.isDestroyed()) win.webContents.send('build:log', line);
  }, options);
});

ipcMain.handle('shell:showItem', async (event, target) => {
  if (target && fs.existsSync(target)) shell.showItemInFolder(target);
});

ipcMain.handle('shell:openPath', async (event, target) => {
  if (target && fs.existsSync(target)) await shell.openPath(target);
});

ipcMain.handle('window:control', async (event, action) => {
  if (!win) return;
  if (action === 'min') win.minimize();
  if (action === 'max') win.isMaximized() ? win.unmaximize() : win.maximize();
  if (action === 'close') win.close();
});
