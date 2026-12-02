// The village's pixel art, ported from the design prototype (design/village/prototype-v2: render.js, render2.js, village.js) to draw sim.js villages.
import { Layout, isLandmark } from "./sim.js";

export const C = {
  wood: "#9a6a3a", woodD: "#6b4423", woodL: "#c08a52", thatch: "#d9b45a", thatchD: "#a88432", roof: "#b8483a", roofD: "#83302a",
  stone: "#a9adb2", stoneD: "#72777e", plaster: "#e8e2d6", plasterD: "#c4baa8", glass: "#2b3350", lit: "#ffd36b", door: "#4a2f1a",
  canvas: "#eadfc4", canvasD: "#c4b089", dirt: "#6e4c2e", dirtD: "#4f3520", grass: "#5c9e48", grassD: "#3f7a34", leaf: "#58b44c",
  crop: "#e8c547", iron: "#3d3d44", fireO: "#ff8a3d", fireY: "#ffd34d", fireR: "#e5533d", smoke: "#cfcfd6", rain: "#7fb7ff",
  water: "#3d7fd6", waterD: "#2c5fa8", waterL: "#8fc4ff", brick: "#b5573f", brickD: "#8a3e2c", plank: "#c9925a",
  book1: "#c2563a", book2: "#3f7fbf", book3: "#5c9e48",
};

