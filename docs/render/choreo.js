// Scripted scenes: a Stage plays a timeline of walks, drops, digs and interactions that repeats every `period` seconds.
// Scripted critters stand still unless a walk is moving them. Positions are fractions of the stage width.
class Choreo {
  constructor(st, period) {
    Object.assign(this, { st, period, t: -1e-9, events: [], hooks: [] });
    st.script = this;
    st.crabs.forEach(c => { c.nextTurn = Infinity; });
    st.speed = c => c.cue && !(st.inter && st.inter.members.includes(c)) ? c.cue.pace : 0;
  }
  at(t, fn) { this.events.push({ t: ((t % this.period) + this.period) % this.period, fn }); this.events.sort((p, q) => p.t - q.t); }
  every(fn) { this.hooks.push(fn); }
  before(dt) {
    const from = this.t, to = this.t + dt, P = this.period;
    this.t = to;
    for (const e of this.events) if (Math.floor((to - e.t) / P) > Math.floor((from - e.t) / P)) e.fn();
    for (const h of this.hooks) h(to);
  }
  after() {
    for (const c of this.st.crabs) {
      const q = c.cue; if (!q) continue;
      const k = Math.min(1, (this.t - q.t0) / q.dur);
      c.x = q.from + (q.to - q.from) * k; c.dir = q.dir;
      if (k >= 1) c.cue = null;
    }
  }
  // Plays one whole loop off screen, so the first frame shown follows on from the last.
  warm() { for (let i = 0; i < this.period * 60; i++) this.st.step(1 / 60); }

  crab(i) { return this.st.crabs[i]; }
  dress(i, id, state, tokens) {
    const c = this.crab(i), crit = CRITTERS.find(k => k.id === id);
    if (crit) { c.crit = crit; c.p = { ...c.p, critter: crit }; c.sz = spriteSize(crit); c.dot = dotSize(c.px, crit); c.w = c.sz.w * c.dot; c.h = c.sz.h * c.dot; }
    c.a = { ...c.a, ...(state ? { state } : {}), ...(tokens != null ? { tokens } : {}) };
  }
  go(c, to, dur) { c.cue = { from: c.x, to, t0: this.t, dur, pace: Math.abs(to - c.x) / dur, dir: Math.sign(to - c.x) || c.dir }; }
  place(i, f, dir) { const c = this.crab(i); c.x = f * this.st.W - c.w / 2; c.dir = dir; }
  walk(i, t, f, dur) { this.at(t, () => { const c = this.crab(i); this.go(c, f * this.st.W - c.w / 2, dur); }); }
  // Walks two critters to stand side by side at f, and returns when they get there.
  meet(a, b, t, f, dur) { this.at(t, () => { const m = f * this.st.W; this.go(this.crab(a), m - 2 - this.crab(a).w, dur); this.go(this.crab(b), m + 2, dur); }); return t + dur; }
  face(i, t, dir) { this.at(t, () => { this.crab(i).dir = dir; }); }
  state(i, t, s) { this.at(t, () => { const c = this.crab(i); c.a = { ...c.a, state: s }; }); }
  gone(i) { this.crab(i).mode = "gone"; }
  drop(i, t, f, dir) { this.at(t, () => { const c = this.crab(i); c.cue = null; c.x = f * this.st.W - c.w / 2; c.dir = dir; c.mode = "drop"; c.t = 0; c.landed = false; }); }
  dig(i, t) { this.at(t, () => { const c = this.crab(i); c.cue = null; c.mode = "dig"; c.t = 0; }); }
  pair(kind, a, b, t, loser) { this.at(t, () => { this.st.startInteraction(kind, this.crab(a), this.crab(b)); if (loser != null) this.st.inter.loser = this.crab(loser); }); }
  dance(i, t) { this.at(t, () => this.st.startInteraction("dance", this.crab(i))); }
}

// The site's banner. Two critters grow until their context is compacted and they shrink back, one finishes and starts a fresh
// session, and they wave and leapfrog as they pass. Small screens get the first three critters.
function siteHero(st) {
  const h = new Choreo(st, 20), wide = st.crabs.length >= 5;
  const [A, B, C, D, E] = [0, 1, 2, 3, 4];
  h.dress(A, "pebble"); h.dress(B, "owl", "working"); h.dress(C, "handsUp", "working");
  if (wide) { h.dress(D, "donut", "done"); h.dress(E, "frog", null, 120000); }
  const saw = (t, at, period, ramp) => Math.min(1, ((((t - at) % period) + period) % period) / ramp);
  h.every(t => {
    h.crab(A).a.tokens = Math.round(60000 + 140000 * saw(t, 9, 10, 9));
    h.crab(B).a.tokens = Math.round(30000 + 170000 * saw(t, 12, 20, 19));
    if (h.crab(C).mode !== "gone") h.crab(C).a.tokens = Math.round(10000 + 170000 * saw(t, 17, 20, 13));
  });
  const home = wide ? [.12, .34, .56] : [.17, .5, .83];
  h.place(A, home[0], 1); h.place(B, home[1], -1); h.place(C, home[2], 1);
  const w = h.meet(A, B, 1.0, (home[0] + home[1]) / 2, 2.0); h.pair("wave", A, B, w);
  h.walk(A, 4.5, home[0], 2.5); h.walk(B, 4.5, home[1], 2.5); h.face(B, 7.1, -1);
  h.walk(A, 11.0, home[0] + .05, 3.0); h.walk(A, 15.0, home[0], 3.0);
  h.state(C, 13.0, "done"); h.dance(C, 13.4); h.dig(C, 15.5);
  h.state(C, 16.95, "working"); h.drop(C, 17.0, home[2], 1);
  if (wide) {
    h.place(E, .78, -1); h.place(D, .94, -1);
    const l = h.meet(C, E, 3.0, .67, 2.0); h.pair("leapfrog", C, E, l);
    const l2 = h.meet(E, C, 8.0, .70, 1.5); h.pair("leapfrog", E, C, l2);
    h.walk(C, 10.5, .56, 2.4); h.walk(E, 10.5, .78, 2.0); h.face(E, 12.6, -1);
    h.walk(D, 2.0, .89, 6.0); h.walk(D, 11.0, .95, 6.0);
  } else {
    h.walk(C, 3.0, .78, 3.0); h.walk(C, 8.0, home[2], 3.0);
  }
  h.warm();
  return h;
}
