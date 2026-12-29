#!/usr/bin/env python3
"""Generate docs/api.html from every package's pkg.generated.mbti and the `///`
comments in its sources, so the reference cannot drift from the code.

    python3 scripts/gen_api.py

The output is deterministic (LF endings, sorted items), so CI can re-run the
script and assert `git diff --exit-code docs/api.html` is empty.
"""
from __future__ import annotations

import html
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
OUT = ROOT / "docs" / "api.html"

# (slug, package, source folder, blurb)
PACKAGES = [
    (
        "moonaudio",
        "moonbitstack/moonaudio",
        "src",
        "The root package: the common entry points — `encode_wav`, `decode_wav`, "
        "`sniff`, `spatialize`, `write_to_output` and `new_ring_output`.",
    ),
    (
        "spec",
        "moonbitstack/moonaudio/spec",
        "src/spec",
        "The shared contracts: `AudioFormat` and `AudioBuffer`, the `ContainerKind` "
        "enum, and the open `EffectNode` and `AudioOutput` traits implemented by "
        "every other package.",
    ),
    (
        "codec",
        "moonbitstack/moonaudio/codec",
        "src/codec",
        "Multi-format audio codecs: container sniffing, metadata probing, WAV "
        "(PCM8/16/24/32, IEEE Float32/64, IMA-ADPCM), RFC 9639 FLAC encode/decode, "
        "Ogg Vorbis, MP3, and RFC 6716 Opus header/range decoder cores.",
    ),
    (
        "clock",
        "moonbitstack/moonaudio/clock",
        "src/clock",
        "Sample-accurate musical clock `AudioClock`, beat/bar quantisation, "
        "`Tween`/`Adsr`/`Lfo`/`ParamTrack` automation, and interactive `StemGroup`.",
    ),
    (
        "fx",
        "moonbitstack/moonaudio/fx",
        "src/fx",
        "Audio effects backed by `moondsp`: `GainEffect`, `LowpassEffect`, "
        "`HighpassEffect`, `ParametricEq`, `DistortionEffect`, `DelayEffect`, "
        "`ChorusEffect`, `FdnReverb`, `ConvolverEffect`, `CompressorEffect`, and "
        "`LimiterEffect`.",
    ),
    (
        "spatial",
        "moonbitstack/moonaudio/spatial",
        "src/spatial",
        "The mixing and spatial stage: `DistanceModel`, `SoundCone`, `HrtfPanner`, "
        "`Listener`/`Emitter` Doppler and occlusion, DAG `Mixer`, `VoicePool`, "
        "and `spatialize_3d` (re-exporting `GainEffect`/`LowpassEffect`).",
    ),
    (
        "out",
        "moonbitstack/moonaudio/out",
        "src/out",
        "Output sinks implementing `AudioOutput`: the counting `NullOutput`, the "
        "bounded `RingBufferOutput`, and the wait-free `SpscAudioOutput` over "
        "`moonsync/chan::Spsc` that also implements `Closable`.",
    ),
    (
        "laws",
        "moonbitstack/moonaudio/laws",
        "src/laws",
        "Formal invariants over the library's bounds, checked with "
        "`moon prove src/laws`.",
    ),
]

DERIVED_DOC = {
    "equal": "Structural equality from `Eq`.",
    "not_equal": "The negation of `equal`, from `Eq`.",
    "to_repr": "The debug representation, from `Debug`.",
    "to_string": "The text form, as a `String`.",
    "compare": "Three-way ordering from `Compare`.",
}


def esc(s: str) -> str:
    return html.escape(s, quote=False)


def inline(s: str) -> str:
    spans: list[str] = []

    def stash(m: re.Match) -> str:
        spans.append("<code>" + html.escape(m.group(1), quote=False) + "</code>")
        return f"\x00{len(spans) - 1}\x00"

    s = re.sub(r"`([^`\n]+)`", stash, s)
    s = html.escape(s, quote=False)
    s = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", s)
    s = re.sub(r"\x00(\d+)\x00", lambda m: spans[int(m.group(1))], s)
    return s


