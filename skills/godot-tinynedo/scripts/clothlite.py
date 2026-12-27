"""Check the offline ClothLite snapshot or copy it without changing existing files."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import sys

SKILL = Path(__file__).resolve().parents[1]
SOURCE = SKILL / "assets/clothlite"
LOCK = SKILL / "references/clothlite-lock.json"
ADDON = "addons/cloth_lite/"


def direct(path):
    absolute = path.absolute()
    if absolute != absolute.resolve() or absolute.is_symlink():
        raise ValueError(f"Inspect redirected path before use: {absolute}")
    return absolute


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def inspect(folder, expected):
    found = {p.relative_to(folder).as_posix():digest(direct(p))
             for p in folder.rglob("*") if p.is_file()}
    return sorted(k for k in set(found) | set(expected) if found.get(k) != expected.get(k))


def project(folder):
    root = direct(folder)
    cfg = direct(root / "project.godot")
    if not cfg.is_file():
        raise ValueError("Expected a Godot project root containing project.godot")
    content = cfg.read_text(encoding="utf-8-sig")
    if re.search(r'(?m)^\s*renderer/rendering_method(?:\.windows)?\s*=\s*"(?:gl_compatibility|mobile)"', content):
        raise ValueError("The supplied ClothLite workflow targets Forward+ with Vulkan. Renderer left unchanged.")
    selected = re.search(r'(?m)^\s*rendering_device/driver\.windows\s*=\s*"([^"]+)"', content)
    return direct(root / ADDON), selected.group(1) if selected else "unspecified"


def run(args):
    lock = json.loads(LOCK.read_bytes())
    files = lock["files"]
    if lock["schema"] != 1 or "project.godot" not in files or ADDON+"step.comp" not in files:
        raise ValueError("Invalid snapshot manifest")
    src = direct(SOURCE)
    diff = inspect(src, files)
    if diff:
        raise ValueError("Local asset mismatch: "+", ".join(diff))
    if not (args.demo or args.check or args.addon):
        return {"action":"verified", "files":len(files)}
    options = {}
    if args.demo:
        dst = direct(args.demo)
        action = "created-demo"
        if os.path.lexists(dst):
            raise ValueError("Use a new directory for the demo")
    else:
        dst, backend = project(args.check or args.addon)
        options["windows_driver_setting"] = backend
        if backend.lower() != "vulkan":
            options["warning"] = "Verify the active driver. Only Windows Vulkan was tested. Project settings will not be changed."
        src = src / ADDON
        files = {k.removeprefix(ADDON):v for k,v in files.items() if k.startswith(ADDON)}
        action = "added-runtime"
    if SKILL == dst or SKILL in dst.parents:
        raise ValueError("Use a destination outside the skill")
    if not args.demo:
        if os.path.lexists(dst):
            differences = inspect(dst,files)
            return {"action":"keep-local" if differences else "already-installed",
                    "target":str(dst),"differences":differences,**options}
        if args.check:
            return {"action":"absent","target":str(dst),**options}
    dst.mkdir(parents=True,exist_ok=False)
    for key,expected in files.items():
        data = (src / key).read_bytes()
        if hashlib.sha256(data).hexdigest() != expected:
            raise ValueError("Source changed during copy")
        target = direct(dst / key)
        target.parent.mkdir(parents=True,exist_ok=True)
        with target.open("xb") as output:
            output.write(data)
    if inspect(dst,files):
        raise ValueError(f"Check incomplete copy: {dst}")
    return {"action":action,"target":str(dst),"files":len(files),**options}


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--demo",type=Path,help="Create the tested demo in a new directory")
    modes.add_argument("--check",type=Path,help="Inspect an existing project without changing it")
    modes.add_argument("--addon",type=Path,help="Only add the missing ClothLite runtime to a project")
    args = parser.parse_args()
    try:
        result = run(args)
    except (OSError, RuntimeError, ValueError, KeyError, TypeError) as exc:
        result = {"action":"hold","reason":str(exc)}
    print(json.dumps(result,ensure_ascii=True,indent=2))
    sys.exit(1 if result["action"]=="hold" or (args.addon and result["action"]=="keep-local") else 0)
