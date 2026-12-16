'use strict';

// Streaming ZIP writer with ZIP64 support. No external dependencies.
// Uses data descriptors so files can be streamed without buffering.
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

function crc32Update(crc, buf) {
  let c = (crc ^ -1) >>> 0;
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

function writeChunk(stream, buf) {
  return new Promise((resolve) => {
    if (stream.write(buf)) resolve();
    else stream.once('drain', resolve);
  });
}

function zip64Extra(uncompressed, compressed, offset) {
  const b = Buffer.alloc(20);
  b.writeUInt16LE(0x0001, 0);
  b.writeUInt16LE(16, 2);
  b.writeBigUInt64LE(BigInt(uncompressed), 4);
  b.writeBigUInt64LE(BigInt(compressed), 12);
  return b;
}

function zip64CentralExtra(uncompressed, compressed, offset) {
  const b = Buffer.alloc(28);
  b.writeUInt16LE(0x0001, 0);
  b.writeUInt16LE(24, 2);
  b.writeBigUInt64LE(BigInt(uncompressed), 4);
  b.writeBigUInt64LE(BigInt(compressed), 12);
  b.writeBigUInt64LE(BigInt(offset), 20);
  return b;
}

const STORE_EXT = /\.(png|jpe?g|gif|webp|avif|mp4|m4v|mkv|mov|zip|7z|rar|gz|xz|zst|br|pak|bin|dat|ogg|mp3|wav|flac|aac|woff2?|ttf|otf)$/i;

/**
 * Create a ZIP archive from a directory. Supports >4GB entries/archives and >65535 entries.
 * @returns {Promise<{path:string, files:number, rawBytes:number, zipBytes:number, zip64:boolean, entries:number}>}
 */
async function zipDirectory(sourceDir, outPath, options = {}) {
  const items = collect(sourceDir);
  const out = fs.createWriteStream(outPath);
  let offset = 0;
  let rawBytes = 0;
  let files = 0;
  let zip64 = false;
  const central = [];

  const write = async (buf) => {
    await writeChunk(out, buf);
    offset += buf.length;
  };

  for (const item of items) {
    const stat = fs.statSync(item.abs);
    if (!item.dir) {
      rawBytes += stat.size;
      files++;
    }
    const nameBuf = Buffer.from(item.name, 'utf8');
    const dt = dosDateTime(stat.mtime || new Date());
    const localOffset = offset;
    const needsZip64 = !item.dir && stat.size >= 0xffffffff;
    if (needsZip64) zip64 = true;
    const extra = needsZip64 ? zip64Extra(0, 0) : Buffer.alloc(0);
    const version = needsZip64 ? 45 : 20;
    const local = Buffer.alloc(30);
    local.writeUInt32LE(0x04034b50, 0);
    local.writeUInt16LE(version, 4);
    local.writeUInt16LE(0x0808, 6); // UTF-8 + data descriptor
    local.writeUInt16LE(item.dir ? 0 : (options.compress === false || STORE_EXT.test(item.name) ? 0 : 8), 8);
    local.writeUInt16LE(dt.time, 10);
    local.writeUInt16LE(dt.day, 12);
    local.writeUInt32LE(0, 14);
    local.writeUInt32LE(needsZip64 ? 0xffffffff : 0, 18);
    local.writeUInt32LE(needsZip64 ? 0xffffffff : 0, 22);
    local.writeUInt16LE(nameBuf.length, 26);
    local.writeUInt16LE(extra.length, 28);
    await write(local);
    await write(nameBuf);
    if (extra.length) await write(extra);

    let crc = 0;
    let compressed = 0;
    const method = item.dir ? 0 : local.readUInt16LE(8);

    if (!item.dir) {
      const rs = fs.createReadStream(item.abs, { highWaterMark: 1024 * 1024 });
      if (method === 0) {
        for await (const chunk of rs) {
          crc = crc32Update(crc, chunk);
          compressed += chunk.length;
          await write(chunk);
        }
      } else {
        const deflate = zlib.createDeflateRaw({ level: options.level == null ? 8 : options.level });
        rs.on('data', (chunk) => { crc = crc32Update(crc, chunk); });
        rs.on('error', (err) => deflate.destroy(err));
        rs.pipe(deflate);
        for await (const chunk of deflate) {
          compressed += chunk.length;
          await write(chunk);
        }
      }
    }

    const descriptor = Buffer.alloc(needsZip64 ? 24 : 16);
    descriptor.writeUInt32LE(0x08074b50, 0);
    descriptor.writeUInt32LE(crc, 4);
    if (needsZip64) {
      descriptor.writeBigUInt64LE(BigInt(compressed), 8);
      descriptor.writeBigUInt64LE(BigInt(item.dir ? 0 : stat.size), 16);
    } else {
      descriptor.writeUInt32LE(compressed, 8);
      descriptor.writeUInt32LE(item.dir ? 0 : stat.size, 12);
    }
    await write(descriptor);

    const centralZip64 = needsZip64 || compressed >= 0xffffffff || localOffset >= 0xffffffff;
    if (centralZip64) zip64 = true;
    const cdExtra = centralZip64 ? zip64CentralExtra(item.dir ? 0 : stat.size, compressed, localOffset) : Buffer.alloc(0);
    const cd = Buffer.alloc(46);
    cd.writeUInt32LE(0x02014b50, 0);
    cd.writeUInt16LE(centralZip64 ? 45 : 20, 4);
    cd.writeUInt16LE(centralZip64 ? 45 : 20, 6);
    cd.writeUInt16LE(0x0808, 8);
    cd.writeUInt16LE(method, 10);
    cd.writeUInt16LE(dt.time, 12);
    cd.writeUInt16LE(dt.day, 14);
    cd.writeUInt32LE(crc, 16);
    cd.writeUInt32LE(centralZip64 ? 0xffffffff : compressed, 20);
    cd.writeUInt32LE(centralZip64 ? 0xffffffff : (item.dir ? 0 : stat.size), 24);
    cd.writeUInt16LE(nameBuf.length, 28);
    cd.writeUInt16LE(cdExtra.length, 30);
    cd.writeUInt16LE(0, 32);
    cd.writeUInt16LE(0, 34);
    cd.writeUInt16LE(0, 36);
    cd.writeUInt32LE(item.dir ? 0x10 : 0, 38);
    cd.writeUInt32LE(centralZip64 ? 0xffffffff : localOffset, 42);
    central.push(cd, nameBuf, cdExtra);
  }

  const centralOffset = offset;
  for (const buf of central) await write(buf);
  const centralSize = offset - centralOffset;

  if (zip64 || items.length > 0xffff || centralSize >= 0xffffffff || centralOffset >= 0xffffffff) {
    const z64Offset = offset;
    const z64 = Buffer.alloc(56);
    z64.writeUInt32LE(0x06064b50, 0);
    z64.writeBigUInt64LE(44n, 4);
    z64.writeUInt16LE(45, 12);
    z64.writeUInt16LE(45, 14);
    z64.writeUInt32LE(0, 16);
    z64.writeUInt32LE(0, 20);
    z64.writeBigUInt64LE(BigInt(items.length), 24);
    z64.writeBigUInt64LE(BigInt(items.length), 32);
    z64.writeBigUInt64LE(BigInt(centralSize), 40);
    z64.writeBigUInt64LE(BigInt(centralOffset), 48);
    await write(z64);
    const loc = Buffer.alloc(20);
    loc.writeUInt32LE(0x07064b50, 0);
    loc.writeUInt32LE(0, 4);
    loc.writeBigUInt64LE(BigInt(z64Offset), 8);
    loc.writeUInt32LE(1, 16);
    await write(loc);
    const eocd = Buffer.alloc(22);
    eocd.writeUInt32LE(0x06054b50, 0);
    eocd.writeUInt16LE(0, 4);
    eocd.writeUInt16LE(0, 6);
    eocd.writeUInt16LE(0xffff, 8);
    eocd.writeUInt16LE(0xffff, 10);
    eocd.writeUInt32LE(0xffffffff, 12);
    eocd.writeUInt32LE(0xffffffff, 16);
    eocd.writeUInt16LE(0, 20);
    await write(eocd);
  } else {
    const eocd = Buffer.alloc(22);
    eocd.writeUInt32LE(0x06054b50, 0);
    eocd.writeUInt16LE(0, 4);
    eocd.writeUInt16LE(0, 6);
    eocd.writeUInt16LE(items.length, 8);
    eocd.writeUInt16LE(items.length, 10);
    eocd.writeUInt32LE(centralSize, 12);
    eocd.writeUInt32LE(centralOffset, 16);
    eocd.writeUInt16LE(0, 20);
    await write(eocd);
  }

  await new Promise((resolve, reject) => {
    out.end(resolve);
    out.once('error', reject);
  });
  return { path: outPath, files, rawBytes, zipBytes: fs.statSync(outPath).size, zip64, entries: items.length };
}

module.exports = { zipDirectory };