def md_to_html(text: str) -> str:
    lines = text.split("\n")
    out: list[str] = []
    i, n = 0, len(lines)
    while i < n:
        line = lines[i]
        stripped = line.strip()
        if stripped.startswith("```"):
            i += 1
            buf: list[str] = []
            while i < n and not lines[i].strip().startswith("```"):
                buf.append(lines[i])
                i += 1
            i += 1
            out.append("<pre><code>" + esc("\n".join(buf)) + "</code></pre>")
            continue
        if stripped == "":
            i += 1
            continue
        para = []
        while i < n and lines[i].strip() != "" and not lines[i].strip().startswith("```"):
            para.append(lines[i].strip())
            i += 1
        out.append("<p>" + inline(" ".join(para)) + "</p>")
    return "\n".join(out)


# ---------------------------------------------------------------------------
# sources: /// docs (items and members) and parameter lists
# ---------------------------------------------------------------------------

def strip_doc(line: str) -> str | None:
    s = line.lstrip()
    if not s.startswith("///"):
        return None
    s = s[3:]
    if s.startswith("|"):
        s = s[1:]
    if s.startswith(" "):
        s = s[1:]
    return s.rstrip()


def ident_of(line: str) -> str | None:
    patterns = (
        r"^\s*pub(?:\((?:all|open)\))?\s+fn\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)",
        r"^\s*pub(?:\(all\))?\s+let\s+([A-Za-z_]\w*)",
        r"^\s*pub(?:\(all\))?\s+const\s+([A-Za-z_]\w*)",
        r"^\s*pub(?:\((?:all|open)\))?\s+(?:struct|enum|suberror|trait)\s+([A-Za-z_]\w*)",
        r"^\s*pub\s+typealias\s+([A-Za-z_]\w*)",
    )
    for pat in patterns:
        m = re.match(pat, line)
        if m:
            return m.group(1)
    return None


def grab_params(lines: list[str], idx: int) -> str:
    text, started, depth = "", False, 0
    for k in range(idx, min(len(lines), idx + 30)):
        for ch in lines[k]:
            if not started:
                if ch == "(":
                    started, depth = True, 1
                continue
            if ch == "(":
                depth += 1
                text += ch
            elif ch == ")":
                depth -= 1
                if depth == 0:
                    return text
                text += ch
            else:
                text += ch
    return text


def split_top(s: str) -> list[str]:
    parts, depth, cur = [], 0, ""
    for ch in s:
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append(cur)
            cur = ""
        else:
            cur += ch
    if cur.strip():
        parts.append(cur)
    return parts


def parse_param(p: str):
    p = p.strip()
    m = re.match(r"([A-Za-z_]\w*)([~?]?)\s*:\s*(.+)$", p, re.S)
    if not m:
        return None
    name, opt, rest = m.group(1), m.group(2), m.group(3)
    has_default = "=" in rest
    typ = rest.split("=")[0].strip() if has_default else rest.strip()
    return {"name": name + opt, "type": typ, "default": has_default}


TYPE_OPEN = re.compile(r"^\s*pub(?:\((?:all|open)\))?\s+(?:struct|enum|trait)\s+([A-Za-z_]\w*)[^{]*\{")


def scan_members(lines: list[str], memdocs: dict) -> None:
    i = 0
    while i < len(lines):
        m = TYPE_OPEN.match(lines[i])
        if not m:
            i += 1
            continue
        tname = m.group(1)
        depth = lines[i].count("{") - lines[i].count("}")
        i += 1
        pending: list[str] = []
        while i < len(lines) and depth > 0:
            line = lines[i]
            st = line.strip()
            d = strip_doc(line)
            if d is not None:
                pending.append(d)
                i += 1
                continue
            if depth == 1 and st and not st.startswith("#"):
                doc = "\n".join(pending).strip()
                mm = re.match(r"(?:fn|pub fn)\s+([A-Za-z_]\w*)", st)
                if mm:
                    if doc:
                        memdocs[f"{tname}::{mm.group(1)}"] = doc
                else:
                    mm = re.match(r"(?:mut\s+)?([A-Za-z_]\w*)\s*(?::|,|$)", st)
                    if mm and doc:
                        memdocs[f"{tname}::{mm.group(1)}"] = doc
                pending = []
            elif st and not st.startswith("#"):
                pending = []
            depth += line.count("{") - line.count("}")
            i += 1


