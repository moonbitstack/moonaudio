/* moonaudio site script: skin roll, theme + timezone, language, scroll state, selection policy, copy buttons.
   Loaded in <head> so the skin/theme attributes are set before the first paint. */
(() => {
  const root = document.documentElement;
  const navEntry = performance.getEntriesByType ? performance.getEntriesByType("navigation")[0] : null;
  const navType = navEntry ? navEntry.type : "navigate";
  const store = {
    get(k) { try { return sessionStorage.getItem(k); } catch (e) { return null; } },
    set(k, v) { try { sessionStorage.setItem(k, v); } catch (e) {} },
    del(k) { try { sessionStorage.removeItem(k); } catch (e) {} },
  };

  /* ---------- skin: 25% studio-workstation easter egg, held for the session, re-rolled on refresh ---------- */
  const SKIN_KEY = "moonaudio-skin";
  const skinParam = new URLSearchParams(location.search).get("skin");
  let skin = store.get(SKIN_KEY);
  if (skinParam === "daw" || skinParam === "heat") {
    skin = skinParam;
    store.set(SKIN_KEY, skin);
  } else if (navType === "reload" || (skin !== "heat" && skin !== "daw")) {
    skin = Math.random() < 0.25 ? "daw" : "heat";
    store.set(SKIN_KEY, skin);
  }
  root.dataset.skin = skin;

  /* The easter egg is its own Studio Workstation page, not a skin on the docs
     pages: when rolled, every docs page funnels to daw.html; when not, the
     easter page funnels back to the home page. */
  const pageName = (location.pathname.split("/").pop() || "index.html").toLowerCase();
  const onEasterPage = pageName === "daw.html";
  if (skin === "daw" && !onEasterPage) {
    location.replace("daw.html" + location.search + location.hash);
    return;
  }
  if (skin === "heat" && onEasterPage && skinParam !== "daw") {
    location.replace("index.html");
    return;
  }

  /* ---------- theme: system (default) | light | dark | scheduled 07:00-19:00 + IANA timezone ---------- */
  const THEME_KEY = "moonaudio-theme";
  const TZ_KEY = "moonaudio-tz";
  if (navType === "reload") store.del(THEME_KEY);
  let mode = store.get(THEME_KEY);
  if (!["system", "light", "dark", "scheduled"].includes(mode)) mode = "system";
  let tz = store.get(TZ_KEY) || (Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC");
  try { new Intl.DateTimeFormat("en-US", { timeZone: tz }); } catch (e) { tz = "UTC"; }
  const mq = window.matchMedia ? window.matchMedia("(prefers-color-scheme: dark)") : null;

  function validTz(name) {
    try { new Intl.DateTimeFormat("en-US", { timeZone: name }); return true; } catch (e) { return false; }
  }
  function hourInTz(timeZone) {
    try {
      const s = new Intl.DateTimeFormat("en-US", { timeZone, hour: "numeric", hour12: false }).format(new Date());
      const h = parseInt(s, 10);
      return (h === 24 ? 0 : h);
    } catch (e) { return new Date().getHours(); }
  }
  function resolveTheme() {
    if (mode === "light") return "light";
    if (mode === "dark") return "dark";
    if (mode === "scheduled") {
      const h = hourInTz(tz);
      return (h >= 7 && h < 19) ? "light" : "dark";
    }
    return (mq && mq.matches) ? "dark" : "light";
  }
  function applyTheme() {
    root.dataset.theme = resolveTheme();
  }
  applyTheme();
  if (mq && mq.addEventListener) mq.addEventListener("change", applyTheme);
  setInterval(() => { if (mode === "scheduled") applyTheme(); }, 30000);

  /* ---------- language: first visit detects browser preference (zh* / en*, else en) ---------- */
  const LANG_KEY = "moonaudio-lang";
  function detectLang() {
    const list = (navigator.languages && navigator.languages.length) ? navigator.languages : [navigator.language || "en"];
    const first = String(list[0] || "en").toLowerCase();
    return first.startsWith("zh") ? "zh" : "en";
  }
  let lang = store.get(LANG_KEY);
  if (lang !== "zh" && lang !== "en") {
    lang = detectLang();
  }

  function applyLang() {
    root.lang = lang === "zh" ? "zh" : "en";
    root.dataset.lang = lang;
    const zhTitle = root.getAttribute("data-title-zh");
    const enTitle = root.getAttribute("data-title-en") || document.title;
    if (zhTitle) document.title = lang === "zh" ? zhTitle : enTitle;
    document.querySelectorAll("[data-zh]").forEach((el) => {
      if (!el.hasAttribute("data-en")) el.setAttribute("data-en", el.innerHTML);
      el.innerHTML = lang === "zh" ? el.getAttribute("data-zh") : el.getAttribute("data-en");
    });
    const lb = document.getElementById("langBtn");
    if (lb) {
      lb.textContent = lang === "zh" ? "EN" : "中文";
      lb.setAttribute("aria-label", lang === "zh" ? "Switch to English" : "切换到中文");
    }
    const ze = document.querySelector("[data-zh-label]");
    if (ze) ze.textContent = lang === "zh" ? ze.getAttribute("data-zh-label") : (ze.getAttribute("data-en-label") || ze.textContent);
    document.dispatchEvent(new CustomEvent("moonaudio:lang", { detail: lang }));
  }

  document.addEventListener("DOMContentLoaded", () => {
    /* language buttons */
    const lb = document.getElementById("langBtn");
    if (lb) lb.addEventListener("click", () => {
      lang = lang === "zh" ? "en" : "zh";
      store.set(LANG_KEY, lang);
      applyLang();
    });
    const ze = document.querySelector("[data-zh-label]");
    if (ze && !ze.hasAttribute("data-en-label")) ze.setAttribute("data-en-label", ze.textContent);
    applyLang();

    /* theme menu */
    const menu = document.getElementById("themeMenu");
    const tzInput = document.getElementById("tzInput");
    if (tzInput) tzInput.value = tz;
    const syncMenu = () => {
      document.querySelectorAll("[data-mode]").forEach((b) => {
        const on = b.getAttribute("data-mode") === mode;
        b.classList.toggle("on", on);
        b.setAttribute("aria-pressed", on ? "true" : "false");
      });
    };
    syncMenu();
    document.querySelectorAll("[data-mode]").forEach((b) => {
      b.addEventListener("click", () => {
        mode = b.getAttribute("data-mode");
        store.set(THEME_KEY, mode);
        applyTheme();
        syncMenu();
      });
    });
    if (tzInput) {
      tzInput.addEventListener("change", () => {
        const v = tzInput.value.trim();
        if (validTz(v)) {
          tz = v;
          store.set(TZ_KEY, tz);
          applyTheme();
        } else {
          tzInput.value = tz;
        }
      });
    }
    if (menu) {
      document.addEventListener("pointerdown", (e) => {
        if (menu.open && !menu.contains(e.target)) menu.open = false;
      });
    }

    /* scrollbar: hide the page thumb at the very top */
    const mark = () => root.classList.toggle("at-top", window.scrollY === 0);
    window.addEventListener("scroll", mark, { passive: true });
    mark();

    /* copy buttons */
    document.querySelectorAll(".copy-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        const card = btn.closest(".code");
        const pre = card ? card.querySelector("pre") : null;
        if (!pre) return;
        const text = pre.innerText.replace(/\n$/, "");
        const done = () => {
          const was = btn.textContent;
          btn.textContent = lang === "zh" ? "已复制" : "Copied";
          btn.classList.add("ok");
          setTimeout(() => { btn.textContent = was; btn.classList.remove("ok"); }, 1200);
        };
        if (navigator.clipboard && navigator.clipboard.writeText) {
          navigator.clipboard.writeText(text).then(done, done);
        } else {
          done();
        }
      });
    });
  });

  /* selection and drag guards (also active before DOMContentLoaded) */
  document.addEventListener("dragstart", (e) => {
    const t = e.target;
    if (t && t.closest && t.closest("img,svg,canvas,a")) e.preventDefault();
  });
  document.addEventListener("keydown", (e) => {
    const ae = document.activeElement;
    const editable = ae && (ae.tagName === "INPUT" || ae.tagName === "TEXTAREA" || ae.isContentEditable);
    if ((e.ctrlKey || e.metaKey) && String(e.key).toLowerCase() === "a") {
      if (editable) return;
      e.preventDefault();
      const sel = window.getSelection ? window.getSelection() : null;
      if (!sel) return;
      const node = sel.anchorNode;
      const el = node ? (node.nodeType === 1 ? node : node.parentElement) : null;
      const pre = el && el.closest ? el.closest("pre, code") : null;
      if (pre && pre.tagName === "PRE") {
        const r = document.createRange();
        r.selectNodeContents(pre);
        sel.removeAllRanges();
        sel.addRange(r);
      } else {
        sel.removeAllRanges();
      }
    }
  });
})();
