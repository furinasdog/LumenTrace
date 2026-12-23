"""Build the standalone Iris pack with the Python standard library."""
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
import hashlib
import re

ROOT = Path(__file__).resolve().parent
DIMS = {"world0":"OVERWORLD", "world-1":"NETHER", "world1":"END"}
PROGRAMS = {
    "shadow": ("shadow","shadow"),
    "shadow_entities": ("shadow_dynamic","shadow"),
    "shadow_block": ("shadow_dynamic","shadow"),
    "deferred": ("screen","indirect"),
    "deferred1": ("screen","light"),
    "composite": ("screen","resolve"),
    "composite1": ("screen","meter"),
    "final": ("screen","display"),
}
for name in ("basic","textured","textured_lit","terrain","terrain_solid","terrain_cutout",
             "block","entities","entities_glowing","hand","spidereyes","particles","beaconbeam",
             "water","hand_water","weather","entities_translucent","block_translucent",
             "particles_translucent","armor_glint","skybasic","skytextured","clouds","damagedblock"):
    kind = "surface"
    if name in ("skybasic","skytextured","clouds"):
        kind = "skip"
    elif name in ("water","hand_water","weather","entities_translucent","block_translucent",
                  "particles_translucent","beaconbeam","armor_glint","damagedblock"):
        kind = "layer"
    PROGRAMS["gbuffers_"+name] = ("geometry",kind)


def sources():
    root = ROOT / "shaders"
    files = {p:(ROOT/p).read_bytes() for p in ("LICENSE","LICENSE.MIT","LICENSE.Bruneton","LICENSE.Hoskins","PROVENANCE.md","README.md","VERSION","CHANGELOG.md")}
    for p in root.rglob("*"):
        if p.is_symlink():
            raise ValueError(p)
        if p.is_file() and p.suffix in (".glsl",".properties",".lang",".json"):
            files[p.relative_to(ROOT).as_posix()] = p.read_bytes()
    for folder, dim in DIMS.items():
        files[f"shaders/{folder}/deferred.csh"] = (
            f'#version 430 compatibility\n#define LT_{dim}\n'
            '#include "/passes/radiance_csh.glsl"\n'
        ).encode()
        for name, pair in PROGRAMS.items():
            for stage, code in zip(("vsh","fsh"),pair):
                unit = f'#version 430 compatibility\n#define LT_{dim}\n#define LT_{name.upper()}\n'
                unit += f'#include "/passes/{code}_{stage}.glsl"\n'
                files[f"shaders/{folder}/{name}.{stage}"] = unit.encode()
        for name in ("voxy.json","voxy_opaque.glsl","voxy_translucent.glsl"):
            files[f"shaders/{folder}/{name}"] = (root/"voxy"/name).read_bytes()
    return files


def build():
    version = (ROOT/"VERSION").read_text().strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+(?:-[a-z0-9.]+)?", version):
        raise ValueError(version)
    path = ROOT/"dist"/f"LumenTrace-{version}.zip"
    path.parent.mkdir(exist_ok=True)
    files = sources()
    for name,data in files.items():
        if name.endswith((".glsl",".vsh",".fsh")):
            for inc in re.findall(r'^\s*#include\s+"/([^"]+)"',data.decode(),re.M):
                if "shaders/"+inc not in files:
                    raise ValueError(f"{name}: missing {inc}")
    with ZipFile(path,"w") as z:
        for key,data in sorted(files.items()):
            entry = ZipInfo(key,(2026,1,1,0,0,0))
            entry.create_system = 0
            entry.external_attr = 0o100644 << 16
            z.writestr(entry,data,compress_type=ZIP_DEFLATED,compresslevel=9)
    with ZipFile(path) as z:
        if z.testzip() or set(z.namelist()) != set(files):
            raise ValueError("ZIP integrity")
    checksum = hashlib.sha256(path.read_bytes()).hexdigest()
    path.with_suffix(".zip.sha256").write_bytes(f"{checksum}  {path.name}\n".encode("ascii"))
    print(path,len(files),checksum)
    return path

if __name__ == "__main__":
    build()