def parse_source(path: Path, docs: dict, params: dict, memdocs: dict) -> None:
    lines = path.read_text(encoding="utf-8").split("\n")
    pending: list[str] = []
    i = 0
    while i < len(lines):
        line = lines[i]
        d = strip_doc(line)
        if d is not None:
            pending.append(d)
            i += 1
            continue
        if line.startswith("#"):
            i += 1
            continue
        if line.strip() == "":
            pending = []
            i += 1
            continue
        ident = ident_of(line)
        if ident is not None:
            if pending:
                text = "\n".join(pending).strip()
                if text:
                    docs.setdefault(ident, text)
            if re.match(r"^\s*pub(?:\([a-z]+\))?\s+fn\b", line):
                raw = grab_params(lines, i)
                ps = [x for x in (parse_param(t) for t in split_top(raw)) if x]
                if ps:
                    params.setdefault(ident, ps)
            pending = []
        else:
            pending = []
        i += 1
    scan_members(lines, memdocs)


# ---------------------------------------------------------------------------
# pkg.generated.mbti
# ---------------------------------------------------------------------------

def parse_mbti(path: Path):
    lines = path.read_text(encoding="utf-8").split("\n")
    package = ""
    items = []
    section = ""
    i = 0
    while i < len(lines):
        line = lines[i]
        m = re.match(r'^package\s+"([^"]+)"', line)
        if m:
            package = m.group(1)
        m = re.match(r"^//\s+(Values|Errors|Types and methods|Type aliases|Traits)\s*$", line)
        if m:
            section = m.group(1)
        if line.startswith("pub"):
            buf = [line]
            depth = line.count("{") - line.count("}")
            j = i + 1
            while depth > 0 and j < len(lines):
                buf.append(lines[j])
                depth += lines[j].count("{") - lines[j].count("}")
                j += 1
            items.append({"section": section, "lines": buf})
            i = j
            continue
        i += 1
    return package, items


def classify(item: dict):
    first = item["lines"][0]
    m = re.match(
        r"^pub(?:\(all\)|\(open\))?\s+(fn|let|const|struct|enum|suberror|impl|typealias|trait)\b(.*)",
        first,
    )
    if not m:
        return None
    kind = m.group(1)
    name = ""
    trait = ""
    if kind == "impl":
        mi = re.match(r"^pub impl\s+(.+?)\s+for\s+([A-Za-z_]\w*)", first)
        if not mi:
            return None
        trait, name = mi.group(1).strip(), mi.group(2)
    elif kind == "fn":
        mm = re.search(r"\bfn\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)", first)
        name = mm.group(1) if mm else ""
    elif kind in ("let", "const"):
        mm = re.search(r"\b(?:let|const)\s+([A-Za-z_]\w*)", first)
        name = mm.group(1) if mm else ""
    else:
        mm = re.search(r"\b(?:struct|enum|suberror|trait|typealias)\s+([A-Za-z_]\w*)", first)
        name = mm.group(1) if mm else ""
    body = item["lines"][1:-1] if len(item["lines"]) > 1 else []
    return {
        "kind": kind,
        "name": name,
        "first": first,
        "body": body,
        "trait": trait,
        "open": first.startswith("pub(all)") or kind == "trait",
    }


# ---------------------------------------------------------------------------
# rendering
# ---------------------------------------------------------------------------

def sig_html(sig: str) -> str:
    e = esc(sig)
    e = re.sub(
        r"\b(pub|fn|let|const|struct|enum|suberror|impl|typealias|trait|raise|for|with|mut)\b",
        r'<span class="kw">\1</span>',
        e,
    )
    e = re.sub(
        r'(<span class="kw">(?:fn|let|const|struct|enum|suberror|typealias|trait)</span>\s+)([A-Za-z_][\w:]*)',
        r'\1<span class="name">\2</span>',
        e,
    )
    return e


