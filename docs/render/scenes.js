// Each scene is one image. Scenes with outputs write docs/<scene>.<ext>; the rest render on request into docs/render/out/.
const SCENES = {};
const FULL = 880;
const BAND = 30;
const CRAB_IDS = CRITTERS.filter(c => c.group === "crab").map(c => c.id);
const ids = sel => sel === "all" ? CRITTERS.map(c => c.id) : sel === "crabs" ? CRAB_IDS : CRITTERS.filter(c => c.group === sel || c.id === sel).map(c => c.id);
const agent = (i, extra) => ({ ...AGENTS[i], ...extra });

function hold(st) { st.crabs.forEach(c => { c.nextTurn = 99; }); }
// Turns a walker around before it walks into its neighbour, so demo strips stay readable.
function apart(rig, st) {
  rig.every(() => {
    const live = st.crabs.filter(c => c.mode === "walk").sort((p, q) => p.x - q.x);
    for (let i = 0; i < live.length - 1; i++) {
      const a = live[i], b = live[i + 1];
      if (a.x + a.w + 10 < b.x) continue;
      if (a.dir > 0 && st.speed(a) > 0) a.dir = -1;
      if (b.dir < 0 && st.speed(b) > 0) b.dir = 1;
    }
  });
}
// Lets exactly one interaction of this kind start, the next time two walkers meet.
function once(rig, st, kind, from = 0) {
  rig.at(from, () => { st.opts.interactions = [kind]; st.opts.interval = 0.05; st.lastInter = -Infinity; });
  rig.every(() => { if (st.inter) st.opts.interactions = []; });
}

// The README banner: the name in pixel letters, and two agents fighting over the same file underneath.
function pixelText(text, px, color) {
  const c = document.createElement("canvas"), x = c.getContext("2d", { willReadFrequently: true }), font = `800 ${px}px -apple-system, system-ui, sans-serif`;
  x.font = font;
  c.width = Math.ceil(x.measureText(text).width) + 2; c.height = Math.ceil(px * 1.25);
  x.font = font; x.textBaseline = "top"; x.fillStyle = color; x.fillText(text, 1, Math.round(px * 0.1));
  const d = x.getImageData(0, 0, c.width, c.height);
  for (let i = 3; i < d.data.length; i += 4) d.data[i] = d.data[i] > 110 ? 255 : 0;
  x.putImageData(d, 0, 0);
  return c;
}
function wordmark(ctx, W, y) {
  const word = pixelText("AGENT CRITTERS", 16, "#ffffff"), shadow = pixelText("AGENT CRITTERS", 16, "#f2a65a");
  const s = Math.max(3, Math.min(6, Math.floor((W - 40) / word.width))), x = Math.round((W - word.width * s) / 2);
  ctx.imageSmoothingEnabled = false;
  ctx.drawImage(shadow, x + s, y + s, shadow.width * s, shadow.height * s);
  ctx.drawImage(word, x, y, word.width * s, word.height * s);
}
// The scene moves every critter itself: each stands still unless a walk is under way.
function heroCast(rig) {
  const fighter = (title, agent) => ({ title, agent, folder: "api", session: "main", state: "working", tokens: 88000 });
  const agents = [fighter("Rewrite auth.ts", "Claude"), fighter("Also rewrite auth.ts", "Codex"), agent(2, { title: "Waiting on you" }), agent(3, { title: "Popcorn break" })];
  const st = rig.panel({ x: 0, y: 0, w: FULL, h: 280, opts: { critters: CRAB_IDS, labels: "hush", size: "fixed", agents, count: 4, interactions: [], seed: "conflict" } });
  hold(st);
  rig.overlay(ctx => wordmark(ctx, FULL, 26));
  st.speed = c => c.cue && !(st.inter && st.inter.members.includes(c)) ? c.cue.pace : 0;
  rig.after(r => st.crabs.forEach(c => {
    const q = c.cue; if (!q) return;
    const k = Math.min(1, (r.t - q.t0) / q.dur);
    c.x = q.from + (q.to - q.from) * k; c.dir = q.dir;
    if (k >= 1) c.cue = null;
  }));
  const C = st.crabs, mid = st.W / 2, at = (t, fn) => rig.at(t, r => fn(r.t));
  return {
    left: i => mid - 2 - C[i].w / 2, right: i => mid + 2 + C[i].w / 2,
    place(i, cx, dir) { C[i].x = cx - C[i].w / 2; C[i].dir = dir; },
    walk(i, t, cx, dur) { at(t, now => { const c = C[i], to = cx - c.w / 2; c.cue = { from: c.x, to, t0: now, dur, pace: Math.abs(to - c.x) / dur, dir: Math.sign(to - c.x) || c.dir }; }); },
    face(i, t, dir) { at(t, () => { C[i].dir = dir; }); },
    state(i, t, s) { at(t, () => { C[i].a = { ...C[i].a, state: s }; }); },
    gone(i) { C[i].mode = "gone"; },
    drop(i, t, cx, dir) { at(t, () => { const c = C[i]; c.x = cx - c.w / 2; c.dir = dir; c.mode = "drop"; c.t = 0; c.landed = false; }); },
    dig(i, t) { at(t, () => { C[i].mode = "dig"; C[i].t = 0; }); },
    scuffle(t, loser) { at(t, () => { st.startInteraction("scuffle", C[0], C[1]); st.inter.loser = C[loser]; }); },
    dance(i, t) { at(t, () => st.startInteraction("dance", C[i])); },
  };
}

