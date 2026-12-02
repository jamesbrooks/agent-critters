// docs/village.html: a live sample day, local replay of your own day files, and a postcard wall. Uses engine.js's critters (loaded first).
import { Sim, sampleDay, lifetime, addDay, parseDay, Layout, sortedBuckets, counts, addCounts, presentSec, isLandmark } from "./sim.js";
import { makeScene, drawVillage, hueColor, mix, clamp, drawStick, drawCloud, drawSun, drawHammer, drawBang, drawZ, bounds, HOME_H, rect } from "./art.js";

const $ = id => document.getElementById(id);
const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
const CRABS = CRITTERS.filter(c => c.group === "crab");
const FONT = '"Pixelify Sans", ui-monospace, monospace';

// ---- Words, as PeekText.swift has them ----
const BUILDING = { well: "Well", windmill: "Windmill", workshop: "Workshop", bell: "Bell tower", bakery: "Bakery", library: "Library", bridge: "Bridge", dock: "Harbour", lighthouse: "Lighthouse" };
const HOME_WORD = ["", "tent", "hut", "cottage", "house"];
const blueprintText = (b, name) => b.civic ? BUILDING[b.civic] : `${name(b.clan)}'s ${HOME_WORD[b.level]}`;
const hhmm = m => String(Math.floor(m / 60) % 24).padStart(2, "0") + ":" + String(Math.floor(m) % 60).padStart(2, "0");
function eventText(e, name) {
  switch (e.kind) {
    case "pitched": return `${name(e.clan)} pitched a tent`;
    case "started": return "Started building " + blueprintText(e.blueprint, name);
    case "finished": return blueprintText(e.blueprint, name) + " finished";
    case "lamp": return e.clan ? `${name(e.clan)} committed, so a lamp was lit` : "A commit lit a lamp";
    case "farm": return "A compaction dug a farm plot";
    case "harvest": return "A farm plot was harvested";
    case "fix": return `${name(e.clan)} fixed the failing tests`;
  }
  return "";
}
const toastText = e => ({ pitched: "Tent pitched", started: "Building started", finished: "Built!", lamp: "Lamp lit", farm: "Plot dug", harvest: "Harvest", fix: "Tests fixed" })[e.kind];
function nextText(v, name) {
  const n = v.next;
  if (!n) return "";
  const parts = ["Next: " + blueprintText(n.blueprint, name)];
  for (const k of ["timber", "stone", "grain"]) if (n.cost[k] > 0) parts.push(`${n.cost[k]} ${k}`);
  if (n.gate) parts.push("needs " + n.gate);
  return parts.join(" · ");
}
const DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"], MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
function dateLabel(day) {
  const [y, m, d] = day.split("-").map(Number);
  const date = new Date(Date.UTC(y, m - 1, d));
  return Number.isNaN(date.getTime()) ? day : `${DAYS[date.getUTCDay()]} ${d} ${MONTHS[m - 1]}`;
}
const addDays = (day, n) => { const [y, m, d] = day.split("-").map(Number); return new Date(Date.UTC(y, m - 1, d + n)).toISOString().slice(0, 10); };
const plural = (n, word) => `${n} ${word}${n === 1 ? "" : "s"}`;
function names(list) { return list.length <= 1 ? list.join("") : list.slice(0, -1).join(", ") + " and " + list[list.length - 1]; }

// ---- The critters walking in front: one per agent present in a clan's current slot, at the village pixel as in the prototype ----
function statesFor(c) {
  const n = Math.min(3, c.agents);
  if (!n) return [];
  const secs = [["working", c.workSec], ["blocked", c.blockedSec], ["done", c.doneSec], ["idle", c.idleSec]];
  const total = secs.reduce((a, [, s]) => a + s, 0);
  if (!total) return Array(n).fill("working");
  const shares = secs.map(([k, s]) => { const exact = (s * n) / total; return { k, n: Math.floor(exact), r: exact - Math.floor(exact) }; });
  let left = n - shares.reduce((a, x) => a + x.n, 0);
  for (const x of [...shares].sort((a, b) => b.r - a.r)) if (left-- > 0) x.n++;
  return shares.flatMap(x => Array(x.n).fill(x.k));
}

const PX = 1;
class Crowd {
  constructor(seed) { this.seed = seed; this.actors = new Map(); }
  clear() { this.actors.clear(); }

