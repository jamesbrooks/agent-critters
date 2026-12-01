// Engine copied from the Agent Critters studio page (docs/studio.html). Rig changes: critters come from critters.json, RIG_DPR, RIG_SIZE_TOKENS, labelTokens, narrow stages, labels follow only drops and digs, label rows fill the strip, Pace.swift walking speed, activity line, label marks.
const CRITTERS = window.CRITTERS_DATA;
const HATS = {
  none: [],
  topHat: [".KKKKKK.", ".KKKKKK.", ".RRRRRR.", "KKKKKKKK"],
  partyHat: ["...Y....", "...MM...", "..MYMM..", ".MMMYMM."],
  crown: ["........", ".Y.YY.Y.", ".YYYYYY.", ".YRYYRY."],
  cap: [".........", ".CCCCC...", "CCCCCCC..", "CCCCCCCCC"],
  beanie: ["...WW...", "..CCCC..", ".CCCCCC.", ".WWWWWW."],
  bow: ["........", "........", "..MM.MM.", "...MMM.."],
};
const HAT_NAMES = Object.keys(HATS);
const COLORS = ["#E5533D", "#F28C28", "#F2C12E", "#8BC34A", "#26A69A", "#42A5F5", "#5C6BC0", "#AB47BC", "#EC407A", "#D97757", "#66D9A8", "#A1887F"];
const FIXED = { E: "#FFFFFF", P: "#141414", K: "#1F1F1F", W: "#F2F2F2", R: "#C62828", Y: "#FFC83D", M: "#FF6FB5", O: "#FF8A3D", G: "#4CAF50", U: "#4FA3FF", N: "#8A5A2B", S: "#9AA3AD" };
const GROUP_NAMES = { crab: "Crabs", sea: "Sea", land: "Land", sky: "Sky", fantasy: "Fantasy", bot: "Bots", snack: "Snacks", dog: "Dogs" };
const groupValue = g => ({ crab: "crabs", bot: "bots", snack: "snacks", dog: "dogs" })[g] || g;
// The shortest critters setting for a set of ids: "all", whole groups by name, then single ids.
function critterValue(ids) {
  if (CRITTERS.every(c => ids.has(c.id))) return "all";
  const parts = [];
  for (const g of new Set(CRITTERS.map(c => c.group))) {
    const members = CRITTERS.filter(c => c.group === g);
    if (members.every(c => ids.has(c.id))) parts.push(groupValue(g));
    else parts.push(...members.filter(c => ids.has(c.id)).map(c => c.id));
  }
  return parts.join(",");
}

const AGENTS = [
  { title: "Fix login redirect", agent: "Claude", folder: "web-app", session: "main", state: "working", tokens: 160000 },
  { title: "Release notes draft", agent: "Codex", folder: "docs", session: "main", state: "done", tokens: 22000 },
  { title: "Flaky test hunt", agent: "Claude", folder: "api", session: "tests", state: "blocked", tokens: 95000 },
  { title: "Docker cleanup", agent: "Pi", folder: "infra", session: "ops", state: "idle", tokens: 0 },
  { title: "Schema migration", agent: "Claude", folder: "db", session: "main", state: "working", tokens: 210000 },
  { title: "Bump dependencies", agent: "Codex", folder: "mobile", session: "ops", state: "working", tokens: 60000 },
  { title: "Write onboarding guide", agent: "Claude", folder: "handbook", session: "docs", state: "done", tokens: 130000 },
  { title: "Profile slow query", agent: "OpenCode", folder: "api", session: "perf", state: "working", tokens: 40000 },
];