// One agent is strolling when a second drops in on the same file. They scuffle, the loser burrows away and the winner dances.
SCENES.hero = {
  fps: 30, seconds: 10.3, width: FULL, height: 280, outputs: ["gif", "avif", "png"], still: 4.7,
  build(rig) {
    const h = heroCast(rig);
    h.place(0, 360, -1); h.gone(1); h.place(2, 60, 1); h.place(3, 820, -1);
    h.walk(0, 0, 320, 1.2);
    h.drop(1, 1.3, 540, -1);
    h.face(0, 1.9, 1);
    h.walk(0, 2.4, h.left(0), 1.6); h.walk(1, 2.4, h.right(1), 1.6);
    h.scuffle(4.0, 1);
    h.dig(1, 7.0); h.dance(0, 7.1);
    h.walk(0, 9.2, 360, 1.1);
    h.walk(2, 1.0, 150, 2.2); h.walk(2, 6.0, 60, 2.2); h.face(2, 8.3, 1);
    h.state(3, 4.3, "working"); h.walk(3, 4.6, 760, 1.5); h.walk(3, 8.4, 820, 1.5); h.face(3, 9.95, -1); h.state(3, 9.95, "idle");
  },
};

// Critters
SCENES.critters = {
  fps: 12, seconds: 6, width: FULL, height: Math.ceil(CRITTERS.length / 5) * 140 - 8,
  build(rig) {
    const cols = 5, gap = 10, w = (FULL - gap * (cols - 1)) / cols, h = 92, rowH = 140;
    const states = ["working", "done", "blocked", "idle"];
    const STATE_NAME = { working: "working", done: "done", blocked: "waiting", idle: "idle" };
    CRITTERS.forEach((c, i) => {
      const x = (i % cols) * (w + gap), y = Math.floor(i / cols) * rowH;
      const st = rig.panel({ x, y, w, h, radius: 10, opts: { critters: [c.id], labels: "none", count: 1, seed: c.id, scale: 4,
        agents: [{ title: c.name, agent: "Claude", folder: c.id, session: "demo", state: "working", x: 0.5, dir: i % 2 ? -1 : 1 }] } });
      hold(st);
      rig.every(r => {
        const s = states[Math.floor(r.t / 1.5) % 4];
        if (st.crabs[0].a.state !== s) st.crabs[0].a = { ...st.crabs[0].a, state: s };
      });
      rig.overlay((ctx, r) => {
        ctx.font = "500 10px -apple-system, system-ui, sans-serif"; ctx.fillStyle = "rgba(236,232,244,0.55)";
        ctx.fillText(STATE_NAME[st.crabs[0].a.state], x + 8, y + 15);
        ctx.font = "600 13px -apple-system, system-ui, sans-serif"; ctx.fillStyle = "#ece8f4";
        ctx.fillText(c.name, x + 2, y + h + 19);
        ctx.font = "400 11.5px ui-monospace, Menlo, monospace"; ctx.fillStyle = "#f2a65a";
        ctx.fillText(c.id, x + 2, y + h + 36);
        ctx.font = "500 10px -apple-system, system-ui, sans-serif"; ctx.fillStyle = "#9d97ad"; ctx.textAlign = "right";
        ctx.fillText(GROUP_NAMES[c.group].toUpperCase(), x + w - 2, y + h + 19);
      });
    });
  },
};

