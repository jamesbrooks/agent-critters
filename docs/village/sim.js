// A line-for-line port of Sources/AgentCritters/Village (Model, Layout, Sim, SampleDays). The Swift code is the source of truth; parity.mjs checks the two agree.

export const COUNT_NAMES = ["edits", "reads", "cmds", "testsPass", "testsFail", "fixes", "commits", "compactions", "subagents",
  "waits", "agents", "workSec", "doneSec", "idleSec", "blockedSec"];

const idiv = (a, b) => Math.trunc(a / b);

export function counts(init = {}) {
  const c = {};
  for (const n of COUNT_NAMES) c[n] = 0;
  return Object.assign(c, init);
}
export function addCounts(into, b) { for (const n of COUNT_NAMES) into[n] += b[n]; return into; }
export const cloneCounts = c => addCounts(counts(), c);
export const isEmpty = c => COUNT_NAMES.every(n => c[n] === 0);
export const presentSec = c => c.workSec + c.doneSec + c.idleSec + c.blockedSec;

export const stock = (timber = 0, stone = 0, grain = 0) => ({ timber, stone, grain });
const KINDS = ["timber", "stone", "grain"];
export const stockTotal = s => s.timber + s.stone + s.grain;
const covers = (a, b) => KINDS.every(k => a[k] >= b[k]);
const minus = (a, b) => stock(a.timber - b.timber, a.stone - b.stone, a.grain - b.grain);

export const slotName = minute => String(idiv(minute, 60)).padStart(2, "0") + ":" + String(minute % 60).padStart(2, "0");
export function slotMinute(slot) {
  const parts = String(slot).split(":");
  if (parts.length !== 2 || !/^[0-9]+$/.test(parts[0]) || !/^[0-9]+$/.test(parts[1])) return null;
  const h = +parts[0], m = +parts[1];
  return h < 48 && m < 60 ? h * 60 + m : null;
}

// ---- Layout.swift ----
export const Layout = {
  width: 504,
  homeSpots: [176, 330, 40, 262],
  fireOffset: -20,
  districtLamps: [-14, 13],
  roadLamps: [302, 78, 351, 284],
  maxLamps: 8,
  farmSpots: [80, 90, 100, 110],
  farmWidth: 9,
  storeX: 126,
  stream: [398, 424],
  seaX: 468,
  home: level => [{ w: 0, h: 0 }, { w: 13, h: 10 }, { w: 15, h: 15 }, { w: 19, h: 19 }, { w: 21, h: 25 }][level],
  civic: civic => ({
    well: { x: 150, w: 7, h: 10 }, windmill: { x: 66, w: 22, h: 28 }, workshop: { x: 214, w: 21, h: 15 },
    bell: { x: 292, w: 9, h: 24 }, bakery: { x: 362, w: 17, h: 17 }, library: { x: 232, w: 15, h: 18 },
    bridge: { x: 411, w: 32, h: 8 }, dock: { x: 462, w: 18, h: 10 }, lighthouse: { x: 490, w: 11, h: 34 },
  })[civic],
  alternatives: { windmill: 440, workshop: 382, bell: 198, bakery: 9 },

  // The day's arrangement from its seed: home spots in order of arrival, and the civic buildings moved to their other spot.
  plan(seed) {
    let r = seed >>> 0;
    r = Math.imul(r ^ (r >>> 16), 0x7feb352d) >>> 0;
    r = Math.imul(r ^ (r >>> 15), 0x846ca68b) >>> 0;
    r = (r ^ (r >>> 16)) >>> 0;
    const pool = Layout.homeSpots.slice(), homeSpots = [];
    let k = r % 24;
    while (pool.length) { homeSpots.push(pool.splice(k % pool.length, 1)[0]); k = idiv(k, pool.length + 1); }
    const bits = idiv(r, 24);
    const moved = new Set(["windmill", "workshop", "bell", "bakery"].filter((_, i) => (bits >> i) & 1));
    return { homeSpots, moved, civicX: civic => moved.has(civic) ? Layout.alternatives[civic] : Layout.civic(civic).x };
  },
};

// ---- Model.swift and Sim.swift ----
export const HOME = { none: 0, tent: 1, hut: 2, cottage: 3, house: 4 };
export const CIVIC_ORDER = ["well", "windmill", "workshop", "bell", "bakery"];
export const LANDMARK_ORDER = ["library", "dock", "lighthouse", "bridge"];
export const isLandmark = civic => ["library", "bridge", "dock", "lighthouse"].includes(civic);

