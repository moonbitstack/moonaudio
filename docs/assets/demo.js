// Demo page and home deck glue. All audio numbers come from the compiled
// engine (docs/engine/moonaudio.js, built from src/examples/browser/).
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => [...r.querySelectorAll(s)];
const root = document.documentElement;
const isZh = () => root.dataset.lang === "zh";
const T = (en, zh) => (isZh() ? zh : en);

let apiPromise = null;
function getApi() {
  if (!apiPromise) {
    apiPromise = import("../engine/moonaudio.js").then((m) => m).catch(() => null);
  }
  return apiPromise;
}
const csv = (s) => (s ? s.split(",").map(Number) : []);
const cssVar = (name, fallback) => getComputedStyle(root).getPropertyValue(name).trim() || fallback;
const preferStill = () => window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;

function withAlpha(color, alpha) {
  const c = String(color).trim();
  if (c.startsWith("#")) {
    const h = c.length === 4 ? "#" + c[1] + c[1] + c[2] + c[2] + c[3] + c[3] : c;
    if (h.length === 7) {
      const r = parseInt(h.slice(1, 3), 16), g = parseInt(h.slice(3, 5), 16), b = parseInt(h.slice(5, 7), 16);
      return `rgba(${r},${g},${b},${Math.max(0, Math.min(1, alpha))})`;
    }
  }
  return c;
}

/* ---------------------------- canvas painter ---------------------------- */

const canvasState = new WeakMap();

function spectrumOf(left, right) {
  const n = Math.min(left.length, right.length, 480);
  const bands = 32;
  const sr = 48000;
  const mags = new Array(bands).fill(0);
  for (let b = 0; b < bands; b++) {
    const f = 70 * Math.pow(4200 / 70, b / (bands - 1));
    const w = (2 * Math.PI * f) / sr;
    let re = 0, im = 0;
    for (let i = 0; i < n; i++) {
      const s = (left[i] || 0) + (right[i] || 0);
      const win = 0.5 - 0.5 * Math.cos((2 * Math.PI * i) / Math.max(1, n - 1));
      re += s * win * Math.cos(w * i);
      im += s * win * Math.sin(w * i);
    }
    mags[b] = Math.min(1, Math.sqrt(re * re + im * im) / (n * 0.3));
  }
  return mags.map((v, i) => Math.max(v, (mags[i - 1] || 0) * 0.4, (mags[i + 1] || 0) * 0.4));
}

function prepareCanvas(canvas) {
  const rect = canvas.getBoundingClientRect();
  const w = Math.max(140, Math.round(rect.width)), h = Math.max(90, Math.round(rect.height));
  const dpr = window.devicePixelRatio || 1;
  if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) {
    canvas.width = Math.round(w * dpr);
    canvas.height = Math.round(h * dpr);
  }
  const ctx = canvas.getContext("2d");
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  return { ctx, w, h };
}