// labels: one GIF per style
const LABEL_AGENTS = [agent(0, { x: 0.3, dir: -1 }), agent(1, { x: 0.46, dir: 1 }), agent(2, { x: 0.7 }), agent(3, { x: 0.93 })];
for (const style of ["hush", "pill", "minimal", "bubble", "sign", "tag", "attention", "pixel", "none"]) {
  SCENES["labels-" + style] = {
    fps: 15, seconds: 5, width: FULL, height: 180,
    build(rig) {
      const st = rig.panel({ x: 0, y: 0, w: FULL, h: 180, opts: { critters: CRAB_IDS, labels: style, size: "context", agents: LABEL_AGENTS.map(a => ({ ...a })), count: 4, seed: "labels" } });
      hold(st); apart(rig, st);
    },
  };
}

// size
const SIZE_AGENTS = [
  agent(0, { state: "working", tokens: 5000, x: 0.3, dir: -1 }),
  agent(1, { state: "done", tokens: 60000, x: 0.44, dir: 1 }),
  agent(2, { state: "blocked", tokens: 110000, x: 0.64 }),
  agent(4, { state: "done", tokens: 150000, x: 0.83, dir: -1 }),
  agent(6, { state: "done", tokens: 30000, x: 0.99, dir: 1 }),
];
for (const mode of ["context", "random", "fixed"]) {
  SCENES["size-" + mode] = {
    fps: 15, seconds: 6, width: FULL, height: 230,
    build(rig) {
      const st = rig.panel({ x: 0, y: 0, w: FULL, h: 230, opts: { critters: CRAB_IDS, labels: "hush", size: mode, agents: SIZE_AGENTS.map(a => ({ ...a })), count: 5, seed: "sizes" } });
      hold(st); apart(rig, st);
      if (mode === "context") rig.every((r, dt) => st.crabs.forEach(c => { c.a.tokens = Math.min(c.a.tokens + dt * 12000, 400000); }));
    },
  };
}

// labelMarks
SCENES["label-marks"] = {
  fps: 12, seconds: 4, width: FULL, height: 2 * (BAND + 150),
  build(rig) {
    ["glyph", "dot"].forEach((marks, i) => {
      const agents = [agent(1, { state: "done", x: 0.12, dir: 1 }), agent(2, { state: "blocked", x: 0.42, dir: -1 }),
        agent(4, { state: "error", x: 0.7, dir: 1 }), agent(0, { state: "working", x: 0.95, dir: -1 })];
      const st = rig.panel({ x: 0, y: BAND + i * (BAND + 150), w: FULL, h: 150, radius: 8, caption: `labelMarks ${marks}`, note: marks === "glyph" ? "default" : "",
        opts: { critters: CRAB_IDS, labels: "hush", labelMarks: marks, size: "context", agents, count: 4, seed: "marks" } });
      hold(st); apart(rig, st);
    });
  },
};

// labelTokens
SCENES["label-tokens"] = {
  fps: 12, seconds: 4, width: FULL, height: 2 * (BAND + 150),
  build(rig) {
    [true, false].forEach((on, i) => {
      const agents = [agent(0, { x: 0.1, dir: 1 }), agent(1, { x: 0.5, dir: -1 }), agent(4, { x: 0.9, dir: -1 })];
      const st = rig.panel({ x: 0, y: BAND + i * (BAND + 150), w: FULL, h: 150, radius: 8, caption: `labelTokens ${on}`, note: on ? "default" : "",
        opts: { critters: CRAB_IDS, labels: "hush", size: "context", labelTokens: on, agents, count: 3, seed: "tokens" } });
      hold(st); apart(rig, st);
    });
  },
};

