"""Numerical tests of the terrain-independent clear-sky data. Requires NumPy."""
from pathlib import Path
import numpy as np
import sys
base=Path(sys.argv[1] if len(sys.argv)>1 else '.')
fname=base/'Daylight.rgba16f'
a=np.fromfile(fname,dtype='<f2')
assert a.size==96*72*64*4
a=a.reshape(64,72,96,4).astype(np.float64)
assert np.isfinite(a).all() and a.min()>=0 and a.max()<16
assert np.all(a[:,:,:,3]==a[:,0:1,0:1,3])
assert np.ptp(a[-1,:,:],axis=0).max()<1e-5
assert np.ptp(a[:,:,-1,:],axis=1).max()<1e-5
assert np.min(np.diff(a[:,0,0,3]))>-1e-4
def light(sun,elevation,bearing):
    b=.25 if sun<0 else .10
    f=np.clip(abs(sun)/(12. if sun<0 else 90.),0.,1.)
    j=2*f/(b+np.sqrt(b*b+4*(1-b)*f))
    coord=np.array([16+(-16 if sun<0 else 47)*j,71*np.sqrt(np.clip(bearing/180.,0.,1.)),95*np.sqrt(np.clip(elevation/90.,0.,1.))])
    base=np.minimum(coord.astype(int),np.array([62,70,94]))
    t=coord-base
    return sum(a[tuple(base+w)]*np.prod(np.where(w,t,1.-t)) for w in np.ndindex(2,2,2))
samples=np.loadtxt(base/'reference.csv',delimiter=',',skiprows=1)
estimated=np.array([light(*s[:3]) for s in samples])[:,:3]
ref=samples[:,3:6]
delta=np.abs(estimated-ref)
# Compare a bounded linear display value to avoid scaling relative error near black.
display=lambda v: v*17/(1+v*17)
err=np.abs(display(estimated)-display(ref))
print('samples',len(estimated),'min/max',a.min(),a.max())
for label,e in [('linear',delta),('compressed unit range',err)]:
    print(label,'mean p95 max',round(e.mean(),6),round(np.percentile(e,95),6),round(e.max(),6))
    i=np.argmax(e.max(axis=1))
    print('worst view',samples[i,:3],'pred',np.round(estimated[i],5),'reference',np.round(ref[i],5))
print('day zenith',np.round(light(40,90.,80.),5))
print('sunset horizon',np.round(light(0.,0.,0.),5))
assert light(40,90.,80.)[2]>3*light(40,90.,80.)[0]
assert light(0.,0.,0.)[0]>light(0.,0.,0.)[2]*10
assert err.mean()<.005 and np.percentile(err,95)<.02