// ---------- Helpers ----------
function hashStr(s) { let h = 2166136261; for (const ch of s) { h ^= ch.charCodeAt(0); h = Math.imul(h, 16777619); } return h >>> 0; }
function rng(seed) { let a = seed >>> 0; return () => { a |= 0; a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
function mix(hex, f, to) {
  const n = parseInt(hex.slice(1), 16);
  const c = [(n >> 16) & 255, (n >> 8) & 255, n & 255].map(v => Math.round(v + (to - v) * f));
  return `rgb(${c.join(",")})`;
}
function luminance(hex) { const n = parseInt(hex.slice(1), 16); return (0.299 * ((n >> 16) & 255) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255)) / 255; }

function personality(id, allowed) {
  const r = rng(hashStr(id));
  const ci = Math.floor(r() * COLORS.length);
  let ai = Math.floor(r() * (COLORS.length - 1)); if (ai >= ci) ai++;
  return {
    color: COLORS[ci], accent: COLORS[ai],
    hat: HAT_NAMES[Math.floor(r() * HAT_NAMES.length)],
    speed: 0.7 + r() * 0.7,
    critter: allowed[Math.floor(r() * allowed.length)],
    randomSize: r(),
  };
}

function palette(critter, p) {
  const dark = mix(p.color, 0.45, 0);
  return { ...FIXED, B: p.color, H: mix(p.color, 0.35, 255), D: dark, L: dark, C: p.accent, ...(critter.palette || {}) };
}

function density(c) { return Math.max(1, (c.rows.length + (c.walk && c.walk[0] ? c.walk[0].length : 0)) / 24, c.rows[0].length / 32); }
function hatScale(c) { return Math.max(1, Math.round(density(c))); }
// A big critter's pixel size, rounded down to whole screen pixels so it stays sharp.
function dotSize(px, c) {
  const d = density(c), dpr = window.RIG_DPR || window.devicePixelRatio || 1;
  return d > 1 ? Math.max(1, Math.floor(px * dpr / d)) / dpr : px;
}

const rowCache = new Map();
function spriteRows(c, { raised = false, eyesShut = false, walk = 0, hat = "none", flipped = false }) {
  const key = [c.id, raised, eyesShut, walk, hat, flipped].join("|");
  if (rowCache.has(key)) return rowCache.get(key);
  let body = c.rows.map((r, i) => (raised && c.raised && c.raised[i]) || r);
  if (eyesShut) body[c.eyeRow] = body[c.eyeRow].replace(/[EP]/g, "D");
  const w = body[0].length;
  const k = hatScale(c);
  const pad = Math.max(0, 4 * k - c.eyeRow);
  const frames = c.walk && c.walk.length ? c.walk : [[]];
  let rows = Array(pad).fill(".".repeat(w)).concat(body, frames[walk % frames.length]);
  const hr = (c.hats === false ? [] : HATS[hat]).flatMap(line => Array(k).fill([...line].map(ch => ch.repeat(k)).join("")));
  const er = c.eyeRow + pad;
  const eyeIdx = [...rows[er]].map((ch, i) => "EP".includes(ch) ? i : -1).filter(i => i >= 0);
  const centre = eyeIdx.length ? (eyeIdx[0] + eyeIdx[eyeIdx.length - 1]) / 2 : (w - 1) / 2;
  hr.forEach((line, i) => {
    const y = er - hr.length + i;
    const x0 = Math.round(centre - (line.length - 1) / 2);
    const row = rows[y].split("");
    [...line].forEach((ch, j) => { const x = x0 + j; if (ch !== "." && x >= 0 && x < w) row[x] = ch; });
    rows[y] = row.join("");
  });
  if (flipped) rows = rows.map(r => [...r].reverse().join(""));
  rowCache.set(key, rows);
  return rows;
}
function spriteSize(c) { const s = spriteRows(c, {}); return { w: s[0].length, h: s.length }; }

function drawRows(ctx, rows, pal, x, bottom, px, sx = 1, sy = 1) {
  const w = rows[0].length, h = rows.length;
  const pw = px * sx, ph = px * sy;
  const left = x + (w * px - w * pw) / 2;
  const top = bottom - h * ph;
  for (let r = 0; r < h; r++) {
    const row = rows[r];
    for (let c = 0; c < w; c++) {
      const col = pal[row[c]];
      if (!col) continue;
      ctx.fillStyle = col;
      ctx.fillRect(Math.round(left + c * pw), Math.round(top + r * ph), Math.ceil(pw), Math.ceil(ph));
    }
  }
}

// Pixel size per critter: steps of half a point so every pixel lands on whole Retina pixels.
const SIZE_TOKENS = 200000;
function pixelSize(base, mode, agent, p) {
  let f = 1;
  if (mode === "context") f = 1 + Math.min(Math.max(agent.tokens || 0, 0) / (window.RIG_SIZE_TOKENS || SIZE_TOKENS), 1);
  else if (mode === "random") f = 1 + p.randomSize;
  return Math.round(base * f * 2) / 2;
}
function fmtTokens(n) { return n >= 1000 ? Math.round(n / 1000) + "k" : String(n); }

// Same as Pace.swift: scale keeps the default pace at any pixel size, and with sizeSpeed bigger critters walk slower.
// Mirrors Crowding.pressure in Sources/AgentCritters/Crowding.swift.
function crowdPressure(me, others) {
  const r = me.w * 5, mc = me.x + me.w / 2;
  let a = 0, b = 0;
  for (const o of others) {
    const off = (o.x + o.w / 2 - mc) * me.dir, wt = 1 - Math.abs(off) / r;
    if (off === 0 || wt <= 0) continue;
    if (off > 0) a += wt; else b += wt;
  }
  return (a - b) / (a + b + 1);
}
function pace(px, scale, speed, sizeSpeed) { return (scale / 3) * (sizeSpeed && px > 0 ? scale / px : 1) * speed; }

// ---------- Timings (mirror the spec) ----------
const DROP = { fall: 0.45, squash: 0.1, bounce: 0.25, label: 0.3 };
const DROP_TOTAL = DROP.fall + DROP.squash + DROP.bounce + DROP.label;
const DIG = 1.4;
const SCUFFLE = { face: 0.2, cloud: 1.2, knock: 0.35, dizzy: 1.2 };
const SCUFFLE_TOTAL = SCUFFLE.face + SCUFFLE.cloud + SCUFFLE.knock + SCUFFLE.dizzy;

// ---------- Stage ----------
class Stage {
  constructor(canvas, opts) {
    this.c = canvas; this.ctx = canvas.getContext("2d");
    this.opts = Object.assign({ critters: ["classic"], labels: "hush", labelMarks: "glyph", interactions: [], interval: 20, scale: 3, size: "fixed", count: 4, arrivals: true, agents: AGENTS, demo: null, quickStart: true }, opts);
    this.particles = []; this.inter = null; this.clock = 0;
    this.lastInter = -Infinity; this.reset();
  }
  set(opts) {
    const rebuild = ["critters", "count", "scale", "agents", "size"].some(k => k in opts && JSON.stringify(opts[k]) !== JSON.stringify(this.opts[k]));
    Object.assign(this.opts, opts);
    if (rebuild) this.reset(true);
  }
  reset(drop = false) {
    const allowed = this.opts.critters.map(id => CRITTERS.find(c => c.id === id)).filter(Boolean);
    const list = allowed.length ? allowed : [CRITTERS[0]];
    const W = Math.max(this.c.clientWidth, 100);
    const agents = this.opts.agents.slice(0, this.opts.count);
    this.inter = null;
    this.crabs = agents.map((a, i) => {
      const p = personality((this.opts.seed || "") + a.title, list);
      const sz = spriteSize(p.critter);
      const px = pixelSize(this.opts.scale, this.opts.size, a, p);
      const dot = dotSize(px, p.critter);
      const w = sz.w * dot;
      const slot = (W - w) * (agents.length === 1 ? 0.5 : (0.06 + 0.88 * i / (agents.length - 1)));
      return {
        a, p, crit: p.critter, sz, px, dot, w, h: sz.h * dot,
        x: a.x != null ? a.x * (W - w) : slot, dir: a.dir || (i % 2 ? -1 : 1),
        clock: Math.random() * 4, mode: drop ? (this.opts.arrivals ? "drop" : "fadein") : "walk", t: drop ? -i * 0.18 : 0, landed: !drop,
        nextTurn: 4 + Math.random() * 8, alpha: drop && !this.opts.arrivals ? 0 : 1,
      };
    });
    this.lastInter = this.opts.quickStart ? -Infinity : this.clock;
  }
  get W() { return this.c.clientWidth; }
  get H() { return this.c.clientHeight; }
  dropAll() { this.crabs.forEach((c, i) => { c.mode = this.opts.arrivals ? "drop" : "fadein"; c.t = -i * 0.18; c.landed = false; c.alpha = this.opts.arrivals ? 1 : 0; }); this.inter = null; }
  digAll() { this.crabs.forEach((c, i) => { if (c.mode !== "gone") { c.mode = this.opts.arrivals ? "dig" : "fadeout"; c.t = -i * 0.12; } }); this.inter = null; }
  speed(c) {
    if (c.mode !== "walk" || this.inter && this.inter.members.includes(c)) return 0;
    const base = { working: 42, done: 12 }[c.a.state] || 0;
    return base * c.p.speed * pace(c.px, this.opts.scale, this.opts.speed ?? 1, this.opts.sizeSpeed !== false);
  }
  puff(x, n, sand) {
    const ground = this.H - 4;
    for (let i = 0; i < n; i++) {
      const s = Math.random() < 0.5 ? -1 : 1;
      this.particles.push({ x: x + s * Math.random() * 10, y: ground - 2, vx: s * (20 + Math.random() * 60), vy: -(30 + Math.random() * (sand ? 110 : 50)), life: 0, max: 0.4 + Math.random() * 0.5,
        col: sand ? ["#c9a86a", "#b08d52", "#dcc08a"][i % 3] : "rgba(235,230,245,0.85)", size: this.opts.scale * (Math.random() < 0.3 ? 2 : 1) });
    }
  }
  startInteraction(kind, a, b) {
    if (kind === "dance") { this.inter = { kind, t: 0, members: [a], a }; this.lastInter = this.clock; return; }
    if (a.x > b.x) [a, b] = [b, a];
    const inter = { kind, t: 0, members: [a, b], a, b, dirs: [a.dir, b.dir] };
    if (kind === "scuffle") { inter.loser = Math.random() < 0.5 ? a : b; inter.puffs = Array.from({ length: 16 }, () => ({ dx: Math.random() * 2 - 1, dy: Math.random(), r: 0.5 + Math.random() * 0.7 })); }
    if (kind === "leapfrog") {
      const jumper = this.speed(a) >= this.speed(b) ? a : b, other = jumper === a ? b : a;
      inter.jumper = jumper; inter.other = other; inter.from = jumper.x;
      inter.to = jumper === a ? other.x + other.w + 4 : other.x - jumper.w - 4;
      inter.to = Math.max(0, Math.min(this.W - jumper.w, inter.to));
      inter.jumpDir = jumper === a ? 1 : -1;
    }
    a.dir = 1; b.dir = -1;
    this.inter = inter; this.lastInter = this.clock;
  }
  findPair() {
    const walkers = this.crabs.filter(c => c.mode === "walk" && this.speed(c) > 0).sort((p, q) => p.x - q.x);
    for (let i = 0; i < walkers.length - 1; i++) {
      const a = walkers[i], b = walkers[i + 1];
      const gap = (b.x + b.w / 2) - (a.x + a.w / 2);
      if (a.dir > 0 && b.dir < 0 && gap < (a.w + b.w) / 2 + 4) return [a, b];
    }
    return null;
  }
  poke() {
    const pairKinds = this.opts.interactions.filter(k => k !== "dance");
    const walkers = this.crabs.filter(c => c.mode === "walk");
    if (this.inter) return;
    if (pairKinds.length && walkers.length >= 2) {
      const sorted = walkers.sort((p, q) => p.x - q.x);
      const [a, b] = [sorted[0], sorted[1]];
      const kind = pairKinds[Math.floor(Math.random() * pairKinds.length)];
      const meet = (a.x + b.x + b.w) / 2;
      a.x = meet - a.w - 2; b.x = meet + 2;
      this.startInteraction(kind, a, b);
    } else if (this.opts.interactions.includes("dance") && walkers.length) {
      this.startInteraction("dance", walkers[0]);
    }
  }
  step(dt) {
    if (this.script) this.script.before(dt);
    this.clock += dt;
    const W = this.W;
    for (const c of this.crabs) {
      c.clock += dt; c.t += dt;
      const px = pixelSize(this.opts.scale, this.opts.size, c.a, c.p);
      if (px !== c.px) {
        const cx = c.x + c.w / 2;
        c.px = px; c.dot = dotSize(px, c.crit); c.w = c.sz.w * c.dot; c.h = c.sz.h * c.dot; c.x = Math.max(0, Math.min(W - c.w, cx - c.w / 2));
        if (c.mode === "walk") { c.grow = 0.25; this.puff(cx, 4, false); }
      }
      if (c.grow) c.grow = Math.max(0, c.grow - dt);
      if (c.mode === "drop") {
        if (c.t >= DROP.fall && !c.landed) { c.landed = true; this.puff(c.x + c.w / 2, 8, false); }
        if (c.t >= DROP_TOTAL) c.mode = "walk";
      } else if (c.mode === "fadein") {
        c.alpha = Math.min(1, Math.max(0, c.t) / 0.4); if (c.t >= 0.4) c.mode = "walk";
      } else if (c.mode === "dig") {
        if (c.t > 0 && c.t < DIG && Math.random() < dt * 22) this.puff(c.x + c.w / 2, 2, true);
        if (c.t >= DIG) c.mode = "gone";
      } else if (c.mode === "fadeout") {
        c.alpha = Math.max(0, 1 - Math.max(0, c.t) / 0.4); if (c.t >= 0.4) c.mode = "gone";
      }
      const sp = this.speed(c);
      if (sp > 0) {
        c.nextTurn -= dt;
        const room = this.opts.elbowRoom ?? 0.3;
        const pr = room ? crowdPressure(c, this.crabs.filter(o => o !== c && o.mode !== "gone" && o.mode !== "dig" && o.mode !== "fadeout")) : 0;
        const early = Math.random() < Math.max(0, pr) * room * 2 * dt;
        if (c.nextTurn < 0 || early) {
          if (early || Math.random() >= Math.max(0, -pr) * room) c.dir *= -1;
          c.nextTurn = 4 + Math.random() * 8;
        }
        c.x += c.dir * sp * dt;
        if (c.x < 0) { c.x = 0; c.dir = 1; }
        if (c.x > W - c.w) { c.x = W - c.w; c.dir = -1; }
      }
    }
    if (this.inter) this.advance(dt);
    else if (!this.opts.demo && this.opts.interactions.length && this.clock - this.lastInter >= this.opts.interval) {
      const pairKinds = this.opts.interactions.filter(k => k !== "dance");
      const pair = pairKinds.length ? this.findPair() : null;
      if (pair) this.startInteraction(pairKinds[Math.floor(Math.random() * pairKinds.length)], ...pair);
      else if (this.opts.interactions.includes("dance") && this.clock - this.lastInter >= this.opts.interval * 1.5) {
        const dancer = this.crabs.find(c => c.mode === "walk" && c.a.state === "done");
        if (dancer) this.startInteraction("dance", dancer); else this.lastInter = this.clock - this.opts.interval * 0.5;
      }
    }
    if (this.opts.demo) this.runDemo(dt);
    this.particles = this.particles.filter(p => (p.life += dt) < p.max);
    for (const p of this.particles) { p.vy += 380 * dt; p.x += p.vx * dt; p.y += p.vy * dt; }
    if (this.script) this.script.after(dt);
  }
  runDemo(dt) {
    const d = this.opts.demo;
    if (!this.inter) d.wait = (d.wait ?? 0.6) - dt;
    if (!this.inter && d.wait <= 0 && this.crabs.every(c => c.mode === "walk")) {
      const [a, b] = this.crabs;
      const W = this.W, meet = W / 2;
      if (d.kind === "dance") { a.x = W / 2 - a.w / 2; this.startInteraction("dance", a); }
      else { a.x = meet - a.w - 2; b.x = meet + 2; this.startInteraction(d.kind, a, b); }
      d.wait = 2.2;
    }
  }
  advance(dt) {
    const it = this.inter; it.t += dt; const t = it.t;
    if (it.kind === "scuffle") {
      const { face, cloud, knock } = SCUFFLE;
      if (t >= face && !it.cloudPuffed) { it.cloudPuffed = true; this.puff((it.a.x + it.b.x + it.b.w) / 2, 10, false); }
      if (t >= face + cloud && !it.knocked) { it.knocked = true; it.kfrom = it.loser.x; it.kto = it.loser.x + (it.loser === it.a ? -24 : 24) * this.opts.scale / 3; }
      if (it.knocked && t < face + cloud + knock) { const k = (t - face - cloud) / knock; it.loser.x = it.kfrom + (it.kto - it.kfrom) * k; }
      if (t >= SCUFFLE_TOTAL) { it.a.dir = -1; it.b.dir = 1; this.inter = null; }
    } else if (it.kind === "wave") {
      if (t >= 1.2) { it.a.dir = it.dirs[0]; it.b.dir = it.dirs[1]; this.inter = null; }
    } else if (it.kind === "leapfrog") {
      const k = Math.min(1, t / 0.8);
      it.jumper.x = it.from + (it.to - it.from) * k;
      it.jumper.dir = it.jumpDir;
      if (t >= 0.8) { it.other.dir = -it.jumpDir; this.inter = null; }
    } else if (it.kind === "dance") {
      if (t >= 2) this.inter = null;
    }
  }
  pose(c) {
    const t = c.clock, s = this.opts.scale / 3;
    const r = { walk: 0, raised: false, dx: 0, lift: 0, sink: 0, sx: 1, sy: 1, label: 1, hidden: false, flip: c.crit.facesWalk && c.dir > 0 };
    const sp = this.speed(c);
    if (sp > 0) r.walk = Math.floor(t / (0.12 / Math.max(sp / (42 * s), 0.3))) % 2;
    if (c.grow) { const k = c.grow / 0.25; r.sy = 1 - 0.18 * k; r.sx = 1 + 0.12 * k; }
    if (c.a.state === "working" && c.mode === "walk") { r.lift = r.walk ? c.dot : 0; r.raised = Math.floor(t / 0.5) % 2 === 0; }
    if (c.a.state === "blocked") { r.lift = Math.abs(Math.sin(t * 5)) * 10 * s; r.raised = Math.floor(t / 0.25) % 2 === 0; }
    if (c.a.state === "error") { r.dx = Math.sin(t * 40) * 1.5; r.raised = true; }
    if (c.mode === "drop") {
      const T = c.t, h0 = c.h * 2.5;
      r.walk = 0; r.raised = true; r.label = 0;
      if (T < 0) r.hidden = true;
      else if (T < DROP.fall) { const k = T / DROP.fall; r.lift = h0 * (1 - k * k); }
      else if (T < DROP.fall + DROP.squash) { const k = (T - DROP.fall) / DROP.squash; r.sy = 0.72 + 0.28 * k; r.sx = 1.22 - 0.22 * k; r.lift = 0; r.raised = false; }
      else if (T < DROP.fall + DROP.squash + DROP.bounce) { const k = (T - DROP.fall - DROP.squash) / DROP.bounce; r.lift = Math.sin(Math.PI * k) * c.h * 0.22; }
      else { r.lift = 0; r.raised = false; r.label = Math.min(1, (T - DROP.fall - DROP.squash - DROP.bounce) / DROP.label); }
    }
    if (c.mode === "fadein" || c.mode === "fadeout") { r.label = c.alpha; if (c.t < 0 && c.mode === "fadein") r.hidden = true; }
    if (c.mode === "dig") {
      const k = Math.max(0, c.t) / DIG;
      r.label = Math.max(0, 1 - Math.max(0, c.t) / 0.2);
      r.lift = 0; r.walk = Math.floor(t / 0.06) % 2; r.raised = Math.floor(t / 0.08) % 2 === 0;
      r.dx = Math.sin(t * 60) * 1.5; r.sink = Math.pow(Math.min(k, 1), 1.4) * (c.h + 6);
    }
    r.labelLift = c.mode === "drop" ? r.lift : c.mode === "dig" ? -r.sink : 0;
    const it = this.inter;
    if (it && it.members.includes(c)) {
      const T = it.t;
      r.walk = 0; r.lift = 0;
      if (it.kind === "scuffle") {
        const { face, cloud, knock } = SCUFFLE;
        if (T >= face && T < face + cloud) r.hidden = true;
        if (c === it.loser && T >= face + cloud && T < face + cloud + knock) { const k = (T - face - cloud) / knock; r.lift = Math.sin(Math.PI * k) * 12 * s; r.raised = true; }
        if (c === it.loser && T >= face + cloud) r.eyesShut = Math.floor(T / 0.3) % 2 === 0;
      } else if (it.kind === "wave") {
        r.raised = T < 0.6 ? Math.floor(T / 0.15) % 2 === 0 : false;
      } else if (it.kind === "leapfrog") {
        const k = Math.min(1, T / 0.8);
        if (c === it.jumper) { r.lift = Math.sin(Math.PI * k) * it.other.h * 1.2; r.raised = true; r.walk = Math.floor(T / 0.1) % 2; }
        else if (k > 0.2 && k < 0.7) { r.sy = 0.8; r.sx = 1.08; }
      } else if (it.kind === "dance") {
        const k = T / 2, hop = Math.floor(k * 8);
        r.lift = Math.abs(Math.sin(k * Math.PI * 8)) * 8 * s;
        r.dx = (hop % 2 ? 3 : -3) * s; r.raised = hop % 2 === 0; r.flip = c.crit.facesWalk ? hop % 2 === 0 : false;
      }
      r.flip = c.crit.facesWalk && c.dir > 0;
      if (it.kind === "dance") r.flip = c.crit.facesWalk && Math.floor(T * 4) % 2 === 0;
    }
    return r;
  }
  draw() {
    const dpr = window.RIG_DPR || window.devicePixelRatio || 1, W = this.W, H = this.H;
    if (this.c.width !== Math.round(W * dpr) || this.c.height !== Math.round(H * dpr)) { this.c.width = Math.round(W * dpr); this.c.height = Math.round(H * dpr); }
    const ctx = this.ctx; ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const g = ctx.createLinearGradient(0, 0, W, H);
    g.addColorStop(0, "#0b1a24"); g.addColorStop(0.35, "#2a0f22"); g.addColorStop(0.7, "#3b0a26"); g.addColorStop(1, "#4a1636");
    ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
    const ground = H - 4, px = this.opts.scale;
    const labels = [];
    for (const c of this.crabs) {
      if (c.mode === "gone") continue;
      const r = this.pose(c);
      if (r.hidden) { labels.push({ c, r, x: c.x + c.w / 2, top: ground - c.h, alpha: 0 }); continue; }
      const rows = spriteRows(c.crit, { walk: r.walk, raised: r.raised, eyesShut: c.a.state === "idle" || r.eyesShut, hat: c.p.hat, flipped: r.flip });
      const bottom = ground - r.lift + r.sink;
      ctx.save();
      ctx.globalAlpha = (c.a.state === "idle" ? 0.62 : 1) * (c.mode === "fadein" || c.mode === "fadeout" ? c.alpha : 1);
      ctx.beginPath(); ctx.rect(0, 0, W, ground); ctx.clip();
      ctx.shadowColor = "rgba(0,0,0,0.35)"; ctx.shadowBlur = 4; ctx.shadowOffsetY = 2;
      drawRows(ctx, rows, palette(c.crit, c.p), c.x + r.dx, bottom, c.dot, r.sx, r.sy);
      ctx.restore();
      if (c.a.state === "idle" && r.label > 0) {
        const z = Math.floor(c.clock / 0.8) % 3;
        ctx.fillStyle = `rgba(255,255,255,${0.6 * r.label})`;
        ctx.font = "700 10px -apple-system, system-ui, sans-serif";
        ctx.fillText("z".repeat(z + 1), c.x + c.w - 2, bottom - c.h - z * 3);
      }
      labels.push({ c, r, x: c.x + c.w / 2, top: bottom - c.h, alpha: r.label });
    }
    this.drawEffects(ctx, ground);
    for (const p of this.particles) { ctx.globalAlpha = 1 - p.life / p.max; ctx.fillStyle = p.col; ctx.fillRect(Math.round(p.x), Math.round(p.y), p.size, p.size); }
    ctx.globalAlpha = 1;
    if (this.opts.labelTokens !== false) labels.forEach(l => { l.showTokens = l.c.a.tokens != null; });
    if (this.opts.activity !== "off") labels.forEach(l => { l.activity = l.c.a.activity || null; });
    drawLabels(ctx, labels, this.opts.labels, this.opts.labelMarks, W, ground, Math.max(...this.crabs.map(c => c.h), 30));
  }
  drawEffects(ctx, ground) {
    const it = this.inter; if (!it) return;
    const T = it.t, s = this.opts.scale / 3;
    ctx.font = `700 ${Math.round(11 * Math.max(s, 0.8))}px -apple-system, system-ui, sans-serif`;
    if (it.kind === "scuffle") {
      const { face, cloud } = SCUFFLE;
      if (T >= face && T < face + cloud) {
        const cx = (it.a.x + it.b.x + it.b.w) / 2, span = (it.a.w + it.b.w) * 0.65, hgt = Math.max(it.a.h, it.b.h);
        for (const p of it.puffs) {
          const jx = Math.sin(T * 30 + p.dx * 9) * 3, jy = Math.cos(T * 27 + p.dy * 7) * 3;
          const size = Math.round(p.r * hgt * 0.55 / 3) * 3 + 6;
          ctx.fillStyle = p.dy > 0.6 ? "#d9d4e2" : "#f4f1f8";
          ctx.fillRect(Math.round(cx + p.dx * span - size / 2 + jx), Math.round(ground - hgt * (0.15 + p.dy * 0.75) - size / 2 + jy), size, size);
        }
        const k = Math.floor(T * 10);
        const cols = [it.a.p.color, it.b.p.color];
        for (let i = 0; i < 3; i++) {
          const ang = (k * 2.3 + i * 2.1), rx = Math.cos(ang) * span * 1.1, ry = Math.sin(ang) * hgt * 0.5;
          ctx.fillStyle = cols[(k + i) % 2]; ctx.fillRect(Math.round(cx + rx), Math.round(ground - hgt * 0.5 + ry), 3 * s * 2, 3 * s * 2);
          ctx.fillStyle = "#FFC83D"; ctx.fillText("✦", cx - rx * 0.8, ground - hgt * 0.5 - ry * 0.9);
        }
      }
      if (T >= face + cloud && T < SCUFFLE_TOTAL && it.loser) {
        const l = it.loser, cx = l.x + l.w / 2, top = ground - l.h - 6;
        ctx.fillStyle = "#FFC83D";
        for (let i = 0; i < 3; i++) { const a = T * 6 + i * 2.09; ctx.fillText("✦", cx + Math.cos(a) * 12 * s - 4, top + Math.sin(a) * 4); }
      }
    } else if (it.kind === "wave") {
      const k = Math.min(1, T / 1.2), cx = (it.a.x + it.b.x + it.b.w) / 2;
      ctx.globalAlpha = 1 - k; ctx.fillStyle = "#FF6FB5";
      ctx.fillText("♥", cx - 5, ground - Math.max(it.a.h, it.b.h) - 4 - 16 * k * s * 1.4);
      ctx.globalAlpha = 1;
    } else if (it.kind === "dance") {
      const c = it.a, cx = c.x + c.w / 2;
      ctx.fillStyle = "#ffffff";
      for (let i = 0; i < 2; i++) { const k = ((T + i * 0.7) % 1.4) / 1.4; ctx.globalAlpha = 1 - k; ctx.fillText("♪", cx + (i ? 10 : -16) * s, ground - c.h - 6 - k * 22 * s); }
      ctx.globalAlpha = 1;
    }
  }
}

// ---------- Labels ----------
// Mirrors Labels.swift: soft state colours, glyph or dot marks, and the hush, attention and pixel styles.
const BADGE = { done: "✓", blocked: "?", error: "✗" };
const TONE = { done: "done", blocked: "waiting", error: "error" };
const SOFT = { dark: { done: "#9CCBA8", waiting: "#E9C07A", error: "#E79A91" }, light: { done: "#4F8F61", waiting: "#A87410", error: "#B5524A" } };
const PIXEL_ICONS = {
  "✓": ["......#", ".....##", "#...##.", "##.##..", ".###...", "..#...."],
  "?": [".###.", "#...#", "...#.", "..#..", ".....", "..#.."],
  "✗": ["#...#", ".#.#.", "..#..", ".#.#.", "#...#"],
};
const DETAIL_STYLES = ["pill", "bubble", "hush", "attention", "pixel"];
const FADES_IDLE = ["hush", "attention", "pixel"];
const SYS = "-apple-system, system-ui, sans-serif";
function drawLabels(ctx, items, style, marks, W, ground, maxH) {
  if (style === "none") return;
  const fontAct = `italic 400 9px ${SYS}`;
  const anyAct = style !== "tag" && items.some(i => i.activity);
  const twoLines = DETAIL_STYLES.includes(style);
  const roomy = style === "hush" || style === "attention" || style === "pixel";
  const baseH = style === "pixel" ? 33 : roomy ? 31 : twoLines ? 28 : style === "minimal" ? 14 : 18;
  const rowStep = Math.max(anyAct ? (twoLines ? 42 : 32) : 30, baseH + (anyAct ? 11 : 0) + 2);
  const ends = Array(Math.max(3, Math.floor((ground - maxH - 38) / rowStep) + 1)).fill(-1e9);
  const fontTitle = style === "sign" ? `700 10px ${SYS}` : style === "tag" ? `600 10px ${SYS}` : style === "pixel" ? `500 12px "Pixelify Sans", ${SYS}` : `600 11px ${SYS}`;
  const markSize = style === "sign" || style === "tag" ? 10 : 11;
  const fontDetail = `400 9px ${SYS}`;
  const sorted = items.filter(i => i.alpha > 0).sort((a, b) => a.x - b.x);
  for (const it of sorted) {
    const a = it.c.a, glyph = BADGE[a.state], tone = TONE[a.state];
    const detail = `${a.agent} · ${a.folder} · ${a.session}` + (it.showTokens ? ` · ${fmtTokens(a.tokens || 0)}` : "");
    const icon = style === "pixel" && marks !== "dot" ? PIXEL_ICONS[glyph] : null;
    ctx.font = `600 ${markSize}px ${SYS}`;
    const bw = !glyph ? 0 : marks === "dot" ? 11 : icon ? icon[0].length * 1.5 + 5 : ctx.measureText(glyph + " ").width;
    ctx.font = fontTitle;
    const tw = ctx.measureText(a.title).width + bw;
    ctx.font = fontDetail;
    const dw = twoLines ? ctx.measureText(detail).width : 0;
    const act = style !== "tag" ? it.activity : null;
    ctx.font = fontAct;
    const aw = act ? ctx.measureText(act).width : 0;
    const padX = style === "minimal" ? 0 : roomy ? 8 : style === "tag" ? 9 : 6;
    const w = Math.ceil(Math.max(tw, dw, aw)) + padX * 2;
    const h = baseH + (act ? 11 : 0);
    const x = Math.min(Math.max(it.x - w / 2, 2), W - w - 2);
    let level = ends.findIndex(e => e + 6 < x); if (level < 0) level = ends.indexOf(Math.min(...ends));
    ends[level] = x + w;
    const lift = (it.r && it.r.labelLift) || 0;
    const y = ground - maxH - 10 - h - level * rowStep - lift;
    ctx.save(); ctx.globalAlpha = it.alpha * (FADES_IDLE.includes(style) && a.state === "idle" ? 0.55 : 1);
    const textY = y + (style === "pixel" ? 17 : roomy ? 15 : twoLines ? 13 : style === "minimal" ? 11 : 13);
    const detailY = y + (style === "pixel" ? 28 : roomy ? 26 : 24) + (act ? 11 : 0);
    let ink = "#fff", sub = "rgba(255,255,255,0.65)", onLight = false, markInk = null;
    if (level > 0 && (roomy || style === "pill" || style === "tag")) tether(ctx, it, x, w, y + h, ground - maxH - 6 - lift);
    if (style === "pill") {
      ctx.fillStyle = "rgba(0,0,0,0.55)"; ctx.beginPath(); ctx.roundRect(x, y, w, h, 6); ctx.fill();
    } else if (style === "hush") {
      ctx.fillStyle = "rgba(0,0,0,0.36)"; ctx.beginPath(); ctx.roundRect(x, y, w, h, 7); ctx.fill();
      ctx.strokeStyle = "rgba(255,255,255,0.16)"; ctx.lineWidth = 0.5; ctx.beginPath(); ctx.roundRect(x + 0.25, y + 0.25, w - 0.5, h - 0.5, 7); ctx.stroke();
      ink = "rgba(255,255,255,0.94)"; sub = "rgba(255,255,255,0.6)";
    } else if (style === "attention") {
      if (tone === "waiting") {
        ctx.save(); ctx.shadowColor = "rgba(0,0,0,0.18)"; ctx.shadowBlur = 4; ctx.shadowOffsetY = 1;
        ctx.fillStyle = "#FFF2DA"; ctx.beginPath(); ctx.roundRect(x + 0.5, y + 0.5, w - 1, h - 1, 7); ctx.fill(); ctx.restore();
        ctx.strokeStyle = "rgba(212,152,52,0.55)"; ctx.lineWidth = 1; ctx.stroke();
        ink = "#3B2805"; sub = "#7A5A22"; onLight = true;
      } else if (tone === "error") {
        ctx.fillStyle = "rgba(70,22,20,0.72)"; ctx.beginPath(); ctx.roundRect(x + 0.5, y + 0.5, w - 1, h - 1, 7); ctx.fill();
        ctx.strokeStyle = "rgba(255,160,150,0.35)"; ctx.lineWidth = 0.5; ctx.stroke();
        ink = "#FFE1DC"; sub = "rgba(255,214,208,0.7)";
      } else {
        ctx.shadowColor = "rgba(0,0,0,0.45)"; ctx.shadowBlur = 3; ctx.shadowOffsetY = 1;
        sub = "rgba(255,255,255,0.72)";
      }
    } else if (style === "pixel") {
      const n = 2;
      ctx.fillStyle = "rgba(24,22,32,0.8)"; ctx.beginPath();
      [[x, y + n], [x + n, y + n], [x + n, y], [x + w - n, y], [x + w - n, y + n], [x + w, y + n], [x + w, y + h - n], [x + w - n, y + h - n],
        [x + w - n, y + h], [x + n, y + h], [x + n, y + h - n], [x, y + h - n]].forEach(([px, py], i) => i ? ctx.lineTo(px, py) : ctx.moveTo(px, py));
      ctx.closePath(); ctx.fill();
      ink = "#F1EEF7"; sub = "rgba(241,238,247,0.58)";
    } else if (style === "minimal") {
      ctx.shadowColor = "rgba(0,0,0,0.9)"; ctx.shadowBlur = 3; ctx.shadowOffsetY = 1;
    } else if (style === "bubble") {
      ctx.fillStyle = "rgba(255,255,255,0.92)";
      ctx.beginPath(); ctx.roundRect(x, y, w, h, 8); ctx.fill();
      const tx = Math.min(Math.max(it.x, x + 10), x + w - 10);
      const tipY = level > 0 ? y + h + 8 + level * 6 : y + h + 7;
      ctx.beginPath(); ctx.moveTo(tx - 4, y + h - 0.5); ctx.lineTo(tx + 4, y + h - 0.5); ctx.lineTo(Math.min(Math.max(it.x, x + 4), x + w - 4), Math.min(tipY, it.top - 2)); ctx.closePath(); ctx.fill();
      ink = "#1d1b22"; sub = "#5d5867"; onLight = true;
    } else if (style === "sign") {
      const sx = Math.round(it.x) - 1, top = y + h, bottom = it.top;
      ctx.fillStyle = "#6B4A2B"; ctx.fillRect(sx, top, 2, Math.max(0, bottom - top));
      ctx.fillStyle = "#F3E3C3"; ctx.strokeStyle = "#8A6A43"; ctx.lineWidth = 1;
      ctx.beginPath(); ctx.roundRect(x + 0.5, y + 0.5, w - 1, h - 1, 2); ctx.fill(); ctx.stroke();
      ink = "#4A3520"; sub = "#7a6247"; onLight = true;
    } else if (style === "tag") {
      const col = it.c.p.color;
      ctx.fillStyle = col; ctx.beginPath(); ctx.roundRect(x, y, w, h, h / 2); ctx.fill();
      ink = luminance(col) > 0.55 ? "#141414" : "#ffffff"; markInk = ink;
    }
    let tx = x + padX;
    if (glyph) {
      ctx.fillStyle = markInk || SOFT[onLight ? "light" : "dark"][tone];
      if (marks === "dot") { ctx.beginPath(); ctx.arc(tx + 3, textY - 3.5, 3, 0, Math.PI * 2); ctx.fill(); }
      else if (icon) icon.forEach((row, ry) => [...row].forEach((ch, rx) => { if (ch === "#") ctx.fillRect(tx + rx * 1.5, textY - 9.5 + ry * 1.5, 1.5, 1.5); }));
      else { ctx.font = `600 ${markSize}px ${SYS}`; ctx.fillText(glyph + " ", tx, textY); }
      tx += bw;
    }
    ctx.font = fontTitle; ctx.fillStyle = ink; ctx.fillText(a.title, tx, textY);
    if (act) { ctx.font = fontAct; ctx.fillStyle = sub; ctx.fillText(act, x + padX, textY + 11); }
    if (twoLines) { ctx.font = fontDetail; ctx.fillStyle = sub; ctx.fillText(detail, x + padX, detailY); }
    ctx.restore();
  }
}
function tether(ctx, it, x, w, yTop, yBottom) {
  ctx.strokeStyle = "rgba(255,255,255,0.25)"; ctx.lineWidth = 1;
  ctx.beginPath(); ctx.moveTo(it.x, yBottom); ctx.lineTo(Math.min(Math.max(it.x, x + 6), x + w - 6), yTop); ctx.stroke();
}