// interactions
const MEET = 1.3;
const INTER_SECONDS = { scuffle: MEET + 4.1, wave: MEET + 2.6, leapfrog: MEET + 2.1, none: MEET + 2.5 };
for (const kind of ["scuffle", "wave", "leapfrog", "none"]) {
  SCENES["interactions-" + kind] = {
    fps: 15, seconds: INTER_SECONDS[kind], width: FULL, height: 170,
    build(rig) {
      const agents = [agent(0, { title: "Fix login redirect", tokens: 60000 }), agent(4, { tokens: 60000 })];
      const st = rig.panel({ x: 0, y: 0, w: FULL, h: 170, opts: { critters: CRAB_IDS, labels: "hush", size: "context", agents, count: 2, interactions: [], seed: "inter-" + kind } });
      const [a, b] = st.crabs;
      a.dir = 1; b.dir = -1;
      a.x = FULL / 2 - a.w - 2 - st.speed(a) * MEET; b.x = FULL / 2 + 2 + st.speed(b) * MEET;
      hold(st);
      if (kind !== "none") once(rig, st, kind);
    },
  };
}
SCENES["interactions-dance"] = {
  fps: 15, seconds: 3, width: FULL, height: 170,
  build(rig) {
    const agents = [agent(1, { tokens: 60000 })];
    const st = rig.panel({ x: 0, y: 0, w: FULL, h: 170, opts: { critters: CRAB_IDS, labels: "hush", size: "context", agents, count: 1, interactions: [], seed: "inter-dance" } });
    const c = st.crabs[0];
    c.x = FULL / 2 - c.w / 2 - 6; c.dir = 1;
    hold(st);
    rig.at(0.5, () => st.startInteraction("dance", c));
  },
};

// interactionInterval: two strips over 24 seconds, played four times as fast
SCENES["interaction-interval"] = {
  fps: 10, seconds: 6, speed: 4, width: FULL, height: 2 * (BAND + 150),
  build(rig) {
    [5, 60].forEach((interval, i) => {
      const agents = [0, 1, 4, 5, 6, 7].map((n, k) => agent(n, { state: k % 3 === 1 ? "done" : "working", x: k / 5, dir: k % 2 ? -1 : 1 }));
      rig.panel({ x: 0, y: BAND + i * (BAND + 150), w: FULL, h: 150, radius: 8, caption: `interactionInterval ${interval}`, note: interval === 5 ? "at most one every 5 s" : "at most one a minute",
        opts: { critters: CRAB_IDS, labels: "hush", size: "fixed", agents, count: 6, interval, interactions: ["scuffle", "wave", "leapfrog", "dance"], quickStart: false, seed: "interval" } });
    });
    rig.overlay((ctx, r) => {
      ctx.font = "500 12px ui-monospace, Menlo, monospace"; ctx.fillStyle = "#9d97ad"; ctx.textAlign = "right";
      ctx.fillText(`${Math.floor(r.t).toString().padStart(2, "0")} s  (4× speed)`, FULL - 4, BAND - 9);
    });
  },
};

// arrivals
SCENES.arrivals = {
  fps: 15, seconds: 6.6, width: FULL, height: 2 * (BAND + 160),
  build(rig) {
    [true, false].forEach((on, i) => {
      const agents = [agent(0, { x: 0.15, dir: 1 }), agent(1, { x: 0.5, dir: -1 }), agent(4, { x: 0.85, dir: -1 })];
      const st = rig.panel({ x: 0, y: BAND + i * (BAND + 160), w: FULL, h: 160, radius: 8, caption: `arrivals ${on}`, note: on ? "default: drop in, dig out" : "fade in, fade out",
        opts: { critters: CRAB_IDS, labels: "hush", size: "context", arrivals: on, agents, count: 3, seed: "arrivals" } });
      hold(st); apart(rig, st);
      st.crabs.forEach(c => { c.mode = "gone"; });
      rig.at(0, () => { st.dropAll(); hold(st); });
      rig.at(4.2, () => st.digAll());
    });
  },
};

