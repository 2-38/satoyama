"""First hair. From the project root run python3 Research/Groom/first.py.
Uses the shared radial scalp and the same NumPy and SciPy as build.py.
"""
import struct

import numpy as np

from build import ASSETS, Groom, Scalp, PI, TAU, direction, unit, ramp


class Down(Groom):
    """Short guides brushing out from a single crown whorl."""

    def __init__(self, skin, near):
        super().__init__(skin, near)
        self.rng = np.random.default_rng(4731+int(skin.female))
        self.skin.trim = True
        self.pole = unit(np.array([.103, 1., -.369]))
        self.color = np.array([.176, .121, .092])

    def hairline(self, a):
        temple = ramp((np.abs(np.arctan2(np.sin(a), np.cos(a)))-.78)*2.6)
        return (self.skin.line(a)+.053+.023*np.sin(5*a+.63)
                + .016*np.sin(11*a-.13)+.085*temple)

    def wisps(self, count):
        # Equal steps of solid angle with an irrational azimuth increment.
        # Jitter each root in its own cell and add a softer, uneven fringe.
        rng = self.rng
        border = count//5
        interior = count-border
        t = np.linspace(0, 1, 7)[None, :, None]
        a = rng.uniform(-PI, PI, (count, 1))
        a[border:] = (np.arange(interior)[:, None]*2.399963229728653
                      + rng.uniform(-.019,.019,(interior,1)))
        lower = self.hairline(a)
        lat = lower+rng.uniform(.035,.209,(count,1))
        y = (np.arange(interior)[:,None]+rng.uniform(.03,.97,(interior,1)))/interior
        base = np.sin(lower[border:]+.047)
        lat[border:] = np.arcsin(base+(1.-base)*y)
        d = direction(a,lat)
        outward = d*np.sum(d*self.pole,axis=-1,keepdims=True)-self.pole
        swirl = np.cross(self.pole,d)
        size = (count,1,1)
        # Spiral most strongly by the crown. Let the fringe fall over
        # the forehead instead of brushing a notch into the temples.
        whorl = np.exp(-8.*np.square(d-self.pole).sum(-1))
        curve = (.44+.74*whorl[...,None]+.122*np.sin(7*a[...,None])
                 + rng.uniform(-.117,.117,size))
        forward = unit(outward+curve*swirl)
        extent = rng.uniform(.235,.518,size)
        extent *= 1.-.51*ramp((.38-lat[...,None])*3.)
        extent[:border] = rng.uniform(.118,.347,(border,1,1))
        side = np.array([-.5,.5])[None,None,:]
        width = rng.uniform(.0022,.0048,size)*(.83+.29*t)
        eccentric = rng.uniform(-.012,.012,size)
        arc = width*side+eccentric*np.sin(t*PI)
        p = (d[:,:,None]+forward[:,:,None]*(extent*t)[...,None]
             + unit(np.cross(forward,d))[:,:,None]*arc[...,None])
        p = unit(p)
        lon = np.arctan2(p[...,0],p[...,2])
        angle = np.arcsin(np.clip(p[...,1],-1.,1.))
        depth = ramp((angle-self.hairline(lon)+.05)*4.61)
        bed = 1.39 + 1.99*ramp(p[...,1])+.85*ramp(p[...,2])-1.27*whorl[...,None]
        h = rng.uniform(1.16,4.87,size)*(.62+.38*ramp(d[...,1:2]))
        loft = bed*depth+h*np.sin(.78*PI*t)+2.21*t-5.21*(1-t)**5
        strands = self.skin.scalp(p,loft)
        shade = rng.uniform(.739,1.29,count)
        assert np.max(loft[:,0])<0.
        # No opaque base. Each eighth ribbon survives at a distance,
        # with exactly the same root, direction, colour and seven stations.
        for j in range(0,count,1 if self.near else 8):
            u = np.arctan2(np.sin(a[j]),np.cos(a[j]))
            self.patch(strands[j],p[j],side[0]*.2+72*u,t[0]*27-104,shade[j])
            # The otherwise constant material slot carries the height
            # in metres. Swift restores material 38 after fitting the head.
            self.vertices[-1][:,7] += np.maximum(0,loft[j].ravel())*.001

    def save(self, name):
        self.wisps(3680)
        assert all(len(g)==12 for g in self.indices)
        v = np.concatenate(self.vertices).astype('<f4')
        i = np.concatenate(self.indices).astype('<u4')
        assert ((v[:,-1]>-.125)&(v[:,-1]<-.075)).all()
        assert i.max()<len(v) and v.shape[1]==12
        dst = ASSETS / (name+'Down'+('' if self.near else 'Low')+'.mesh')
        payload = struct.pack('<II',len(v),i.size)+v.tobytes()+i.tobytes()
        dst.write_bytes(payload)
        print(dst.name, len(v), len(i))


if __name__=='__main__':
    for name in ('male','female'):
        scalp = Scalp(name)
        for near in [False,True]:
            Down(scalp,near).save(name)