  sync(view, jump) {
    const want = new Map();
    for (const d of view.v.districts) {
      const c = view.slotCounts(d.clan);
      statesFor(c).forEach((state, i) => want.set(`${d.clan}#${i}`, { d, i, state, c }));
    }
    for (const [key, a] of this.actors) if (!want.has(key)) { this.actors.delete(key); if (!jump) view.puff(a.x, 6); }
    for (const [key, w] of want) {
      let a = this.actors.get(key);
      if (!a) {
        const p = personality(`${this.seed}:${key}`, CRABS);
        const w0 = spriteRows(p.critter, { hat: p.hat })[0].length * PX;
        const spot = w.d.x + (w.i % 2 ? 1 : -1) * (14 + w.i * 8);
        a = { key, clan: w.d.clan, i: w.i, p, w: w0, x: clamp(spot, 6 + w0 / 2, Layout.width - 6 - w0 / 2), dir: w.i % 2 ? -1 : 1, clock: Math.random() * 4,
          drop: jump ? 1 : 0, pause: 0, target: null, since: view.minute };
        this.actors.set(key, a);
      }
      if (a.state !== w.state) { a.since = view.minute; a.target = null; }
      a.state = w.state; a.c = w.c; a.d = w.d;
    }
    // Two or more resting critters of a clan sit at its campfire, as on the strip.
    view.fires = new Map();
    for (const d of view.v.districts) {
      const resting = [...this.actors.values()].filter(a => a.clan === d.clan && (a.state === "done" || a.state === "blocked"));
      for (const a of this.actors.values()) if (a.clan === d.clan) a.seat = null;
      if (resting.length >= 2) {
        resting.forEach((a, n) => { const side = n % 2 ? 1 : -1; a.seat = d.fireX + side * (a.w / 2 + 3 + Math.floor(n / 2) * (a.w - 6)); });
        view.fires.set(d.clan, 1);
      }
    }
    if (jump) for (const a of this.actors.values()) { a.x = a.seat ?? a.x; a.target = null; }
  }

  goal(a, view) {
    if (a.seat != null) return a.seat;
    if (a.state === "idle" || a.state === "blocked") return a.x;
    const home = a.d.x, v = view.v;
    if (a.state === "working") {
      const own = v.sites.find(s => !s.blueprint.civic && s.blueprint.clan === a.clan);
      const civic = v.sites.filter(s => s.blueprint.civic).sort((x, y) => Math.abs(x.x - home) - Math.abs(y.x - home))[0];
      const site = a.i === 0 ? own || civic : civic || own;
      if (site) { a.job = "build"; return site.x + (a.i % 2 ? 1 : -1) * (6 + a.w / 2); }
    }
    a.job = null;
    if (a.target == null || a.pause > 0) return a.target ?? a.x;
    return a.target;
  }

  update(dt, view) {
    for (const a of this.actors.values()) {
      a.clock += dt;
      if (a.drop < 1) a.drop = Math.min(1, a.drop + dt / 0.5);
      let goal = this.goal(a, view);
      const roam = a.seat == null && a.job !== "build" && (a.state === "working" || a.state === "done");
      if (roam && (a.target == null || Math.abs(a.target - a.x) < 1)) {
        if (a.target != null && a.pause <= 0) a.pause = 0.6 + Math.random() * (a.state === "done" ? 3 : 1.2);
        a.pause -= dt;
        if (a.pause <= 0 || a.target == null) {
          const span = a.state === "working" ? 60 : 26, home = a.d.x;
          a.target = clamp(home + (Math.random() * 2 - 1) * span, 6 + a.w / 2, Layout.width - 6 - a.w / 2);
          if (a.state === "working" && Math.random() < 0.3) a.target = Layout.storeX + 8;
          a.pause = 0;
        }
        goal = a.target;
      }
      const speed = a.state === "working" ? 16 * a.p.speed : 6 * a.p.speed;
      const gap = goal - a.x;
      a.walking = Math.abs(gap) > 0.8 && a.drop >= 1;
      if (a.walking) { a.dir = Math.sign(gap); a.x += Math.sign(gap) * Math.min(Math.abs(gap), speed * dt); }
      else if (a.seat != null) a.dir = a.x < a.d.fireX ? 1 : -1;
    }
  }