function paintCanvas(canvas, ts) {
  const st = canvasState.get(canvas);
  if (!st) return;
  const { ctx, w, h } = prepareCanvas(canvas);
  ctx.clearRect(0, 0, w, h);
  const cyan = cssVar("--cyan", "#2ef2ff"), hot = cssVar("--hot", "#ff2fa0"), sun = cssVar("--sun", "#ffe14d");
  const acid = cssVar("--acid", "#b8ff2e"), violet = cssVar("--violet", "#8f5bff");
  const t = st.started ? (ts - st.started) / 1000 : 0;
  const beatT = (t % 0.46) / 0.46;
  const beat = Math.pow(1 - beatT, 3);
  const mid = h / 2;

  // heat bloom behind the wave
  const bx = w * 0.5 + Math.sin(t * 0.55) * w * 0.07;
  const bloom = ctx.createRadialGradient(bx, mid, 0, bx, mid, Math.max(w, h) * 0.62);
  bloom.addColorStop(0, withAlpha(hot, 0.16 + 0.1 * beat));
  bloom.addColorStop(0.45, withAlpha(violet, 0.07));
  bloom.addColorStop(1, "rgba(0,0,0,0)");
  ctx.fillStyle = bloom;
  ctx.fillRect(0, 0, w, h);

  // graticule
  ctx.strokeStyle = "rgba(255,255,255,.07)";
  ctx.lineWidth = 1;
  for (let x = 0; x < w; x += Math.max(28, w / 15)) {
    ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, h); ctx.stroke();
  }
  for (let i = 1; i < 4; i++) {
    const y = (h * i) / 4;
    ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke();
  }
  ctx.strokeStyle = "rgba(255,255,255,.2)";
  ctx.beginPath(); ctx.moveTo(0, mid); ctx.lineTo(w, mid); ctx.stroke();

  // pulsating shock rings
  for (let k = 0; k < 2; k++) {
    const p = ((t / 0.92) + k * 0.5) % 1;
    const r = 14 + p * Math.min(w, h) * 0.62;
    ctx.beginPath();
    ctx.ellipse(bx, mid, r, r * 0.52, 0, 0, Math.PI * 2);
    ctx.strokeStyle = withAlpha(k === 0 ? hot : cyan, (1 - p) * 0.32);
    ctx.lineWidth = 1.6;
    ctx.stroke();
  }

  // rising embers
  for (let i = 0; i < 16; i++) {
    const seed = Math.sin(i * 12.9898 + 4.1) * 43758.5453;
    const f = seed - Math.floor(seed);
    const speed = 0.11 + 0.2 * f;
    const p = ((t * speed + f) % 1);
    const x = w * (0.08 + 0.84 * ((f * 7.13) % 1)) + Math.sin(t * 1.4 + i) * 8;
    const y = h * (0.98 - p * 0.9);
    const a = Math.sin(p * Math.PI) * (preferStill() ? 0.35 : 0.75);
    ctx.beginPath();
    ctx.arc(x, y, 1.1 + 1.9 * f, 0, Math.PI * 2);
    ctx.fillStyle = withAlpha([sun, hot, cyan][i % 3], a);
    ctx.shadowColor = [sun, hot, cyan][i % 3];
    ctx.shadowBlur = 10;
    ctx.fill();
    ctx.shadowBlur = 0;
  }

  if (!st.left || !st.left.length) {
    ctx.fillStyle = "rgba(255,255,255,.62)";
    ctx.font = "600 11px ui-monospace, monospace";
    ctx.textAlign = "center";
    ctx.fillText(st.empty || "live module not built in this preview", w / 2, mid - 6);
    return;
  }

  const left = st.left, right = st.right || st.left, n = left.length;
  let peak = 1e-6;
  for (let i = 0; i < n; i++) peak = Math.max(peak, Math.abs(left[i]), Math.abs(right[i] || 0));
  const scale = (h * 0.34) / peak;

  // spectrum bars around the centre line (from the real samples)
  if (st.mags) {
    const bands = st.mags.length, step = w / bands;
    for (let b = 0; b < bands; b++) {
      const m = st.mags[b];
      const shimmer = 0.72 + 0.28 * Math.sin(t * 4.6 + b * 0.7);
      const amp = h * (0.03 + 0.24 * Math.pow(m, 0.55) * shimmer + 0.055 * beat * Math.exp(-Math.pow((b / bands - ((t * 0.42) % 1)) * 2.6, 2)));
      const x = b * step + 1;
      const bw = Math.max(1.5, step - 2);
      const grad = ctx.createLinearGradient(0, mid - amp, 0, mid + amp);
      grad.addColorStop(0, withAlpha(sun, 0.55));
      grad.addColorStop(0.5, withAlpha(hot, 0.42));
      grad.addColorStop(1, withAlpha(violet, 0.35));
      ctx.fillStyle = grad;
      ctx.globalAlpha = 0.5;
      ctx.fillRect(x, mid - amp, bw, amp * 2);
      ctx.globalAlpha = 1;
    }
  }

  function trace(arr, colorA, colorB, lineWidth) {
    if (!arr || !arr.length) return;
    const path = () => {
      ctx.beginPath();
      for (let i = 0; i < arr.length; i++) {
        const x = (i / (arr.length - 1)) * w;
        const wobble = 1 + 0.035 * Math.sin(t * 7 + i * 0.05);
        const y = mid - (arr[i] || 0) * scale * wobble;
        if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
      }
    };
    // filled heat haze under the wave
    path();
    ctx.lineTo(w, mid); ctx.lineTo(0, mid); ctx.closePath();
    const fill = ctx.createLinearGradient(0, 0, 0, h);
    fill.addColorStop(0, withAlpha(colorB, 0.02));
    fill.addColorStop(0.5, withAlpha(colorB, 0.16));
    fill.addColorStop(1, withAlpha(colorB, 0.02));
    ctx.fillStyle = fill;
    ctx.fill();
    // glow pass
    const stroke = ctx.createLinearGradient(0, 0, w, 0);
    stroke.addColorStop(0, colorA);
    stroke.addColorStop(0.55, colorB);
    stroke.addColorStop(1, colorA);
    path();
    ctx.strokeStyle = stroke;
    ctx.lineJoin = "round";
    ctx.lineCap = "round";
    ctx.lineWidth = lineWidth;
    ctx.shadowColor = colorB;
    ctx.shadowBlur = 16 + 8 * beat;
    ctx.globalAlpha = 0.95;
    ctx.stroke();
    ctx.shadowBlur = 0;
    ctx.globalAlpha = 1;
  }

  trace(right, hot, sun, 2.6);
  trace(left, cyan, acid, 2.4);

  // bright peak beads on both channels
  const bead = (arr, color) => {
    if (!arr || !arr.length) return;
    let at = 0;
    for (let i = 0; i < arr.length; i++) if (Math.abs(arr[i]) > Math.abs(arr[at])) at = i;
    const x = (at / (arr.length - 1)) * w;
    const y = mid - arr[at] * scale;
    ctx.beginPath();
    ctx.arc(x, y, 2.6 + 1.4 * beat, 0, Math.PI * 2);
    ctx.fillStyle = color;
    ctx.shadowColor = color;
    ctx.shadowBlur = 18;
    ctx.fill();
    ctx.shadowBlur = 0;
  };
  bead(right, sun);
  bead(left, acid);
}

