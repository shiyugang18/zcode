#!/usr/bin/env node
/**
 * 生成 Zcode Mobile App 图标（单尺寸 1024×1024，RGB 无透明通道，Xcode 14+ 直接用）。
 *
 *   node Scripts/make-icon.js
 *
 * 零依赖：自绘光栅化（3× 超采样抗锯齿 + SDF 矢量徽标）+ 手写 PNG 编码。
 * 图案 1:1 还原 App Store 版 Zcode Mobile：深曜石底 + 白色斜切 Z 标志 + 右下角青蓝渐变扫码手机互联徽标。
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

// 1:1 对齐 App Store 图标 (step_24.png) 的 Z 标志坐标（直接以 1024×1024 画布为基准）
// 主斜杠：右上角 (792, 228) -> 左下角 (172, 796)，斜杠顶宽 216px、底宽 216px
// 上横杠：左起 x=266，高度 66px（y=228..294），右端与主斜杠保持等距 40px 平行斜切 + 圆角
// 下横杠：右止 x=657（在右下角青蓝徽标左侧留出干净间距），高度 65px（y=731..796），左端与主斜杠平行斜切 + 圆角
const LOGO_1024 = [
  // 上横杠
  "M533 228 L491 278 C484 287 474 294 461 294 H266 V228 Z",
  // 主斜杠
  "M792 228 L388 796 H172 L576 228 Z",
  // 下横杠
  "M429 796 L471 746 C478 737 488 731 501 731 H657 V796 Z",
];

// ---- SVG path -> 多边形 ----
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
        const steps = 28;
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

// ---- 扫描线填充（用于 Z logo）----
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
      const x0 = Math.max(0, Math.ceil(xs[k] - 0.5));
      const x1 = Math.min(hi, Math.ceil(xs[k + 1] - 0.5));
      const cell = Math.floor(row / ss) * size;
      for (let px = x0; px < x1; px++) {
        cov[cell + Math.floor(px / ss)]++;
      }
    }
  }
  return cov;
}

// ---- 2D SDF 辅助函数（用于右下角扫码框 + 手机 + 锁链徽标）----
function clamp(v, lo, hi) {
  return v < lo ? lo : v > hi ? hi : v;
}

function sdRoundedBox(px, py, bx, by, r) {
  const qx = Math.abs(px) - bx + r;
  const qy = Math.abs(py) - by + r;
  const ox = Math.max(qx, 0);
  const oy = Math.max(qy, 0);
  return Math.sqrt(ox * ox + oy * oy) + Math.min(Math.max(qx, qy), 0) - r;
}

function sdSegment(px, py, ax, ay, bx, by) {
  const pax = px - ax, pay = py - ay;
  const bax = bx - ax, bay = by - ay;
  const h = clamp((pax * bax + pay * bay) / (bax * bax + bay * bay), 0, 1);
  const dx = pax - bax * h;
  const dy = pay - bay * h;
  return Math.sqrt(dx * dx + dy * dy);
}

/**
 * 右下角扫码手机互联徽标的 SDF（距离 <= 0 在图形内部）。
 * 对齐 App Store 图标位置：中心 (814, 760)，整体尺寸约 226×226px，与 Z 下横杠 (x<=657) 保持清晰间距。
 */
