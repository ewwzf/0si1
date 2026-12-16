'use strict';
// 静态语法检查：对运行与构建相关的全部 JS 执行 `node --check`。
const { spawnSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..');
const targets = [];
const skipDirs = new Set(['node_modules', 'dist', 'build', 'docs', '.git']);

function collect(dir) {
  if (!fs.existsSync(dir)) return;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (skipDirs.has(entry.name) || entry.name.startsWith('.')) continue;
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) collect(full);
    else if (/\.(js|cjs|mjs)$/.test(entry.name)) targets.push(full);
  }
}

for (const dir of ['lib', 'renderer', 'scripts']) collect(path.join(root, dir));
for (const file of ['main.js', 'preload.js']) {
  const full = path.join(root, file);
  if (fs.existsSync(full)) targets.push(full);
}

let failed = 0;
for (const file of targets) {
  const res = spawnSync(process.execPath, ['--check', file], { encoding: 'utf8' });
  if (res.status !== 0) {
    failed += 1;
    console.error(`✗ ${path.relative(root, file)}`);
    if (res.stderr) console.error(res.stderr.trim());
  }
}

if (failed > 0) {
  console.error(`语法检查失败：${failed} / ${targets.length} 个文件`);
  process.exit(1);
}
console.log(`语法检查通过：${targets.length} 个 JS 文件`);