"""Run only on a trusted copy of the included Godot demo. Does not change system settings."""
import argparse, os, json, re, subprocess, sys, time
from pathlib import Path

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("godot",type=Path)
p.add_argument("demo",type=Path)
p.add_argument("output",type=Path)
p.add_argument("--camera-check", action="store_true")
a=p.parse_args()
game=a.demo.resolve(strict=True)
exe=a.godot.resolve(strict=True)
out=a.output.resolve()
if not (game/"project.godot").is_file() or not (game/"node_test.gd").is_file():
    p.error("Use the bundled demo")
out.mkdir(parents=True,exist_ok=False)
runs=[("node",["--script","res://node_test.gd"],"NODE_PASS"),
      ("verify",["--script","res://verify.gd"],"TINY_TEST_PASS"),
      ("standard",["--","frames=300"],"CLOTH_RESULT"),
      ("fast",["--","frames=300","fast"],"CLOTH_RESULT")]
if a.camera_check:
    for side in ("back","side"):
        runs.append((side,["--","frames=84",side,"grid","out="+(out/side).as_posix()],"CAPTURE_DONE"))
answers={}
for name,extra,marker in runs:
    log=out/(name+".log")
    startup=None
    flags=0
    if os.name=="nt":
        startup=subprocess.STARTUPINFO()
        startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        startup.wShowWindow = subprocess.SW_HIDE
        flags = subprocess.BELOW_NORMAL_PRIORITY_CLASS
    cmd=[str(exe),"--path",str(game),"--audio-driver","Dummy","--rendering-method","forward_plus",
         "--rendering-driver","vulkan","--fixed-fps","60","--max-fps","90","--quit-after","340",
         "--log-file",str(log),*extra]
    t=time.monotonic()
    r=subprocess.run(cmd, timeout=110, startupinfo=startup, creationflags=flags,
                     stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    txt=log.read_text("utf8",errors="replace") if log.exists() else r.stdout.decode("utf8","replace")
    if r.returncode or marker not in txt or re.search(r"(?im)(SCRIPT ERROR|ERROR:|leaked at exit|RID allocations)",txt):
        print(name,"FAILED",txt[-1800:],flush=True)
        sys.exit(1)
    lines=[x for x in txt.splitlines() if x.startswith(("NODE_TEST","CLOTH_RESULT","ABLATION","Vulkan "))]
    answers[name]=lines
    print(name,"OK",*lines,flush=True)
    (out/"results.json").write_text(json.dumps(answers,indent=2),encoding="utf8")
