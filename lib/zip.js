'use strict';

// Minimal ZIP writer (deflate / store), UTF-8 names, no external deps.
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const CRC_TABLE = (() => {
  const table = new Int32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c;
  }
  return table;
})();

function crc32(buf) {
  let c = -1;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ -1) >>> 0;
}

function dosDateTime(date) {
  const time = (date.getHours() << 11) | (date.getMinutes() << 5) | Math.floor(date.getSeconds() / 2);
  const day = ((date.getFullYear() - 1980) << 9) | ((date.getMonth() + 1) << 5) | date.getDate();
  return { time, day };
}

function collect(root) {
  const entries = [];
  const walk = (dir, rel) => {
    const names = fs.readdirSync(dir, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name));
    for (const item of names) {
      const abs = path.join(dir, item.name);
      const relPath = rel ? rel + '/' + item.name : item.name;
      if (item.isDirectory()) {
        entries.push({ abs, name: relPath + '/', dir: true });
        walk(abs, relPath);
      } else if (item.isFile()) {
        entries.push({ abs, name: relPath, dir: false });
      }
    }
  };
  walk(root, '');
  return entries;
}

/**
 * Create a zip from a directory.
 * @returns {{path:string, files:number, rawBytes:number, zipBytes:number}}
 */
function zipDirectory(sourceDir, outPath) {
  const items = collect(sourceDir);
  const chunks = [];
  const central = [];
  let offset = 0;
  let rawBytes = 0;
  let files = 0;

  for (const item of items) {
    const nameBuf = Buffer.from(item.name, 'utf8');
    let data = Buffer.alloc(0);
    if (!item.dir) {
      data = fs.readFileSync(item.abs);
      rawBytes += data.length;
      files++;
    }
    const crc = item.dir ? 0 : crc32(data);
    const deflated = item.dir ? Buffer.alloc(0) : zlib.deflateRawSync(data, { level: 8 });
    const stored = deflated.length >= data.length;
    const payload = item.dir ? Buffer.alloc(0) : stored ? data : deflated;
    const method = stored ? 0 : 8;
    const { time, day } = dosDateTime(new Date());

    const local = Buffer.alloc(30);
    local.writeUInt32LE(0x04034b50, 0);
    local.writeUInt16LE(20, 4);
    local.writeUInt16LE(0x0800, 6);
    local.writeUInt16LE(method, 8);
    local.writeUInt16LE(time, 10);
    local.writeUInt16LE(day, 12);
    local.writeUInt32LE(crc, 14);
    local.writeUInt32LE(payload.length, 18);
    local.writeUInt32LE(data.length, 22);
    local.writeUInt16LE(nameBuf.length, 26);
    local.writeUInt16LE(0, 28);

    chunks.push(local, nameBuf, payload);

    const cd = Buffer.alloc(46);
    cd.writeUInt32LE(0x02014b50, 0);
    cd.writeUInt16LE(20, 4);
    cd.writeUInt16LE(20, 6);
    cd.writeUInt16LE(0x0800, 8);
    cd.writeUInt16LE(method, 10);
    cd.writeUInt16LE(time, 12);
    cd.writeUInt16LE(day, 14);
    cd.writeUInt32LE(crc, 16);
    cd.writeUInt32LE(payload.length, 20);
    cd.writeUInt32LE(data.length, 24);
    cd.writeUInt16LE(nameBuf.length, 28);
    cd.writeUInt16LE(0, 30);
    cd.writeUInt16LE(0, 32);
    cd.writeUInt16LE(0, 34);
    cd.writeUInt16LE(0, 36);
    cd.writeUInt32LE(item.dir ? 0x10 : 0, 38);
    cd.writeUInt32LE(offset, 42);
    central.push(cd, nameBuf);

    offset += local.length + nameBuf.length + payload.length;
  }

  const centralBuf = Buffer.concat(central);
  const eocd = Buffer.alloc(22);
  eocd.writeUInt32LE(0x06054b50, 0);
  eocd.writeUInt16LE(0, 4);
  eocd.writeUInt16LE(0, 6);
  eocd.writeUInt16LE(items.length, 8);
  eocd.writeUInt16LE(items.length, 10);
  eocd.writeUInt32LE(centralBuf.length, 12);
  eocd.writeUInt32LE(offset, 16);
  eocd.writeUInt16LE(0, 20);

  const all = Buffer.concat([...chunks, centralBuf, eocd]);
  fs.writeFileSync(outPath, all);
  return { path: outPath, files, rawBytes, zipBytes: all.length };
}

module.exports = { zipDirectory };
