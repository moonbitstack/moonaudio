// Studio Workstation easter-egg page. Every readout and waveform is produced by
// the moonaudio library compiled to docs/engine/moonaudio.js.
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => [...r.querySelectorAll(s)];
const root = document.documentElement;
const preferStill = () => window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
const cssVar = (n, f) => getComputedStyle(root).getPropertyValue(n).trim() || f;
const csv = (s) => (s ? s.split(",").map(Number) : []);
let apiPromise = null;
function getApi() {
  if (!apiPromise) apiPromise = import("../engine/moonaudio.js").then((m) => m).catch(() => null);
  return apiPromise;
}

const state = {
  freq: 440, gain: 0.7, cut: 0.26, x: 0.7, z: 1.6,
  playing: true, cap: 4, step: 0, playX: 0, record: false,
};
const pattern = [
  [1, 0, 0, 1, 0, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 0],
  [0, 0, 1, 0, 1, 0, 0, 0, 0, 0, 1, 0, 1, 0, 0, 1],
  [0, 1, 0, 0, 0, 1, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0],
  [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 1],
];
const rackNames = [["WAV", "codec · encode/decode"], ["GAIN", "GainEffect"], ["LPF", "LowpassEffect"], ["PAN", "spatialize_3d"]];

/* ------------------------------ scope painter ------------------------------ */
const scopeState = new WeakMap();
function painter(canvas, ts) {
  const st = scopeState.get(canvas);
  if (!st) return;
  const rect = canvas.getBoundingClientRect();
  const w = Math.max(140, Math.round(rect.width)), h = Math.max(80, Math.round(rect.height));
  const dpr = window.devicePixelRatio || 1;
  if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) {
    canvas.width = Math.round(w * dpr); canvas.height = Math.round(h * dpr);
  }
  const ctx = canvas.getContext("2d");
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, w, h);
  const cyan = cssVar("--d-cyan", "#5bc8f5"), cyan2 = cssVar("--d-cyan2", "#a6e4fc");
  const amber = cssVar("--d-amber", "#ffb648"), amber2 = cssVar("--d-amber2", "#ffd58a");
  const green = cssVar("--d-green", "#7dff9e");
  const mid = h / 2;
  const t = st.started ? (ts - st.started) / 1000 : 0;

  // grid
  ctx.strokeStyle = "rgba(255,255,255,.07)"; ctx.lineWidth = 1;
  const stepX = Math.max(20, w / 20);
  for (let x = 0; x < w; x += stepX) { ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, h); ctx.stroke(); }
  for (let i = 1; i < 4; i++) { const y = (h * i) / 4; ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke(); }
  ctx.strokeStyle = "rgba(255,255,255,.18)";
  ctx.beginPath(); ctx.moveTo(0, mid); ctx.lineTo(w, mid); ctx.stroke();
  // fine ticks on the centre line
  ctx.fillStyle = "rgba(255,255,255,.22)";
  for (let x = 0; x < w; x += 8) ctx.fillRect(x, mid - 2, 1, 4);

  // scan sweep
  const sweepX = ((t * 0.32) % 1) * w;
  const sweep = ctx.createLinearGradient(sweepX - 46, 0, sweepX, 0);
  sweep.addColorStop(0, "rgba(0,0,0,0)"); sweep.addColorStop(1, "rgba(255,255,255,.055)");
  ctx.fillStyle = sweep; ctx.fillRect(sweepX - 46, 0, 46, h);

  if (!st.left || !st.left.length) {
    ctx.fillStyle = "rgba(255,255,255,.55)"; ctx.font = "600 10px ui-monospace,monospace"; ctx.textAlign = "center";
    ctx.fillText(st.empty || "engine not built in this preview", w / 2, mid - 6);
    return;
  }
  const L = st.left, R = st.right || st.left, n = L.length;
  let peak = 1e-6;
  for (let i = 0; i < n; i++) peak = Math.max(peak, Math.abs(L[i]), Math.abs(R[i] || 0));
  const scale = (h * 0.36) / peak;

  function trace(arr, cA, cB, width) {
    ctx.beginPath();
    for (let i = 0; i < arr.length; i++) {
      const x = (i / (arr.length - 1)) * w;
      const y = mid - arr[i] * scale * (1 + 0.02 * Math.sin(t * 5 + i * 0.04));
      if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
    }
    const grad = ctx.createLinearGradient(0, 0, w, 0);
    grad.addColorStop(0, cA); grad.addColorStop(0.5, cB); grad.addColorStop(1, cA);
    ctx.strokeStyle = grad; ctx.lineWidth = width; ctx.lineJoin = "round"; ctx.lineCap = "round";
    ctx.shadowColor = cB; ctx.shadowBlur = 12; ctx.globalAlpha = 0.95; ctx.stroke();
    ctx.shadowBlur = 0; ctx.globalAlpha = 1;
  }
  trace(R, amber, amber2, 2.2);
  trace(L, cyan, cyan2, 2.0);

  // small peak markers
  const mark = (arr, color) => {
    let at = 0;
    for (let i = 0; i < arr.length; i++) if (Math.abs(arr[i]) > Math.abs(arr[at])) at = i;
    const x = (at / (arr.length - 1)) * w, y = mid - arr[at] * scale;
    ctx.beginPath(); ctx.arc(x, y, 2.2, 0, Math.PI * 2);
    ctx.fillStyle = color; ctx.shadowColor = color; ctx.shadowBlur = 12; ctx.fill(); ctx.shadowBlur = 0;
  };
  mark(R, green);
  mark(L, green);
}

