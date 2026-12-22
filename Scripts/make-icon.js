#!/usr/bin/env node
/**
 * 生成 App 图标（单尺寸 1024×1024，Xcode 14+ 的 AppIcon.appiconset 直接用）。
 *
 *   node Scripts/make-icon.js
 *
 * 零依赖：自绘光栅化（3× 超采样抗锯齿）+ 手写 PNG 编码。
 * 图案取自远控页面启动壳里的 ZCode logo（viewBox 0 0 256 218）。
 */
"use strict";

const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const SIZE = 1024;
const SS = 3;
const OUT = path.join(
  __dirname,
  "..",
  "App",
  "Sources",
  "Resources",
  "Assets.xcassets",
  "AppIcon.appiconset",
  "AppIcon-1024.png"
);

const LOGO = [
  // 上横杠（右端是斜切）
  "M134.4 0.130152L116.48 25.6022C113.665 29.5699 109.054 32.0019 104.064 32.0019H6.3999V0C6.3999 0.130149 134.4 0.130152 134.4 0.130152Z",
  // 斜杠
  "M256 0.130127L102.401 217.732H0L153.599 0.130127H256Z",
  // 下横杠（左端是斜切）
  "M121.601 217.732L139.65 192.134C142.465 188.166 147.076 185.734 152.067 185.734H249.604V217.736H121.601V217.732Z",
];
const VIEWBOX_W = 256;
const VIEWBOX_H = 218;
const LOGO_WIDTH_RATIO = 0.62;

// ---- SVG path -> 多边形（只支持这段 logo 用到的 M/L/C/H/V/Z）----
function parsePath(d) {
  const tokens = d.match(/[A-Za-z]|-?\d*\.?\d+/g) || [];
  const polys = [];
  let poly = null;
  let i = 0;
  let x = 0;
  let y = 0;
  const num = () => parseFloat(tokens[i++]);

  while (i < tokens.length) {
    const cmd = tokens[i++];
    switch (cmd) {
      case "M":
        x = num();
        y = num();
        poly = [[x, y]];
        polys.push(poly);
        break;
      case "L":
        x = num();
        y = num();
        poly.push([x, y]);
        break;
      case "H":
        x = num();
        poly.push([x, y]);
        break;
      case "V":
        y = num();
        poly.push([x, y]);
        break;
      case "C": {
        const x1 = num(), y1 = num(), x2 = num(), y2 = num(), x3 = num(), y3 = num();
        const steps = 24;
        for (let s = 1; s <= steps; s++) {
          const t = s / steps;
          const mt = 1 - t;
          poly.push([
            mt * mt * mt * x + 3 * mt * mt * t * x1 + 3 * mt * t * t * x2 + t * t * t * x3,
            mt * mt * mt * y + 3 * mt * mt * t * y1 + 3 * mt * t * t * y2 + t * t * t * y3,
          ]);
        }
        x = x3;
        y = y3;
        break;
      }
      case "Z":
        break;
      default:
        throw new Error(`unsupported path command: ${cmd}`);
    }
  }
  return polys;
}

// ---- 扫描线填充，覆盖率累积到 SIZE×SIZE 的格子里 ----
function rasterize(edges, size, ss) {
  const cov = new Uint16Array(size * size);
  const hi = size * ss;
  for (let row = 0; row < hi; row++) {
    const py = row + 0.5;
    const xs = [];
    for (const [ax, ay, bx, by] of edges) {
      if ((ay <= py && py < by) || (by <= py && py < ay)) {
        xs.push(ax + ((py - ay) * (bx - ax)) / (by - ay));
      }
    }
    xs.sort((p, q) => p - q);
    for (let k = 0; k + 1 < xs.length; k += 2) {
      const x0 = Math.ceil(xs[k] - 0.5);
      const x1 = Math.ceil(xs[k + 1] - 0.5);
      const cell = Math.floor(row / ss) * size;
      for (let px = x0; px < x1; px++) {
        cov[cell + Math.floor(px / ss)]++;
      }
    }
  }
  return cov;
}

// ---- PNG 编码 ----
const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (const b of buf) c = CRC_TABLE[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length, 0);
  const body = Buffer.concat([Buffer.from(type, "ascii"), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([length, body, crc]);
}

// 输出 RGB（不带 alpha）：App Store Connect 的图标校验拒绝含透明通道的图。
function encodePNG(width, height, rgb) {
  const stride = width * 3 + 1;
  const raw = Buffer.alloc(stride * height);
  for (let y = 0; y < height; y++) {
    raw[y * stride] = 0; // filter: None
    rgb.copy(raw, y * stride + 1, y * width * 3, (y + 1) * width * 3);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 2; // color type: RGB
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk("IHDR", ihdr),
    chunk("IDAT", zlib.deflateSync(raw, { level: 9 })),
    chunk("IEND", Buffer.alloc(0)),
  ]);
}

// ---- 合成 ----
function main() {
  const scale = (SIZE * LOGO_WIDTH_RATIO) / VIEWBOX_W;
  const ox = (SIZE - VIEWBOX_W * scale) / 2;
  const oy = (SIZE - VIEWBOX_H * scale) / 2;

  const edges = [];
  for (const d of LOGO) {
    for (const poly of parsePath(d)) {
      for (let i = 0; i < poly.length; i++) {
        const [ax, ay] = poly[i];
        const [bx, by] = poly[(i + 1) % poly.length];
        edges.push([(ox + ax * scale) * SS, (oy + ay * scale) * SS, (ox + bx * scale) * SS, (oy + by * scale) * SS]);
      }
    }
  }

  const cov = rasterize(edges, SIZE, SS);
  const samples = SS * SS;
  const rgb = Buffer.alloc(SIZE * SIZE * 3);
  for (let y = 0; y < SIZE; y++) {
    for (let x = 0; x < SIZE; x++) {
      const t = y / (SIZE - 1);
      // logo 后面一点柔和的提亮，纯平铺的深底会显得死板
      const dx = (x / SIZE - 0.5) / 0.6;
      const dy = (y / SIZE - 0.45) / 0.6;
      const r = Math.min(1, Math.sqrt(dx * dx + dy * dy));
      const glow = (1 - r) * (1 - r) * 12;
      const a = cov[y * SIZE + x] / samples;
      const o = (y * SIZE + x) * 3;
      for (let c = 0; c < 3; c++) {
        const bg = [0, 0, 0][c] + ([21, 23, 24][c] * t) + glow;
        rgb[o + c] = Math.round(bg * (1 - a) + 255 * a);
      }
    }
  }

  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  fs.writeFileSync(OUT, encodePNG(SIZE, SIZE, rgb));
  console.log(`written: ${OUT} (${fs.statSync(OUT).size} bytes)`);
}

main();