// A blueprint is { civic } or { clan, level }.
export const bpEqual = (a, b) => a.civic ? a.civic === b.civic : !b.civic && a.clan === b.clan && a.level === b.level;
export const bpKey = b => b.civic || `${b.clan}.${b.level}`;

export const Sim = {
  workRate: 100, doneRate: 50, idleRate: 15,
  builderCap: 3 * 15 * 100,
  ripe: 600, harvestGrain: 2, tithe: 6,
  materialSec: 360, plotSec: 5400, settleSec: 900,

  cost(b) {
    const c = (t, s, g, l) => ({ stock: stock(t, s, g), labour: l });
    if (!b.civic) return [c(0, 0, 0, 0), c(0, 0, 0, 5), c(5, 4, 6, 44), c(6, 6, 12, 60), c(40, 32, 36, 220)][b.level];
    return {
      well: c(2, 4, 0, 24), windmill: c(8, 8, 18, 84), workshop: c(8, 8, 16, 80), bell: c(8, 14, 10, 88), bakery: c(12, 10, 22, 112),
      library: c(200, 220, 240, 0), dock: c(260, 300, 320, 0), lighthouse: c(320, 440, 360, 0), bridge: c(440, 560, 400, 0),
    }[b.civic];
  },

  // p: { counts (lifetime plus today, for landmarks), today, clanCommits(clan) today, farms }
  gate(b, p) {
    const need = (have, want, words) => have >= want ? null : `${want} ${words}`;
    const c = p.counts, t = p.today;
    if (!b.civic) {
      const commits = p.clanCommits(b.clan);
      return [null, null, need(commits, 2, "commits in this repo today"), need(commits, 4, "commits in this repo today"), need(commits, 15, "commits in this repo today")][b.level];
    }
    switch (b.civic) {
      case "well": return null;
      case "windmill": return need(t.commits, 5, "commits today");
      case "workshop": return need(t.testsPass + t.testsFail, 3, "test runs today");
      case "bell": return need(t.waits, 5, "waits answered today");
      case "bakery": return need(p.farms, 2, "farm plots");
      case "library": return need(c.commits, 25, "commits");
      case "dock": return need(c.compactions, 30, "compactions");
      case "lighthouse": return need(c.fixes, 30, "fixes");
      case "bridge": return need(c.commits, 100, "commits");
    }
  },

  lead: 50,
  typicalDay: { commits: 14, tests: 17, waits: 12, farms: 4 },

  // How much today's work so far favours a daily civic building, in thousandths of a typical day's worth.
  favour(civic, today, farms) {
    const t = Sim.typicalDay;
    switch (civic) {
      case "windmill": return idiv(today.commits * 1000, t.commits);
      case "workshop": return idiv((today.testsPass + today.testsFail) * 1000, t.tests);
      case "bell": return idiv(today.waits * 1000, t.waits);
      case "bakery": return idiv(farms * 1000, t.farms);
      default: return 0;
    }
  },

  labour: c => idiv(c.workSec * 100 + c.doneSec * 50 + c.idleSec * 15, 60),

  // Materials one bucket earns, in thirds: two thirds of a working time's pay split evenly, a third by the kinds of work done.
  materialThirds(c) {
    const w = stock(c.edits + c.subagents, c.cmds + c.testsPass + c.testsFail, c.reads);
    const total = stockTotal(w);
    const out = stock();
    for (const k of KINDS) out[k] = idiv(2 * c.workSec + (total > 0 ? idiv(3 * c.workSec * w[k], total) : c.workSec), Sim.materialSec);
    return out;
  },

  // The village after folding the day's buckets up to and including minute `through` (null for the whole day).
  fold(day, lifetime, through = null) {
    const f = new Fold(day, lifetime);
    const buckets = sortedBuckets(day).filter(b => !isEmpty(b.counts) && (through == null || b.minute <= through));
    let i = 0;
    while (i < buckets.length) {
      const minute = buckets[i].minute;
      const slot = new Map();
      while (i < buckets.length && buckets[i].minute === minute) {
        const b = buckets[i];
        if (!slot.has(b.clan)) slot.set(b.clan, counts());
        addCounts(slot.get(b.clan), b.counts);
        i++;
      }
      f.step(minute, [...slot.entries()].sort((a, b) => cmp(a[0], b[0])));
    }
    return f.result();
  },
};

