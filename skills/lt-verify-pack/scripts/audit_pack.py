"""Read-only audit of LumenTrace's packaged Iris configuration. Python 3.10+."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import sys
from zipfile import BadZipFile, ZipFile


def pairs(src):
    result = {}
    for raw in src.splitlines():
        line = raw.strip()
        if not line or line.startswith(("#", "!")) or "=" not in line:
            continue
        key, val = (s.strip() for s in line.split("=", 1))
        if key in result and key.startswith(("profile.", "screen", "sliders", "option.")):
            raise ValueError(f"duplicate key {key}")
        result[key] = val
    return result


def settings(src):
    result = {}
    for line in src.splitlines():
        macro = re.fullmatch(r"(//\s*)?#define\s+(LT_\w+)(?:\s+(\S+)\s+//\s*\[([^\]]+)\])?", line.strip())
        const = re.fullmatch(r"const\s+\w+\s+(\w+)\s*=\s*([^;]+);\s*//\s*\[([^\]]+)\]", line.strip())
        if macro:
            off, name, default, choices = macro.groups()
            if name == "LT_CONFIG":
                continue
            if choices is None:
                default, choices = ("off" if off else "on"), "off on"
        elif const:
            name, default, choices = const.groups()
        else:
            continue
        if name in result or default not in choices.split():
            raise ValueError(f"duplicate setting or invalid default: {name}")
        result[name] = {"default": default, "choices": choices.split(), "pages": []}
    return result


def audit(path, baseline=False, expected=None):
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    if expected and (not re.fullmatch("[0-9a-fA-F]{64}", expected) or expected.lower() != digest):
        raise ValueError("publisher SHA-256 missing, invalid or mismatched")
    if baseline and not expected:
        raise ValueError("supply the independently verified 0.4.6 --sha256")
    with ZipFile(path) as pack:
        names = set(pack.namelist())
        if len(names) != len(pack.infolist()):
            raise ValueError("duplicate ZIP entry")

        def read(name):
            return pack.read(name).decode("utf-8-sig")

        version = read("VERSION").strip()
        if baseline and version != "0.4.6":
            raise ValueError(f"baseline must be 0.4.6, got {version}")
        required = {"LICENSE", "PROVENANCE.md"}
        for dim in ("world0", "world-1", "world1"):
            required.update(f"shaders/{dim}/{part}" for part in
                            ("deferred.csh", "final.fsh", "final.vsh", "gbuffers_terrain.fsh"))
        if required - names:
            raise ValueError(f"missing entries: {sorted(required - names)}")
        props = pairs(read("shaders/shaders.properties"))
        langs = {lang: pairs(read(f"shaders/lang/{lang}.lang")) for lang in ("zh_cn", "en_us")}
        options = settings(read("shaders/lib/config.glsl"))
        code = "\n".join(read(n) for n in names if n.endswith(".glsl") and n != "shaders/lib/config.glsl")

    errors = []
    seen = set()

    def visit(key, chain):
        if key in chain or key not in props:
            errors.append(f"cyclic or missing page {key}")
            return
        if key in seen:
            return
        seen.add(key)
        for token in props[key].split():
            if token in ("<profile>", "<empty>"):
                continue
            if token.startswith("[") and token.endswith("]"):
                visit("screen." + token[1:-1], chain + (key,))
            elif token in options:
                options[token]["pages"].append(key)
            else:
                errors.append(f"unknown menu token {key}: {token}")

    visit("screen", ())
    if "<profile>" not in props.get("screen", "").split():
        errors.append("profile selector missing")
    for key in props:
        if re.fullmatch(r"screen\.\w+", key) and key not in seen and key != "screen.columns":
            errors.append("orphan page " + key)
    sliders = set(props.get("sliders", "").split())
    for name in sorted(sliders - options.keys()):
        errors.append("unknown slider " + name)
    for name, item in options.items():
        if len(item["pages"]) != 1:
            errors.append("unreachable or repeated option " + name)
        if name.startswith("LT_") and not re.search(r"\b" + re.escape(name) + r"\b", code):
            errors.append("no GLSL reference " + name)
        item["slider"] = name in sliders
        item["labels"] = {lang: words.get("option." + name, "") for lang, words in langs.items()}
    profiles = {key: val for key, val in props.items() if key.startswith("profile.")}
    for label in ("FAST", "BALANCED", "QUALITY"):
        if not profiles.get("profile." + label):
            errors.append("missing profile " + label)
    for key, val in profiles.items():
        for part in val.split():
            name, sep, arg = part.lstrip("!").partition("=")
            value = arg if sep else ("off" if part.startswith("!") else "on")
            if name not in options or value not in options[name]["choices"]:
                errors.append(f"invalid profile assignment {key}: {part}")
    labels = (seen - {"screen"}) | set(profiles) | {"option." + n for n in options}
    for lang, words in langs.items():
        for key in sorted(labels):
            if not words.get(key):
                errors.append(f"missing {lang}: {key}")
    return {"version": version, "sha256": digest, "pages": sorted(seen), "profiles": profiles,
            "option_count": len(options), "options": options, "errors": errors,
            "runtime_checks": ["Iris compile", "U01-U04", "profile and sidecar behavior"]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("zip", type=Path)
    parser.add_argument("--baseline", action="store_true")
    parser.add_argument("--sha256")
    args = parser.parse_args()
    try:
        result = audit(args.zip, args.baseline, args.sha256)
    except (OSError, KeyError, ValueError, BadZipFile, RuntimeError) as exc:
        parser.error(str(exc))
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return int(bool(result["errors"]))


if __name__ == "__main__":
    sys.exit(main())
