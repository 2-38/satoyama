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
        radius = (bed+1.2)*rise-.72*(1-rise)
        p = skin.scalp(d,radius)
        shade = (.99+.108*furrow*(1-t))*(1-.13*(1-rise))
        self.patch(p,d,83*tuft,93*(theta-lip),shade,True)

    def roots(self, count):
        # Short strokes extend from the forehead into the next layer.
        # Use a finer angular step at the temples, where the hairline turns.
        a = np.linspace(-1.81,1.81,count)[:,None,None]
        a += self.rng.uniform(-.005,.005,a.shape)
        start = self.skin.line(a) + self.rng.uniform(-.053,.101,a.shape)
        span = self.rng.uniform(.156,.442,a.shape)
        drift = .13*np.tanh((a-self.skin.part)*8)+self.rng.normal(0,.031,a.shape)
        if not self.skin.female:
            drift -= .12*np.cos(a)
        t = np.linspace(0,1,6)[None,:,None]
        side = np.array([-1,1])[None,None,:]
        lon = a + side*self.rng.uniform(.00085,.0025,a.shape)*(.35+np.sqrt(t)) + t*drift
        theta = start+t*span
        d = direction(lon,theta)
        rise = ramp((theta-self.skin.line(lon)) * 6)
        p = self.skin.scalp(d,self.skin.volume(d)*rise+.18+2.35*np.sin(PI*t))
        for j in range(count):
            self.patch(p[j],d[j],side[0]*.2+81*a[j],t[0]*34-60,self.rng.uniform(1.15,1.84))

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
        # Locks spring from either edge of the part. These are laid
        # curves with transverse camber. A few finer hairs carry past
        # the end of the main group onto forehead and temple.
        t = np.linspace(0,1,17)[:,None]
        s = np.linspace(-1,1,4)[None,:]
        part = self.skin.part
        for side in (-1,1):
            for i in range(28):
                across = (i+self.rng.random())/28
                peak = (0.7+.51*across if self.skin.female else .61+.61*across)
                terminal = part + side*(across*1.49+.052)
                radius = (.048 if self.skin.female else .057)*self.rng.uniform(.68,1.14)
                drop = self.rng.uniform(-.022,.119)+.061*across**4
                drop -= .062*np.exp(-(across/.27)**2)
                if self.skin.female:
                    drop = drop*.81-.083+.146*across**5
                # The medial locks sweep away from the part.
                root = part + side*(.015+.46*across**2)
                lon = root+(terminal-root)*t
                lon += side*t**2*(.192-.166*across)
                if not self.skin.female:
                    lon += .11*t*t*(1.-across)
                lon = lon+s*radius*(.67+t)**.65*(1-.975*t**2)
                lon += .036*side*np.sin(t*TAU+.25*i)
                lip = self.skin.line(lon)
                theta = peak*(1.-t)+t*(lip-drop)+.024*s*t
                d = direction(lon,theta)
                rise = ramp((theta-lip+.113)*5.9)
                # Begin inside the cap. The tips follow the forehead.
                lifted = 4.4+3.8*self.rng.random()
                billow = (lifted + 2.15*(1-s*s))*np.sin(PI*t)**.81
                h = self.skin.volume(d)*rise + billow + (2.34*t-2.1)
                p = self.skin.scalp(d,h)
                across_uv = 83*terminal + 7*s + .58*np.cos(7*t+i)
                shade = (.97+.14*(1-s*s)) * self.rng.uniform(.91,1.23)
                self.patch(p,d,across_uv,-310+132*t,shade)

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
            self.roots(394)
            self.nape()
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
