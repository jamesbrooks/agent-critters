// Runs one scene with seeded randomness and a fixed time step, then writes every frame as a PNG data URL (or plays it live with &preview=1).
(function () {
  const q = new URLSearchParams(location.search);
  const out = document.documentElement;
  const emit = (text) => { const pre = document.createElement("pre"); pre.textContent = text; out.appendChild(pre); };

  if (q.has("list")) { emit("SCENES " + Object.keys(SCENES).filter(k => q.get("list") === "all" || SCENES[k].outputs).join(" ")); return; }
  const name = q.get("scene");
  const def = SCENES[name];
  if (!def) { emit("ERROR unknown scene " + name); return; }

  const DPR = 2;
  window.RIG_DPR = DPR;
  Math.random = rng(hashStr("scene:" + name));

  const main = document.createElement("canvas");
  main.width = def.width * DPR; main.height = def.height * DPR;
  const ctx = main.getContext("2d");

  const rig = {
    panels: [], events: [], hooks: [], afters: [], overlays: [], log: [], t: 0,
    panel(p) {
      const c = document.createElement("canvas");
      Object.defineProperty(c, "clientWidth", { value: p.w });
      Object.defineProperty(c, "clientHeight", { value: p.h });
      p.stage = new Stage(c, p.opts || {});
      this.panels.push(p);
      return p.stage;
    },
    at(t, fn) { this.events.push({ t, fn, done: false }); },
    every(fn) { this.hooks.push(fn); },
    after(fn) { this.afters.push(fn); },
    overlay(fn) { this.overlays.push(fn); },
    note(s) { this.log.push(`${this.t.toFixed(2)} ${s}`); },
  };
  def.build(rig);

  const SUB = 4;
  const speed = def.speed || 1;
  const dt = speed / def.fps / SUB;

  function step() {
    for (let i = 0; i < SUB; i++) {
      rig.t += dt;
      for (const e of rig.events) if (!e.done && rig.t >= e.t) { e.done = true; e.fn(rig); }
      for (const h of rig.hooks) h(rig, dt);
      for (const p of rig.panels) {
        const before = p.stage.inter;
        p.stage.step(dt);
        if (p.stage.inter && p.stage.inter !== before) rig.note(`${p.caption || "panel"}: ${p.stage.inter.kind}`);
      }
      for (const h of rig.afters) h(rig, dt);
    }
  }
  function draw() {
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    if (def.background === "none") ctx.clearRect(0, 0, main.width, main.height);
    else { ctx.fillStyle = def.background || "#12101a"; ctx.fillRect(0, 0, main.width, main.height); }
    for (const p of rig.panels) {
      p.stage.draw();
      ctx.setTransform(1, 0, 0, 1, 0, 0);
      if (p.radius) {
        ctx.save(); ctx.beginPath(); ctx.roundRect(p.x * DPR, p.y * DPR, p.w * DPR, p.h * DPR, p.radius * DPR); ctx.clip();
        ctx.drawImage(p.stage.c, p.x * DPR, p.y * DPR); ctx.restore();
      } else ctx.drawImage(p.stage.c, p.x * DPR, p.y * DPR);
    }
    ctx.setTransform(DPR, 0, 0, DPR, 0, 0);
    for (const o of rig.overlays) { ctx.save(); o(ctx, rig); ctx.restore(); }
    for (const p of rig.panels) if (p.caption) caption(ctx, p.caption, p.note, p.x + 2, p.y - 9);
  }

  const frames = Math.round(def.seconds * def.fps);
  if (q.has("preview")) {
    document.addEventListener("DOMContentLoaded", () => document.body.appendChild(main));
    let f = 0;
    setInterval(() => { if (f++ >= frames) location.reload(); step(); draw(); }, 1000 / def.fps);
    return;
  }
  const still = def.still != null ? Math.min(frames - 1, Math.round(def.still * def.fps)) : frames - 1;
  emit(`META fps=${def.fps} frames=${frames} width=${def.width} height=${def.height} outputs=${(def.outputs || []).join(",")} still=${still}`);
  for (let f = 0; f < frames; f++) {
    step(); draw();
    emit("FRAME " + main.toDataURL("image/png"));
  }
  rig.log.forEach(l => emit("LOG " + l));
})();

function caption(ctx, text, note, x, y) {
  ctx.font = "600 13px ui-monospace, Menlo, monospace";
  ctx.fillStyle = "#f2a65a";
  ctx.fillText(text, x, y);
  if (!note) return;
  const w = ctx.measureText(text).width;
  ctx.font = "400 12px -apple-system, system-ui, sans-serif";
  ctx.fillStyle = "#9d97ad";
  ctx.fillText(note, x + w + 10, y);
}