def slug(name: str) -> str:
    return name.replace("::", "-")


def render_params(params: list) -> str:
    items = [p for p in params if p["name"].rstrip("~?") != "self"]
    if not items:
        return ""
    spans = []
    for p in items:
        d = ' <span class="d">= …</span>' if p["default"] else ""
        spans.append(
            f'<span class="p"><b>{esc(p["name"])}</b> <span class="pt">{esc(p["type"])}</span>{d}</span>'
        )
    return '<div class="params">' + "".join(spans) + "</div>"


def clean_sig(first: str) -> str:
    s = re.sub(r"\s*\{\s*$", "", first.strip())
    return s


def render_item(item: dict, docs: dict, params: dict, anchor: str) -> str:
    name = item["name"]
    doc = docs.get(name, "")
    if not doc:
        last = name.split("::")[-1]
        doc = DERIVED_DOC.get(last, "")
    sig = clean_sig(item["first"])
    doc_html = f'<div class="doc">{md_to_html(doc)}</div>' if doc else ""
    prm = render_params(params.get(name, []))
    return (
        f'<article class="api-item" id="{anchor}">\n'
        f'<div class="sig">{sig_html(sig)}</div>\n{doc_html}\n{prm}\n</article>'
    )


def render_members(body: list[str], tname: str, kind: str, docs: dict) -> str:
    if not body:
        return ""
    lis = []
    for raw in body:
        ln = raw.strip()
        if not ln or ln.startswith("}") or ln.startswith("#") or ln.startswith("//"):
            continue
        if kind == "trait" and re.match(r"^fn\s+", ln):
            m = re.match(r"^fn\s+([A-Za-z_]\w*)", ln)
            mname = m.group(1) if m else ""
            doc = docs.get(f"{tname}::{mname}", "")
            doc_html = f'<span class="mdoc">{md_to_html(doc)}</span>' if doc else ""
            lis.append(f'<li><span class="kw">fn</span> {sig_html(ln[3:].strip())}{doc_html}</li>')
            continue
        mf = re.match(r"^(mut\s+)?([A-Za-z_]\w*)\s*:\s*(.+?)\s*,?\s*$", ln)
        if mf:
            doc = docs.get(f"{tname}::{mf.group(2)}", "")
            doc_html = f'<span class="mdoc">{md_to_html(doc)}</span>' if doc else ""
            label = (mf.group(1) or "") + mf.group(2)
            lis.append(
                f'<li><b>{esc(label)}</b> : <span class="pt">{esc(mf.group(3))}</span>{doc_html}</li>'
            )
            continue
        mv = re.match(r"^([A-Za-z_]\w*)\s*,?\s*$", ln)
        if mv:
            doc = docs.get(f"{tname}::{mv.group(1)}", "")
            doc_html = f'<span class="mdoc">{md_to_html(doc)}</span>' if doc else ""
            lis.append(f"<li><b>{esc(mv.group(1))}</b>{doc_html}</li>")
            continue
        lis.append(f"<li>{esc(ln)}</li>")
    if not lis:
        return ""
    return '<ul class="members">' + "".join(lis) + "</ul>"


