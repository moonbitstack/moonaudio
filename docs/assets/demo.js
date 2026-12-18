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

function drawTraces(canvas, left, right, emptyText) {
  const ctx = canvas.getContext("2d");
  const rect = canvas.getBoundingClientRect();
  const w = Math.max(120, Math.round(rect.width)), h = Math.max(80, Math.round(rect.height));
  const dpr = window.devicePixelRatio || 1;
  if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) {
    canvas.width = Math.round(w * dpr);
    canvas.height = Math.round(h * dpr);
  }
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, w, h);
  const cyan = cssVar("--cyan", "#2ef2ff"), hot = cssVar("--hot", "#ff2fa0"), line = "rgba(255,255,255,.08)";
  ctx.strokeStyle = line;
  ctx.lineWidth = 1;
  for (let x = 0; x < w; x += Math.max(26, w / 16)) {
    ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, h); ctx.stroke();
  }
  for (let i = 1; i < 4; i++) {
    const y = (h * i) / 4;
    ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke();
  }
  ctx.strokeStyle = "rgba(255,255,255,.16)";
  ctx.beginPath(); ctx.moveTo(0, h / 2); ctx.lineTo(w, h / 2); ctx.stroke();
  if (!left || !left.length) {
    ctx.fillStyle = "rgba(255,255,255,.55)";
    ctx.font = "600 11px ui-monospace, monospace";
    ctx.textAlign = "center";
    ctx.fillText(emptyText || "live module not built in this preview", w / 2, h / 2 - 6);
    return;
  }
  const n = left.length;
  let peak = 1e-6;
  for (let i = 0; i < n; i++) {
    peak = Math.max(peak, Math.abs(left[i]), Math.abs(right[i] || 0));
  }
  const scale = (h * 0.4) / peak;
  const trace = (arr, color, alpha) => {
    ctx.beginPath();
    ctx.strokeStyle = color;
    ctx.globalAlpha = alpha;
    ctx.lineWidth = 2;
    ctx.lineJoin = "round";
    for (let i = 0; i < n; i++) {
      const x = (i / (n - 1)) * w;
      const y = h / 2 - (arr[i] || 0) * scale;
      if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
    }
    ctx.stroke();
    ctx.globalAlpha = 1;
  };
  trace(right, hot, 0.85);
  trace(left, cyan, 0.95);
}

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

  const g = $("#homeGain"), c = $("#homeCut");
  const fill = (el) => el.style.setProperty("--f", ((el.value - el.min) / (el.max - el.min) * 100) + "%");
  const setNote = (txt) => { const n = $("#homeEngineNote"); if (n) n.textContent = txt; };

  async function renderHome() {
    const gain = +g.value / 100, cut = +c.value / 100;
    fill(g); fill(c);
    $("#homeGainV").textContent = gain.toFixed(2);
    $("#homeCutV").textContent = cut.toFixed(2);
    $("#homeRoute").textContent = "GAIN " + gain.toFixed(2) + " · CUTOFF " + cut.toFixed(2);
    const api = await getApi();
    if (!api) {
      setNote(T("Live module not built in this local preview — the deployed site compiles it from src/examples/browser.",
        "本地预览未构建实时模块——部署站点会从 src/examples/browser 现编。"));
      $("#homeLR").textContent = "L — · R —";
      drawTraces(scope, null, null, T("live module not built in this preview", "本地预览未构建实时模块"));
      return;
    }
    const r = JSON.parse(api.demo_render(440, gain, cut, 2.0, 0.0, 420));
    $("#homeLR").textContent = "L " + r.lg.toFixed(2) + " · R " + r.rg.toFixed(2);
    setNote(T("Waveform computed live by moonaudio compiled to JavaScript — 440 Hz voice, source at x = 2 m.",
      "波形由编译成 JavaScript 的 moonaudio 实时算出——440 Hz 声部，声源 x = 2 m。"));
    drawTraces(scope, csv(r.left), csv(r.right));
  }
  [g, c].forEach((el) => el.addEventListener("input", renderHome));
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
    const r = JSON.parse(api.demo_render(v.freq, v.gain, v.cut, v.sx, v.sz, 420));
    drawTraces(scope, csv(r.left), csv(r.right));
    $("#bReadout").innerHTML =
      `<span class="k">spatialize_3d</span> → lg <b>${r.lg.toFixed(4)}</b> · rg <b>${r.rg.toFixed(4)}</b>\n` +
      `<span class="k">Mixer</span> GainEffect(${v.gain.toFixed(2)}) → LowpassEffect(${v.cut.toFixed(2)}) · <span class="s">${r.frames} frames</span>\n` +
      `<span class="c">// 48 kHz sine voice through the compiled library; both channels drawn above</span>`;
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