  draw(l, G, view) {
    const sorted = [...this.actors.values()].sort((a, b) => (a.seat != null) - (b.seat != null) || a.x - b.x);
    for (const a of sorted) {
      const clk = a.clock, st = a.state, atSite = a.job === "build" && !a.walking;
      const walk = a.walking ? Math.floor(clk / 0.14) % 2 : 0;
      let raised = st === "working" ? Math.floor(clk / 0.5) % 2 === 0 : st === "blocked" ? Math.floor(clk / 0.25) % 2 === 0 : false;
      if (atSite) raised = Math.floor(clk * 3) % 2 === 0;
      let lift = st === "blocked" ? Math.round(Math.abs(Math.sin(clk * 5)) * 2) : st === "working" && walk ? 1 : 0;
      if (a.drop < 1) lift = Math.round((1 - a.drop * a.drop) * 40);
      const crit = a.p.critter;
      const rows = spriteRows(crit, { walk, raised: raised || a.drop < 1, eyesShut: st === "idle", hat: a.p.hat, flipped: !!crit.facesWalk && a.dir > 0 });
      const w = rows[0].length * PX, h = rows.length * PX, left = Math.round(a.x - w / 2), bottom = G - lift;
      l.save();
      if (st === "idle") l.globalAlpha = 0.75;
      drawRows(l, rows, palette(crit, a.p), left, bottom, PX);
      l.restore();
      const top = bottom - h;
      if (atSite) drawHammer(l, a.dir > 0 ? left + w : left - 3, top + 4 + (Math.floor(clk * 3) % 2));
      if (a.seat != null) {
        const dir = a.x < a.d.fireX ? 1 : -1;
        drawStick(l, dir > 0 ? left + w - 1 : left, bottom - Math.floor(h / 3), dir, view.minute - a.since, view.t);
      }
      if (st === "blocked") drawBang(l, Math.round(a.x) - 1, top - 9);
      if (st === "idle") { const z = Math.floor(clk / 0.8) % 3; for (let k = 0; k <= z; k++) drawZ(l, left + w + k * 4, top + 2 - k * 4); }
      if (a.i === 0 && a.c) {
        if (a.c.testsFail > 0 && !a.c.testsPass) drawCloud(l, Math.round(a.x), top - 7, view.t, true);
        else if (a.c.testsPass > 0) drawSun(l, Math.round(a.x), top - 6, view.t);
        const ducks = Math.min(5, a.c.subagents);
        for (let k = 0; k < ducks; k++) drawDuck(l, Math.round(a.x - a.dir * (w / 2 + 4 + k * 7)), G, a.p.color, a.walking ? (Math.floor(clk / 0.14) + k) % 2 : 0, a.dir);
      }
    }
  }
}

const DUCK = ["D....D", "BPBBPB", ".BBBB."], DUCK_FEET = [["L.LL.L"], [".L..L."]];
function drawDuck(l, cx, G, color, step, dir) {
  const rows = [...DUCK, ...DUCK_FEET[step]].map(r => dir > 0 ? r : [...r].reverse().join(""));
  const pal = { B: color, D: mix(color, "#000000", 0.45), L: mix(color, "#000000", 0.45), P: "#141414" };
  rows.forEach((row, y) => [...row].forEach((ch, x) => { if (pal[ch]) rect(l, cx - 3 + x, G - rows.length + y, 1, 1, pal[ch]); }));
}

// ---- A village on a canvas, at a whole number of screen pixels per art pixel ----
class VillageView {
  constructor(host, { seed, label }) {
    this.host = host; this.S = makeScene(Layout.width, 64);
    this.cv = document.createElement("canvas"); this.cv.className = "village";
    this.cv.setAttribute("role", "img"); this.cv.setAttribute("aria-label", label);
    host.append(this.cv);
    this.ctx = this.cv.getContext("2d");
    this.crowd = new Crowd(seed); this.puffs = []; this.toasts = []; this.fires = new Map(); this.t = 0;
    this.visible = true;
    new ResizeObserver(() => this.resize()).observe(host);
    host.addEventListener("scroll", () => this.draw(), { passive: true });
    new IntersectionObserver(es => { this.visible = es[0].isIntersecting; }, { rootMargin: "100px" }).observe(host);
    this.resize();
  }