function drawScope(left, right, empty) {
  const canvas = $("#dwScope");
  if (!canvas) return;
  if (!left || !left.length) {
    scopeState.set(canvas, { left: null, right: null, empty: empty || "", started: performance.now() });
  } else {
    scopeState.set(canvas, { left, right: right || left, started: performance.now() });
  }
  painter(canvas, performance.now());
}

(function loop() {
  if (!preferStill()) {
    const canvas = $("#dwScope");
    if (canvas && scopeState.has(canvas)) painter(canvas, performance.now());
  }
  requestAnimationFrame(loop);
})();

/* ------------------------------ chrome / rack ------------------------------ */
function buildChrome() {
  const ruler = $("#dwRuler");
  for (let i = 0; i <= 8; i++) {
    const s = document.createElement("span");
    s.style.left = (i / 8) * 100 + "%";
    s.textContent = "000" + (1 + Math.floor(i / 2)) + (i % 2 ? "·3" : "·1");
    ruler.appendChild(s);
  }
  const rack = $("#dwRack");
  const inner = document.createElement("div");
  inner.className = "rack-inner";
  pattern.forEach((p, c) => {
    const row = document.createElement("div");
    row.className = "rrow";
    const nm = document.createElement("div");
    nm.className = "nm";
    nm.innerHTML = `<b>${rackNames[c][0]}</b>${rackNames[c][1]}`;
    row.appendChild(nm);
    p.forEach((v, i) => {
      const b = document.createElement("button");
      b.type = "button";
      b.className = "stp" + (v ? " on" : "");
      b.dataset.c = String(c); b.dataset.i = String(i);
      b.setAttribute("aria-label", rackNames[c][0] + " step " + (i + 1));
      b.addEventListener("click", () => b.classList.toggle("on"));
      row.appendChild(b);
    });
    inner.appendChild(row);
  });
  rack.appendChild(inner);

  // meters
  $$(".mtr").forEach((m) => { for (let i = 0; i < 14; i++) m.appendChild(document.createElement("i")); });
  const master = $("#dwMasterMeter");
  for (let ch = 0; ch < 2; ch++) {
    const b = document.createElement("div"); b.className = "bar";
    for (let i = 0; i < 14; i++) b.appendChild(document.createElement("i"));
    master.appendChild(b);
  }

  // tracks
  $$(".track").forEach((t) => t.addEventListener("click", () => {
    $$(".track").forEach((x) => x.classList.remove("sel"));
    t.classList.add("sel");
  }));
  $$(".track .ms i").forEach((b) => b.addEventListener("click", (e) => { e.stopPropagation(); b.classList.toggle("on"); }));

  // leave the easter egg for the rest of this session and open the docs site
  const leaveEgg = () => { try { sessionStorage.setItem("moonaudio-skin", "heat"); } catch (e) {} };
  $("#dwExit").addEventListener("click", () => { leaveEgg(); location.href = "index.html"; });
  $$("[data-exit]").forEach((a) => a.addEventListener("click", leaveEgg));

  // copy console
  $("#dwCopy").addEventListener("click", () => {
    const pre = document.querySelector(".lower pre");
    if (!pre) return;
    const done = () => {
      const b = $("#dwCopy"); const old = b.textContent;
      b.textContent = "Copied";
      setTimeout(() => { b.textContent = old; }, 1200);
    };
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(pre.innerText.replace(/\n$/, "")).then(done, done);
    else done();
  });
}