const cmp = (a, b) => a < b ? -1 : a > b ? 1 : 0;
export const sortedBuckets = day => day.buckets.slice().sort((a, b) => a.minute - b.minute || cmp(a.clan, b.clan));

export function lifetime() {
  return { days: 0, counts: counts(), clans: new Map(), landmarks: new Set(), project: null, fund: stock() };
}

// Lifetime.adding: rolls the totals forward past `day`, keeping landmarks finished that day and the landmark still under way.
export function addDay(life, day, village) {
  const out = { days: life.days, counts: cloneCounts(life.counts), clans: new Map([...life.clans].map(([k, v]) => [k, cloneCounts(v)])),
    landmarks: new Set(life.landmarks), project: village.project, fund: { ...village.fund } };
  const active = day.buckets.filter(b => !isEmpty(b.counts));
  if (active.length) out.days += 1;
  for (const b of active) {
    addCounts(out.counts, b.counts);
    if (!out.clans.has(b.clan)) out.clans.set(b.clan, counts());
    addCounts(out.clans.get(b.clan), b.counts);
  }
  for (const b of village.buildings) if (isLandmark(b.civic)) out.landmarks.add(b.civic);
  return out;
}

class Fold {
  constructor(day, life) {
    this.day = day; this.life = life;
    this.village = { width: Layout.width, day: day.day, districts: [], buildings: [], sites: [], lamps: [], farms: [], stock: stock(), events: [],
      next: null, totals: counts(), project: null, fund: stock() };
    this.today = counts(); this.todayClans = new Map(); this.thirds = stock(); this.plotsDug = 0; this.work = [];
    this.built = new Set(life.landmarks); this.growth = []; this.districtLamps = new Map(); this.roadLamps = 0;
    this.clanCommits = new Map(); this.plan = Layout.plan(day.seed ?? 0);
    this.project = null; this.fund = stock(); this.titheCarry = stock();
    for (const civic of LANDMARK_ORDER) if (this.built.has(civic)) this.village.buildings.push({ civic, x: Layout.civic(civic).x });
    if (life.project && !this.built.has(life.project)) { this.project = life.project; this.fund = { ...life.fund }; }
  }

  get progress() {
    const total = addCounts(cloneCounts(this.life.counts), this.today);
    return { counts: total, today: this.today, farms: this.growth.length, clanCommits: clan => this.todayClans.get(clan)?.commits ?? 0 };
  }

  districtX(clan) { return this.village.districts.find(d => d.clan === clan)?.x ?? null; }
  note(minute, event, x) { this.village.events.push({ minute, ...event, x }); }

  step(minute, slot) {
    for (const [clan, c] of slot) {
      addCounts(this.today, c);
      if (!this.todayClans.has(clan)) this.todayClans.set(clan, counts());
      addCounts(this.todayClans.get(clan), c);
    }
    for (const [clan] of slot) {
      if (this.districtX(clan) != null || this.village.districts.length >= Layout.homeSpots.length) continue;
      const c = this.todayClans.get(clan);
      if (c.workSec < Sim.settleSec && c.commits === 0) continue;
      const x = this.plan.homeSpots[this.village.districts.length];
      const info = this.day.clans[clan];
      this.village.districts.push({ clan, hamlet: info?.hamlet ?? clan, hue: info?.hue ?? 0, x, fireX: x + Layout.fireOffset, level: HOME.none });
      const tent = { clan, level: HOME.tent };
      this.work.push({ blueprint: tent, x, done: 0, need: Sim.cost(tent).labour * 100 });
      this.note(minute, { kind: "pitched", clan }, x);
    }
    this.pickProject(minute);

    while (this.plotsDug < idiv(this.today.workSec, Sim.plotSec)) {
      this.plotsDug++;
      this.dig(minute);
    }
    for (const [clan, c] of slot) {
      const t = Sim.materialThirds(c);
      for (const k of KINDS) this.thirds[k] += t[k];
      this.earn(stock(idiv(this.thirds.timber, 3), idiv(this.thirds.stone, 3), idiv(this.thirds.grain, 3)));
      for (const k of KINDS) this.thirds[k] %= 3;
      for (let n = 0; n < c.commits; n++) {
        const made = (this.clanCommits.get(clan) ?? 0) + 1;
        this.clanCommits.set(clan, made);
        if (made % 2 === 1) this.lamp(minute, clan);
      }
      for (let n = 0; n < c.compactions; n++) this.dig(minute);
      for (let n = 0; n < c.fixes; n++) this.note(minute, { kind: "fix", clan }, this.districtX(clan) ?? Layout.storeX);
    }
    this.finishProject(minute);
    this.startSites(minute);

    let hands = slot.reduce((sum, [, c]) => sum + Sim.labour(c), 0);
    const isTent = w => !w.blueprint.civic && w.blueprint.level === HOME.tent;
    const order = [...this.work.keys()].filter(i => isTent(this.work[i])).concat([...this.work.keys()].filter(i => !isTent(this.work[i])));
    for (const i of order) {
      const w = this.work[i];
      const take = Math.min(hands, Sim.builderCap, w.need - w.done);
      w.done += take;
      hands -= take;
    }
    for (const w of this.work) if (w.done >= w.need) this.finish(minute, w);
    this.work = this.work.filter(w => w.done < w.need);

    if (slot.some(([, c]) => presentSec(c) > 0 || c.agents > 0)) {
      const spare = Math.min(50, idiv(hands, 30));
      for (let i = 0; i < this.growth.length; i++) {
        this.growth[i] += 100 + spare;
        while (this.growth[i] >= Sim.ripe) {
          this.growth[i] -= Sim.ripe;
          this.earn(stock(0, 0, Sim.harvestGrain));
          this.note(minute, { kind: "harvest" }, Layout.farmSpots[i] + idiv(Layout.farmWidth, 2));
        }
      }
      this.finishProject(minute);
    }
  }

