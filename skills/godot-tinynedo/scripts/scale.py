"""Build a separate, version-checked multi-panel feasibility test for Godot 4.8."""
import argparse, hashlib, json, os, re, shutil, subprocess
from pathlib import Path

BASE=Path(__file__).resolve().parents[1]
ASSETS=BASE/"assets"
ADDON=Path("addons/tinynedo")
LOCK=json.loads((BASE/"references/lock.json").read_text("utf8"))

def edit(s, old, new, n=1):
    if s.count(old)!=n:
        raise ValueError("Pinned solver changed, review this port before patching: "+old)
    return s.replace(old,new)

def adapt(s):
    # Only the copy in the *new bench project* is adapted. Upstream kernels stay unmodified on disk.
    s=edit(s,"extends RefCounted","extends RefCounted\n## Local benchmark variant: independent per-panel reductions, optional main-RD output.")
    s=edit(s,"var rd: RenderingDevice",'''var last_bytes := PackedByteArray()
var islands := 1
var direct := false
var rd: RenderingDevice''')
    s=edit(s,'rd = RenderingServer.create_local_rendering_device()', '''if islands < 1 or n%islands != 0 or (islands>1 and (n/islands)%64 != 0):
		return _fail("Expected equal independent panels aligned to 64 vertices")
	rd = RenderingServer.get_rendering_device() if direct else RenderingServer.create_local_rendering_device()''')
    s=edit(s,'_make("pool",128)','_make("pool",128*islands)')
    s=edit(s,'_make("ls",32)','_make("ls",32*islands)')
    s=edit(s,'\t_put("ls",PackedFloat32Array([-9.21034037,-9.21034037,-9.21034037,0,-9.21034037,-9.21034037,-9.21034037,0]).to_byte_array())',
           '''	var init := PackedFloat32Array()
	for k in islands:
		init.append_array(PackedFloat32Array([-9.21034037,-9.21034037,-9.21034037,0,-9.21034037,-9.21034037,-9.21034037,0]))
	_put("ls",init.to_byte_array())''')
    s=edit(s,'[n,groups,nc,0]','[n,groups,nc,n/islands]')
    s=edit(s,'\tvar shader_src := RDShaderSource.new()', '''	if islands > 1:
		src = _separate(src,key)
	var shader_src := RDShaderSource.new()''')
    s=edit(s,'\trd.submit()', '''	if direct:
		count += 1
		return PackedVector3Array()
	rd.submit()''')
    s=edit(s,'\t\trd.free()\n','\t\tif not direct:\n\t\t\trd.free()\n')
    s=edit(s,'var out := rd.buffer_get_data(buffers.pos).to_float32_array()', 'last_bytes = rd.buffer_get_data(buffers.pos)\n\tvar out := last_bytes.to_float32_array()')
    # The additional benchmark code is reviewed alongside the locked shader layouts.
    return s+"\n"+(ASSETS/"scale/partition.gdinc").read_text("utf8")

def build(dest):
    if dest.exists() or dest.resolve()!=dest.absolute():
        raise ValueError("Use a new, non-redirected folder")
    src=ASSETS/"demo"
    for key,value in LOCK["files"].items():
        if not (src/key).is_file() or (src/key).resolve()!=(src/key).absolute() or hashlib.sha256((src/key).read_bytes()).hexdigest()!=value:
            raise ValueError("Verify source before building: "+key)
    if LOCK["commit"]!="4add69b0a58375a8cace0a77036ca5d99e071dfa":
        raise ValueError("Review partitioning for the new upstream revision")
    code=adapt((src/ADDON/"solver.gd").read_text("utf8"))
    dest.mkdir(parents=True,exist_ok=False)
    for rel in LOCK["files"]:
        if rel.startswith(ADDON.as_posix()+"/") and not rel.endswith((".gd",".uid")):
            target=dest/rel
            target.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(src/rel,target)
    (dest/ADDON/"solver.gd").write_bytes(code.encode())
    for name in ("bench.gd","worker.gd","panels.gdshader","main.tscn","project.godot","check.gd"):
        shutil.copyfile(ASSETS/"scale"/name,dest/name)
    (dest/ADDON/"PORT.md").open("a",encoding="utf8").write(
        "\nBenchmark-only variant. solver.gd specializes GLSL reductions and state per panel at runtime. "
        "Optional main RenderingDevice position texture. This stripped build is for the scaling test only.\n")
    print("BUILD_OK",dest,flush=True)

def run(godot,dest,logdir,quick=False):
    logdir.mkdir(parents=True,exist_ok=False)
    exe=godot.resolve(strict=True)
    opts={}
    if os.name=="nt":
        info=subprocess.STARTUPINFO()
        info.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        info.wShowWindow=subprocess.SW_HIDE
        opts.update(startupinfo=info,creationflags=subprocess.BELOW_NORMAL_PRIORITY_CLASS)
    def launch(tag,extra,marker,seconds):
        path=logdir/(tag+".log")
        args=[str(exe),"--path",str(dest),"--log-file",str(path),"--audio-driver","Dummy",*extra]
        p=subprocess.run(args,timeout=seconds,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,**opts)
        txt=path.read_text("utf8",errors="replace") if path.exists() else p.stdout.decode("utf8","replace")
        if p.returncode or marker not in txt or re.search(r"(?mi)(SCRIPT ERROR|SHADER ERROR|ERROR:|leaked at exit|RID allocations|BENCH_FAIL)",txt):
            print(txt[-2200:])
            raise RuntimeError("Inspect "+str(path))
        print(tag,"OK",flush=True)
        return txt
    launch("import",["--headless","--import"],"Godot Engine",80)
    launch("compile",["--headless","--script","res://check.gd"],"SHADERS_OK",35)
    txt=launch("bench",["--rendering-method","forward_plus","--rendering-driver","vulkan",
           "--resolution","1920x1080","--disable-vsync","--","report="+logdir.as_posix(),
           "quick" if quick else "full"],"BENCH_DONE",180 if quick else 420)
    results=json.loads((logdir/"results.json").read_text("utf8"))
    if (not results["isolation"]["ok"] or not results["rows"] or
        len(results["rows"])!=results["expected"] or not results["complete"]):
        raise RuntimeError("Incomplete run")
    for x in results["rows"]:
        print(x["case"],"frame",x["frame50"],x["frame95"],"blocking",x["wait95"],"gpu",x["gpu95"])
    return results

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project",type=Path,help="New directory for the standalone test project")
    parser.add_argument("--godot",type=Path,help="Also run this fresh build with the given Godot executable")
    parser.add_argument("--output",type=Path,help="New directory for logs, results and screenshots")
    parser.add_argument("--quick",action="store_true",help="Smoke only, not a performance measurement")
    a=parser.parse_args()
    if bool(a.godot)!=bool(a.output) or (a.output and a.output.exists()):
        parser.error("Pass both --godot and --output (new directory) to run")
    dst=a.project.absolute()
    build(dst)
    if a.godot:
        run(a.godot,dst,a.output.absolute(),a.quick)
