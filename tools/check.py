"""Exercise local snapshots and non-overwriting installation without Godot or network access."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile

SKILL = Path(__file__).resolve().parents[1] / "skills/godot-tinynedo"


def call(script, *args):
    result = subprocess.run(
        [sys.executable, "-I", "-B", "-X", "utf8", str(SKILL/"scripts"/script), *map(str,args)],
        stdout=subprocess.PIPE, check=True, encoding="utf8",
    )
    return result.stdout


def inventory(folder):
    return {p.relative_to(folder).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in folder.rglob("*") if p.is_file()}


def require(condition, why):
    if not condition:
        raise RuntimeError(why)


def main():
    with tempfile.TemporaryDirectory(prefix="cloth-lab-") as temp:
        base = Path(temp)
        lite, tiny, multi = (base/n for n in ("ClothLite","TinyNeDO","ScaleLab"))
        call("clothlite.py","--demo",lite)
        call("ensure.py","--offline","--demo",tiny)
        call("scale.py",multi)
        for project, manifest in [(lite,"clothlite-lock.json"),(tiny,"lock.json")]:
            expected = json.loads((SKILL/"references"/manifest).read_bytes())["files"]
            require(inventory(project)==expected, "Snapshot drift: "+project.name)
        require((multi/"project.godot").is_file() and (multi/"bench.gd").is_file(), "ScaleLab incomplete")
        require(len(list((multi/"addons/tinynedo/kernels").glob("*.comp")))==13,"Missing kernels")
        original = inventory(tiny)
        result = json.loads(call("clothlite.py","--addon",tiny))
        require(result["action"]=="added-runtime","Runtime copy failed")
        require(original.items()<=inventory(tiny).items(),"Original project modified")
        result = json.loads(call("clothlite.py","--addon",tiny))
        require(result["action"]=="already-installed","Repeat install changed project")
        (tiny/"addons/cloth_lite/step.comp").write_text("// local edit\n",encoding="utf8")
        edited = inventory(tiny)
        result = json.loads(call("clothlite.py","--check",tiny))
        require(result["action"]=="keep-local" and result["differences"]==["step.comp"],"Edit not detected")
        require(inventory(tiny)==edited,"Read-only check wrote to the project")
    print("PASS: ClothLite, tinyNeDO, ScaleLab and runtime preservation")


if __name__ == "__main__":
    main()