function sdBadge(x, y) {
  const cx = 814;
  const cy = 760;
  const px = x - cx;
  const py = y - cy;

  // 1) 四角取景框（圆角 L 括号，带平滑圆帽）
  const frameHalf = 105;
  const frameCornerR = 26;
  const strokeHalf = 7.4;
  const gapHalf = 54;

  const ax = Math.abs(px);
  const ay = Math.abs(py);

  const boxD = Math.abs(sdRoundedBox(px, py, frameHalf, frameHalf, frameCornerR)) - strokeHalf;
  let bracketD = 1e9;
  if (ax >= gapHalf && ay >= gapHalf) {
    bracketD = boxD;
  } else {
    const cap1 = Math.hypot(ax - gapHalf, ay - frameHalf) - strokeHalf;
    const cap2 = Math.hypot(ax - frameHalf, ay - gapHalf) - strokeHalf;
    bracketD = Math.min(cap1, cap2);
    if (ax >= gapHalf - strokeHalf && ay >= frameHalf - frameCornerR) {
      bracketD = Math.min(bracketD, Math.max(boxD, gapHalf - ax));
    }
    if (ay >= gapHalf - strokeHalf && ax >= frameHalf - frameCornerR) {
      bracketD = Math.min(bracketD, Math.max(boxD, gapHalf - ay));
    }
  }

  // 2) 中央竖版手机外框
  const phoneW = 46;
  const phoneH = 72;
  const phoneR = 17;
  const phoneStroke = 7.2;
  const phoneFrameD = Math.abs(sdRoundedBox(px, py, phoneW, phoneH, phoneR)) - phoneStroke;

  // 3) 手机底部 Home 指示横条
  const barD = sdSegment(px, py, -11, 49, 11, 49) - 5.2;

  // 4) 手机屏幕中央 45° 倾斜锁链图标（与 SF Symbol `link` 一致的双环互扣形态）
  const linkCy = -7;
  const lx = px;
  const ly = py - linkCy;
  const c45 = Math.SQRT1_2;
  // rx 沿左下->右上方向，ry 垂直于链条轴线
  const rx = (lx - ly) * c45;
  const ry = (lx + ly) * c45;

  const linkStroke = 4.6;
  const halfLen = 13.5;
  const halfRad = 8.4;
  const shift = 11.2;

  // 左下环（开口朝右上内侧）
  const rawRing1 = Math.abs(sdRoundedBox(rx + shift, ry, halfLen, halfRad, halfRad)) - linkStroke;
  const cut1 = Math.max(rx - (-shift + 4.5), -(ry + 1.2)); // 留出真实锁链开口
  const ring1 = Math.max(rawRing1, -cut1 > 0 ? -1e9 : 0); // 仅保留环体，用下方简洁开口替代

  // 用更精确的“胶囊环减缺口”公式实现标准双环互扣
  const r1Box = Math.abs(sdRoundedBox(rx + shift, ry, halfLen, halfRad, halfRad)) - linkStroke;
  const r1Gap = sdRoundedBox(rx - 0.5, ry - 5.5, 5.2, 4.8, 2.0);
  const link1 = Math.max(r1Box, -r1Gap);

  const r2Box = Math.abs(sdRoundedBox(rx - shift, ry, halfLen, halfRad, halfRad)) - linkStroke;
  const r2Gap = sdRoundedBox(rx + 0.5, ry + 5.5, 5.2, 4.8, 2.0);
  const link2 = Math.max(r2Box, -r2Gap);

  const bridge = sdSegment(rx, ry, -8.5, 0, 8.5, 0) - 4.0;
  const linkD = Math.min(link1, link2, bridge);
  void ring1;

  return Math.min(bracketD, phoneFrameD, barD, linkD);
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
    raw[y * stride] = 0;
    rgb.copy(raw, y * stride + 1, y * width * 3, (y + 1) * width * 3);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;
  ihdr[9] = 2; // RGB
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk("IHDR", ihdr),
    chunk("IDAT", zlib.deflateSync(raw, { level: 9 })),
    chunk("IEND", Buffer.alloc(0)),
  ]);
}

// ---- 合成 ----
function main() {
  const edges = [];
  for (const d of LOGO_1024) {
    for (const poly of parsePath(d)) {
      for (let i = 0; i < poly.length; i++) {
        const [ax, ay] = poly[i];
        const [bx, by] = poly[(i + 1) % poly.length];
        edges.push([ax * SS, ay * SS, bx * SS, by * SS]);
      }
    }
  }

  const cov = rasterize(edges, SIZE, SS);
  const samples = SS * SS;
  const rgb = Buffer.alloc(SIZE * SIZE * 3);

  // 右下角青蓝渐变色：左上 #5CD7FA -> 右下 #3B82F6
  const gradStart = [92, 215, 250];
  const gradEnd = [59, 130, 246];

  for (let y = 0; y < SIZE; y++) {
    for (let x = 0; x < SIZE; x++) {
      // 深曜石底色 + 中心柔和微亮（#18181A -> #0A0A0B）
      const dx = (x / SIZE - 0.5) / 0.62;
      const dy = (y / SIZE - 0.44) / 0.62;
      const r = Math.min(1, Math.sqrt(dx * dx + dy * dy));
      const glow = (1 - r) * (1 - r) * 14;
      let cr = 10 + glow;
      let cg = 10 + glow;
      let cb = 11 + glow * 1.05;

      // 叠加白色 Z 标志
      const za = cov[y * SIZE + x] / samples;
      if (za > 0) {
        cr = cr * (1 - za) + 255 * za;
        cg = cg * (1 - za) + 255 * za;
        cb = cb * (1 - za) + 255 * za;
      }

      // 叠加右下角青蓝扫码互联徽标
      if (x >= 680 && x <= 955 && y >= 625 && y <= 900) {
        const d = sdBadge(x + 0.5, y + 0.5);
        const ba = clamp(0.5 - d / 1.4, 0, 1);
        if (ba > 0) {
          const gt = clamp(((x - 705) * 0.45 + (y - 650) * 0.55) / 225, 0, 1);
          const br = gradStart[0] + (gradEnd[0] - gradStart[0]) * gt;
          const bg = gradStart[1] + (gradEnd[1] - gradStart[1]) * gt;
          const bb = gradStart[2] + (gradEnd[2] - gradStart[2]) * gt;
          cr = cr * (1 - ba) + br * ba;
          cg = cg * (1 - ba) + bg * ba;
          cb = cb * (1 - ba) + bb * ba;
        }
      }

      const o = (y * SIZE + x) * 3;
      rgb[o] = clamp(Math.round(cr), 0, 255);
      rgb[o + 1] = clamp(Math.round(cg), 0, 255);
      rgb[o + 2] = clamp(Math.round(cb), 0, 255);
    }
  }

  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  fs.writeFileSync(OUT, encodePNG(SIZE, SIZE, rgb));
  console.log(`written: ${OUT} (${fs.statSync(OUT).size} bytes)`);
}

main();