  earn(income) {
    for (const k of KINDS) {
      const n = income[k];
      if (n <= 0) continue;
      let give = 0;
      if (this.project) {
        this.titheCarry[k] += n;
        const share = idiv(this.titheCarry[k], Sim.tithe);
        this.titheCarry[k] -= share * Sim.tithe;
        give = Math.min(share, Math.max(0, Sim.cost({ civic: this.project }).stock[k] - this.fund[k]));
      }
      this.fund[k] += give;
      this.village.stock[k] += n - give;
    }
  }

  lamp(minute, clan) {
    const v = this.village;
    if (v.lamps.length >= Layout.maxLamps) return;
    const lit = this.districtLamps.get(clan) ?? 0;
    const home = this.districtX(clan);
    if (home != null && lit < Layout.districtLamps.length) {
      this.districtLamps.set(clan, lit + 1);
      const x = home + Layout.districtLamps[lit];
      v.lamps.push({ x, clan });
      this.note(minute, { kind: "lamp", clan }, x);
    } else if (this.roadLamps < Layout.roadLamps.length) {
      const x = Layout.roadLamps[this.roadLamps++];
      v.lamps.push({ x, clan: null });
      this.note(minute, { kind: "lamp", clan: null }, x);
    }
  }

  dig(minute) {
    if (this.growth.length < Layout.farmSpots.length) {
      const x = Layout.farmSpots[this.growth.length];
      this.growth.push(0);
      this.note(minute, { kind: "farm" }, x);
    } else {
      for (let i = 0; i < this.growth.length; i++) this.growth[i] += Sim.ripe / 4;
    }
  }

  pickProject(minute) {
    if (this.project) return;
    const p = this.progress;
    const next = LANDMARK_ORDER.find(c => !this.built.has(c) && Sim.gate({ civic: c }, p) == null);
    if (!next) return;
    this.project = next;
    this.fund = stock();
    this.titheCarry = stock();
    this.note(minute, { kind: "started", blueprint: { civic: next } }, Layout.civic(next).x);
  }

  finishProject(minute) {
    const p = this.project;
    if (!p || !covers(this.fund, Sim.cost({ civic: p }).stock)) return;
    this.built.add(p);
    this.village.buildings.push({ civic: p, x: Layout.civic(p).x });
    this.note(minute, { kind: "finished", blueprint: { civic: p } }, Layout.civic(p).x);
    this.project = null;
    this.fund = stock();
    this.titheCarry = stock();
  }

  building(b) { return this.work.some(w => bpEqual(w.blueprint, b)); }