// scale (shown with size fixed so only scale changes)
SCENES.scale = {
  fps: 12, seconds: 4, width: FULL, height: [2, 3, 4, 5].reduce((s, k) => s + BAND + 14 * k + 64, 0),
  build(rig) {
    let y = 0;
    for (const scale of [2, 3, 4, 5]) {
      const h = 14 * scale + 64;
      const agents = [agent(0, { x: 0.12, dir: 1 }), agent(1, { x: 0.5, dir: -1 }), agent(5, { x: 0.88, dir: -1 })];
      const st = rig.panel({ x: 0, y: y + BAND, w: FULL, h, radius: 8, caption: `scale ${scale}`, note: scale === 3 ? "default" : "",
        opts: { critters: CRAB_IDS, labels: "hush", size: "fixed", scale, agents, count: 3, seed: "scale" } });
      hold(st); apart(rig, st);
      y += BAND + h;
    }
  },
};

// critters
SCENES["critters-setting"] = {
  fps: 12, seconds: 5, width: FULL, height: 3 * (BAND + 120),
  build(rig) {
    [["crabs", "default"], ["sea", "a group"], ["all", "every critter"]].forEach(([sel, note], i) => {
      const n = sel === "all" ? 8 : 6;
      const agents = AGENTS.slice(0, n).map((a, k) => ({ ...a, state: k % 4 === 3 ? "done" : a.state === "idle" ? "working" : a.state, x: (k + 0.5) / n, dir: k % 2 ? -1 : 1 }));
      const st = rig.panel({ x: 0, y: BAND + i * (BAND + 120), w: FULL, h: 120, radius: 8, caption: `critters ${sel}`, note,
        opts: { critters: ids(sel), labels: "none", size: "context", agents, count: n, seed: "pick3" } });
      hold(st); apart(rig, st);
    });
  },
};

// displays and spread: two screens drawn as monitors
SCENES.displays = {
  fps: 12, seconds: 5, width: FULL, height: 2 * (BAND + 262) + 6,
  build(rig) {
    const sw = 396, sh = 210, gap = 40, x0 = (FULL - 2 * sw - gap) / 2;
    const all = [agent(0, { x: 0.1, dir: 1 }), agent(1, { x: 0.4, dir: -1 }), agent(2, { x: 0.65 }), agent(5, { x: 0.9, dir: -1 })];
    const screens = [];
    [["mirror", "default: every critter on each screen"], ["split", "each critter on one screen"]].forEach(([spread, note], row) => {
      const y = BAND + row * (BAND + 262) + 10;
      [0, 1].forEach(d => {
        const agents = spread === "mirror" ? all : all.filter((_, k) => k % 2 === d);
        const st = rig.panel({ x: x0 + d * (sw + gap), y, w: sw, h: sh, radius: 4, caption: d === 0 ? `displays all + spread ${spread}` : null, note: d === 0 ? note : null,
          opts: { critters: CRAB_IDS, labels: "hush", size: "context", scale: 2, agents: agents.map(a => ({ ...a, x: spread === "mirror" ? a.x : (a.x * 0.6 + 0.2) })), count: agents.length, seed: "displays" } });
        hold(st); apart(rig, st);
        screens.push({ x: x0 + d * (sw + gap), y, d });
      });
    });
    rig.overlay(ctx => {
      for (const s of screens) {
        ctx.strokeStyle = "#3a3448"; ctx.lineWidth = 8;
        ctx.beginPath(); ctx.roundRect(s.x - 4, s.y - 4, sw + 8, sh + 8, 8); ctx.stroke();
        ctx.fillStyle = "rgba(255,255,255,0.10)"; ctx.fillRect(s.x, s.y, sw, 10);
        ctx.fillStyle = "#3a3448";
        ctx.beginPath(); ctx.moveTo(s.x + sw / 2 - 18, s.y + sh + 8); ctx.lineTo(s.x + sw / 2 + 18, s.y + sh + 8); ctx.lineTo(s.x + sw / 2 + 26, s.y + sh + 24); ctx.lineTo(s.x + sw / 2 - 26, s.y + sh + 24); ctx.closePath(); ctx.fill();
        ctx.font = "500 12px -apple-system, system-ui, sans-serif"; ctx.fillStyle = "#9d97ad"; ctx.textAlign = "center";
        ctx.fillText(`Display ${s.d + 1}`, s.x + sw / 2, s.y + sh + 40);
      }
    });
  },
};

