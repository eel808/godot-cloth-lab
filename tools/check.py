"""Check the ClothLite template and exercise safe installation without a GPU or network."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile

SKILL = Path(__file__).resolve().parents[1] / "skills/godot-tinynedo"
INSTALL = SKILL / "scripts/clothlite.py"
RUNTIME = "addons/cloth_lite/"


def require(condition, why):
    if not condition:
        raise RuntimeError(why)


def check_action(action, *args, exit_code=0):
    result = subprocess.run(
        [sys.executable, "-I", "-B", "-X", "utf8", str(INSTALL), *map(str, args)],
        stdout=subprocess.PIPE, encoding="utf8",
    )
    info = json.loads(result.stdout)
    require(result.returncode == exit_code and info["action"] == action, info)
    return info


def inventory(folder):
    return {p.relative_to(folder).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in folder.rglob("*") if p.is_file()}


def main():
    expected = json.loads((SKILL / "references/clothlite-lock.json").read_bytes())["files"]
    runtime = {k: v for k, v in expected.items() if k.startswith(RUNTIME)}
    check_action("verified")
    with tempfile.TemporaryDirectory(prefix="clothlite-") as temp:
        base = Path(temp).resolve()
        demo = base / "demo"
        check_action("created-demo", "--demo", demo)
        check_action("hold", "--demo", demo, exit_code=1)
        require(inventory(demo) == expected, "Demo content changed")

        game = base / "game"
        game.mkdir()
        (game / "project.godot").write_bytes((demo / "project.godot").read_bytes())
        (game / "main.tscn").write_bytes(b'[gd_scene format=3]\n[node name="Game" type="Node"]\n')
        original = inventory(game)
        check_action("absent", "--check", game)
        require(inventory(game) == original, "Inspection wrote to game")
        check_action("added-runtime", "--addon", game)
        check_action("already-installed", "--addon", game)
        require(inventory(game) == original | runtime, "Unexpected installation contents")

        (game / RUNTIME / "step.comp").write_bytes(b"// local edit\n")
        edited = inventory(game)
        report = check_action("keep-local", "--check", game)
        require(report["differences"] == ["step.comp"], "Local edit not detected")
        check_action("keep-local", "--addon", game, exit_code=1)
        require(inventory(game) == edited, "Local edit overwritten")

    print(f"PASS ClothLite | {len(expected)} demo files | {len(runtime)} runtime files | local edits preserved")


if __name__ == "__main__":
    main()