/* ------------------------------ controls ------------------------------ */
const inputFreq = () => $("#mxFreq"), inputGain = () => $("#mxGain"), inputCut = () => $("#mxCut"), inputPan = () => $("#mxPan");
function syncControls() {
  const f = inputFreq(), g = inputGain(), c = inputCut(), p = inputPan();
  f.value = String(state.freq);
  g.value = String(Math.round(state.gain * 100));
  c.value = String(Math.round(state.cut * 100));
  p.value = String(Math.round(((state.x + 5) / 10) * 100));
  const fp = (state.freq - 110) / (880 - 110) * 100;
  const gp = state.gain * 100;
  const cp = (state.cut * 100 - 4) / 92 * 100;
  const pp = (state.x + 5) / 10 * 100;
  const set = (id, pct, capId) => {
    const k = $(id); if (k) k.style.setProperty("--v", pct);
    const cap = $(capId); if (cap) cap.style.bottom = (4 + (pct / 100) * 88) + "px";
  };
  set("#knobFreq", fp, "#capFreq");
  set("#knobGain", gp, "#capGain");
  set("#knobCut", cp, "#capCut");
  set("#knobPan", pp, "#capPan");
  $("#mxFreqV").textContent = Math.round(state.freq) + " Hz";
  $("#mxGainV").textContent = state.gain <= 0.001 ? "−∞ dB" : (state.gain < 1 ? "−" : "+") + Math.abs(20 * Math.log10(state.gain)).toFixed(1) + " dB";
  $("#mxCutV").textContent = state.cut.toFixed(2);
  const sgn = (v) => (v >= 0 ? "+" : "") + v.toFixed(1) + " m";
  $("#mxPanV").textContent = sgn(state.x);
  $("#dwSrcV").textContent = "x " + sgn(state.x) + " · z " + sgn(state.z);
  $("#dwDistV").textContent = Math.hypot(state.x, state.z).toFixed(1) + " m";
  // radar dot (x in -5..5 maps to ±0.86 of the disc)
  const dot = $("#dwDot");
  dot.style.left = ((state.x / 5) * 0.5 + 0.5) * 80 + 10 + "%";
  dot.style.top = ((state.z / 5) * 0.5 + 0.5) * 80 + 10 + "%";
}

async function refresh() {
  syncControls();
  const api = await getApi();
  if (!api) {
    drawScope(null, null, "engine not built in this preview");
    $("#dwEngineNote").textContent = "Live module not built in this local preview — the deployed site compiles src/examples/browser to docs/engine/moonaudio.js.";
    return;
  }
  const r = JSON.parse(api.demo_render(state.freq, state.gain, state.cut, state.x, state.z, 520));
  drawScope(csv(r.left), csv(r.right));
  $("#dwLR").textContent = "L " + r.lg.toFixed(2) + " · R " + r.rg.toFixed(2);
  $("#dwParam").textContent = Math.round(state.freq) + " Hz · G " + state.gain.toFixed(2) + " · LP " + state.cut.toFixed(2) + " · X " + (state.x >= 0 ? "+" : "") + state.x.toFixed(1) + " m";
  $("#dwLG").textContent = r.lg.toFixed(2);
  $("#dwRG").textContent = r.rg.toFixed(2);
  $("#dwLBar").style.setProperty("--w", Math.min(100, r.lg * 100) + "%");
  $("#dwRBar").style.setProperty("--w", Math.min(100, r.rg * 100) + "%");
  $("#dwEngineNote").textContent = `demo_render(${Math.round(state.freq)} Hz, gain ${state.gain.toFixed(2)}, cutoff ${state.cut.toFixed(2)}, x=${state.x.toFixed(1)}, z=${state.z.toFixed(1)}) → ${r.frames} frames · engine: docs/engine/moonaudio.js`;
}