  // The well first. Then the first open gate in CIVIC_ORDER, unless today's work favours another open one by more than `lead` percent.
  nextCivic(p) {
    const open = CIVIC_ORDER.filter(c => !this.built.has(c) && !this.building({ civic: c }) && Sim.gate({ civic: c }, p) == null);
    if (!open.length) return undefined;
    if (open[0] === "well") return "well";
    const score = c => Sim.favour(c, this.today, this.growth.length);
    let best = open[0];
    for (const c of open) if (score(c) > score(best)) best = c;
    return score(best) * 100 > score(open[0]) * (100 + Sim.lead) ? best : open[0];
  }

  homeCandidates() {
    return this.village.districts.map((d, i) => ({ d, i }))
      .filter(({ d }) => d.level >= HOME.tent && d.level < HOME.house)
      .sort((a, b) => a.d.level - b.d.level || a.i - b.i)
      .map(({ d }) => ({ clan: d.clan, level: d.level + 1 }));
  }

  startSites(minute) {
    const p = this.progress;
    if (!this.work.some(w => w.blueprint.civic)) {
      const civic = this.nextCivic(p);
      if (civic) this.start(minute, { civic });
    }
    if (!this.work.some(w => !w.blueprint.civic && w.blueprint.level !== HOME.tent)) {
      const home = this.homeCandidates().find(b => Sim.gate(b, p) == null && covers(this.village.stock, Sim.cost(b).stock));
      if (home) this.start(minute, home);
    }
  }

  start(minute, b) {
    const cost = Sim.cost(b);
    if (!covers(this.village.stock, cost.stock)) return;
    this.village.stock = minus(this.village.stock, cost.stock);
    const x = b.civic ? this.plan.civicX(b.civic) : this.districtX(b.clan) ?? 0;
    this.work.push({ blueprint: b, x, done: 0, need: cost.labour * 100 });
    this.note(minute, { kind: "started", blueprint: b }, x);
  }

  finish(minute, w) {
    const b = w.blueprint;
    if (!b.civic) {
      const d = this.village.districts.find(d => d.clan === b.clan);
      if (d) d.level = b.level;
    } else {
      this.built.add(b.civic);
      this.village.buildings.push({ civic: b.civic, x: w.x });
    }
    this.note(minute, { kind: "finished", blueprint: b }, w.x);
  }

  nextBuild() {
    const p = this.progress;
    const first = this.nextCivic(p);
    let candidates = first ? [{ civic: first }] : [];
    candidates = candidates.concat(CIVIC_ORDER.filter(c => !this.built.has(c) && !this.building({ civic: c }) && c !== first).map(c => ({ civic: c })));
    candidates = candidates.concat(this.homeCandidates().filter(b => !this.building(b)));
    if (this.project) candidates.push({ civic: this.project });
    candidates = candidates.concat(LANDMARK_ORDER.filter(c => !this.built.has(c) && c !== this.project).map(c => ({ civic: c })));
    const pick = candidates.find(b => Sim.gate(b, p) == null) ?? candidates[0];
    if (!pick) return null;
    const cost = Sim.cost(pick);
    const left = pick.civic && pick.civic === this.project ? minus(cost.stock, this.fund) : { ...cost.stock };
    return { blueprint: pick, cost: left, labour: cost.labour, gate: Sim.gate(pick, p) };
  }

  result() {
    const out = this.village;
    out.sites = this.work.map(w => ({ blueprint: w.blueprint, x: w.x, progress: w.done / Math.max(1, w.need) }));
    if (this.project) {
      const need = stockTotal(Sim.cost({ civic: this.project }).stock);
      out.sites.push({ blueprint: { civic: this.project }, x: Layout.civic(this.project).x, progress: stockTotal(this.fund) / Math.max(1, need) });
    }
    out.farms = this.growth.map((g, i) => ({ x: Layout.farmSpots[i], growth: g / Sim.ripe }));
    out.totals = this.today;
    out.project = this.project;
    out.fund = { ...this.fund };
    out.next = this.nextBuild();
    return out;
  }
}

// ---- Personality.swift's SeededRandom: FNV-1a seeded SplitMix64 ----
const M64 = (1n << 64n) - 1n;
export class SeededRandom {
  constructor(seed) {
    let h = 0xCBF29CE484222325n;
    for (const byte of new TextEncoder().encode(seed)) h = ((h ^ BigInt(byte)) * 0x100000001B3n) & M64;
    this.state = h;
  }
  next() {
    this.state = (this.state + 0x9E3779B97F4A7C15n) & M64;
    let z = this.state;
    z = ((z ^ (z >> 30n)) * 0xBF58476D1CE4E5B9n) & M64;
    z = ((z ^ (z >> 27n)) * 0x94D049BB133111EBn) & M64;
    return z ^ (z >> 31n);
  }
}

