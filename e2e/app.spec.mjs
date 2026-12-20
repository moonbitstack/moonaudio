import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { expect, test } from "@playwright/test";
import { PlaywrightAgent } from "@midscene/web/playwright";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, "..");
const DOCS = path.join(ROOT, "docs");
const ENGINE = path.join(DOCS, "engine", "moonaudio.js");
const CACHE_DIR = path.join(HERE, "cache");
const ORIGIN = "http://moonstack.local";

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".svg": "image/svg+xml",
  ".json": "application/json; charset=utf-8",
  ".txt": "text/plain; charset=utf-8",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
};

function ensureEngine() {
  if (fs.existsSync(ENGINE) && fs.statSync(ENGINE).size > 0) return;
  execFileSync("moon", ["build", "--target", "js", "--release", "src/examples/browser"], {
    cwd: ROOT,
    stdio: "inherit",
  });
  fs.mkdirSync(path.dirname(ENGINE), { recursive: true });
  fs.copyFileSync(
    path.join(ROOT, "_build", "js", "release", "build", "examples", "browser", "browser.js"),
    ENGINE
  );
}

async function mountStaticDocs(page) {
  await page.route(`${ORIGIN}/**`, async (route) => {
    const u = new URL(route.request().url());
    let rel = decodeURIComponent(u.pathname);
    if (rel === "/") rel = "/index.html";
    const full = path.resolve(DOCS, "." + rel);
    if (!full.startsWith(DOCS) || !fs.existsSync(full) || fs.statSync(full).isDirectory()) {
      await route.fulfill({ status: 404, body: "Not found" });
      return;
    }
    const ext = path.extname(full).toLowerCase();
    await route.fulfill({
      status: 200,
      contentType: MIME[ext] || "application/octet-stream",
      body: fs.readFileSync(full),
    });
  });
}

test("black-box user verifies Cyber Heatwave main site and DAW easter-egg workstation", async ({ page }) => {
  ensureEngine();
  fs.mkdirSync(CACHE_DIR, { recursive: true });
  await mountStaticDocs(page);

  const errors = [];
  page.on("pageerror", (e) => errors.push(`pageerror: ${e.message}`));
  page.on("console", (m) => {
    if (m.type() === "error") errors.push(`console.error: ${m.text()}`);
  });

  // 1. Main Cyber Heatwave homepage
  await page.goto(`${ORIGIN}/index.html?skin=heat`);
  await page.waitForLoadState("networkidle");
  await expect(page.locator("#homeLR")).not.toContainText("—");

  const hasKey = Boolean(process.env.MIDSCENE_MODEL_API_KEY);
  const agent = new PlaywrightAgent(page, {
    cache: {
      id: "moonaudio-site",
      cacheDir: CACHE_DIR,
      strategy: hasKey ? "read-write" : "read-only",
    },
    generateReport: false,
    autoPrintReportMsg: false,
  });

  if (hasKey) {
    await agent.aiAssert(
      "The Cyber Heatwave homepage hero displays MOON AUDIO alongside a live deck oscilloscope showing dual colored waveforms, with the yellow HOT CHAIN sticker not overlapping the 48 KHZ · 16-BIT PCM text"
    );
  }

  await page.locator("#sniffSeg").scrollIntoViewIfNeeded();
  await page.waitForTimeout(250);
  await agent.aiAct('Click the "Ogg" button in the container sniffer');
  await page.waitForTimeout(200);
  await expect(page.locator("#sniffBig")).toContainText("Ogg");

  // 2. DAW Studio Workstation Easter-egg page
  await page.goto(`${ORIGIN}/daw.html?skin=daw`);
  await page.waitForLoadState("networkidle");
  await page.locator('[data-mode="dark"]').click();
  await page.waitForTimeout(500);
  await expect(page.locator("#dwLR")).not.toContainText("—");
  await expect(page.locator("#dwPeak")).not.toContainText("—");

  // Verify LED VU meters have positive rendered height and active lit segments
  const meterStats = await page.evaluate(() => {
    const chSegs = [...document.querySelectorAll(".mtr i")];
    const lit = chSegs.filter((el) => el.classList.contains("lit")).length;
    const minH = chSegs.length ? Math.min(...chSegs.map((el) => el.getBoundingClientRect().height)) : 0;
    const mSegs = [...document.querySelectorAll("#dwMasterMeter .bar i")];
    const mLit = mSegs.filter((el) => el.classList.contains("lit")).length;
    return { lit, minH, mLit };
  });
  expect(meterStats.minH).toBeGreaterThan(2);
  expect(meterStats.lit).toBeGreaterThan(0);
  expect(meterStats.mLit).toBeGreaterThan(0);

  if (hasKey) {
    await agent.aiAssert(
      "The DAW Studio Workstation displays a dark hardware console with 4 tracks on the left (none muted), clean arrangement ruler labels without edge clipping, a channel rack with 16-step LEDs and patch snapshot buttons plus Peak/RMS/Width telemetry, a 4-channel mixer with faders, rotary knobs, and thin vertical LED VU meter bars showing lit green segments, and a dual-trace oscilloscope monitor on the right"
    );
  }

  // Exercise patch snapshot preset, mute toggle, and Day theme
  await agent.aiAct('Click the "LEAD" preset button in the Channel Rack');
  await page.waitForTimeout(250);
  await expect(page.locator("#mxFreqV")).toContainText("660 Hz");

  await page.locator('.track[data-track="1"] [data-ms="m"]').click();
  await expect(page.locator('.lane[data-lane="1"] .clip')).toHaveClass(/muted/);

  await agent.aiAct('Click the "Day" theme button in the top menu bar');
  await page.waitForTimeout(300);
  if (hasKey) {
    await agent.aiAssert(
      "In Day light mode the DAW Studio Workstation renders warm cream/ivory studio panels, crisp legible console.mbt code without harsh pitch-black inner shadow smudging, and clearly visible vertical VU meters"
    );
  }

  // Mobile 390px overflow checks on both main site and DAW easter egg
  await page.setViewportSize({ width: 390, height: 844 });
  for (const p of ["index.html?skin=heat", "daw.html?skin=daw"]) {
    await page.goto(`${ORIGIN}/${p}`);
    await page.waitForLoadState("networkidle");
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth + 1);
    expect(overflow, `${p} overflows horizontally at 390px`).toBe(false);
  }

  expect(errors).toEqual([]);
});