function bindControls() {
  inputFreq().addEventListener("input", (e) => { state.freq = +e.target.value; refresh(); });
  inputGain().addEventListener("input", (e) => { state.gain = +e.target.value / 100; refresh(); });
  inputCut().addEventListener("input", (e) => { state.cut = +e.target.value / 100; refresh(); });
  inputPan().addEventListener("input", (e) => { state.x = (+e.target.value / 100) * 10 - 5; refresh(); });

  // transport
  const playBtn = $("#dwPlay");
  playBtn.addEventListener("click", () => {
    state.playing = !state.playing;
    playBtn.classList.toggle("on", state.playing);
    playBtn.setAttribute("aria-label", state.playing ? "Pause" : "Play");
    if (!state.playing) $$(".stp.beat").forEach((p) => p.classList.remove("beat"));
  });
  $("#dwStop").addEventListener("click", () => {
    state.playing = false; state.step = 0; state.playX = 0; state.record = false;
    playBtn.classList.remove("on"); playBtn.setAttribute("aria-label", "Play");
    $("#dwRec").classList.remove("on");
    $$(".stp").forEach((p) => p.classList.remove("beat"));
    $("#dwPh").style.left = "0%";
    setPos(0, 0);
  });
  $("#dwHome").addEventListener("click", () => { state.playX = 0; $("#dwPh").style.left = "0%"; });
  $("#dwRec").addEventListener("click", (e) => {
    state.record = !state.record;
    e.currentTarget.classList.toggle("on", state.record);
  });

  // radar drag
  const radar = $("#dwRadar");
  let dragging = false;
  const move = (e) => {
    const r = radar.getBoundingClientRect();
    let nx = ((e.clientX - r.left) / r.width - 0.5) * 2;
    let ny = ((e.clientY - r.top) / r.height - 0.5) * 2;
    const m = Math.hypot(nx, ny);
    if (m > 0.86) { nx = (nx / m) * 0.86; ny = (ny / m) * 0.86; }
    state.x = (nx / 0.86) * 4.3;
    state.z = (ny / 0.86) * 4.3;
    refresh();
  };
  radar.addEventListener("pointerdown", (e) => { dragging = true; radar.setPointerCapture(e.pointerId); move(e); });
  radar.addEventListener("pointermove", (e) => { if (dragging) move(e); });
  radar.addEventListener("pointerup", () => { dragging = false; });

  // sniffer
  $$("#dwSniff button").forEach((b) => b.addEventListener("click", async () => {
    $$("#dwSniff button").forEach((x) => x.classList.toggle("on", x === b));
    const api = await getApi();
    if (!api) { $("#dwSniffOut").textContent = "engine not built"; return; }
    const kind = api.demo_sniff(b.dataset.k);
    $("#dwSniffOut").innerHTML = "→ <b>ContainerKind::" + kind + "</b>";
  }));

  // sinks
  $$("#dwCapSeg button").forEach((b) => b.addEventListener("click", () => {
    state.cap = +b.dataset.cap;
    $$("#dwCapSeg button").forEach((x) => x.classList.toggle("on", x === b));
    runSink();
  }));
  $("#dwSinkRun").addEventListener("click", runSink);
}

async function runSink() {
  const api = await getApi();
  if (!api) { $("#dwSinkOut").textContent = "engine not built"; return; }
  const r = JSON.parse(api.demo_sink(state.cap, 3));
  $("#dwSinkOut").innerHTML =
    `Ring <b>${r.ring_written}/${state.cap}</b> · Spsc <b>${r.spsc_written}/${state.cap}</b> · read [${r.spsc_read}]<br>` +
    `close → ${r.after_close} · Null <b>${r.null_written}</b>`;
}

/* ------------------------------ animation ------------------------------ */
function setPos(step, tick) {
  const bar = Math.floor(step / 4) + 1, beat = (step % 4) + 1;
  $("#dwPos").innerHTML = String(bar).padStart(3, "0") + '<span class="sfx">|</span>' + beat + '<span class="sfx">|</span>' + String(tick || 0).padStart(3, "0");
}

function meterFrame(ts) {
  if (!preferStill()) {
    const t = ts / 1000;
    const amps = [state.gain * 0.9, state.gain, state.gain * (0.35 + state.cut * 0.7), state.gain * 0.85];
    $$(".mtr").forEach((m, c) => {
      const p = pattern[c][state.step];
      const base = amps[c] * (state.playing ? (p ? 0.85 : 0.22) : 0.08);
      const lvl = Math.min(14, Math.round(base * 14 * (0.72 + 0.28 * Math.sin(t * 9 + c * 1.7))));
      [...m.children].forEach((seg, i) => { seg.className = i < lvl ? (i >= 12 ? "lit h" : i >= 10 ? "lit w" : "lit") : ""; });
    });
    const mbar = $("#dwMasterMeter")?.children;
    if (mbar) {
      for (let k = 0; k < 2; k++) {
        const lvl = Math.min(14, Math.round((state.gain * (0.45 + 0.25 * Math.sin(t * 5 + k * 2)) + (state.playing ? 0.15 : 0)) * 14 * (0.7 + 0.3 * Math.sin(t * 11 + k))));
        [...mbar[k].children].forEach((seg, i) => { seg.className = i < lvl ? (i >= 12 ? "lit h" : i >= 10 ? "lit w" : "lit") : ""; });
      }
    }
  }
  requestAnimationFrame(meterFrame);
}

function startTransitions() {
  let last = performance.now();
  setInterval(() => {
    if (!state.playing) return;
    state.step = (state.step + 1) % 16;
    $$(".stp").forEach((b) => b.classList.toggle("beat", +b.dataset.i === state.step && b.classList.contains("on")));
    setPos(state.step, Math.floor(Math.random() * 960));
  }, 230);
  function frame(ts) {
    const dt = Math.min(60, ts - last); last = ts;
    if (state.playing) {
      state.playX = (state.playX + dt / 12000) % 1;
      const ph = $("#dwPh"); if (ph) ph.style.left = state.playX * 100 + "%";
    }
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);
}

/* ------------------------------ boot ------------------------------ */
buildChrome();
bindControls();
refresh();
runSink();
if (preferStill()) meterFrame(performance.now());
else requestAnimationFrame(meterFrame);
startTransitions();
document.addEventListener("moonaudio:lang", () => refresh());
