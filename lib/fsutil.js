'use strict';

const fs = require('fs');
const path = require('path');

/** Recursively measure a directory. */
function dirStats(dir) {
  let bytes = 0;
  let files = 0;
  let folders = 0;
  const walk = (current) => {
    let items = [];
    try { items = fs.readdirSync(current, { withFileTypes: true }); } catch { return; }
    for (const item of items) {
      const abs = path.join(current, item.name);
      if (item.isDirectory()) {
        folders++;
        walk(abs);
      } else if (item.isFile()) {
        try {
          bytes += fs.statSync(abs).size;
          files++;
        } catch { /* skip */ }
      }
    }
  };
  walk(dir);
  return { bytes, files, folders };
}

function formatBytes(bytes) {
  if (bytes >= 1024 ** 3) return (bytes / 1024 ** 3).toFixed(2) + ' GB';
  if (bytes >= 1024 ** 2) return (bytes / 1024 ** 2).toFixed(1) + ' MB';
  if (bytes >= 1024) return (bytes / 1024).toFixed(1) + ' KB';
  return bytes + ' B';
}

module.exports = { dirStats, formatBytes };