  resize() {
    const dpr = window.devicePixelRatio || 1, css = this.host.clientWidth;
    const k = Math.max(Math.ceil(dpr * 1.25), Math.floor((css * dpr) / this.S.W));
    if (k === this.k && dpr === this.dpr) return;
    const centre = this.host.scrollWidth > this.host.clientWidth ? (this.host.scrollLeft + this.host.clientWidth / 2) / this.host.scrollWidth : 0.45;
    this.k = k; this.dpr = dpr;
    this.cv.width = this.S.W * k; this.cv.height = this.S.H * k;
    this.cv.style.width = `${(this.S.W * k) / dpr}px`; this.cv.style.height = `${(this.S.H * k) / dpr}px`;
    this.host.scrollLeft = Math.max(0, centre * this.host.scrollWidth - this.host.clientWidth / 2);
    this.draw();
  }

  load(day, life) {
    this.day = day; this.life = life; this.through = undefined; this.crowd.clear(); this.puffs = []; this.toasts = [];
    this.slots = new Map();
    for (const b of day.buckets) {
      const key = `${b.minute}|${b.clan}`;
      if (!this.slots.has(key)) this.slots.set(key, counts());
      addCounts(this.slots.get(key), b.counts);
    }
    const active = sortedBuckets(day).filter(b => presentSec(b.counts) > 0 || b.counts.agents > 0);
    this.first = active.length ? active[0].minute : 9 * 60;
    this.last = active.length ? active[active.length - 1].minute + 15 : 18 * 60;
  }

  slotCounts(clan, minute = this.minute) { return this.slots.get(`${Math.floor(minute / 15) * 15}|${clan}`) || counts(); }

  setMinute(minute, jump = true) {
    this.minute = minute;
    const through = Math.floor(minute / 15) * 15 - 15;
    if (through !== this.through) {
      const before = this.v;
      this.v = Sim.fold(this.day, this.life, through);
      const forward = before && this.through != null && through === this.through + 15;
      if (forward && !jump) {
        const fresh = this.v.events.slice(before.events.length).filter(e => e.kind !== "harvest" || Math.random() < 0.5);
        fresh.slice(-3).forEach((e, n) => { this.puff(e.x, e.kind === "finished" ? 12 : 5); this.toasts.push({ text: toastText(e), x: e.x, t: -0.7 * n, big: e.kind === "finished" }); });
      }
      this.through = through;
      this.slot = undefined;
    }
    const slot = Math.floor(minute / 15) * 15;
    if (slot !== this.slot) { this.slot = slot; this.crowd.sync(this, jump); this.live = this.liveSignals(); }
    if (jump) { this.toasts = []; this.draw(); }
  }

  liveSignals() {
    const live = { working: false, commandRunning: false, blocked: false, lastTest: null, litClans: new Set() };
    for (const d of this.v.districts) {
      const c = this.slotCounts(d.clan);
      if (c.workSec > 0) { live.working = true; live.litClans.add(d.clan); }
      if (c.cmds > 0 && c.workSec > 0) live.commandRunning = true;
      if (c.blockedSec > 0) live.blocked = true;
    }
    for (const b of sortedBuckets(this.day)) {
      if (b.minute > this.slot) break;
      if (b.counts.testsFail) live.lastTest = "fail";
      if (b.counts.testsPass) live.lastTest = "pass";
    }
    return live;
  }

  puff(x, n) { for (let i = 0; i < n; i++) this.puffs.push({ x: x + (Math.random() * 2 - 1) * 6, y: -Math.random() * 6, vx: (Math.random() * 2 - 1) * 10, vy: -4 - Math.random() * 8, t: 0, life: 0.5 + Math.random() * 0.5 }); }

  tick(dt) {
    this.t += dt;
    this.crowd.update(dt, this);
    for (const p of this.puffs) { p.t += dt; p.x += p.vx * dt; p.y += p.vy * dt; }
    this.puffs = this.puffs.filter(p => p.t < p.life);
    for (const s of this.toasts) s.t += dt;
    this.toasts = this.toasts.filter(s => s.t < 2.6);
  }