def build_package(mbti_path: Path, sources: list[Path], docs: dict, params: dict):
    package, raw = parse_mbti(mbti_path)
    memdocs: dict = {}
    for src in sources:
        parse_source(src, docs, params, memdocs)
    for k, v in memdocs.items():
        docs.setdefault(k, v)

    types: dict[str, dict] = {}
    errors: dict[str, dict] = {}
    methods: dict[str, list] = {}
    impls: dict[str, list] = {}
    functions: list[dict] = []
    constants: list[dict] = []

    for it in raw:
        c = classify(it)
        if not c:
            continue
        if c["kind"] in ("struct", "enum", "trait", "suberror"):
            if c["kind"] == "suberror":
                errors[c["name"]] = c
            else:
                types[c["name"]] = c
        elif c["kind"] == "fn":
            if "::" in c["name"]:
                methods.setdefault(c["name"].split("::")[0], []).append(c)
            else:
                functions.append(c)
        elif c["kind"] in ("let", "const"):
            constants.append(c)
        elif c["kind"] == "impl":
            impls.setdefault(c["name"], []).append(c)

    def mkey(c):
        last = c["name"].split("::")[-1]
        return (0 if last == "new" else 1, last)

    for tname in sorted(types):
        types[tname]["methods"] = sorted(methods.get(tname, []), key=mkey)
    for ename in sorted(errors):
        errors[ename]["methods"] = sorted(methods.get(ename, []), key=mkey)
    functions.sort(key=lambda c: c["name"])
    constants.sort(key=lambda c: c["name"])
    return {
        "package": package,
        "types": types,
        "errors": errors,
        "functions": functions,
        "constants": constants,
        "impls": impls,
    }


def render_package(pkg_slug: str, model: dict, docs: dict, params: dict, blurb: str) -> str:
    alias = model["package"].split("/")[-1]
    out = [f'<section class="api-pkg" id="pkg-{pkg_slug}">']
    out.append("<header>")
    out.append(f'<h2><span class="mono">@{esc(alias)}</span> {esc(model["package"])}</h2>')
    out.append(f'<div class="imp">import {{ "{esc(model["package"])}" }}</div>')
    out.append(f'<div class="pkg-blurb">{md_to_html(blurb)}</div>')
    out.append("</header>")

    if model["types"]:
        out.append('<div class="api-cat"><h3>Types and traits</h3></div>')
        for tname, t in model["types"].items():
            out.append(f'<section class="api-type" id="type-{pkg_slug}-{slug(tname)}">')
            out.append(
                f'<div class="type-head"><h3>{esc(tname)}</h3><span class="kind">{esc(t["kind"])}</span></div>'
            )
            out.append(f'<div class="sig">{sig_html(clean_sig(t["first"]))}</div>')
            doc = docs.get(tname, "")
            if doc:
                out.append(f'<div class="doc">{md_to_html(doc)}</div>')
            if t["open"]:
                out.append(render_members(t["body"], tname, t["kind"], docs))
            own = [m for m in t["methods"] if docs.get(m["name"])]
            derived = [m for m in t["methods"] if not docs.get(m["name"])]
            if own:
                out.append('<div class="method-list"><div class="mlabel">Methods</div>')
                for m in own:
                    out.append(render_item(m, docs, params, f"m-{pkg_slug}-{slug(m['name'])}"))
                out.append("</div>")
            ilist = model["impls"].get(tname, [])
            if ilist:
                out.append('<div class="mlabel" style="margin-top:10px">Implements</div>')
                out.append('<ul class="impls">')
                for im in ilist:
                    out.append(
                        f'<li><span class="kw">impl</span> {esc(im["trait"])} for {esc(tname)}</li>'
                    )
                out.append("</ul>")
            if derived:
                out.append('<div class="method-list"><div class="mlabel">Trait methods</div>')
                for m in derived:
                    out.append(render_item(m, docs, params, f"m-{pkg_slug}-{slug(m['name'])}"))
                out.append("</div>")
            out.append("</section>")

    if model["errors"]:
        out.append('<div class="api-cat"><h3>Errors</h3></div>')
        for ename, e in model["errors"].items():
            out.append(f'<section class="api-type" id="err-{pkg_slug}-{slug(ename)}">')
            out.append(
                f'<div class="type-head"><h3>{esc(ename)}</h3><span class="kind">suberror</span></div>'
            )
            out.append(f'<div class="sig">{sig_html(clean_sig(e["first"]))}</div>')
            doc = docs.get(ename, "")
            if doc:
                out.append(f'<div class="doc">{md_to_html(doc)}</div>')
            own = [m for m in e["methods"] if docs.get(m["name"])]
            if own:
                out.append('<div class="method-list"><div class="mlabel">Methods</div>')
                for m in own:
                    out.append(render_item(m, docs, params, f"m-{pkg_slug}-{slug(m['name'])}"))
                out.append("</div>")
            out.append("</section>")

    if model["functions"]:
        out.append(f'<div class="api-cat" id="fn-{pkg_slug}"><h3>Functions</h3></div>')
        for f in model["functions"]:
            out.append(render_item(f, docs, params, f"fn-{pkg_slug}-{slug(f['name'])}"))

    if model["constants"]:
        out.append(f'<div class="api-cat" id="const-{pkg_slug}"><h3>Constants</h3></div>')
        for c in model["constants"]:
            out.append(render_item(c, docs, params, f"const-{pkg_slug}-{slug(c['name'])}"))

    out.append("</section>")
    return "\n".join(out)


