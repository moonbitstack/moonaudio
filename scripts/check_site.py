#!/usr/bin/env python3
"""Static checks for the moonaudio documentation site.

Verifies that the five-piece site exists and stays wired to the repository:

  * every page carries the shared stylesheet, script, logo, favicon and nav
  * every internal link resolves to a file in docs/
  * CSS scrollbar rules keep standard properties inside the
    `@supports not selector(::-webkit-scrollbar)` guard, and no rule mixes a
    single-side border with a border-radius
  * docs/api.html lists every public item of every package's
    pkg.generated.mbti (functions, types, traits, methods, fields, variants)
  * the workflow, ignore files and browser engine glue are in place

Run: python3 scripts/check_site.py
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
PAGES = ["index.html", "guide.html", "demo.html", "api.html"]
REPO = "https://github.com/moonbitstack/moonaudio"

failures: list[str] = []
notes: list[str] = []


def fail(msg: str) -> None:
    failures.append(msg)


def read(p: Path) -> str:
    return p.read_text(encoding="utf-8")


# ---------------------------------------------------------------- required files
REQUIRED = [
    "docs/index.html",
    "docs/guide.html",
    "docs/demo.html",
    "docs/api.html",
    "docs/assets/logo.svg",
    "docs/assets/logo-day.svg",
    "docs/assets/site.css",
    "docs/assets/site.js",
    "docs/assets/demo.js",
    "docs/daw.html",
    "docs/assets/daw.css",
    "docs/assets/daw.js",
    "docs/skills/moonaudio/SKILL.md",
    "scripts/gen_api.py",
    "scripts/check_snippets.py",
    "scripts/check_site.py",
    "src/examples/browser/moon.pkg",
    "src/examples/browser/main.mbt",
    ".github/workflows/docs.yml",
]
for rel in REQUIRED:
    if not (ROOT / rel).is_file():
        fail(f"missing required file: {rel}")

# ---------------------------------------------------------------- html pages
for name in PAGES:
    p = DOCS / name
    if not p.is_file():
        continue
    text = read(p)
    ctx = f"docs/{name}"
    for needle, why in [
        ('<html lang="en"', "html lang must default to en"),
        ('charset="utf-8"', "missing charset"),
        ('name="viewport"', "missing viewport meta"),
        ("<title>", "missing title"),
        ('name="description"', "missing description meta"),
        ('rel="stylesheet" href="assets/site.css"', "missing shared stylesheet"),
        ('<script src="assets/site.js"></script>', "missing shared script"),
        ('href="https://github.com/moonbitstack/moonaudio"', "missing GitHub link"),
        ("assets/logo.svg", "missing logo reference"),
        ("assets/logo-day.svg", "missing day logo reference"),
        ('class="logo-night"', "missing night logo class"),
        ('class="logo-day"', "missing day logo class"),
        ("data-title-zh", "missing Chinese page title"),
        ('data-skin="heat"', "missing default skin attribute"),
        ('data-mode="scheduled"', "missing scheduled theme option"),
        ('id="tzInput"', "missing IANA timezone input"),
        ('id="langBtn"', "missing language toggle"),
    ]:
        if needle not in text:
            fail(f"{ctx}: {why} ({needle})")
    # favicon must be a data URI with xmlns and single quotes
    m = re.search(r'<link rel="icon" href="([^"]+)"', text)
    if not m:
        fail(f"{ctx}: missing favicon")
    else:
        href = m.group(1)
        if not href.startswith("data:image/svg+xml"):
            fail(f"{ctx}: favicon is not an inline SVG data URI")
        if "xmlns='http://www.w3.org/2000/svg'" not in href and "xmlns%3D'http://www.w3.org/2000/svg'" not in href:
            if "xmlns='http://www.w3.org/2000/svg'" not in __import__("urllib.parse").parse.unquote(href):
                fail(f"{ctx}: favicon SVG data URI lacks xmlns with single quotes")
        if '"' in href.replace("&quot;", ""):
            fail(f"{ctx}: favicon data URI contains raw double quotes")
    # navigation links: all four pages + repo entry top and bottom
    for target in ['href="index.html"', 'href="guide.html"', 'href="api.html"', 'href="demo.html"']:
        if target not in text:
            fail(f"{ctx}: missing nav entry {target}")
    if text.count(REPO) < 2:
        fail(f"{ctx}: expected a GitHub link in both header and footer")
    # internal links resolve
    for m in re.finditer(r'href="([^"]+)"', text):
        href = m.group(1)
        if href.startswith(("http://", "https://", "#", "mailto:", "data:")):
            continue
        path = href.split("#")[0].split("?")[0]
        if not path:
            continue
        target = (p.parent / path).resolve()
        if not target.exists():
            fail(f"{ctx}: broken internal link {href}")

# every page needs a back-to-repo entry and the shared five-piece nav check
for name in PAGES:
    p = DOCS / name
    if p.is_file():
        body = read(p)
        if body.count('class="nav-links"') != 1:
            fail(f"docs/{name}: expected one primary navigation block")

# ---------------------------------------------------------------- easter-egg workstation page
daw_path = DOCS / "daw.html"
if daw_path.is_file():
    daw = read(daw_path)
    for needle, why in [
        ('<html lang="en"', "html lang must default to en"),
        ('charset="utf-8"', "missing charset"),
        ('name="viewport"', "missing viewport meta"),
        ("<title>", "missing title"),
        ('name="description"', "missing description meta"),
        ('rel="stylesheet" href="assets/daw.css"', "must load its own DAW stylesheet"),
        ('<script src="assets/site.js"></script>', "must load the shared roll/theme script"),
        ('type="module" src="assets/daw.js"', "must load its own DAW script"),
        ("assets/logo.svg", "missing logo reference"),
        ("assets/logo-day.svg", "missing day logo reference"),
        ('class="logo-night"', "missing night logo class"),
        ('class="logo-day"', "missing day logo class"),
        ("data-page=\"daw\"", "missing easter page marker"),
        ("data-mode=\"system\"", "missing theme mode control"),
        ("data-mode=\"light\"", "missing day theme control"),
        ("data-mode=\"dark\"", "missing night theme control"),
        ('data-lang="mbt"', "missing a compiled MoonBit console snippet"),
    ]:
        if needle not in daw:
            fail(f"docs/daw.html: {why} ({needle})")
    if daw.count(REPO) < 2:
        fail("docs/daw.html: expected GitHub links in header and footer")
    if 'id="dwScope"' not in daw or 'id="dwRack"' not in daw or 'id="dwRadar"' not in daw:
        fail("docs/daw.html: missing monitor / channel rack / radar elements")
    if "data-exit" not in daw:
        fail("docs/daw.html: missing a way back to the documentation site")
    m = re.search(r'<link rel="icon" href="([^"]+)"', daw)
    if not m or not m.group(1).startswith("data:image/svg+xml"):
        fail("docs/daw.html: missing inline SVG favicon")
    elif "xmlns='http://www.w3.org/2000/svg'" not in __import__("urllib.parse").parse.unquote(m.group(1)):
        fail("docs/daw.html: favicon data URI lacks xmlns with single quotes")
    # the easter page must stay independent of the documentation stylesheet
    if 'assets/site.css' in daw:
        fail("docs/daw.html: easter page must not depend on the documentation site stylesheet")

site_js_path = DOCS / "assets" / "site.js"
if site_js_path.is_file():
    sjs = read(site_js_path)
    for needle, why in [
        ("daw.html", "missing easter-page routing"),
        ("location.replace", "missing redirect for the easter roll"),
        ("Math.random() < 0.25", "missing the 25% easter roll"),
        ("moonaudio-skin", "missing session skin storage"),
    ]:
        if needle not in sjs:
            fail(f"docs/assets/site.js: {why}")
    if "script" in sjs and "onEasterPage" not in sjs:
        fail("docs/assets/site.js: missing easter page detection")

# ---------------------------------------------------------------- api completeness
def mbti_names(path: Path) -> list[str]:
    text = read(path)
    names: list[str] = []
    lines = text.split("\n")
    i = 0
    while i < len(lines):
        line = lines[i]
        m = re.match(r"^pub(?:\([a-z]+\))?\s+(fn|let|const|struct|enum|suberror|trait|typealias)\b(.*)", line)
        if m:
            kind, rest = m.group(1), m.group(2)
            if kind == "fn":
                mm = re.search(r"\bfn(?:\[[^\]]*\])?\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)", line)
                if mm:
                    names.append(mm.group(1))
            elif kind in ("let", "const"):
                mm = re.search(r"\b(?:let|const)\s+([A-Za-z_]\w*)", line)
                if mm:
                    names.append(mm.group(1))
            else:
                mm = re.search(r"\b(?:struct|enum|suberror|trait|typealias)\s+([A-Za-z_]\w*)", line)
                if mm:
                    names.append(mm.group(1))
            # collect members of multi-line pub(all) struct/enum/trait blocks
            is_public_members = line.startswith("pub(all)") or kind == "trait"
            depth = line.count("{") - line.count("}")
            j = i + 1
            while depth > 0 and j < len(lines):
                s = lines[j].strip()
                if is_public_members and s and not s.startswith(("#", "//", "}", "pub", "fn")):
                    # struct field / enum variant
                    mm = re.match(r"(?:mut\s+)?([A-Za-z_]\w*)\s*(?::|,|$)", s)
                    if mm:
                        names.append(mm.group(1))
                elif s.startswith("fn "):
                    mm = re.match(r"fn\s+([A-Za-z_]\w*)", s)
                    if mm:
                        names.append(mm.group(1))
                depth += lines[j].count("{") - lines[j].count("}")
                j += 1
            i = j
            continue
        mi = re.match(r"^pub impl\s+(.+?)\s+for\s+([A-Za-z_]\w*)", line)
        if mi:
            names.append(mi.group(2))
        i += 1
    return names


api_path = DOCS / "api.html"
if api_path.is_file():
    api_text = read(api_path)
    total = 0
    missing: list[str] = []
    mbtis = [ROOT / "src" / "pkg.generated.mbti"] + sorted((ROOT / "src").glob("*/pkg.generated.mbti"))
    # exclude example packages
    mbtis = [m for m in mbtis if "examples" not in m.parts]
    for mbti in mbtis:
        if not mbti.is_file():
            fail(f"missing interface file: {mbti.relative_to(ROOT)}")
            continue
        for name in mbti_names(mbti):
            total += 1
            if name not in api_text:
                missing.append(f"{mbti.parent.name}:{name}")
    for m in missing:
        fail(f"docs/api.html does not list public item {m}")
    notes.append(f"api items checked: {total}")
    # every article needs a signature and a doc paragraph
    items = re.findall(r'<article class="api-item"[^>]*>(.*?)</article>', api_text, re.S)
    for art in items:
        if 'class="sig"' not in art or 'class="doc"' not in art:
            fail("docs/api.html: an api-item lacks a signature or doc paragraph")
            break
    if "<script" in api_text and "assets/site.js" not in api_text:
        fail("docs/api.html: unexpected script without shared site.js")

# ---------------------------------------------------------------- logo assets
for rel in ("docs/assets/logo.svg", "docs/assets/logo-day.svg"):
    lp = ROOT / rel
    if not lp.is_file():
        fail(f"missing logo asset: {rel}")
        continue
    svg = read(lp)
    if "<svg" not in svg or 'viewBox="0 0 64 64"' not in svg:
        fail(f"{rel}: expected a 64x64 svg mark")
    if "M9.6 32L15.6 32L19.2 24.6L22 39L30.6 10.4L34.2 53.8L40 21.6L43.8 38.8L48.2 32L54.4 32" not in svg:
        fail(f"{rel}: waveform path drifted from the shared mark")
night = read(ROOT / "docs/assets/logo.svg") if (ROOT / "docs/assets/logo.svg").is_file() else ""
day = read(ROOT / "docs/assets/logo-day.svg") if (ROOT / "docs/assets/logo-day.svg").is_file() else ""
if night and day and night == day:
    fail("logo-day.svg must differ from the night logo")

# ---------------------------------------------------------------- css checks
css_path = DOCS / "assets" / "site.css"
if css_path.is_file():
    css = read(css_path)

    def strip_supports_not(text: str) -> str:
        marker = "@supports not selector(::-webkit-scrollbar)"
        out = []
        i = 0
        while True:
            j = text.find(marker, i)
            if j < 0:
                out.append(text[i:])
                break
            out.append(text[i:j])
            k = text.find("{", j)
            if k < 0:
                break
            depth = 1
            m = k + 1
            while m < len(text) and depth > 0:
                if text[m] == "{":
                    depth += 1
                elif text[m] == "}":
                    depth -= 1
                m += 1
            i = m
        return "".join(out)

    guarded_ok = css.count("@supports not selector(::-webkit-scrollbar)") >= 1
    if not guarded_ok:
        fail("site.css: missing @supports not selector(::-webkit-scrollbar) guard")
    outside = strip_supports_not(css)
    for prop in ("scrollbar-width", "scrollbar-color"):
        if prop in outside:
            fail(f"site.css: {prop} appears outside the @supports not selector guard")
    if "user-select:none" not in css.replace(" ", ""):
        fail("site.css: global user-select:none rule missing")
    if "user-select:text" not in css.replace(" ", ""):
        fail("site.css: text selection allowance for code/inputs missing")
    if "-webkit-user-drag:none" not in css.replace(" ", ""):
        fail("site.css: -webkit-user-drag:none rule missing")
    # single-side border + border-radius in the same declaration block
    for m in re.finditer(r"([^{}]+)\{([^{}]*)\}", css):
        sel, body = m.group(1).strip(), m.group(2)
        if "border-radius" not in body:
            continue
        for side in ("border-left", "border-top"):
            if side in body:
                fail(f"site.css: rule mixes {side} with border-radius: {sel[:60]}")
    # custom webkit scrollbar rules
    if "::-webkit-scrollbar" not in css:
        fail("site.css: custom webkit scrollbar rules missing")
    # day/night logo pair: hidden by default, swapped on the light theme
    for needle, why in [
        (".brand .logo-day", "missing day-logo hide rule"),
        ('html[data-theme="light"] .brand .logo-day', "missing day-logo show rule"),
        ('html[data-theme="light"] .brand .logo-night', "missing night-logo hide rule"),
    ]:
        if needle not in css:
            fail(f"site.css: {why}")

daw_css_path = DOCS / "assets" / "daw.css"
if daw_css_path.is_file():
    dc = read(daw_css_path)
    for needle in ("@supports not selector(::-webkit-scrollbar)", "::-webkit-scrollbar", "user-select:none", "-webkit-user-select:none", "user-select:text", "-webkit-user-drag:none"):
        if needle not in dc.replace(" ", ""):
            if needle not in dc and needle != "user-select:none":
                fail(f"assets/daw.css: missing {needle}")
    outside_dc = strip_supports_not(dc)
    for prop in ("scrollbar-width", "scrollbar-color"):
        if prop in outside_dc:
            fail(f"assets/daw.css: {prop} appears outside the @supports not selector guard")
    for m in re.finditer(r"([^{}]+)\{([^{}]*)\}", dc):
        sel, body = m.group(1).strip(), m.group(2)
        if "border-radius" not in body:
            continue
        for side in ("border-left", "border-top"):
            if side in body:
                fail(f"assets/daw.css: rule mixes {side} with border-radius: {sel[:60]}")
    for needle, why in [
        (".dw-brand .logo-day", "missing day-logo hide rule"),
        ('html[data-theme="light"] .dw-brand .logo-day', "missing day-logo show rule"),
        ('html[data-theme="light"] .dw-brand .logo-night', "missing night-logo hide rule"),
    ]:
        if needle not in dc:
            fail(f"assets/daw.css: {why}")

# ---------------------------------------------------------------- wiring files
gitignore = read(ROOT / ".gitignore") if (ROOT / ".gitignore").is_file() else ""
if "docs/engine/" not in gitignore:
    fail(".gitignore must ignore docs/engine/ (the built browser engine is not committed)")
moonignore = read(ROOT / ".moonignore") if (ROOT / ".moonignore").is_file() else ""
if "src/examples/" not in moonignore:
    fail(".moonignore must ignore src/examples/")

docs_yml = ROOT / ".github" / "workflows" / "docs.yml"
if docs_yml.is_file():
    y = read(docs_yml)
    for needle, why in [
        ("name: Docs", "workflow must be named Docs"),
        ("ubuntu-26.04", "must run on ubuntu-26.04"),
        ("actions/configure-pages@v6", "configure-pages@v6 missing"),
        ("actions/upload-pages-artifact@v5", "upload-pages-artifact@v5 missing"),
        ("actions/deploy-pages@v5", "deploy-pages@v5 missing"),
        ("src/examples/browser", "must build the browser example"),
        ("docs/engine/moonaudio.js", "must emit docs/engine/moonaudio.js"),
        ("python3 scripts/gen_api.py", "must regenerate the API reference"),
        ("git diff --exit-code docs/api.html", "must verify api.html is current"),
        ("python3 scripts/check_site.py", "must run check_site.py"),
        ("python3 scripts/check_snippets.py", "must run check_snippets.py"),
    ]:
        if needle not in y:
            fail(f".github/workflows/docs.yml: {why}")

ci_yml = ROOT / ".github" / "workflows" / "ci.yml"
if ci_yml.is_file():
    c = read(ci_yml)
    for needle in ["moon test --target all", "moon check --target all", "moon build --target all"]:
        if needle not in c:
            fail(f".github/workflows/ci.yml: missing {needle}")
    if "scripts/gen_api.py" not in c:
        fail(".github/workflows/ci.yml: missing generated API check")
    if "scripts/check_site.py" not in c:
        fail(".github/workflows/ci.yml: missing site check")

# ---------------------------------------------------------------- report
for n in notes:
    print(n)
if failures:
    print(f"check_site: {len(failures)} problem(s)")
    for f in failures:
        print("  - " + f)
    sys.exit(1)
print("check_site: OK")