  draw() {
    if (!this.v) return;
    const S = this.S, k = this.k, dpr = this.dpr, ctx = this.ctx, hour = this.minute / 60;
    drawVillage(S, this.v, { hour, t: this.t, live: this.live, fires: this.fires, puffs: this.puffs, actors: (l, G) => this.crowd.draw(l, G, this) });
    ctx.imageSmoothingEnabled = false;
    ctx.drawImage(S.cv, 0, 0, S.W * k, S.H * k);
    const G = S.G;
    const text = (str, x, y, { size = 10, color = "#fff", bg = "rgba(10,12,30,.55)", alpha = 1, align = "center", weight = 500 } = {}) => {
      ctx.save(); ctx.globalAlpha = alpha;
      ctx.font = `${weight} ${size * dpr}px ${FONT}`; ctx.textAlign = align; ctx.textBaseline = "alphabetic";
      const X = x * k, Y = y * k, w = ctx.measureText(str).width, pad = 4 * dpr;
      const left = align === "center" ? X - w / 2 - pad : X - pad;
      ctx.fillStyle = bg; ctx.beginPath(); ctx.roundRect(left, Y - size * dpr - dpr, w + pad * 2, size * dpr + 4 * dpr, 4 * dpr); ctx.fill();
      ctx.fillStyle = color; ctx.fillText(str, X, Y); ctx.restore();
    };
    const small = k / dpr < 2;
    for (const d of this.v.districts) text(d.hamlet, clamp(d.x, 30, S.W - 30), G - Math.max(HOME_H[d.level], 10) - 5, { size: small ? 9 : 10, color: mix(hueColor(d.hue), "#ffffff", 0.45) });
    for (const s of this.toasts) if (s.t >= 0) text(s.text, clamp(s.x, 30, S.W - 30), G - 36 - s.t * 5, { size: s.big ? 11 : 9.5, color: s.big ? "#ffe08a" : "#fff", alpha: clamp(2.4 - s.t, 0, 1), weight: s.big ? 700 : 500 });
    text(`${this.dateLabel} · ${hhmm(this.minute)}`, (this.host.scrollLeft * dpr) / k + 4, 11, { size: small ? 10 : 12, align: "left", weight: 600 });
  }
}

// ---- A player: a view, a HUD and a time slider ----
function player(root, { seed, label, rate, loop }) {
  const view = new VillageView(root.querySelector(".vstage"), { seed, label });
  const slider = root.querySelector("input[type=range]"), play = root.querySelector(".play"), clock = root.querySelector(".clock");
  const chips = root.querySelector(".chips"), next = root.querySelector(".next"), log = root.querySelector(".log");
  const state = { playing: !reduce, hold: 0, name: c => c };
  function hud() {
    const v = view.v, name = c => v.districts.find(d => d.clan === c)?.hamlet ?? c;
    const items = [["Timber", v.stock.timber], ["Stone", v.stock.stone], ["Grain", v.stock.grain], ["Lamps", v.lamps.length], ["Plots", v.farms.length]];
    chips.replaceChildren(...items.map(([k, n]) => Object.assign(document.createElement("span"), { textContent: `${k} ${n}` })));
    next.textContent = nextText(v, name) || "Nothing left to build today";
    const lines = v.events.slice(-3).reverse().map(e => Object.assign(document.createElement("li"), { textContent: `${hhmm(e.minute)}  ${eventText(e, name)}` }));
    log.replaceChildren(...(lines.length ? lines : [Object.assign(document.createElement("li"), { textContent: "Nobody's here yet." })]));
    clock.textContent = hhmm(view.minute);
    slider.value = Math.round(view.minute);
    slider.setAttribute("aria-valuetext", hhmm(view.minute));
    play.textContent = state.playing ? "Pause" : view.minute >= +slider.max ? "Play again" : "Play";
    play.setAttribute("aria-pressed", String(state.playing));
  }
  let lastHud = -1;
  const api = {
    view,
    load(day, life, { start, end, minute, dateText }) {
      view.load(day, life);
      view.dateLabel = dateText;
      start ??= Math.floor(view.first / 60) * 60;
      end ??= Math.max(start + 60, Math.ceil(view.last / 60) * 60);
      slider.min = start; slider.max = end; slider.step = 1;
      view.setMinute(minute ?? start, true);
      hud();
    },
    tick(dt) {
      if (!view.day || !view.visible || document.hidden) return;
      if (state.playing) {
        if (view.minute >= +slider.max) {
          state.hold += dt;
          if (!loop) { state.playing = false; hud(); }
          else if (state.hold > 3) { state.hold = 0; view.setMinute(+slider.min, true); }
        } else view.setMinute(Math.min(+slider.max, view.minute + dt * rate), false);
      }
      view.tick(dt);
      view.draw();
      if (Math.floor(view.minute) !== lastHud) { lastHud = Math.floor(view.minute); hud(); }
    },
  };
  slider.addEventListener("input", () => { view.setMinute(+slider.value, true); hud(); });
  play.addEventListener("click", () => {
    if (!state.playing && view.minute >= +slider.max) view.setMinute(+slider.min, true);
    state.playing = !state.playing; state.hold = 0; hud();
  });
  root.addEventListener("keydown", e => {
    if (e.target === slider || e.target.closest("input, button")) return;
    if (e.key === " ") { e.preventDefault(); play.click(); }
  });
  return api;
}