function drawTraces(canvas, left, right, emptyText) {
  if (!left || !left.length) {
    canvasState.set(canvas, { left: null, right: null, mags: null, empty: emptyText || "", started: performance.now() });
  } else {
    canvasState.set(canvas, {
      left, right: right || left, mags: spectrumOf(left, right || left), started: performance.now(),
    });
  }
  paintCanvas(canvas, performance.now());
}

(function animateCanvases() {
  if (!preferStill()) {
    for (const c of $$(".screen canvas")) {
      if (canvasState.has(c)) paintCanvas(c, performance.now());
    }
  }
  requestAnimationFrame(animateCanvases);
})();

/* ------------------------------ home ------------------------------ */
async function initHome() {
  const scope = $("#homeScope");
  if (!scope) return;

  /* pads */
  const pads = $("#homePads");
  const pattern = [1, 0, 1, 1, 0, 1, 0, 1];
  pattern.forEach((v, i) => {
    const b = document.createElement("button");
    b.type = "button";
    b.className = "pad" + (v ? " on" : "");
    b.dataset.i = String(i);
    b.setAttribute("aria-label", "pad " + (i + 1));
    b.addEventListener("click", () => b.classList.toggle("on"));
    pads.appendChild(b);
  });
  let step = 0;
  setInterval(() => {
    step = (step + 1) % 8;
    $$(".pad", pads).forEach((p, i) => p.classList.toggle("hit", i === step && p.classList.contains("on")));
    const st = $("#homeStep");
    if (st) st.textContent = "STEP " + String(step + 1).padStart(2, "0");
  }, 230);

  const g = $("#homeGain"), c = $("#homeCut"), pan = $("#homePan");
  const fill = (el) => el.style.setProperty("--f", ((el.value - el.min) / (el.max - el.min) * 100) + "%");
  const setNote = (txt) => { const n = $("#homeEngineNote"); if (n) n.textContent = txt; };

  async function renderHome() {
    const gain = +g.value / 100, cut = +c.value / 100, sx = (+pan.value / 100) * 3.0;
    [g, c, pan].forEach(fill);
    $("#homeGainV").textContent = gain.toFixed(2);
    $("#homeCutV").textContent = cut.toFixed(2);
    $("#homePanV").textContent = (sx >= 0 ? "+" : "") + sx.toFixed(1) + " m";
    $("#homeRoute").textContent = "GAIN " + gain.toFixed(2) + " · CUTOFF " + cut.toFixed(2);
    const api = await getApi();
    if (!api) {
      setNote(T("Live module not built in this local preview — the deployed site compiles it from src/examples/browser.",
        "本地预览未构建实时模块——部署站点会从 src/examples/browser 现编。"));
      $("#homeLR").textContent = "L — · R —";
      drawTraces(scope, null, null, T("live module not built in this preview", "本地预览未构建实时模块"));
      return;
    }
    const r = JSON.parse(api.demo_render(440, gain, cut, sx, 1.6, 460));
    $("#homeLR").textContent = "L " + r.lg.toFixed(2) + " · R " + r.rg.toFixed(2);
    setNote(T("Live waveform: 440 Hz five-partial voice through Mixer (Gain + Lowpass) and spatialize_3d, computed by moonaudio compiled to JavaScript.",
      "实时波形：440 Hz 五阶谐波声部穿过 Mixer（增益 + 低通）与 spatialize_3d，由编译成 JavaScript 的 moonaudio 现算。"));
    drawTraces(scope, csv(r.left), csv(r.right));
  }
  [g, c, pan].forEach((el) => el.addEventListener("input", renderHome));
  renderHome();

  /* container sniffer */
  const sniffData = {
    wav: { name: "Wav", note: "RIFF at 0 · WAVE at 8 → ContainerKind::Wav", rows: [["0000", "52 49 46 46 24 00 00 00 57 41 56 45", "RIFF....WAVE"], ["0010", "66 6D 74 20 10 00 00 00 01 00 01 00", "fmt ..... PCM, mono"], ["0020", "80 BB 00 00 00 77 01 00 02 00 10 00", "..... 48 kHz · 16-bit"]] },
    ogg: { name: "Ogg", note: "OggS capture pattern at offset 0 → ContainerKind::Ogg", rows: [["0000", "4F 67 67 53 00 02 00 00 00 00 00 00", "OggS............"], ["0010", "00 00 00 00 01 00 00 00 00 00 00 00", "Vorbis stream head"]] },
    mp3: { name: "Mp3", note: "ID3 tag or 0xFF frame sync → ContainerKind::Mp3", rows: [["0000", "49 44 33 04 00 00 00 00 00 00 FF FB", "ID3 v2.4 tag ...."], ["0010", "90 64 00 00 00 00 00 00 00 00 00 00", "... MPEG frame sync"]] },
    flac: { name: "Flac", note: "fLaC marker at offset 0 → ContainerKind::Flac", rows: [["0000", "66 4C 61 43 00 00 00 22 00 00 00 00", "fLaC....\"......."], ["0010", "10 00 10 00 00 0E 00 00 00 00 00 00", "STREAMINFO block"]] },
  };
  let currentSniff = "wav";
  async function showSniff(k) {
    currentSniff = k;
    $$("#sniffSeg button").forEach((b) => b.classList.toggle("on", b.dataset.k === k));
    const d = sniffData[k];
    $("#hexdump").innerHTML = d.rows.map((r) => `<div class="row"><span>${r[0]}</span><div>${r[1]}<br>${r[2]}</div></div>`).join("");
    const api = await getApi();
    if (!api) {
      $("#sniffBig").innerHTML = "→ <em>—</em>";
      $("#sniffNote").textContent = T("live module not built in this preview", "本地预览未构建实时模块");
      return;
    }
    const kind = api.demo_sniff(k);
    $("#sniffBig").innerHTML = "→ <em>" + kind + "</em>";
    $("#sniffNote").textContent = d.note;
  }
  $$("#sniffSeg button").forEach((b) => b.addEventListener("click", () => showSniff(b.dataset.k)));
  showSniff("wav");

  /* output sinks */
  let cap = 4;
  async function runSink() {
    const api = await getApi();
    if (!api) {
      $("#sinkRead").innerHTML = T("live module not built in this preview", "本地预览未构建实时模块");
      $("#slots").innerHTML = "";
      return;
    }
    const r = JSON.parse(api.demo_sink(cap, 3));
    const slots = $("#slots");
    slots.innerHTML = "";
    for (let i = 0; i < 8; i++) {
      const d = document.createElement("div");
      d.className = "slot" + (i < Math.min(8, r.ring_buffered) ? " fill" : "");
      d.textContent = i < Math.min(8, r.ring_buffered) ? "f" + (i + 1) : "";
      slots.appendChild(d);
    }
    $("#sinkRead").innerHTML =
      `<b>RingBufferOutput::new(${cap})</b> write_frames(3) → ${r.ring_written} · buffered ${r.ring_buffered}/${cap}<br>` +
      `<b>SpscAudioOutput::new(capacity=${cap})</b> write_frames(3) → ${r.spsc_written} · buffered ${r.spsc_buffered}/${r.spsc_capacity}` +
      ` · read_frames(2) → [${r.spsc_read}] · after close → ${r.after_close}<br>` +
      `<b>NullOutput::new()</b> write_frames(3) → ${r.null_written} frames counted`;
    $$("#sinkCapSeg button").forEach((b) => b.classList.toggle("on", +b.dataset.cap === cap));
  }
  $$("#sinkCapSeg button").forEach((b) => b.addEventListener("click", () => { cap = +b.dataset.cap; runSink(); }));
  $("#sinkRun").addEventListener("click", runSink);
  runSink();
  document.addEventListener("moonaudio:lang", () => { renderHome(); showSniff(currentSniff); runSink(); });

  /* spatial radar */
  const radar = $("#homeRadar"), dot = $("#homeDot");
  if (radar && dot) {
    let nx = 0.36, ny = 0;
    async function updateRadar() {
      dot.style.left = ((nx * 0.5 + 0.5) * 80 + 10) + "%";
      dot.style.top = ((ny * 0.5 + 0.5) * 80 + 10) + "%";
      const sx = nx * 5, sz = ny * 5;
      const dist = Math.sqrt(sx * sx + sz * sz);
      $("#homeDV").textContent = dist.toFixed(1) + " m";
      $("#homeDT").style.setProperty("--w", Math.min(100, dist * 10) + "%");
      const api = await getApi();
      if (!api) {
        $("#homeLV").textContent = "—"; $("#homeRV").textContent = "—";
        $("#homeLT").style.setProperty("--w", "0%"); $("#homeRT").style.setProperty("--w", "0%");
        return;
      }
      const r = JSON.parse(api.demo_spatial(sx, 0.0, sz, 1.0, 50.0));
      $("#homeLV").textContent = r.lg.toFixed(2);
      $("#homeRV").textContent = r.rg.toFixed(2);
      $("#homeLT").style.setProperty("--w", Math.min(100, r.lg * 100) + "%");
      $("#homeRT").style.setProperty("--w", Math.min(100, r.rg * 100) + "%");
    }
    let dragging = false;
    const move = (e) => {
      const r = radar.getBoundingClientRect();
      let x = ((e.clientX - r.left) / r.width - 0.5) * 2;
      let y = ((e.clientY - r.top) / r.height - 0.5) * 2;
      const m = Math.hypot(x, y);
      if (m > 0.86) { x = (x / m) * 0.86; y = (y / m) * 0.86; }
      nx = x; ny = y; updateRadar();
    };
    radar.addEventListener("pointerdown", (e) => { dragging = true; radar.setPointerCapture(e.pointerId); move(e); });
    radar.addEventListener("pointermove", (e) => { if (dragging) move(e); });
    radar.addEventListener("pointerup", () => { dragging = false; });
    updateRadar();
  }
}

