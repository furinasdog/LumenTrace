"""Check generated Iris stages and link each vertex/fragment pair offline."""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
import build  # noqa: E402

INCLUDE = re.compile(r'^[ \t]*#[ \t]*include[ \t]+"/([^"]+)"[ \t]*(?://[^\n]*)?$', re.M)
CONFIG = "shaders/lib/config.glsl"


def expand(files, name, stack=()):
    """Resolve only includes available to Iris in this ZIP, including inactive branches."""
    if name in stack:
        raise ValueError("Cyclic include: " + " -> ".join((*stack, name)))
    if name not in files:
        raise ValueError("Missing include: " + " -> ".join((*stack, name)))
    text = files[name].decode("utf-8").replace("\r\n", "\n")
    expanded = INCLUDE.sub(
        lambda match: expand(files, "shaders/" + match[1], (*stack, name)), text
    )
    if re.search(r'^[ \t]*#[ \t]*include\b', expanded, re.M):
        raise ValueError(f"Unsupported include in {name}")
    return expanded


def programs(files):
    """Reject any orphaned or missing stage before starting the compiler."""
    expected = {
        f"shaders/{world}/{program}"
        for world in build.DIMS
        for program in build.PROGRAMS
    }
    for suffix in (".vsh", ".fsh"):
        found = {name[:-4] for name in files if name.endswith(suffix)}
        if expected != found:
            raise ValueError(f"{suffix} stage mismatch: {sorted(expected ^ found)}")
    return sorted(expected)


def profile_options(files):
    settings = files["shaders/shaders.properties"].decode("utf-8").replace("\\\n", " ")
    profiles = {}
    for profile, values in re.findall(r"^profile\.(\w+)\s*=\s*(.*)$", settings, re.M):
        options = {}
        for token in values.partition("#")[0].split():
            name, eq, value = token.partition("=")
            if eq:
                options[name] = value
            else:
                options[name.removeprefix("!")] = not name.startswith("!")
        profiles[profile] = options
    return profiles


def configure(files, options):
    """Apply a profile without changing the user's settings or source tree."""
    text = files[CONFIG].decode("utf-8").replace("\r\n", "\n")
    for key, value in options.items():
        name = re.escape(key)
        if isinstance(value, bool):
            pattern = rf"^[ \t]*(?://[ \t]*)?#define[ \t]+{name}[ \t]*(?=//|$)"
            replacement = ("" if value else "//") + "#define " + key + " "
        else:
            pattern = rf"^([ \t]*(?:#define[ \t]+{name}[ \t]+|const (?:int|float) {name}\s*=\s*))[^ \t\n;/]+"
            replacement = rf"\g<1>{value}"
        text, count = re.subn(pattern, replacement, text, flags=re.M)
        if count != 1:
            raise ValueError(f"Expected one definition of {key}, found {count}")
    return {**files, CONFIG: text.encode()}


def voxy_fragment(files, world, layer):
    """Type-check the local callback against the fields it uses, without a mod runtime."""
    folder = f"shaders/{world}/"
    interface = json.loads(files[folder + "voxy.json"])
    types = {"vxProjInv": "mat4", "gbufferModelViewInverse": "mat4",
             "sunPosition": "vec3", "rainStrength": "float"}
    header = "#version 430 compatibility\n"
    for var in interface["uniforms"]:
        header += f"uniform {types[var]} {var};\n"
    header += """
struct VoxyFragmentParameters {
    uint face;
    uint customId;
    vec4 sampledColour;
    vec4 tinting;
    vec2 lightMap;
};
"""
    body = expand(files, folder + f"voxy_{layer}.glsl")
    return header + body + "\nvoid main(){ VoxyFragmentParameters p; voxy_emitFragment(p); }\n"


def tasks(files, matrix):
    pairs = programs(files)
    variants = {"default": {}}
    if matrix:
        variants.update(profile_options(files))
        # Exercise the endpoints of all numeric controls, including
        # non-zero lower bounds such as cloud height and penumbra width.
        choices = re.findall(r"^#define (LT_\w+) [\d.]+ // \[([\d. ]+)\]",
                             files[CONFIG].decode(), re.M)
        variants["minimal"] = {key: values.split()[0] for key, values in choices}
        variants["minimal"].update(LT_DOF=False, LT_TEMPORAL=False, LT_REFLECT=False)
        variants["maximum"] = {key: values.split()[-1] for key, values in choices}
        variants["maximum"]["LT_BLOCK_SHADOWS"] = True
    for variant, options in variants.items():
        configured = configure(files, options)
        for world in build.DIMS:
            compute = f"shaders/{world}/deferred.csh"
            yield variant + "/" + compute, {"comp": expand(configured, compute)}
        for name in pairs:
            sources = {ext: expand(configured, name + suffix)
                       for ext, suffix in (("vert", ".vsh"), ("frag", ".fsh"))}
            yield variant + "/" + name, sources
            if matrix and name.endswith("/shadow"):
                # Iris supplies the stage constant. Link both the guarded
                # entity path and the fallback without relying on its ordinal.
                head, body = sources["vert"].split("\n", 1)
                vertex = head + "\n#define MC_RENDER_STAGE_ENTITIES 1\n" + body
                yield variant + "/iris/" + name, dict(sources, vert=vertex)
    for world in build.DIMS:
        for layer in ("opaque", "translucent"):
            yield f"{world}/voxy_{layer}", {"frag": voxy_fragment(files, world, layer)}


def check(compiler, scratch, job):
    index, (name, sources) = job
    paths = []
    for ext, text in sources.items():
        path = scratch / f"{index}.{ext}"
        path.write_bytes(text.encode())
        paths.append(path)
    result = subprocess.run([compiler, "-l", *paths], capture_output=True,
                            text=True, encoding="utf-8", errors="replace")
    if result.returncode:
        return f"{name}\n{result.stdout}{result.stderr}"
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", default="glslangValidator")
    parser.add_argument("--matrix", action="store_true",
                        help="Also link every profile and numeric control endpoints")
    parser.add_argument("--jobs", type=int, default=min(6, os.cpu_count() or 1))
    args = parser.parse_args()
    compiler = shutil.which(args.compiler)
    if not compiler:
        parser.error("Set --compiler to an installed glslangValidator executable")
    if args.jobs < 1:
        parser.error("--jobs must be positive")
    jobs = list(enumerate(tasks(build.sources(), args.matrix)))
    with TemporaryDirectory(dir=ROOT / "tests") as directory:
        scratch = Path(directory)
        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            logs = list(pool.map(lambda job: check(compiler, scratch, job), jobs))
    errors = [log for log in logs if log]
    for error in errors[:10]:
        print(error, file=sys.stderr)
    count = len(jobs)
    compute = sum("comp" in sources for _, (_, sources) in jobs)
    print(f"GLSL: {count - len(errors)}/{count} checks passed "
          f"({count - compute - 2 * len(build.DIMS)} linked pairs, {compute} compute, {2 * len(build.DIMS)} Voxy callbacks)")
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