// ---- Live sample day ----
const players = [];
const live = player($("live"), { seed: "live", label: "A pixel village through one invented working day: critters walk between tents and building sites as the village grows.", rate: 10, loop: true });
players.push(live);
const busyNames = { low: "Quiet", medium: "Normal", high: "Flat out", weekend: "Weekend" };
let busy = "medium", seed = 1;
function loadLive() {
  const dayName = busy === "weekend" ? "2026-12-05" : "2026-12-02";
  const day = sampleDay(busy, seed, dayName);
  live.load(day, lifetime(), { start: 7 * 60, end: 21 * 60, minute: reduce ? 18 * 60 : 7 * 60 + 30, dateText: dateLabel(dayName) });
  $("seed").value = seed;
  const v = Sim.fold(day, lifetime());
  const hamlets = v.districts.map(d => d.hamlet);
  $("live-sum").textContent = hamlets.length
    ? `${names(hamlets)} · ${plural(v.totals.commits, "commit")} · ${plural(v.totals.testsPass, "test run")} passed by the end of the day`
    : "Nobody works today. The plot stays empty.";
}
const busyGroup = $("busy");
for (const key of ["low", "medium", "high", "weekend"]) {
  const b = Object.assign(document.createElement("button"), { type: "button", textContent: busyNames[key] });
  b.setAttribute("aria-pressed", String(key === busy));
  b.addEventListener("click", () => { busy = key; busyGroup.querySelectorAll("button").forEach(x => x.setAttribute("aria-pressed", String(x === b))); loadLive(); });
  busyGroup.append(b);
}
$("seed").addEventListener("change", () => { const n = Math.trunc(+$("seed").value); seed = Number.isFinite(n) ? clamp(n, 0, 4294967295) : 1; loadLive(); });
$("reseed").addEventListener("click", () => { seed = 1 + Math.floor(Math.random() * 9999); loadLive(); });
loadLive();

// ---- Your own days, replayed locally ----
const replay = player($("replay"), { seed: "replay", label: "Your village replayed from your day files.", rate: 10, loop: false });
players.push(replay);
let mine = new Map(), chain = [], picked = null;
function rebuild() {
  const days = [...mine.values()].sort((a, b) => a.day < b.day ? -1 : a.day > b.day ? 1 : 0);
  let life = lifetime();
  chain = days.map(day => { const before = life, v = Sim.fold(day, before); life = addDay(before, day, v); return { day, life: before, v }; });
  $("replay").hidden = !chain.length;
  const list = $("days");
  list.replaceChildren(...chain.map(entry => {
    const b = Object.assign(document.createElement("button"), { type: "button", textContent: dateLabel(entry.day.day) });
    b.title = entry.day.day;
    b.addEventListener("click", () => pick(entry));
    entry.button = b;
    return b;
  }));
  if (chain.length) pick(chain.find(e => e.day.day === picked) || chain[chain.length - 1]);
}
function pick(entry) {
  picked = entry.day.day;
  for (const e of chain) e.button.setAttribute("aria-pressed", String(e === entry));
  replay.load(entry.day, entry.life, { dateText: dateLabel(entry.day.day) });
  const v = entry.v, n = chain.indexOf(entry) + 1, landmarks = v.buildings.map(b => b.civic).filter(isLandmark);
  const bits = [`Day ${n} of ${chain.length}`, plural(v.totals.commits, "commit"), plural(v.totals.testsPass, "passing test run"), plural(v.lamps.length, "lamp") + " lit"];
  if (landmarks.length) bits.push("standing for good: " + landmarks.map(c => BUILDING[c]).join(", "));
  $("replay-sum").textContent = bits.join(" · ");
}
async function readFiles(files) {
  const errors = [];
  for (const file of [...files].slice(0, 400)) {
    if (file.size > 4 << 20) { errors.push(`${file.name}: too big for a day file`); continue; }
    try {
      const text = await new Promise((ok, fail) => { const r = new FileReader(); r.onload = () => ok(r.result); r.onerror = () => fail(new Error("couldn't read it")); r.readAsText(file); });
      const day = parseDay(text);
      mine.set(day.day, day);
    } catch (e) { errors.push(`${file.name}: ${e.message}`); }
  }
  $("errors").replaceChildren(...errors.slice(0, 8).map(text => Object.assign(document.createElement("li"), { textContent: text })));
  rebuild();
}
$("pick").addEventListener("click", () => $("files").click());
$("files").addEventListener("change", e => { readFiles(e.target.files); e.target.value = ""; });
const drop = $("drop");
drop.addEventListener("dragover", e => { e.preventDefault(); drop.classList.add("over"); });
drop.addEventListener("dragleave", () => drop.classList.remove("over"));
drop.addEventListener("drop", e => { e.preventDefault(); drop.classList.remove("over"); if (e.dataTransfer?.files?.length) readFiles(e.dataTransfer.files); });
$("sample-week").addEventListener("click", () => {
  mine = new Map();
  for (let n = 0; n < 7; n++) {
    const day = addDays("2026-11-30", n);
    mine.set(day, sampleDay(n >= 5 ? "weekend" : ["medium", "high", "medium", "low", "medium"][n], 40 + n, day));
  }
  $("errors").replaceChildren();
  picked = null;
  rebuild();
});
$("clear").addEventListener("click", () => { mine = new Map(); picked = null; $("errors").replaceChildren(); rebuild(); });