def render_sidebar(models: list[tuple[str, dict]]) -> str:
    out = ['<nav class="api-nav scroll" aria-label="API contents">']
    for pkg_slug, model in models:
        alias = model["package"].split("/")[-1]
        out.append('<div class="group">')
        out.append(f'<div class="pkg">@{esc(alias)}</div>')
        for tname in model["types"]:
            out.append(f'<a href="#type-{pkg_slug}-{slug(tname)}">{esc(tname)}</a>')
        for ename in model["errors"]:
            out.append(f'<a href="#err-{pkg_slug}-{slug(ename)}">{esc(ename)}</a>')
        if model["functions"]:
            out.append(f'<a href="#fn-{pkg_slug}">Functions</a>')
        if model["constants"]:
            out.append(f'<a href="#const-{pkg_slug}">Constants</a>')
        out.append("</div>")
    out.append("</nav>")
    return "\n".join(out)


FAVICON = (
    "data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2064%2064'"
    "%3E%3Cdefs%3E%3ClinearGradient%20id='f'%20x1='10'%20y1='32'%20x2='54'%20y2='32'%20gradient"
    "Units='userSpaceOnUse'%3E%3Cstop%20offset='0'%20stop-color='%23ffe14d'/%3E%3Cstop%20offset"
    "='.45'%20stop-color='%23ff7a1a'/%3E%3Cstop%20offset='1'%20stop-color='%23ff2fa0'/%3E%3C/li"
    "nearGradient%3E%3C/defs%3E%3Crect%20x='2'%20y='2'%20width='60'%20height='60'%20rx='15'%20f"
    "ill='%230c0716'/%3E%3Crect%20x='3.4'%20y='3.4'%20width='57.2'%20height='57.2'%20rx='13.8'"
    "%20fill='none'%20stroke='url(%23f)'%20stroke-width='3.2'/%3E%3Cpath%20d='M8.5%2032H17.5L22"
    "%2017L27%2044.5L31.5%208L36%2055.5L40.5%2019L45.5%2042L50%2032H55.5'%20fill='none'%20strok"
    "e='url(%23f)'%20stroke-width='6.6'%20stroke-linecap='round'%20stroke-linejoin='round'/%3E"
    "%3C/svg%3E"
)

OCTO = (
    '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 .5C5.7.5.5 5.7.5 12c0 5.1 3.3 9.4 7.9 10.9'
    '.6.1.8-.3.8-.6v-2c-3.2.7-3.9-1.4-3.9-1.4-.5-1.3-1.3-1.7-1.3-1.7-1.1-.7.1-.7.1-.7 1.2.1 1.8 1.2 1.8 1.2 '
    '1 1.8 2.7 1.3 3.4 1 .1-.8.4-1.3.7-1.6-2.6-.3-5.3-1.3-5.3-5.7 0-1.3.5-2.3 1.2-3.1-.1-.3-.5-1.5.1-3.1 '
    '0 0 1-.3 3.3 1.2a11.5 11.5 0 0 1 6 0C17.3 4.7 18.3 5 18.3 5c.6 1.6.2 2.8.1 3.1.8.8 1.2 1.8 1.2 3.1 '
    '0 4.4-2.7 5.4-5.3 5.7.4.4.8 1.1.8 2.2v3.3c0 .3.2.7.8.6 4.6-1.5 7.9-5.8 7.9-10.9C23.5 5.7 18.3.5 12 .5z"/></svg>'
)