// ---- SampleDays.swift ----
export const BUSY = ["low", "medium", "high", "weekend", "typical"];
export const SAMPLE_CLANS = [
  ["k3f9a", { hamlet: "Mossbury", hue: 27 }],
  ["k81c0", { hamlet: "Pebblewick", hue: 174 }],
  ["k5d27", { hamlet: "Fernholm", hue: 330 }],
  ["kb4e1", { hamlet: "Wickford", hue: 262 }],
];

function profile(busy) {
  const p = (agents, repos, start, hours, leftOpen, turn, gap, blocked, wait, test, commit, subagent) =>
    ({ agents, repos, start, hours, leftOpen, turn, gap, blocked, wait, test, commit, subagent });
  if (busy === "medium") return p(4, 3, [8, 13], [3, 6], 0.4, 14, 10, 0.35, 8, 0.5, 0.45, 0.03);
  if (busy === "typical") return p(4, 3, [9, 10], [3.5, 4.5], 0.4, 14, 10, 0.35, 8, 0.5, 0.45, 0.03);
  if (busy === "high") return p(7, 4, [8, 11], [5, 10], 0.3, 22, 4, 0.40, 13, 0.6, 0.45, 0.04);
  return p(2, 1, [9, 14], [1.5, 3], 0.6, 8, 25, 0.30, 4, 0.35, 0.3, 0.01);
}

const AVAILABILITY = { 8: 0.5, 9: 0.9, 10: 1, 11: 1, 12: 0.4, 13: 0.8, 14: 1, 15: 1, 16: 0.9, 17: 0.7, 18: 0.4, 19: 0.2 };
const availability = minute => AVAILABILITY[idiv(minute, 60)] ?? 0.05;

export function sampleDay(busy, seed, day) {
  const rng = new SeededRandom(`sample-day:${busy}:${seed}:${day}`);
  const unit = () => Number(rng.next() >> 11n) / 9007199254740992;
  const range = ([lo, hi]) => lo + unit() * (hi - lo);
  const exp = mean => -mean * Math.log(1 - unit());
  const chance = p => unit() < p;

  const p = profile(busy);
  const agents = busy === "weekend" ? (chance(0.3) ? 1 : 0) : p.agents;
  const repos = SAMPLE_CLANS.slice(0, p.repos);
  const buckets = new Map(), present = new Map();
  const add = (minute, clan, change) => {
    if (minute < 0 || minute >= 24 * 60) return;
    const slot = idiv(minute, 15) * 15;
    if (!buckets.has(slot)) buckets.set(slot, new Map());
    const byClan = buckets.get(slot);
    if (!byClan.has(clan)) byClan.set(clan, counts());
    change(byClan.get(clan));
  };
  const state = (minute, clan, agent, key) => {
    if (minute < 0 || minute >= 24 * 60) return;
    const slot = idiv(minute, 15) * 15;
    if (!present.has(slot)) present.set(slot, new Map());
    if (!present.get(slot).has(clan)) present.get(slot).set(clan, new Set());
    present.get(slot).get(clan).add(agent);
    add(minute, clan, c => { c[key] += 60; });
  };
  const failing = new Map();
  const close = 20 * 60;

  for (let agent = 0; agent < agents; agent++) {
    const clan = repos[agent % repos.length][0];
    const window = chance(0.7) ? 200 : 256;
    let context = range([0.1, 0.3]) * window;
    const start = Math.trunc(range(p.start) * 60);
    const end = start + Math.trunc(range(p.hours) * 60);
    const leftOpen = chance(p.leftOpen);
    let t = start;

    while (t < end && t < close) {
      const length = Math.min(60, Math.max(2, Math.round(exp(p.turn))));
      const blockAt = chance(p.blocked) ? Math.trunc(length * range([0.3, 0.8])) : null;
      for (let m = 0; m < length; m++) {
        if (m === blockAt) {
          const wait = Math.max(1, Math.round(exp(p.wait)));
          for (let w = 0; w < wait; w++) state(t + w, clan, agent, "blockedSec");
          t += wait;
          add(t, clan, c => { c.waits += 1; });
        }
        state(t, clan, agent, "workSec");
        const edit = chance(0.45), read = chance(0.70), search = chance(0.30);
        const cmd = chance(0.55), web = chance(0.05);
        add(t, clan, c => {
          c.edits += edit ? 1 : 0;
          c.reads += (read ? 1 : 0) + (search ? 1 : 0) + (web ? 1 : 0);
          c.cmds += cmd ? 1 : 0;
        });
        context += (edit ? 0.8 : 0) + (read ? 1.2 : 0) + (search ? 0.4 : 0) + (cmd ? 0.6 : 0) + (web ? 2 : 0);
        if (context > 0.8 * window) {
          context = 0.15 * window;
          add(t, clan, c => { c.compactions += 1; });
        }
        if (chance(p.subagent)) {
          const back = t + Math.trunc(range([3, 8]));
          add(back, clan, c => { c.subagents += 1; });
        }
        t += 1;
      }

      let passed = true;
      if (chance(p.test)) {
        const wasFailing = failing.get(clan) ?? false;
        passed = chance(wasFailing ? 0.85 : 0.75);
        const fixed = passed && wasFailing;
        failing.set(clan, !passed);
        add(t, clan, c => {
          if (passed) c.testsPass += 1; else c.testsFail += 1;
          if (fixed) c.fixes += 1;
        });
      }
      if (passed && chance(p.commit)) add(t, clan, c => { c.commits += 1; });

      const gap = Math.max(1, Math.round(exp(p.gap / availability(t))));
      const stop = leftOpen ? close : end;
      for (let g = 0; g < gap; g++) if (t + g < stop) state(t + g, clan, agent, g < 10 ? "doneSec" : "idleSec");
      t += gap;
    }
    if (leftOpen) while (t < close) { state(t, clan, agent, "idleSec"); t += 1; }
  }

  const file = { day, tz: "+00:00", seed, clans: {}, buckets: [] };
  for (const [slot, byClan] of buckets) {
    for (const [clan, c] of byClan) {
      c.agents = present.get(slot)?.get(clan)?.size ?? 0;
      file.buckets.push({ minute: slot, clan, counts: c });
    }
  }
  file.buckets = sortedBuckets(file);
  for (const [id, info] of repos) if (file.buckets.some(b => b.clan === id)) file.clans[id] = { ...info };
  return file;
}

