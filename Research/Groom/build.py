#!/usr/bin/env python3
"""Build both hair LODs from the two neutral head meshes. Not needed at runtime.
From the project root:
uv run --no-project --with numpy==2.5.5 --with scipy==1.18.1 Research/Groom/build.py
"""
import math
import struct
from pathlib import Path

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import map_coordinates, gaussian_filter
from scipy.spatial import ConvexHull

ASSETS = Path(__file__).resolve().parents[2] / 'Assets'
PI = math.pi
TAU = math.tau


def norm(v):
    return np.linalg.norm(v, axis=-1, keepdims=True)


def unit(v):
    return v / np.maximum(1e-12, norm(v))


def ramp(x):
    u = np.clip(x, 0, 1)
    return u*u*(3-2*u)


def direction(lon, lat):
    c = np.cos(lat)
    return np.stack(np.broadcast_arrays(np.sin(lon)*c, np.sin(lat), np.cos(lon)*c), axis=-1)


class Scalp:
    """A radial shell around the crown in millimetres. Exclude both ears."""
    def __init__(self, name):
        self.female = name == 'female'
        self.center = np.array([0., 7., -74. if self.female else -84.])
        data = (ASSETS / (name + '.mesh')).read_bytes()
        count = struct.unpack_from('<I', data)[0]
        head = np.frombuffer(data, dtype='<f4', count=count*12, offset=8).reshape(-1,12)
        p = head[:, :3].astype(float) * 1000
        ears = (np.abs(p[:,0]) > (70 if self.female else 72)) & (p[:,1] < 11)
        mask = ~ears & ((p[:,2] < -10) | (p[:,1] > 17))
        hull = ConvexHull(p[mask] - self.center)
        planes = hull.equations[:, :3] / -hull.equations[:,3:]
        vectors = direction(np.linspace(-PI, PI, 257), np.linspace(-1.10, PI/2, 145)[:, None])
        r = np.concatenate([1/(v @ planes.T).max(1) for v in np.array_split(vectors.reshape(-1,3), 160)])
        self.radii = gaussian_filter(r.reshape(145,257), .72)
        self.radii[:,0] = self.radii[:,-1] = (self.radii[:,0]+self.radii[:,-1])/2
        self.part = .12 if self.female else -.226
        self.root = PchipInterpolator(
            [0., .2, .38, .54, .78, .98, 1.06, 1.17, 1.265, 1.56, 1.76, 1.92, 2.06, 2.33, 2.76, PI],
            [.414, .440, .421, .355, .289, .258, .162, -.088, .087, .164, .132, .023, -.377, -.69, -.717, -.68])

    def line(self, a):
        phi = np.arctan2(np.sin(a), np.cos(a))
        if self.female:
            phi = phi + .031*np.sin(2*phi) + .057*np.sin(phi)**6
        temple = np.exp(-((abs(phi)-.889)/.27)**2)
        return (self.root(abs(phi)) + .022*np.sin(a*7+.8) + .012*np.cos(a*17)
                + .006*np.sin(46*a-.9) + (.069 if self.female else .094)*temple
                + .039*np.sin(3*a-.71)*np.exp(-((phi+.06)/.84)**2))

    def scalp(self, d, h):
        lon = np.arctan2(d[...,0], d[...,2])
        lat = np.arcsin(np.clip(d[...,1], -1, 1))
        coord = [144*(lat+1.10)/(PI/2+1.10), 256*(lon+PI)/TAU]
        radius = map_coordinates(self.radii, coord, order=1, mode='nearest')
        return self.center + d*(radius+h)[...,None]

    def volume(self, d):
        # Part and occipital volume. Lateral variation follows the skull,
        # instead of widening the entire silhouette uniformly.
        x, y, z = np.moveaxis(d, -1, 0)
        crest = np.exp(-((x-self.part-.07*z)*7.5)**2) * ramp(y*1.5) * ramp((z+.45)*3)
        if self.female:
            return 5 + 6*ramp(y) + 5*ramp(-z) - 4*crest
        return 4.1 + 11*ramp(y) + 4*ramp(z)*ramp(x+.37) - 5*crest