// speed
SCENES.speed = {
  fps: 12, seconds: 4, width: FULL, height: 3 * (BAND + 130),
  build(rig) {
    [[0.5, ""], [1, "default"], [2, ""]].forEach(([speed, note], i) => {
      const agents = [agent(0, { x: 0.12, dir: 1 }), agent(5, { x: 0.5, dir: 1 }), agent(1, { x: 0.85, dir: -1 })];
      const st = rig.panel({ x: 0, y: BAND + i * (BAND + 130), w: FULL, h: 130, radius: 8, caption: `speed ${speed}`, note,
        opts: { critters: CRAB_IDS, labels: "none", size: "fixed", speed, agents, count: 3, seed: "speed" } });
      hold(st); apart(rig, st);
    });
  },
};

// sizeSpeed: a small and a double-size critter side by side
SCENES["size-speed"] = {
  fps: 12, seconds: 5, width: FULL, height: 2 * (BAND + 190),
  build(rig) {
    [[true, "default: bigger critters walk slower"], [false, "every size walks at the same pace"]].forEach(([on, note], i) => {
      const agents = [agent(0, { title: "Small context", tokens: 4000, x: 0.02, dir: 1 }), agent(4, { title: "Huge context", tokens: 230000, x: 0.02, dir: 1 })];
      const st = rig.panel({ x: 0, y: BAND + i * (BAND + 190), w: FULL, h: 190, radius: 8, caption: `sizeSpeed ${on}`, note,
        opts: { critters: ["compact"], labels: "hush", size: "context", sizeSpeed: on, agents, count: 2, seed: "sizespeed" } });
      st.crabs.forEach(c => { c.p = { ...c.p, speed: 1 }; });
      st.crabs[1].x = 10; st.crabs[0].x = 10 + st.crabs[1].w + 30;
      hold(st);
    });
  },
};

// activity: the line saying what each agent is doing now, in three label styles
SCENES.activity = {
  fps: 12, seconds: 4, width: FULL, height: 3 * (BAND + 170),
  build(rig) {
    [["hush", "a middle line"], ["minimal", "a second line under the title"], ["sign", "a second line under the title"]].forEach(([labels, note], i) => {
      const agents = [
        agent(0, { title: "Fix login redirect", activity: "Fixing flaky login tests", x: 0.12, dir: -1 }),
        agent(4, { title: "Schema migration", activity: "Running swift test", x: 0.5, dir: 1 }),
        agent(2, { title: "Deploy staging", activity: "Needs OK: Run deploy", x: 0.86 }),
      ];
      const st = rig.panel({ x: 0, y: BAND + i * (BAND + 170), w: FULL, h: 170, radius: 8, caption: `labels ${labels}`, note,
        opts: { critters: CRAB_IDS, labels, size: "context", agents, count: 3, seed: "activity" } });
      hold(st); apart(rig, st);
    });
  },
};