SUN_ICON = (
    '<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.6" aria-hidden="true">'
    '<circle cx="8" cy="8" r="3.2"/><path d="M8 1v2M8 13v2M1 8h2M13 8h2M3.2 3.2l1.4 1.4M11.4 11.4l1.4 1.4'
    'M12.8 3.2l-1.4 1.4M4.6 11.4l-1.4 1.4"/></svg>'
)


def chrome(nav_current: str) -> str:
    def link(href: str, key: str, en: str, zh: str) -> str:
        cur = ' aria-current="page"' if key == nav_current else ""
        return f'<a href="{href}"{cur} data-zh="{zh}">{en}</a>'

    return f"""<a class="skip" href="#main">Skip to content</a>
<div class="chrome">
  <div class="topstrip" aria-hidden="true">
    <div class="tick heat-only">
      <span>WAV <b>PCM16</b></span><span>OGG · MP3 · FLAC SNIFF</span><span>EFFECTNODE CHAIN</span><span>EQUAL-POWER 3D PAN</span><span>SPSC RING SINK</span><span>PURE MOONBIT</span><span>4 TARGETS</span>
      <span>WAV <b>PCM16</b></span><span>OGG · MP3 · FLAC SNIFF</span><span>EFFECTNODE CHAIN</span><span>EQUAL-POWER 3D PAN</span><span>SPSC RING SINK</span><span>PURE MOONBIT</span><span>4 TARGETS</span>
    </div>
    <div class="daw-status daw-only">
      <span class="lights"><i></i><i></i><i></i></span><b>moonaudio</b>
      <span class="chip">API REFERENCE</span><span class="chip">48 kHz · 16-bit PCM</span><span class="chip live">● 4 TARGETS READY</span>
    </div>
  </div>
  <div class="wrap">
    <header class="topbar">
      <a class="brand" href="index.html"><img class="logo-night" src="assets/logo.svg" alt="" width="38" height="38"><img class="logo-day" src="assets/logo-day.svg" alt="" width="38" height="38">MOON<em>AUDIO</em></a>
      <nav class="nav-links" aria-label="Primary">
        {link("index.html", "home", "Home", "主页")}
        {link("guide.html", "guide", "Guide", "指南")}
        {link("api.html", "api", "API", "API 参考")}
        {link("demo.html", "demo", "Demo", "工作台")}
      </nav>
      <div class="tools">
        <button class="tool-btn" id="langBtn" type="button">中文</button>
        <details class="menu" id="themeMenu">
          <summary class="tool-btn" aria-label="Theme">{SUN_ICON}<span data-zh="主题">Theme</span></summary>
          <div class="menu-pop">
            <div class="menu-title" data-zh="主题模式">Theme mode</div>
            <button class="opt" type="button" data-mode="system">System <small data-zh="跟随系统">Follow OS</small></button>
            <button class="opt" type="button" data-mode="light">Light <small data-zh="浅色">Light</small></button>
            <button class="opt" type="button" data-mode="dark">Dark <small data-zh="深色">Dark</small></button>
            <button class="opt" type="button" data-mode="scheduled">Scheduled <small>07:00–19:00</small></button>
            <label class="tz"><span data-zh="时区 (IANA)">Timezone (IANA)</span>
              <input id="tzInput" type="text" list="tzList" spellcheck="false" autocomplete="off" aria-label="IANA timezone">
            </label>
            <datalist id="tzList">
              <option value="UTC"></option><option value="Asia/Shanghai"></option><option value="Asia/Tokyo"></option>
              <option value="Europe/London"></option><option value="Europe/Berlin"></option><option value="America/New_York"></option>
              <option value="America/Los_Angeles"></option><option value="Australia/Sydney"></option>
            </datalist>
            <p class="menu-note" data-zh="手动切换存于本次会话；刷新后回到跟随系统。">Manual choice stays for this session; a refresh returns to following the system.</p>
          </div>
        </details>
        <a class="tool-btn" href="https://github.com/moonbitstack/moonaudio" target="_blank" rel="noopener" aria-label="GitHub repository">
          {OCTO}<span>GitHub</span>
        </a>
      </div>
    </header>
  </div>
</div>"""