class Groom:
    def __init__(self, scalp, near):
        self.skin = scalp
        self.near = near
        self.color = np.array([.157, .111, .09]) if scalp.female else np.array([.136, .099, .084])
        self.rng = np.random.default_rng(1327 + int(scalp.female))
        self.count = 0
        self.vertices = []
        self.indices = []

    def patch(self, p, outward, u, v, brightness, wrap=False):
        rows, cols, _ = p.shape
        dx = np.gradient(p, axis=1)
        dy = np.gradient(p, axis=0)
        if wrap:
            dx[:,0] = dx[:,-1] = (p[:,1]-p[:,-2])*.5
        normal = unit(np.cross(dx,dy))
        product = np.sum(normal*outward,axis=-1,keepdims=True)
        normal = np.where(product<0, -normal, normal)
        normal = unit(normal*.64+outward*.36)
        cell = self.count + np.arange(rows*cols).reshape(rows,cols)
        a = cell[:-1,:-1].ravel()
        b, c, d = a+1, a+cols+1, a+cols
        indices = np.stack([a,b,c,a,c,d],axis=-1).reshape(-1,3)
        local = p.reshape(-1,3)[indices-self.count]
        n = np.cross(local[:,1]-local[:,0],local[:,2]-local[:,0])
        keep = norm(n).ravel()>1e-6
        inward = (n*normal.reshape(-1,3)[indices[:,0]-self.count]).sum(1)<0
        indices[inward] = indices[inward,::-1]
        self.indices.append(indices[keep])
        uv = np.broadcast_arrays(u,v,p[...,0])
        rgb = self.color*np.broadcast_to(brightness,p.shape[:2])[...,None]
        vertex = np.concatenate((p*.001, uv[0][...,None]*.001,normal, np.full_like(p[...,:1],38.),
                                 rgb,uv[1][...,None]*.001), axis=2)
        assert np.isfinite(vertex).all() and norm(normal).min()>.99
        self.vertices.append(vertex.reshape(-1,12))
        self.count += rows*cols

    def cap(self):
        skin = self.skin
        rows,cols = (35,191) if self.near else (9,56)
        a = np.linspace(-PI,PI,cols+1)[None,:]
        t = np.linspace(0,1,rows+1)[:,None]**1.22
        part = skin.part
        region = a-part
        if skin.female:
            shift = .39*np.sin(region)+.29*np.sin(2.*region)
            shift += .12*np.sin(a-.82)
        else:
            shift = -.39*np.cos(a)+.09*np.sin(a)+.32*np.sin(2.*region)
        lon = a+shift*np.sin(PI*t)
        lip = skin.line(lon)
        theta = lip + t*(PI/2-lip)
        d = direction(lon,theta)
        rise = ramp((theta-lip)*6)
        tuft = a+.019*np.sin(14*a+6*t)+.008*np.cos(8*a-8*t)
        furrow = np.sin(tuft*36+.6*np.cos(32*a))*.58 + .28*np.cos(tuft*17+2*t)
        bed = skin.volume(d)+1.45*furrow*(1-t)
        radius = (bed+1.2)*rise-1.59*(1-rise)
        p = skin.scalp(d,radius)
        shade = (.99+.108*furrow*(1-t))*(1-.13*(1-rise))
        self.patch(p,d,83*tuft,93*(theta-lip),shade,True)

    def roots(self, count):
        # A strip starts under the scalp, emerges at a shallow angle and
        # rejoins the bed of hair, with shorter sections around the temples.
        a = np.linspace(-1.84,1.84,count)[:,None,None]
        a += self.rng.uniform(-.003,.003,a.shape)
        rng,skin = self.rng,self.skin
        start = skin.line(a) + rng.normal(-.015,.041,a.shape)
        span = rng.uniform(.145,.309,a.shape)
        side = np.tanh((a-skin.part)*7.3)
        drift = .145*side+.083*np.sin(a+skin.part)+rng.normal(0,.032,a.shape)
        if not skin.female:
            drift -= .078*np.cos(a)
        t = np.linspace(0,1,7)[None,:,None]
        s = np.array([-1,1])[None,None,:]
        swing = .33*np.sin(t*PI)+t
        rise = t*(1.28-.28*t)
        breadth = rng.uniform(.0007,.0023,a.shape)*(.45+.75*np.sqrt(t))
        lon = a + s*breadth + swing*drift
        lon += .017*np.sin(t*6+11*a)*np.sin(PI*t)
        theta = start+rise*span
        d = direction(lon,theta)
        lift = ramp((theta-skin.line(lon))*6)
        r = skin.volume(d)*lift - .52 + 2.16*np.sin(t*PI)
        p = skin.scalp(d,r)
        for j in range(count):
            self.patch(p[j],d[j],s[0]*.2+81*a[j],t[0]*34-113,self.rng.uniform(1.25,1.89))

    def nape(self):
        # Taper both edges below the ear. The narrow end hugs the
        # underside of the head while the other end merges into the cap.
        count = 168
        a = np.linspace(1.95,TAU-1.95,count)[:,None,None]
        a += self.rng.uniform(-.008,.008,a.shape)
        t = np.linspace(0,1,5)[None,:,None]
        side = np.array([-1,1])[None,None,:]
        delta = self.rng.uniform(.0018,.0095,a.shape) * (.04+np.sqrt(t))
        lon = a + side*delta + t*(self.rng.normal(0,.026,a.shape)+.072*np.sin(a))
        lip = self.skin.line(lon)
        theta = lip-self.rng.uniform(.015,.094,a.shape)+t*self.rng.uniform(.178,.322,a.shape)
        d = direction(lon,theta)
        rise = ramp((theta-lip)*6)
        p = self.skin.scalp(d,self.skin.volume(d)*rise+.68+2.15*np.sin(PI*t))
        for j in range(count):
            self.patch(p[j],d[j],side[0]*.55+83*a[j],t[0]*34-60,self.rng.uniform(.99,1.42))

    def fringe(self):
        # The direction of each lock changes continuously from the part to
        # the temple. All transverse offsets (including height) must taper
        # together or a strand ends in a flat chisel across the forehead.
        t = np.linspace(0,1,20)[:,None]
        s = np.linspace(-1,1,4)[None,:]
        part = self.skin.part
        for side in (-1,1):
            for i in range(35):
                across = (i+self.rng.random())/35
                peak = (0.76+.43*across if self.skin.female else .696+.53*across)
                terminal = part + side*(across*1.53+.084)
                radius = (.061 if self.skin.female else .066)*self.rng.uniform(.72,1.26)
                # Groups of varying length, denser toward the temples.
                drop = self.rng.uniform(-.057,.10)+.036*np.sin(19*across+side)
                drop -= .056*np.exp(-(across/.25)**2)
                drop += .092*np.exp(-((across-.54)/.28)**2)
                if self.skin.female:
                    drop = .615*drop-.119+.14*across**4
                root = part + side*(.026+.39*across**2)
                u = .35*t + .65*ramp(t)
                lon = root+(terminal-root)*u
                lon += side*t**1.4*(.18-.19*across)
                if not self.skin.female:
                    lon += .136*t**2*(1.-across)
                lon += .023*side*np.sin(4*t+.28*i)
                sign = -1 if self.skin.female else 1
                lon += .062*side*sign*np.sin(PI*t)
                crest = np.maximum(.001,1-t*t)**1.35
                radius_t = radius*(.75+t)*crest
                lon = lon+s*radius_t
                # Filter out high angular frequencies of the root line.
                # A swept lock can cross them without following each nick.
                lip = sum(self.skin.line(terminal+step) for step in (-.055,0,.055))/3.
                theta = peak+(lip-drop-peak)*(.5*ramp(t)+.5*t)
                theta = theta+s*radius_t*(.54+.34*t)
                d = direction(lon,theta)
                rise = ramp((theta-self.skin.line(lon)+.062)*5.1)
                lifted = self.rng.uniform(4.3,8.8)
                wave = 1+.11*np.sin(8*t+side*across*2.6)
                arch = (lifted + 2.2*(1-s*s))*np.maximum(.0001,np.sin(PI*t))**.92
                h = self.skin.volume(d)*rise + arch*wave + (-2.25+3.07*t)
                # The tips of neighbouring locks end at slightly different
                # depths; some disappear under a neighbouring lock.
                p = self.skin.scalp(d,h+self.rng.uniform(.6,2.3)*t**2)
                across_uv = 83*terminal + s*(101*radius) + .4*np.cos(7*t+i)
                shade = (.97+.186*(1-s*s)) * self.rng.uniform(1.03,1.42)
                self.patch(p,d,across_uv,-310+132*t,shade)

    def tendrils(self,count):
        # Wisps leaving a curl: spread towards the end, with each pair of
        # edges still forming a usable thin fallback ribbon.
        rng,skin = self.rng,self.skin
        a = np.linspace(-1.49,1.49,count)[:,None,None]
        a += self.rng.uniform(-.012,.012,a.shape)
        side = np.tanh((a-skin.part)*8.)
        start = skin.line(a)+rng.uniform(.054,.246,a.shape)
        drop = rng.uniform(.022,.123,a.shape)*(.62 if skin.female else 1.0)
        drift = .176*side+rng.normal(0,.054,a.shape)
        if not skin.female:
            drift += .118*np.cos(a)
        t = np.linspace(0,1,7)[None,:,None]
        s = np.array([-1,1])[None,None,:]
        breadth = rng.uniform(.0011,.0033,a.shape)*(.89-.72*ramp(t))
        wave = rng.uniform(-.053,.053,a.shape)
        curl = np.sin(t*PI)
        lon = a + drift*t*(1.7-.7*t) + curl*wave + s*breadth
        theta = start+(skin.line(a+drift)-drop-start)*ramp(.95*t)
        d = direction(lon,theta)
        rise = ramp((theta-skin.line(lon)+.041)*5.54)
        r = skin.volume(d)*rise + rng.uniform(4.2,9.8,a.shape)*curl
        p = skin.scalp(d,r-.93+3.1*t)
        for j in range(count):
            self.patch(p[j],d[j],s[0]*.31+81*a[j],t[0]*34-123,self.rng.uniform(1.15,1.54))

    def knot(self):
        # The tied length coils around the back of the head. Indent the
        # centre and vary the section rather than attaching a sphere.
        rows,cols = (16,46) if self.near else (7,18)
        a = np.linspace(-PI,PI,cols+1)[None,:]
        t = np.linspace(-PI/2,PI/2,rows+1)[:,None]
        b = a+t*1.18
        wave = np.sin(8*b+1.22*np.cos(3*b))
        r = np.cos(t)*(1+.064*wave)
        p = np.stack(np.broadcast_arrays(48*np.sin(a)*r-6,46*np.cos(a)*r+36,
                         -182+35*np.sin(t)-8*np.exp(-10*r*r)*np.sin(t)),axis=-1)
        d = unit(p-np.array([-6.,36.,-182.]))
        # Keep this island away from the scalp's root band. The vertex
        # loader also uses the island to shorten a child's tied hair.
        self.patch(p,d,b*45,t*42+410,.85+.10*wave,True)

    def build(self, name):
        self.cap()
        if self.skin.female:
            self.knot()
        if self.near:
            self.fringe()
            self.nape()
            # Material coordinates -113..-79 mm identify the last strips as
            # 7-station, two-vertex guides for analytic subpixel rasterisation.
            # Also include their faces for non-mesh-shader rendering.
            tail = len(self.indices)
            self.roots(584)
            self.tendrils(146)
            for patch,verts in zip(self.indices[tail:],self.vertices[tail:]):
                assert len(verts)==14 and len(patch)==12
                assert np.all((verts[:,-1]>-.125)&(verts[:,-1]<-.075))
        v = np.concatenate(self.vertices).astype('<f4')
        i = np.concatenate(self.indices).astype('<u4')
        assert i.max()<len(v) and v.shape[1]==12
        dst = ASSETS / (name+('Comb' if self.near else 'CombLow')+'.mesh')
        dst.write_bytes(struct.pack('<II',len(v),i.size)+v.tobytes()+i.tobytes())
        print(dst.name,len(v),'vertices',len(i),'triangles')


if __name__=='__main__':
    for label in ('male','female'):
        scalp = Scalp(label)
        for close in [False,True]:
            Groom(scalp,close).build(label)