// ---- Day files (Model.swift's DayFile coding) ----
export function encodeDay(file) {
  return JSON.stringify({ v: 1, day: file.day, tz: file.tz, seed: file.seed, clans: file.clans,
    b: sortedBuckets(file).map(b => [slotName(b.minute), b.clan, ...COUNT_NAMES.map(n => b.counts[n])]),
    cols: ["slot", "clan", ...COUNT_NAMES] });
}

const LIMITS = { bytes: 4 << 20, rows: 20000, clans: 256, name: 40 };

// Reads a day file the way DayFile's decoder does, but refuses anything odd instead of trusting it. Throws with a short reason.
export function parseDay(text) {
  if (typeof text !== "string" || text.length > LIMITS.bytes) throw new Error("too big for a day file");
  let raw;
  try { raw = JSON.parse(text); } catch { throw new Error("not JSON"); }
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) throw new Error("not a day file");
  if (typeof raw.day !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(raw.day)) throw new Error("no day in it");
  if (!Array.isArray(raw.b) || raw.b.length > LIMITS.rows) throw new Error("no buckets in it");
  const cols = raw.cols ?? [];
  if (!Array.isArray(cols) || cols.length > 64 || !cols.every(c => typeof c === "string")) throw new Error("bad column list");

  const clans = {};
  if (raw.clans != null) {
    if (typeof raw.clans !== "object" || Array.isArray(raw.clans)) throw new Error("bad clan list");
    const entries = Object.entries(raw.clans);
    if (entries.length > LIMITS.clans) throw new Error("too many clans");
    for (const [id, info] of entries) {
      if (!info || typeof info !== "object" || typeof info.hamlet !== "string" || !Number.isInteger(info.hue)) throw new Error("bad clan entry");
      const hamlet = info.hamlet.replace(/[^\p{L}\p{N} '-]/gu, "").slice(0, LIMITS.name) || "Unnamed";
      clans[id.slice(0, LIMITS.name)] = { hamlet, hue: ((info.hue % 360) + 360) % 360 };
    }
  }

  const buckets = [];
  for (const row of raw.b) {
    if (!Array.isArray(row)) throw new Error("bad bucket row");
    let minute = null, clan = "";
    const c = counts();
    for (let i = 0; i < cols.length && i < row.length; i++) {
      const name = cols[i], value = row[i];
      if (name === "slot") { if (typeof value !== "string") throw new Error("bad slot"); minute = slotMinute(value); }
      else if (name === "clan") { if (typeof value !== "string") throw new Error("bad clan"); clan = value.slice(0, LIMITS.name); }
      else {
        if (!Number.isSafeInteger(value)) throw new Error("bad count");
        if (name in c) c[name] = Math.max(0, value);
      }
    }
    if (minute != null && clan) buckets.push({ minute, clan, counts: c });
  }
  const seed = Number.isSafeInteger(raw.seed) ? raw.seed : 0;
  return { day: raw.day, tz: typeof raw.tz === "string" ? raw.tz.slice(0, 8) : "+00:00", seed, clans, buckets };
}

// ---- A compact text summary, compared line for line with the Swift fold in VillageParityTests ----
export function fnv32(text) {
  let h = 0x811c9dc5;
  for (const byte of new TextEncoder().encode(text)) h = Math.imul(h ^ byte, 0x01000193) >>> 0;
  return h.toString(16).padStart(8, "0");
}
const q = x => Math.round(x * 10000);
const st = s => `${s.timber}/${s.stone}/${s.grain}`;

export function eventCode(e) {
  switch (e.kind) {
    case "pitched": return `p:${e.clan}`;
    case "started": return `s:${bpKey(e.blueprint)}`;
    case "finished": return `f:${bpKey(e.blueprint)}`;
    case "lamp": return `l:${e.clan ?? "-"}`;
    case "fix": return `fix:${e.clan}`;
    default: return e.kind;
  }
}

export function summary(label, day, v) {
  const rows = sortedBuckets(day).map(b => `${b.minute} ${b.clan} ${COUNT_NAMES.map(n => b.counts[n]).join(" ")}`).join("\n");
  const events = v.events.map(e => `${e.minute}${eventCode(e)}@${e.x}`).join(",");
  const next = v.next ? `${bpKey(v.next.blueprint)} ${st(v.next.cost)} L${v.next.labour} ${v.next.gate ?? "-"}` : "-";
  return [
    label,
    `rows ${day.buckets.length} ${fnv32(rows)}`,
    `d ${v.districts.map(d => `${d.clan}@${d.x}:${d.level}`).join(" ")}`,
    `b ${v.buildings.map(b => `${b.civic}@${b.x}`).join(" ")}`,
    `s ${v.sites.map(s => `${bpKey(s.blueprint)}@${s.x}:${q(s.progress)}`).join(" ")}`,
    `l ${v.lamps.map(l => l.x).join(" ")}`,
    `f ${v.farms.map(f => `${f.x}:${q(f.growth)}`).join(" ")}`,
    `stock ${st(v.stock)} fund ${st(v.fund)} ${v.project ?? "-"}`,
    `next ${next}`,
    `e ${v.events.length} ${fnv32(events)}`,
  ].join(" | ");
}

// The cases both sides fold: every busy level for four seeds, two part-way folds, and five weeks of rolling lifetime.
export function paritySummary() {
  const out = [];
  for (const busy of BUSY) for (let seed = 1; seed <= 4; seed++) {
    const day = sampleDay(busy, seed, `2026-12-0${seed}`);
    out.push(summary(`${busy} ${seed}`, day, Sim.fold(day, lifetime())));
  }
  for (const [busy, seed, through] of [["medium", 2, 720], ["high", 3, 600]]) {
    const day = sampleDay(busy, seed, `2026-12-0${seed}`);
    out.push(summary(`${busy} ${seed} through ${through}`, day, Sim.fold(day, lifetime(), through)));
  }
  let life = lifetime();
  for (let n = 0; n < 35; n++) {
    const day = sampleDay(n % 7 >= 5 ? "weekend" : "medium", 900 + n, `day-${n}`);
    const v = Sim.fold(day, life);
    out.push(summary(`chain ${n}`, day, v));
    life = addDay(life, day, v);
  }
  out.push(`lifetime | days ${life.days} | commits ${life.counts.commits} | landmarks ${LANDMARK_ORDER.filter(c => life.landmarks.has(c)).join(" ")} | project ${life.project ?? "-"} ${st(life.fund)}`);
  return out.join("\n") + "\n";
}