// Link preview for the site: 1200 x 630 at 2x
SCENES.og = {
  fps: 30, seconds: 2.4, width: 600, height: 315, outputs: ["png"],
  build(rig) {
    const agents = [agent(0, { x: 0.06, dir: -1 }), agent(1, { x: 0.36, dir: 1 }), agent(2, { x: 0.66 }), agent(3, { x: 0.95 })];
    const st = rig.panel({ x: 0, y: 0, w: 600, h: 315, opts: { critters: CRAB_IDS, labels: "hush", size: "fixed", agents, count: 4, interactions: [], seed: "og" } });
    hold(st); apart(rig, st);
    rig.overlay(ctx => {
      ctx.fillStyle = "#ece8f4"; ctx.font = "700 44px -apple-system, system-ui, sans-serif";
      ctx.fillText("Agent Critters", 32, 72);
      ctx.fillStyle = "#c9c2d6"; ctx.font = "400 19px -apple-system, system-ui, sans-serif";
      ctx.fillText("A pixel critter on your Mac's desktop", 34, 106);
      ctx.fillText("for every coding agent you have running.", 34, 132);
    });
  },
};

const byId = id => CRITTERS.find(c => c.id === id);
const PIX = `"Pixelify Sans", -apple-system, system-ui, sans-serif`;
const THEMES = {
  dark: { desk: ["#0b1a24", "#2a0f22", "#3b0a26", "#4a1636"], ink: "#ece8f4", muted: "#a49db5", line: "rgba(255,255,255,0.10)", accent: "#f2a65a" },
  light: { desk: ["#e9f1f6", "#f3eaf1", "#f6e6ee", "#f1dfe9"], ink: "#2a1f33", muted: "#6c6378", line: "rgba(42,31,51,0.12)", accent: "#c8691f" },
};
function sprite(ctx, id, x, bottom, px, { seed = id, flip = false, shut = false, raised = false, hat, shadow = true } = {}) {
  const crit = byId(id), p = personality(seed, [crit]);
  const rows = spriteRows(crit, { hat: hat || p.hat, flipped: flip, eyesShut: shut, raised });
  ctx.save();
  if (shadow) { ctx.shadowColor = "rgba(0,0,0,0.35)"; ctx.shadowBlur = 4; ctx.shadowOffsetY = 2; }
  drawRows(ctx, rows, palette(crit, p), x, bottom, px);
  ctx.restore();
  return { w: rows[0].length * px, h: rows.length * px };
}
const spriteW = (id, px, hat = "none") => spriteRows(byId(id), { hat })[0].length * px;
function desk(ctx, x, y, w, h, r, theme = "dark") {
  const g = ctx.createLinearGradient(x, y, x + w, y + h);
  THEMES[theme].desk.forEach((c, i) => g.addColorStop([0, 0.35, 0.7, 1][i], c));
  ctx.fillStyle = g; ctx.beginPath(); ctx.roundRect(x, y, w, h, r); ctx.fill();
}
function fitText(ctx, s, x, y, size, max, color) {
  do { ctx.font = `500 ${size}px ${PIX}`; size -= 0.5; } while (ctx.measureText(s).width > max && size > 7);
  ctx.fillStyle = color; ctx.textAlign = "center"; ctx.fillText(s, x, y);
}

// Every critter for the README, grouped in the order of critters.json, in dark and light versions.
for (const theme of ["dark", "light"]) {
  const cols = 11, cell = FULL / cols, rowH = 90, top = 10;
  SCENES["roster-" + theme] = {
    fps: 30, seconds: 0.1, width: FULL, height: top + Math.ceil(CRITTERS.length / cols) * rowH + 4, outputs: ["png"], background: "none",
    build(rig) {
      const T = THEMES[theme];
      rig.overlay(ctx => {
        desk(ctx, 0, 0, FULL, this.height, 14, theme);
        CRITTERS.forEach((c, i) => {
          const col = i % cols, row = Math.floor(i / cols), cx = col * cell + cell / 2, ground = top + row * rowH + 66;
          if (col === 0) { ctx.fillStyle = T.line; ctx.fillRect(12, ground + 1, FULL - 24, 2); }
          const px = 3, w = spriteW(c.id, px);
          sprite(ctx, c.id, Math.round(cx - w / 2), ground, px, { hat: "none", flip: (i % 3) === 1 });
          fitText(ctx, c.name, cx, ground + 21, 13, cell - 4, T.ink);
        });
      });
    },
  };
}