/* ------------------------------ workbench (demo.html) ------------------------------ */
async function initBench() {
  const scope = $("#benchScope");
  if (!scope) return;
  const f = $("#bFreq"), g = $("#bGain"), c = $("#bCut"), x = $("#bX"), z = $("#bZ");
  const fill = (el) => el.style.setProperty("--f", ((el.value - el.min) / (el.max - el.min) * 100) + "%");
  const vals = () => ({
    freq: +f.value, gain: +g.value / 100, cut: +c.value / 100,
    sx: +x.value / 10, sz: +z.value / 10,
  });
  const showVals = () => {
    const v = vals();
    $("#bFreqV").textContent = v.freq.toFixed(0) + " Hz";
    $("#bGainV").textContent = v.gain.toFixed(2);
    $("#bCutV").textContent = v.cut.toFixed(2);
    $("#bXV").textContent = (v.sx >= 0 ? "+" : "") + v.sx.toFixed(1) + " m";
    $("#bZV").textContent = (v.sz >= 0 ? "+" : "") + v.sz.toFixed(1) + " m";
    [f, g, c, x, z].forEach(fill);
    return v;
  };
  const setBenchStatus = (html) => { const el = $("#bEngineNote"); if (el) el.innerHTML = html; };

  let ctx = null, source = null, playing = false;

  async function render(restart) {
    const v = showVals();
    const api = await getApi();
    if (!api) {
      setBenchStatus(T("Live module not built in this local preview — the deployed site compiles src/examples/browser to docs/engine/moonaudio.js.",
        "本地预览未构建实时模块——部署站点会把 src/examples/browser 现编到 docs/engine/moonaudio.js。"));
      drawTraces(scope, null, null, T("live module not built in this preview", "本地预览未构建实时模块"));
      return;
    }
    const r = JSON.parse(api.demo_render(v.freq, v.gain, v.cut, v.sx, v.sz, 460));
    drawTraces(scope, csv(r.left), csv(r.right));
    $("#bReadout").innerHTML =
      `<span class="k">spatialize_3d</span> → lg <b>${r.lg.toFixed(4)}</b> · rg <b>${r.rg.toFixed(4)}</b>\n` +
      `<span class="k">Mixer</span> 5 partials → GainEffect(${v.gain.toFixed(2)}) → LowpassEffect(${v.cut.toFixed(2)}) · <span class="s">${r.frames} frames</span>\n` +
      `<span class="c">// 48 kHz harmonic voice through the compiled library; both channels drawn above</span>`;
    if (playing && restart) await startSource();
  }

  async function startSource() {
    const api = await getApi();
    if (!api) return;
    const v = vals();
    const r = JSON.parse(api.demo_render(v.freq, v.gain, v.cut, v.sx, v.sz, 12000));
    const left = csv(r.left), right = csv(r.right);
    if (!window.AudioContext && !window.webkitAudioContext) return;
    if (!ctx) ctx = new (window.AudioContext || window.webkitAudioContext)();
    if (source) { try { source.stop(); } catch (e) {} source.disconnect(); source = null; }
    const buf = ctx.createBuffer(2, left.length, 48000);
    const l = buf.getChannelData(0), rr = buf.getChannelData(1);
    for (let i = 0; i < left.length; i++) { l[i] = left[i]; rr[i] = right[i]; }
    source = ctx.createBufferSource();
    source.buffer = buf;
    source.loop = true;
    source.connect(ctx.destination);
    if (ctx.state === "suspended") await ctx.resume();
    source.start();
  }
  function stopSource() {
    if (source) { try { source.stop(); } catch (e) {} source.disconnect(); source = null; }
  }
  const playBtn = $("#bPlay");
  if (playBtn) {
    playBtn.addEventListener("click", async () => {
      playing = !playing;
      playBtn.setAttribute("aria-pressed", playing ? "true" : "false");
      playBtn.textContent = playing ? T("■ Stop audio", "■ 停止试听") : T("▶ Play audio", "▶ 试听");
      if (playing) await startSource(); else stopSource();
    });
  }
  [f, g, c, x, z].forEach((el) => el.addEventListener("input", () => render(playing)));
  render(false);
  document.addEventListener("moonaudio:lang", () => {
    if (playBtn) playBtn.textContent = playing ? T("■ Stop audio", "■ 停止试听") : T("▶ Play audio", "▶ 试听");
    render(false);
  });

  /* WAV roundtrip */
  const wRun = $("#wRun");
  if (wRun) {
    wRun.addEventListener("click", async () => {
      const api = await getApi();
      if (!api) {
        $("#wOut").textContent = T("live module not built in this preview", "本地预览未构建实时模块");
        return;
      }
      const rate = +$("#wRate").value;
      const mA = Math.round(+$("#wA").value), mB = Math.round(+$("#wB").value), mC = Math.round(+$("#wC").value),
        mD = Math.round(+$("#wD").value), mE = Math.round(+$("#wE").value);
      const r = JSON.parse(api.demo_wav(rate, mA, mB, mC, mD, mE));
      $("#wOut").textContent =
        `encode_wav → ${r.bytes} bytes\n` +
        `sniff(raw) → ContainerKind::${r.kind}\n` +
        `decode_wav → sample_rate=${r.sample_rate} channels=${r.channels}\n` +
        `samples = [${r.decoded}]`;
    });
  }

  /* sinks on the bench */
  const sRun = $("#dSinkRun");
  if (sRun) {
    const dCapEl = $("#dCap"), dFramesEl = $("#dFrames");
    const syncSinkVals = () => {
      $("#dCapV").textContent = dCapEl.value;
      $("#dFramesV").textContent = dFramesEl.value;
    };
    [dCapEl, dFramesEl].forEach((el) => el.addEventListener("input", syncSinkVals));
    syncSinkVals();
    sRun.addEventListener("click", async () => {
      const api = await getApi();
      if (!api) { $("#dSinkOut").textContent = T("live module not built in this preview", "本地预览未构建实时模块"); return; }
      const cap = +$("#dCap").value, frames = +$("#dFrames").value;
      const r = JSON.parse(api.demo_sink(cap, frames));
      $("#dSinkOut").textContent =
        `NullOutput      write_frames(${frames}) → ${r.null_written}\n` +
        `RingBufferOutput(${cap})  write_frames(${frames}) → ${r.ring_written} · buffered ${r.ring_buffered}\n` +
        `SpscAudioOutput(${cap})  write_frames(${frames}) → ${r.spsc_written} · buffered ${r.spsc_buffered}\n` +
        `  read_frames(2) → [${r.spsc_read}]\n` +
        `  close_sync() then write_frames(${frames}) → ${r.after_close}`;
    });
  }
}

initHome();
initBench();
