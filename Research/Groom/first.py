"""A separate first haircut for toddlers, on the shared MPFB scalp.
Run from the project root with python3 Research/Groom/first.py.
"""
import struct
import numpy as np
from build import ASSETS, Groom, Scalp, PI, TAU, direction, unit, ramp

class Down(Groom):
    """Crown whorl opens toward the temples rather than a parting."""
    def __init__(self, skin, near):
        super().__init__(skin, near)
        self.rng = np.random.default_rng(4731+int(skin.female))
        self.pole = unit(np.array([.098, 1., -.362]))
        self.color = np.array([.184,.126,.098])

    def volume(self, d):
        x,y,z = np.moveaxis(d,-1,0)
        whorl = np.exp(-31.*np.square(d - self.pole).sum(-1))
        return 2.6 + 3.25*ramp(y) + 1.42*ramp(z) - 3.7*whorl

    def hairline(self, a):
        return (self.skin.line(a)+.019 + .021*np.sin(5*a+.63)
                + .065*ramp((np.abs(np.arctan2(np.sin(a),np.cos(a)))-.78)*2.6))

    def shell(self):
        rows, cols = (36,192) if self.near else (9,48)
        a = np.linspace(-PI,PI,cols+1)[None,:]
        t = np.linspace(0,1,rows+1)[:,None]**1.22
        # Narrow shallow ridges sweep out from the crown.
        lon = a-.418*t-.41*t*t+.097*np.sin(a+.29)*np.sin(PI*t)
        line = self.hairline(lon)
        lat = line+t*(PI/2-line)
        d = direction(lon,lat)
        rise = ramp((lat-line+.087)*4.2)
        tuft = a+.012*np.sin(a*9+t*6)+.013*np.cos(13*a-4*t)
        waviness = .55*np.sin(tuft*67)+.3*np.sin(tuft*31+t)
        r = -5.7*(1-rise) + rise*(self.volume(d)+.57*waviness*(1-t))
        p = self.skin.scalp(d,r)
        shade = (.95+.14*waviness*(1-t))*(1+1.43*(1-rise))
        self.patch(p,d,72*tuft,93*(lat-line),shade,True)

    def tufts(self):
        # Lay little waves over the crown. The far shell uses
        # six of the same eleven cross-sections of every tuft.
        rng = np.random.default_rng(71974 + int(self.skin.female))
        edge = np.array([-1.,-.53,0.,.53,1.])[None,:]
        t = np.linspace(0.,1.,11)[:,None]
        for j in range(132):
            if j<51:
                a = -1.474+j*.058+rng.uniform(-.025,.025)
                lat = self.hairline(a)+rng.uniform(.199,.373)
                reach = lat-self.hairline(a)+rng.uniform(-.027,.047)
            else:
                a = j*2.399963229728653
                lat = .042+1.428*rng.uniform(.0,1.)
                reach = min(.648,lat-self.hairline(a)+.046)
                if reach<.21:
                    lat = self.hairline(a)+.431
                    reach = .436
            d = direction(a, lat)
            lean = unit(np.cross(self.pole,d))
            fall = d*np.sum(d*self.pole)-self.pole
            axis = unit(unit(fall)+lean*rng.uniform(.37,.99))
            width = rng.uniform(.017,.047)*(1.-.98*t**3)*(.61+.5*np.sin(PI*t))
            curl = np.sin(PI*t)*rng.uniform(-.061,.03)+.006*np.sin(TAU*t-.66)
            tuft = unit(d+axis*(reach*t)[...,None]+np.cross(axis,d)*(curl+width*edge)[...,None])
            lon = np.arctan2(tuft[...,0],tuft[...,2])
            at = np.arcsin(tuft[...,1])-self.hairline(lon)
            bed = ramp((at+.087)*4.2)
            r = self.volume(tuft)*bed-3.1*(1.-bed)
            # Sink both ends into the bed. The slightly hollow flanks
            # show the fibre direction even in low profile.
            crest = np.sin(t*PI)**.77
            r += (rng.uniform(2.02,4.15)-1.02*edge**2)*crest-.86
            r -= 1.76*(1.-t)**6 + 2.85*(1.-bed)**1.3 + .53*(t**3)
            p = self.skin.scalp(tuft,r)
            hue = rng.uniform(.87,1.126)*(1.03-.152*edge**2)
            every = 1 if self.near else 2
            self.patch(p[::every,::every],tuft[::every,::every],edge[:,::every]*2.68+j*.257,
                       21+t[::every]*37,hue[:,::every])

    def wisps(self, count):
        t = np.linspace(0,1,7)[None,:,None]
        a = self.rng.uniform(-PI,PI,(count,1))
        lower = self.hairline(a)
        # Distribute short locks by area, plus a narrow fringe around
        # the hairline. Respect the helix: nothing sweeps over the ear.
        lat = np.arcsin(self.rng.uniform(np.sin(lower+.14),.999))
        m = count//3
        lat[:m] = lower[:m]+self.rng.uniform(.084,.194,(m,1))
        d = direction(a,lat)
        outward = d*np.sum(d*self.pole,axis=-1,keepdims=True)-self.pole
        swirl = np.cross(self.pole,d)
        curve = self.rng.uniform(.42,1.72,d.shape[:-1]+(1,))
        forward = unit(outward+curve*swirl)
        extent = self.rng.uniform(.195,.423,curve.shape)
        extent *= 1.-.52*ramp((.38-lat[...,None])*3.)
        extent[:m] = self.rng.uniform(.118,.241,(m,1,1))
        side = np.array([-.5,.5])[None,None,:]
        width = self.rng.uniform(.0019,.0046,curve.shape)*(.68+.41*t)
        h = self.rng.uniform(1.44,4.33,curve.shape)*(.55+.53*ramp(d[...,1:2]))
        eccentric = self.rng.uniform(-.021,.021,curve.shape)
        p = (d[:,:,None]+forward[:,:,None]*(extent*t)[...,None]
             + unit(np.cross(forward,d))[:,:,None]*(width*side+eccentric*np.sin(t*PI))[...,None])
        p = unit(p)
        lon = np.arctan2(p[...,0],p[...,2])
        angle = np.arcsin(np.clip(p[...,1],-1.,1.))
        depth = ramp((angle-self.hairline(lon)+.087)*4.2)
        height = self.volume(p)*depth - 1.85*(1.-depth)
        loft = h*np.sin(.77*PI*t) + 1.66*t - 3.6*(1-t)**4
        strands = self.skin.scalp(p,height+loft)
        for j in range(count):
            self.patch(strands[j],p[j],side[0]*.2+72*a[j],t[0]*27-104,
                       self.rng.uniform(.73,1.36))

    def save(self, name):
        self.shell()
        self.tufts()
        if self.near:
            self.wisps(2424)
            # 7 stations, two sides per station. These are also the
            # fallback strips on GPUs without a hair mesh stage.
            assert all(len(g)==12 for g in self.indices[133:])
            assert all(((g[:,-1]>-.125)&(g[:,-1]<-.075)).all() for g in self.vertices[133:])
        v = np.concatenate(self.vertices).astype('<f4')
        i = np.concatenate(self.indices).astype('<u4')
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