def footer() -> str:
    return """<footer class="foot">
  <div class="wrap">
    <div class="row">
      <div>
        <a class="brand" href="index.html"><img class="logo-night" src="assets/logo.svg" alt="" width="30" height="30"><img class="logo-day" src="assets/logo-day.svg" alt="" width="30" height="30">MOON<em>AUDIO</em></a>
        <p class="tagline" data-zh="纯 MoonBit 音频编解码、效果链混音、3D 空间化与输出接收端。Apache-2.0。">Pure MoonBit audio codecs, effect-chain mixing, 3D spatialisation and output sinks. Apache-2.0.</p>
      </div>
      <div class="links">
        <a href="https://github.com/moonbitstack/moonaudio" target="_blank" rel="noopener">GitHub ↗</a>
        <a href="https://mooncakes.io/docs/moonbitstack/moonaudio" target="_blank" rel="noopener">mooncakes</a>
        <a href="index.html">Home</a>
        <a href="guide.html">Guide</a>
        <a href="api.html">API</a>
        <a href="demo.html">Demo</a>
      </div>
    </div>
    <div class="legal"><span>Apache-2.0</span><span>Built with MoonBit</span></div>
  </div>
</footer>"""


def render(models: list[tuple[str, dict]], docs: dict, params: dict) -> str:
    body = "\n".join(
        render_package(slug_, model, docs, params, blurb)
        for (slug_, model, _pkg, _folder, blurb) in models
    )
    sidebar = render_sidebar([(slug_, model) for (slug_, model, _p, _f, _b) in models])
    total = sum(
        len(m["types"]) + len(m["errors"]) + len(m["functions"]) + len(m["constants"])
        for (_s, m, _p, _f, _b) in models
    )
    return f"""<!DOCTYPE html>
<html lang="en" data-skin="heat" data-theme="dark" data-title-en="API reference — moonaudio" data-title-zh="API 参考 — moonaudio">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>API reference — moonaudio</title>
<meta name="description" content="Every public type, trait, function and constant in moonaudio, generated from each package's pkg.generated.mbti and source documentation.">
<link rel="icon" href="{FAVICON}">
<link rel="stylesheet" href="assets/site.css">
<script src="assets/site.js"></script>
</head>
<body>
{chrome("api")}

<main id="main">
  <div class="wrap">
    <section class="page-hero api-hero">
      <span class="eyebrow" data-zh="API 参考 · 由 mbti 与源码注释生成">API REFERENCE · GENERATED FROM MBTI AND SOURCE DOCS</span>
      <h1 class="page-title">The <span>reference</span>.</h1>
      <p class="page-lede" data-zh="六个包的全部公开类型、trait、函数、方法与常量。本页由 <code>scripts/gen_api.py</code> 从各包 <code>pkg.generated.mbti</code> 与源码 <code>///</code> 注释生成，共 {total} 个顶层条目。">Every public type, trait, function, method and constant across six packages. Generated by <code>scripts/gen_api.py</code> from each package's <code>pkg.generated.mbti</code> and the <code>///</code> comments in its sources — {total} top-level entries.</p>
    </section>
    <div class="api-layout">
      {sidebar}
      <div class="api-body">
{body}
      </div>
    </div>
  </div>
</main>
{footer()}
</body>
</html>
"""


def main() -> None:
    docs: dict = {}
    params: dict = {}
    models = []
    for slug_, package, folder, blurb in PACKAGES:
        mod_dir = ROOT / folder
        mbti = mod_dir / "pkg.generated.mbti"
        sources = sorted(
            p for p in mod_dir.glob("*.mbt")
            if not p.name.endswith("_test.mbt") and not p.name.endswith("_wbtest.mbt")
        )
        model = build_package(mbti, sources, docs, params)
        models.append((slug_, model, package, folder, blurb))
    html_out = render(models, docs, params)
    OUT.write_text(html_out, encoding="utf-8", newline="\n")
    print(f"wrote {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