const hex = h => { const n = parseInt(h.slice(1), 16); return [n >> 16, (n >> 8) & 255, n & 255]; };
export function mix(a, b, f) { const x = hex(a), y = hex(b); return "#" + x.map((v, i) => Math.round(v + (y[i] - v) * f).toString(16).padStart(2, "0")).join(""); }
export const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
export function hueColor(hue, s = 0.62, l = 0.56) {
  const k = n => (n + hue / 30) % 12, a = s * Math.min(l, 1 - l);
  const f = n => Math.round(255 * (l - a * Math.max(-1, Math.min(k(n) - 3, 9 - k(n), 1))));
  return "#" + [f(0), f(8), f(4)].map(v => v.toString(16).padStart(2, "0")).join("");
}
export function rect(ctx, x, y, w, h, c) { ctx.fillStyle = c; ctx.fillRect(Math.round(x), Math.round(y), w, h); }
export function disc(ctx, cx, cy, r, c) { for (let dy = -r; dy <= r; dy++) { const w = Math.floor(Math.sqrt(r * r - dy * dy)); rect(ctx, cx - w, cy + dy, 2 * w + 1, 1, c); } }
function line(ctx, x0, y0, x1, y1, c) {
  const n = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0)) | 0;
  for (let i = 0; i <= n; i++) rect(ctx, x0 + ((x1 - x0) * i) / (n || 1), y0 + ((y1 - y0) * i) / (n || 1), 1, 1, c);
}
function mulberry(seed) {
  let a = seed >>> 0;
  return () => { a = (a + 0x6d2b79f5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}

// PeekSky.darkness in Peek.swift: 0 by day, 0.3 before 08:36, 0.6 at night.
export const darkness = h => clamp((h - 16.8) / 2.4, 0, 1) * 0.6 + clamp((8.6 - h) / 0.6, 0, 1) * 0.3;

function drawTent(ctx, cx, b, flag) {
  for (let i = 0; i < 7; i++) { rect(ctx, cx - i, b - 7 + i, 2 * i + 1, 1, C.canvas); rect(ctx, cx + 1, b - 7 + i, i, 1, C.canvasD); }
  rect(ctx, cx - 1, b - 3, 3, 3, C.door); rect(ctx, cx, b - 4, 1, 1, C.door);
  rect(ctx, cx, b - 10, 1, 3, C.woodD); rect(ctx, cx + 1, b - 10, 3, 1, flag); rect(ctx, cx + 1, b - 9, 2, 1, flag);
}

function drawHut(ctx, cx, b, flag, lit) {
  rect(ctx, cx - 6, b - 6, 13, 6, C.wood);
  for (let y = b - 5; y < b; y += 2) rect(ctx, cx - 6, y, 13, 1, C.woodD);
  rect(ctx, cx - 2, b - 4, 3, 4, C.door);
  rect(ctx, cx + 2, b - 4, 3, 2, lit ? C.lit : C.glass);
  for (let i = 0; i < 6; i++) { const w = 5 + i * 2 + (i === 5 ? 2 : 0); rect(ctx, cx - Math.floor(w / 2), b - 12 + i, w, 1, i === 5 ? C.thatchD : C.thatch); }
  rect(ctx, cx, b - 15, 1, 3, C.woodD); rect(ctx, cx + 1, b - 15, 3, 1, flag); rect(ctx, cx + 1, b - 14, 2, 1, flag);
}

function smoke(ctx, x, y, t, rise, from = C.smoke, to = "#8a8f9c") {
  for (let k = 0; k < 3; k++) { const p = (t * 0.5 + k / 3) % 1; disc(ctx, x + Math.sin(p * 6) * 1.2, y - p * rise, p < 0.6 ? 1 : 0, mix(from, to, p)); }
}

function drawCottage(ctx, cx, b, flag, lit, t) {
  rect(ctx, cx - 8, b - 8, 17, 8, C.stone);
  for (let y = b - 7; y < b; y += 2) for (let x = cx - 8 + ((y - b) & 2 ? 0 : 2); x < cx + 9; x += 4) rect(ctx, x, y, 1, 1, C.stoneD);
  rect(ctx, cx - 1, b - 5, 3, 5, C.door);
  rect(ctx, cx - 6, b - 6, 3, 3, lit ? C.lit : C.glass); rect(ctx, cx + 4, b - 6, 3, 3, lit ? C.lit : C.glass);
  rect(ctx, cx + 4, b - 18, 2, 6, C.stoneD);
  for (let i = 0; i < 7; i++) { const w = 7 + i * 2 + (i === 6 ? 2 : 0); rect(ctx, cx - Math.floor(w / 2), b - 15 + i, w, 1, i === 6 ? C.roofD : C.roof); }
  rect(ctx, cx - 1, b - 19, 1, 4, C.woodD); rect(ctx, cx, b - 19, 3, 1, flag); rect(ctx, cx, b - 18, 2, 1, flag);
  if (lit) smoke(ctx, cx + 5, b - 19, t, 10);
}

function drawHouse(ctx, cx, b, flag, lit, t) {
  rect(ctx, cx - 9, b - 15, 19, 15, C.plaster);
  rect(ctx, cx - 9, b - 8, 19, 1, C.woodD);
  for (const px of [cx - 9, cx + 9]) rect(ctx, px, b - 15, 1, 15, C.woodD);
  rect(ctx, cx - 1, b - 6, 3, 6, C.door);
  for (const wx of [cx - 7, cx + 4]) { rect(ctx, wx, b - 6, 3, 3, lit ? C.lit : C.glass); rect(ctx, wx, b - 13, 3, 3, lit ? C.lit : C.glass); }
  for (let i = 0; i < 6; i++) { const w = 9 + i * 2 + (i === 5 ? 2 : 0); rect(ctx, cx - Math.floor(w / 2), b - 21 + i, w, 1, i === 5 ? C.roofD : C.roof); }
  rect(ctx, cx + 5, b - 24, 2, 5, C.stoneD);
  rect(ctx, cx - 1, b - 25, 1, 4, C.woodD); rect(ctx, cx, b - 25, 3, 1, flag); rect(ctx, cx, b - 24, 2, 1, flag);
  for (let x = cx - 13; x < cx - 9; x += 2) rect(ctx, x, b - 3, 1, 3, C.woodL);
  rect(ctx, cx - 13, b - 2, 4, 1, C.woodL);
  if (lit) smoke(ctx, cx + 6, b - 25, t, 10);
}

function drawWindmill(ctx, cx, b, angle) {
  for (let r = 0; r < 17; r++) { const half = 4 - Math.floor(r / 6); rect(ctx, cx - half, b - 1 - r, 2 * half + 1, 1, C.plaster); rect(ctx, cx + half - 1, b - 1 - r, 2, 1, C.plasterD); }
  rect(ctx, cx - 1, b - 4, 3, 4, C.door);
  rect(ctx, cx - 1, b - 10, 2, 2, C.glass);
  for (let i = 0; i < 3; i++) rect(ctx, cx - 3 + i, b - 20 + i, 7 - 2 * i, 1, C.roof);
  rect(ctx, cx - 3, b - 18, 7, 1, C.roofD);
  const hy = b - 17;
  for (let k = 0; k < 4; k++) {
    const a = angle + (k * Math.PI) / 2, ca = Math.cos(a), sa = Math.sin(a);
    for (let d = 1; d <= 11; d++) rect(ctx, cx + Math.round(ca * d), hy + Math.round(sa * d), 1, 1, C.woodD);
    for (let d = 4; d <= 11; d++) for (let s = 1; s <= 2; s++) rect(ctx, cx + Math.round(ca * d - sa * s), hy + Math.round(sa * d + ca * s), 1, 1, C.canvas);
  }
  rect(ctx, cx, hy, 1, 1, C.iron);
}

function drawWorkshop(ctx, cx, b, smoking, flagState, t) {
  rect(ctx, cx - 9, b - 8, 19, 8, C.wood);
  for (let y = b - 7; y < b; y += 2) rect(ctx, cx - 9, y, 19, 1, C.woodD);
  for (let i = 0; i < 3; i++) rect(ctx, cx - 10 + i, b - 11 + i, 21 - i * 2, 1, i === 2 ? C.roofD : C.iron);
  rect(ctx, cx - 10, b - 9, 21, 1, C.iron);
  rect(ctx, cx - 3, b - 6, 7, 6, C.door); rect(ctx, cx - 3, b - 6, 7, 1, C.woodD);
  rect(ctx, cx + 6, b - 5, 2, 2, C.lit);
  rect(ctx, cx - 7, b - 15, 3, 5, C.stoneD);
  if (smoking) for (let k = 0; k < 4; k++) { const p = (t * 0.6 + k / 4) % 1; disc(ctx, cx - 6 + Math.sin(p * 5) * 1.5, b - 16 - p * 12, p < 0.5 ? 1 : 0, mix(C.smoke, "#8a8f9c", p)); }
  rect(ctx, cx + 11, b - 13, 1, 13, C.woodD);
  if (flagState) { const c = flagState === "pass" ? "#4caf50" : "#e5533d"; rect(ctx, cx + 12, b - 13, 4, 1, c); rect(ctx, cx + 12, b - 12, 3, 1, c); rect(ctx, cx + 12, b - 11, 2, 1, c); }
}

function drawBell(ctx, cx, b, swing) {
  rect(ctx, cx - 3, b - 18, 7, 18, C.stone);
  for (let y = b - 16; y < b; y += 3) rect(ctx, cx - 3 + ((y / 3) & 1 ? 0 : 3), y, 1, 1, C.stoneD);
  rect(ctx, cx - 1, b - 4, 3, 4, C.door);
  rect(ctx, cx - 2, b - 17, 5, 5, "#2c2a33");
  const sx = Math.round(swing);
  rect(ctx, cx - 1 + sx, b - 16, 3, 2, "#e8c547"); rect(ctx, cx - 1 + sx, b - 14, 3, 1, "#b8932f"); rect(ctx, cx + sx, b - 13, 1, 1, "#b8932f");
  for (let i = 0; i < 5; i++) rect(ctx, cx - i, b - 24 + i + 1, 2 * i + 1, 1, C.roof);
  rect(ctx, cx - 4, b - 19, 9, 1, C.roofD);
}

function drawWell(l, cx, b) {
  rect(l, cx - 3, b - 4, 7, 4, C.stone); rect(l, cx - 3, b - 4, 7, 1, C.stoneD); rect(l, cx - 2, b - 3, 5, 1, C.waterD);
  rect(l, cx - 3, b - 10, 1, 6, C.woodD); rect(l, cx + 3, b - 10, 1, 6, C.woodD);
  for (let i = 0; i < 3; i++) rect(l, cx - 4 + i, b - 12 + i, 9 - i * 2, 1, C.roof);
  rect(l, cx, b - 9, 1, 3, "#d8d8e0"); rect(l, cx - 1, b - 6, 3, 2, C.wood);
}

function drawBakery(ctx, cx, b, lit, t, busy) {
  rect(ctx, cx - 8, b - 9, 17, 9, C.brick);
  for (let y = b - 8; y < b; y += 2) for (let x = cx - 8 + ((y - b) & 2 ? 1 : 3); x < cx + 9; x += 4) rect(ctx, x, y, 2, 1, C.brickD);
  rect(ctx, cx - 9, b - 10, 19, 1, "#f2e6c8"); rect(ctx, cx - 9, b - 11, 19, 1, "#e5533d");
  for (let x = cx - 9; x < cx + 10; x += 4) rect(ctx, x, b - 11, 2, 1, "#f2e6c8");
  for (let i = 0; i < 5; i++) rect(ctx, cx - 7 + i, b - 16 + i, 15 - i * 2, 1, C.roof);
  rect(ctx, cx - 1, b - 5, 3, 5, C.door);
  rect(ctx, cx - 6, b - 6, 4, 3, lit ? C.lit : C.glass); rect(ctx, cx + 3, b - 6, 4, 3, lit ? C.lit : C.glass);
  rect(ctx, cx + 4, b - 19, 2, 5, C.stoneD);
  if (busy) smoke(ctx, cx + 5, b - 20, t, 9, "#fff4e0", "#9a8f80");
  rect(ctx, cx - 6, b - 3, 2, 1, "#e8b25a"); rect(ctx, cx + 4, b - 3, 3, 1, "#d49a4a");
}

function drawLibrary(ctx, cx, b, lit) {
  rect(ctx, cx - 8, b - 12, 16, 12, C.plaster);
  rect(ctx, cx - 9, b - 13, 18, 1, C.stoneD);
  for (let i = 0; i < 4; i++) rect(ctx, cx - 9 + i, b - 17 + i, 18 - i * 2, 1, i === 3 ? C.roofD : "#4f6fa8");
  for (const px of [cx - 7, cx - 3, cx + 2, cx + 6]) rect(ctx, px, b - 11, 1, 11, C.plasterD);
  rect(ctx, cx - 1, b - 5, 3, 5, C.door);
  for (let i = 0; i < 10; i++) rect(ctx, cx - 6 + (i % 5) + (i >= 5 ? 7 : 0), b - 9 + (i % 2), 1, 3, [C.book1, C.book2, C.book3, "#e8c547"][i % 4]);
  if (lit) { rect(ctx, cx - 6, b - 9, 4, 3, "rgba(255,211,107,.55)"); rect(ctx, cx + 2, b - 9, 4, 3, "rgba(255,211,107,.55)"); }
}

function drawBridge(ctx, x0, x1, b) {
  const n = x1 - x0, arc = i => b - 3 - Math.round(Math.sin((i / n) * Math.PI) * 4);
  for (let i = 0; i <= n; i++) { rect(ctx, x0 + i, arc(i), 1, 2, i % 4 === 0 ? C.woodD : C.plank); rect(ctx, x0 + i, arc(i) - 4, 1, 1, C.wood); }
  for (let i = 0; i <= n; i += 6) rect(ctx, x0 + i, arc(i) - 4, 1, 4, C.woodD);
  rect(ctx, x0, b - 2, 2, 3, C.stoneD); rect(ctx, x1 - 1, b - 2, 2, 3, C.stoneD);
}

function drawDock(ctx, cx, b, t) {
  rect(ctx, cx - 9, b - 2, 18, 1, C.plank); rect(ctx, cx - 9, b - 1, 18, 1, C.woodD);
  for (let x = cx - 8; x < cx + 9; x += 5) rect(ctx, x, b - 1, 1, 4, C.woodD);
  const bob = Math.round(Math.sin(t * 2) * 0.6);
  rect(ctx, cx - 4, b + bob, 9, 1, C.wood); rect(ctx, cx - 3, b + 1 + bob, 7, 1, C.woodD);
  rect(ctx, cx, b - 7 + bob, 1, 7, C.woodD); for (let i = 0; i < 5; i++) rect(ctx, cx + 1, b - 7 + i + bob, 4 - Math.floor(i * 0.7), 1, "#f2efe6");
}

function drawLighthouse(ctx, cx, b, lit) {
  for (let r = 0; r < 26; r++) { const half = 4 - Math.floor(r / 9); rect(ctx, cx - half, b - 1 - r, 2 * half + 1, 1, Math.floor(r / 5) % 2 ? "#e5533d" : "#f4efe6"); }
  rect(ctx, cx - 4, b - 27, 9, 1, C.iron);
  rect(ctx, cx - 2, b - 31, 5, 4, lit ? "#fff0b0" : "#3a4160"); rect(ctx, cx - 2, b - 31, 1, 4, C.iron); rect(ctx, cx + 2, b - 31, 1, 4, C.iron);
  for (let i = 0; i < 3; i++) rect(ctx, cx - 2 + i, b - 34 + i, 5 - i * 2, 1, C.roofD);
  rect(ctx, cx - 1, b - 4, 3, 4, C.door);
}

function drawLamp(ctx, x, b, lit) {
  rect(ctx, x, b - 8, 1, 8, C.iron); rect(ctx, x - 1, b - 10, 3, 2, lit ? "#fff0b0" : "#5b5b66"); rect(ctx, x - 1, b - 11, 3, 1, C.iron);
}

function drawFarm(ctx, x, b, growth) {
  rect(ctx, x, b - 1, 9, 1, C.dirt); rect(ctx, x, b, 9, 1, C.dirtD);
  const g = Math.min(1, growth), hgt = g < 0.25 ? 1 : g < 0.6 ? 2 : 3;
  for (let i = 0; i < 4; i++) {
    const px = x + 1 + i * 2;
    rect(ctx, px, b - 1 - hgt, 1, hgt, C.leaf);
    if (g >= 0.6) rect(ctx, px, b - 2 - hgt, 1, 1, g >= 0.85 ? C.crop : "#b8d45a");
  }
}

function drawStore(ctx, x, b, s) {
  const logs = Math.min(15, Math.ceil(s.timber / 2));
  let n = 0;
  for (let row = 0; row < 5 && n < logs; row++) for (let i = 0; i < 5 - row && n < logs; i++, n++) { rect(ctx, x + row + i * 2, b - 1 - row, 2, 1, C.woodL); rect(ctx, x + row + i * 2 + 1, b - 1 - row, 1, 1, C.woodD); }
  const stones = Math.min(12, Math.ceil(s.stone / 2));
  for (let i = 0; i < stones; i++) { const row = Math.floor(i / 4), col = i % 4; rect(ctx, x + 12 + col * 2 + (row & 1), b - 1 - row, 2, 1, (i + row) % 2 ? C.stone : C.stoneD); }
  rect(ctx, x - 6, b - 3, 5, 3, C.wood); rect(ctx, x - 6, b - 3, 5, 1, C.woodL);
  const grain = Math.min(5, Math.ceil(s.grain / 4));
  for (let i = 0; i < grain; i++) rect(ctx, x - 6 + i, b - 4 - (i & 1), 1, 1, i % 2 ? "#e8c547" : "#d9a83a");
}

function drawFire(ctx, cx, b, t, power) {
  rect(ctx, cx - 3, b - 1, 7, 1, C.woodD); rect(ctx, cx - 2, b - 2, 5, 1, C.wood);
  if (power <= 0.05) return;
  const h = Math.max(1, Math.round((3 + Math.sin(t * 13) * 0.8 + Math.sin(t * 7.3)) * power));
  for (let i = 0; i < h; i++) { const w = Math.max(1, 3 - Math.floor(i / 2)); const off = Math.round(Math.sin(t * 11 + i) * 0.6); rect(ctx, cx - Math.floor(w / 2) + off, b - 3 - i, w, 1, i < 1 ? C.fireR : i < 3 ? C.fireO : C.fireY); }
  if (power > 0.6) rect(ctx, cx + Math.round(Math.sin(t * 3) * 2), b - 5 - h - ((t * 4) % 3), 1, 1, C.fireY);
}

function drawScaffold(ctx, cx, b, w, h, t) {
  const x0 = Math.round(cx - w / 2), x1 = x0 + w - 1;
  rect(ctx, x0, b - h, 1, h, C.woodL); rect(ctx, x1, b - h, 1, h, C.woodL);
  for (let y = b - 3; y > b - h; y -= 4) rect(ctx, x0, y, w, 1, C.woodL);
  if (Math.sin(t * 9) > 0.6) rect(ctx, cx + Math.round(Math.sin(t * 3) * w / 3), b - h - 1, 1, 1, "#fff6b0");
}

function drawSite(ctx, cx, b, w, hgt, k, t) {
  drawScaffold(ctx, cx, b, w, hgt, t);
  rect(ctx, cx - w / 2, b - hgt - 4, w, 2, "#2a2d45");
  rect(ctx, cx - w / 2, b - hgt - 4, Math.max(1, Math.round(w * k)), 2, "#ffd36b");
}

function drawStream(ctx, x0, x1, b, t) {
  rect(ctx, x0, b, x1 - x0, 1, C.water); rect(ctx, x0 + 1, b + 1, x1 - x0 - 2, 3, C.waterD);
  for (let i = 0; i < 3; i++) { const p = (t * 6 + i * 11) % (x1 - x0 - 6); rect(ctx, x0 + 3 + p, b + 1 + (i % 2), 2, 1, C.waterL); }
}

function drawPennant(l, x, b, color) { rect(l, x, b - 9, 1, 9, C.woodD); rect(l, x + 1, b - 9, 3, 1, color); rect(l, x + 1, b - 8, 2, 1, color); }

export function drawStick(ctx, hx, hy, dir, minutes, t) {
  for (let i = 0; i < 4; i++) rect(ctx, hx + dir * i, hy - i, 1, 1, "#8a5a2b");
  const mx = hx + dir * 4 - (dir < 0 ? 1 : 0), my = hy - 5;
  const col = minutes < 4 ? "#fbf6ee" : minutes < 10 ? "#f3d18a" : minutes < 18 ? "#c98a3e" : minutes < 26 ? "#6b3b1d" : "#2a1a12";
  rect(ctx, mx, my, 2, 2, col);
  if (minutes >= 26) { const f = Math.sin(t * 15) > 0; rect(ctx, mx + (f ? 1 : 0), my - 1, 1, 1, C.fireO); rect(ctx, mx, my - 2, 1, 1, f ? C.fireY : C.fireO); }
}

export function drawCloud(ctx, cx, y, t, rain) {
  disc(ctx, cx - 3, y, 2, "#8d93a3"); disc(ctx, cx + 1, y - 1, 3, "#9ea4b3"); disc(ctx, cx + 4, y + 1, 2, "#8d93a3");
  rect(ctx, cx - 5, y + 1, 11, 2, "#8d93a3");
  if (rain) for (let i = 0; i < 4; i++) { const p = (t * 2.2 + i * 0.27) % 1; rect(ctx, cx - 4 + i * 3, y + 4 + p * 7, 1, 2, C.rain); }
}

export function drawSun(ctx, cx, y, t) {
  disc(ctx, cx, y, 2, "#ffd34d");
  const r = Math.floor(t * 4) % 2 ? 4 : 3;
  for (const [dx, dy] of [[r, 0], [-r, 0], [0, r], [0, -r]]) rect(ctx, cx + dx, y + dy, 1, 1, "#ffd34d");
}

export function drawHammer(ctx, x, y) { rect(ctx, x + 1, y, 1, 5, C.woodL); rect(ctx, x - 1, y - 1, 4, 2, "#b0b6bf"); }
export function drawBang(ctx, x, y) { rect(ctx, x, y, 2, 5, "#ffd34d"); rect(ctx, x, y + 6, 2, 2, "#ffd34d"); }
export function drawZ(ctx, x, y, c = "#cfd6ff") { rect(ctx, x, y, 3, 1, c); rect(ctx, x + 1, y + 1, 1, 1, c); rect(ctx, x, y + 2, 3, 1, c); }

function glow(ctx, x, y, r, color, a) {
  const g = ctx.createRadialGradient(x, y, 0, x, y, r);
  g.addColorStop(0, color.replace("A", a)); g.addColorStop(1, color.replace("A", 0));
  ctx.fillStyle = g; ctx.fillRect(x - r, y - r, r * 2, r * 2);
}

export const HOME_H = [0, 10, 15, 19, 25];
function drawHome(l, lvl, cx, G, color, lit, t) {
  if (lvl === 1) drawTent(l, cx, G, color);
  if (lvl === 2) drawHut(l, cx, G, color, lit);
  if (lvl === 3) drawCottage(l, cx, G, color, lit, t);
  if (lvl === 4) drawHouse(l, cx, G, color, lit, t);
}

function drawCivic(l, civic, x, G, o) {
  switch (civic) {
    case "well": return drawWell(l, x, G);
    case "windmill": return drawWindmill(l, x, G, o.t * (o.live.working ? 1.1 : 0.12));
    case "workshop": return drawWorkshop(l, x, G, o.live.commandRunning, o.live.lastTest, o.t);
    case "bell": return drawBell(l, x, G, o.live.blocked ? Math.sin(o.t * 7) * 1.4 : 0);
    case "bakery": return drawBakery(l, x, G, o.lit, o.t, o.live.working);
    case "library": return drawLibrary(l, x, G, o.lit);
    case "bridge": return drawBridge(l, Layout.stream[0] - 3, Layout.stream[1] + 3, G);
    case "dock": return drawDock(l, x, G, o.t);
    case "lighthouse": return drawLighthouse(l, x, G, o.lit);
  }
}

// A sky canvas and a layer canvas of W x H art pixels; the layer is darkened at night and laid over the sky.
export function makeScene(W, H) {
  const make = () => { const cv = document.createElement("canvas"); cv.width = W; cv.height = H; return cv; };
  const cv = make(), layer = make();
  return { W, H, G: H - 4, cv, ctx: cv.getContext("2d"), layer, lctx: layer.getContext("2d") };
}

// Draws one moment of `v` (a sim.js village). o: { hour, t, live, fires (clan -> 0..1), actors(lctx, G), puffs, allLit, dusk (0..1) }.
export function drawVillage(S, v, o) {
  const { W, H, G, ctx, lctx: l } = S, t = o.t, hour = o.hour;
  const live = o.live || {}, dark = darkness(hour), night = dark / 0.6, lit = hour >= 17.3 || hour < 7.2;
  const opts = { t, lit, live };
  const sky = ctx.createLinearGradient(0, 0, 0, H);
  sky.addColorStop(0, mix("#2c3566", "#141833", night)); sky.addColorStop(1, mix("#4a4f86", "#24264a", night));
  ctx.fillStyle = sky; ctx.fillRect(0, 0, W, H);
  if (o.dusk) {
    const glowSky = ctx.createLinearGradient(0, H * 0.25, 0, H);
    glowSky.addColorStop(0, "rgba(255,140,90,0)"); glowSky.addColorStop(1, `rgba(255,150,90,${o.dusk})`);
    ctx.fillStyle = glowSky; ctx.fillRect(0, 0, W, H);
  }
  if (night >= 0.25) {
    const rnd = mulberry(3);
    for (let i = 0; i < 48; i++) { const x = Math.floor(rnd() * W), y = Math.floor(rnd() * H * 0.55); if ((Math.sin(t * 2 + i) + 1) / 2 > 0.25) rect(ctx, x, y, 1, 1, `rgba(255,255,255,${((night - 0.25) * 1.2).toFixed(3)})`); }
  }
  ctx.fillStyle = mix("#262b52", "#1a1d38", night);
  for (let x = 0; x < W; x += 2) { const h = Math.round(12 + Math.sin(x / 70) * 5 + Math.sin(x / 23) * 2); ctx.fillRect(x, H - h - 4, 2, h + 4); }

  l.clearRect(0, 0, W, H);
  const [s0, s1] = Layout.stream, built = new Set(v.buildings.map(b => b.civic));
  rect(l, 0, G, W, 1, C.grass); rect(l, 0, G + 1, W, H - G - 1, C.grassD);
  rect(l, s0, G, s1 - s0, H - G, C.waterD); drawStream(l, s0, s1, G, t);
  rect(l, Layout.seaX, G, W - Layout.seaX, H - G, C.waterD); drawStream(l, Layout.seaX, W + 6, G, t * 0.7);
  if (!built.has("bridge")) for (const k of [4, 11, 18]) rect(l, s0 + k, G, 3, 1, C.stone);
  rect(l, Layout.seaX + 14, G - 3, 14, 3, C.stoneD); rect(l, Layout.seaX + 15, G - 4, 12, 1, C.stone);

  for (const lamp of v.lamps) drawLamp(l, lamp.x, G, lit);
  for (const f of v.farms) drawFarm(l, f.x, G, f.growth);
  if (v.districts.length) drawStore(l, Layout.storeX, G, v.stock);

  for (const b of v.buildings) drawCivic(l, b.civic, b.x, G, opts);
  for (const s of v.sites) {
    if (!s.blueprint.civic) continue;
    const civic = s.blueprint.civic, box = Layout.civic(civic);
    const raw = clamp(s.progress, 0, 1), k = isLandmark(civic) ? Math.floor(raw * 8) / 8 : raw;
    if (k > 0) { l.save(); l.beginPath(); l.rect(box.x - 20, G - box.h * k, 40, box.h * k + 8); l.clip(); drawCivic(l, civic, box.x, G, opts); l.restore(); }
    drawSite(l, box.x, G, Math.max(9, box.w), box.h, isLandmark(civic) ? raw : k, t);
  }

  for (const d of v.districts) {
    const color = hueColor(d.hue), s = v.sites.find(x => !x.blueprint.civic && x.blueprint.clan === d.clan);
    const winLit = lit && (o.allLit || (live.litClans && live.litClans.has(d.clan)));
    const k = s ? clamp(s.progress, 0, 1) : 0;
    if (d.level && !(s && k > 0.5)) drawHome(l, d.level, d.x, G, color, winLit && d.level >= 2, t);
    if (!d.level && !s) drawPennant(l, d.x, G, color);
    if (s) {
      const lvl = s.blueprint.level, hh = HOME_H[lvl];
      l.save(); l.beginPath(); l.rect(d.x - 14, G - hh * k, 28, hh * k + 4); l.clip(); drawHome(l, lvl, d.x, G, color, false, t); l.restore();
      drawSite(l, d.x, G, [0, 13, 15, 19, 21][lvl], hh, k, t);
    }
    drawFire(l, d.fireX, G, t, o.fires?.get(d.clan) ?? 0);
  }

  if (o.actors) o.actors(l, G);
  for (const p of o.puffs || []) disc(l, p.x, G + p.y, p.t < p.life * 0.5 ? 1 : 0, mix("#e9e4da", "#a8a39a", clamp(p.t / p.life, 0, 1)));

  if (dark > 0) { l.save(); l.globalCompositeOperation = "source-atop"; l.fillStyle = `rgba(12,14,40,${dark})`; l.fillRect(0, 0, W, H); l.restore(); }
  ctx.drawImage(S.layer, 0, 0);

  ctx.save(); ctx.globalCompositeOperation = "lighter";
  if (lit) for (const lamp of v.lamps) glow(ctx, lamp.x + 0.5, G - 9, 9, "rgba(255,210,120,A)", 0.5);
  for (const d of v.districts) {
    const power = o.fires?.get(d.clan) ?? 0;
    if (power > 0.5) glow(ctx, d.fireX + 0.5, G - 3, 12 + Math.sin(t * 9), "rgba(255,140,60,A)", 0.25 + dark * 0.5);
    if (lit && d.level >= 2 && (o.allLit || live.litClans?.has(d.clan))) glow(ctx, d.x + 4, G - 5, 6, "rgba(255,210,120,A)", 0.35);
  }
  if (lit && built.has("lighthouse")) {
    const bx = Layout.civic("lighthouse").x, s = Math.sin(t * 1.2), L = 70 * Math.abs(s), dir = Math.sign(s) || 1;
    ctx.fillStyle = "rgba(255,240,180,0.28)"; ctx.beginPath(); ctx.moveTo(bx, G - 29); ctx.lineTo(bx + dir * L, G - 29 - 1 - 4 * Math.abs(s)); ctx.lineTo(bx + dir * L, G - 29 + 1 + 4 * Math.abs(s)); ctx.fill();
    glow(ctx, bx + 0.5, G - 29, 8, "rgba(255,240,180,A)", 0.5);
  }
  ctx.restore();
}

// The village's left and right edges in art pixels, for cropping postcards.
export function bounds(v) {
  const xs = [];
  for (const d of v.districts) xs.push(d.fireX - 4, d.x - 14, d.x + 14);
  for (const b of v.buildings) { const box = Layout.civic(b.civic); xs.push(box.x - box.w / 2 - 6, box.x + box.w / 2 + 6); }
  for (const s of v.sites) xs.push(s.x - 12, s.x + 12);
  for (const l of v.lamps) xs.push(l.x - 2, l.x + 2);
  for (const f of v.farms) xs.push(f.x, f.x + Layout.farmWidth);
  if (v.districts.length) xs.push(Layout.storeX - 6, Layout.storeX + 20);
  return xs.length ? [Math.min(...xs), Math.max(...xs)] : [Layout.width / 2 - 20, Layout.width / 2 + 20];
}
