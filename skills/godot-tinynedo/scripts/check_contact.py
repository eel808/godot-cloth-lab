"""Verify all triangles against the sphere at every recorded physics step. Requires NumPy."""
import sys, json
from pathlib import Path
import numpy as np


def dot(a,b):
    return (a*b).sum(axis=-1)


def triangle_distance(tri):
    a,b,c = tri.transpose(1,0,2)
    n = np.cross(b-a,c-a)
    nn = dot(n,n)
    inside = nn > 1e-22
    d2 = np.full(a.shape[0], np.inf)
    for x,y in ((a,b),(b,c),(c,a)):
        h = y-x
        k = np.clip(-dot(x,h)/np.maximum(dot(h,h),1e-24),0,1)
        q = x + k[:,None]*h
        d2 = np.minimum(d2, dot(q,q))
        inside &= dot(np.cross(h,-x),n) >= 0
    d2[inside] = dot(a,n)[inside]**2 / nn[inside]
    return np.sqrt(np.maximum(d2,0))


def run(path):
    with path.open("rb") as f:
        ix = np.fromfile(f,"<i4",3168*3).reshape(-1,3)
        data = np.fromfile(f,"<f4").reshape(-1,1666,3).astype(np.float64)
    if len(data) == 0 or ix.min()<0 or ix.max()>=1665 or not np.isfinite(data).all():
        raise ValueError("Invalid trace, expected the included 45 by 37 demo")
    gap = np.stack([triangle_distance((step[1:]-step[0])[ix])-.367 for step in data])
    pin = data[:,1:46:11]
    report = dict(frames=len(data), faces=len(ix), tests=gap.size, penetrations=int((gap < -1.e-6).sum()),
                  min_gap_mm=round(float(gap.min())*1000,4), closest_step=int(gap.argmin()//len(ix))+1,
                  pin_drift_mm=float(np.linalg.norm(pin - pin[0],axis=-1).max()*1000),
                  contact_steps=int((gap.min(axis=1)<.018).sum()))
    print(json.dumps(report))
    if not report['contact_steps'] or report['penetrations'] or report['pin_drift_mm'] > .01:
        raise SystemExit(1)

if __name__=="__main__":
    run(Path(sys.argv[1]))