// ---- Postcards: three invented weeks, the last one on the wall ----
function postcards() {
  const wall = $("wall");
  let life = lifetime();
  const week = [];
  for (let n = 0; n < 21; n++) {
    const dayName = addDays("2026-11-16", n), weekday = n % 7;
    const day = sampleDay(weekday >= 5 ? "weekend" : ["medium", "high", "medium", "low", "high"][weekday], 70 + n, dayName);
    const v = Sim.fold(day, life);
    if (n >= 14) week.push({ day, v });
    life = addDay(life, day, v);
  }
  const S = makeScene(Layout.width, 64);
  for (const { day, v } of week) {
    drawVillage(S, v, { hour: 18.3, t: 1.3, live: {}, allLit: true, dusk: 0.45 });
    let [x0, x1] = bounds(v);
    x0 = Math.floor(x0 - 24); x1 = Math.ceil(x1 + 24);
    if (x1 - x0 < 320) { const mid = (x0 + x1) / 2; x0 = Math.round(mid - 160); x1 = x0 + 320; }
    x0 = clamp(x0, 0, Layout.width - 320); x1 = clamp(x1, x0 + 320, Layout.width);
    const scale = 3, cv = document.createElement("canvas");
    cv.width = (x1 - x0) * scale; cv.height = S.H * scale;
    const c = cv.getContext("2d"); c.imageSmoothingEnabled = false;
    c.drawImage(S.cv, x0, 0, x1 - x0, S.H, 0, 0, cv.width, cv.height);
    const hamlets = v.districts.map(d => d.hamlet);
    const caption = [dateLabel(day.day), plural(v.totals.commits, "commit"), `${v.totals.testsPass} tests passed`, plural(v.lamps.length, "lamp") + " lit"].join(" · ");
    cv.setAttribute("role", "img");
    cv.setAttribute("aria-label", hamlets.length ? `Postcard of ${names(hamlets)} at dusk` : "Postcard of a quiet, empty plot at dusk");
    const fig = document.createElement("figure"); fig.className = "postcard";
    const cap = document.createElement("figcaption");
    cap.append(Object.assign(document.createElement("strong"), { textContent: caption }), Object.assign(document.createElement("span"), { textContent: hamlets.length ? names(hamlets) : "A quiet day" }));
    fig.append(cv, cap);
    wall.append(fig);
  }
}
postcards();

// ---- One clock for every view ----
let last = performance.now();
function frame(now) {
  const dt = Math.min(0.1, (now - last) / 1000); last = now;
  for (const p of players) p.tick(dt);
  requestAnimationFrame(frame);
}
requestAnimationFrame(frame);
document.addEventListener("visibilitychange", () => { last = performance.now(); });
