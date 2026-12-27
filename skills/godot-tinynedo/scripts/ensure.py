"""Verify the pinned Godot integration, check upstream and copy without replacing a project."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

BASE = Path(__file__).resolve().parent.parent
DEMO = BASE/"assets/demo"
LOCK = json.loads((BASE/"references/lock.json").read_text(encoding="utf-8"))
ADDON = Path("addons/tinynedo")
REPO = "wrong-nebula/tinyNeDO"
API = "https://api.github.com/repos/" + REPO
REPORT = {"repo":REPO, "pinned":LOCK["commit"], "latest":None}


def check(test,why):
    if not test:
        raise ValueError(why)


def read(url):
    if os.name == "nt":
        ps=shutil.which("pwsh.exe") or shutil.which("powershell.exe")
        with tempfile.TemporaryDirectory(prefix="tiny-check-") as tmp:
            p=Path(tmp)/"response"
            cmd=("$ErrorActionPreference='Stop';$ProgressPreference='SilentlyContinue';"
                 "Invoke-WebRequest -UseBasicParsing -UserAgent TinyNedoCheck -Uri $env:TINY_URL "
                 "-OutFile $env:TINY_RESPONSE -TimeoutSec 30")
            r=subprocess.run([ps,"-NoProfile","-NonInteractive","-Command",cmd],
                env=dict(os.environ,TINY_URL=url,TINY_RESPONSE=str(p)),
                timeout=45,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
            check(r.returncode==0,"GitHub request failed: "+r.stdout.decode("utf8","replace")[-240:])
            check(p.stat().st_size<=3_000_000,"Unexpected response")
            return json.loads(p.read_bytes())
    import urllib.request
    req=urllib.request.Request(url,headers={"User-Agent":"TinyNedoCheck"})
    with urllib.request.urlopen(req,timeout=30) as response:
        return json.loads(response.read(3_000_001))


def upstream():
    sha=read(API+"/commits/main")["sha"]
    check(re.fullmatch("[0-9a-f]{40}", sha), "Unrecognized upstream revision")
    REPORT["latest"]=sha
    if sha == LOCK["commit"]:
        return "current"
    tree=read(API+"/git/trees/"+sha+"?recursive=1")
    check(not tree["truncated"],"Git tree truncated")
    index={item["path"]:item["sha"] for item in tree["tree"] if item["type"]=="blob"}
    changed=[key for key,value in LOCK["upstream"].items() if index.get(key)!=value]
    changed.extend(k for k in index if k.startswith("integrations/godot/") and k not in LOCK["upstream"])
    REPORT.update(changed=changed, compare="https://github.com/"+REPO+"/compare/"+LOCK["commit"]+"..."+sha)
    return "review-port" if changed else "upstream-changed-elsewhere"


def inspect(folder, files):
    return [key for key,sha in files.items() if not (folder/key).is_file()
            or (folder/key).resolve()!=(folder/key).absolute()
            or hashlib.sha256((folder/key).read_bytes()).hexdigest()!=sha]


def project(root):
    base=root.absolute()
    check(base==base.resolve() and (base/"project.godot").is_file(),"Expected a Godot project without redirects")
    cfg=(base/"project.godot").read_text(encoding="utf-8-sig")
    check(not re.search(r'(?m)^\s*renderer/rendering_method\s*=\s*"gl_compatibility"',cfg),
          "Compatibility renderer cannot use this compute solver")
    check((base/ADDON).absolute()==(base/ADDON).resolve(),"Linked add-on path, inspect first")
    return base


def run(args):
    files=LOCK["files"]
    addon={k.removeprefix("addons/tinynedo/"):v for k,v in files.items() if k.startswith("addons/tinynedo/")}
    missing=inspect(DEMO,files)
    REPORT.update(verified=not missing, modified=missing)
    check(not missing,"Pinned asset mismatch, preserve and inspect")
    REPORT["update"]="offline" if args.offline else upstream()
    if args.check or args.addon:
        target=project(args.check or args.addon)/ADDON
        if target.exists():
            differences=inspect(target,addon)
            extras=sorted(str(p.relative_to(target)) for p in target.rglob("*") if p.is_file()
                          and p.relative_to(target).as_posix() not in addon)
            REPORT.update(target=str(target), differences=differences, extras=extras)
            return "keep-project-edits" if (differences or extras) else "already-installed"
        if args.check:
            return "absent"
        source=DEMO/ADDON
        files=addon
    elif args.demo:
        target=args.demo.absolute()
        check(target==target.resolve(), "Linked path, inspect first")
        check(not target.exists(),"Provide a new demo folder")
        source=DEMO
    else:
        return "checked"
    target.mkdir(parents=True,exist_ok=False)
    REPORT["target"]=str(target)
    for key in files:
        dest=target/key
        dest.parent.mkdir(parents=True,exist_ok=True)
        with (source/key).open("rb") as src, dest.open("xb") as dst:
            shutil.copyfileobj(src,dst)
    check(not inspect(target,files),"Verify incomplete copy")
    return "created-demo" if args.demo else "installed-addon"


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--offline",action="store_true",help="Skip remote check")
    group=p.add_mutually_exclusive_group()
    group.add_argument("--demo",type=Path,help="New separate Godot project folder")
    group.add_argument("--addon",type=Path,help="Existing project. Add only if absent")
    group.add_argument("--check",type=Path,help="Read only, compare installed add-on with this snapshot")
    try:
        REPORT["action"]=run(p.parse_args())
    except Exception as e:
        REPORT.update(action="hold",reason=str(e))
    print(json.dumps(REPORT,ensure_ascii=True,indent=2))
    sys.exit(int(REPORT["action"]=="hold"))
