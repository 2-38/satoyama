#!/usr/bin/env python3
"""Build both hair LODs from the two neutral head meshes. Not needed at runtime.
From the project root:
uv run --no-project --with numpy==2.5.5 --with scipy==1.18.1 Research/Groom/build.py
"""
from copy import copy
import math
import struct
from pathlib import Path

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import map_coordinates, gaussian_filter, gaussian_filter1d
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
        self.gather = self.trim = self.fringe = False
        # The neck curves inwards behind the ear. A convex shell
        # spans the hollow instead of reaching the skin. Intersect
        # the real surface along each occipital ray, keeping ears
        # out of the hairline. All coordinates here are in mm.
        faces = np.frombuffer(data, dtype='<u4', offset=8+48*count).reshape(-1,3)
        use = (~ears & (p[:,2] < self.center[2]+5) & (p[:,1] < 39))[faces].all(axis=1)
        rows = np.linspace(-1.10, PI/2, 145)[:,None]
        back = ramp((abs(np.linspace(-PI, PI, 257))[None,:]-1.68)*3.48)*ramp((.14-rows)*4.)
        triangles = p[faces[use]] - self.center
        inverse = np.linalg.inv(triangles[abs(np.linalg.det(triangles))>.0001])
        # For ray d and vertex rows V, d @ inv(V) is the vector
        # of barycentric coordinates divided by hit distance.
        radius = self.radii.copy()
        planes = inverse.transpose(1,0,2).reshape(3,-1)
        indices = np.flatnonzero(back)
        for group in np.array_split(indices, 96):
            weights = (vectors.reshape(-1,3)[group] @ planes).reshape(len(group),-1,3)
            valid = (weights>=-1.e-9).all(axis=2)
            divisor = np.min(np.where(valid,weights.sum(axis=2),np.inf),axis=1)
            ok = np.isfinite(divisor) & (divisor>.00625)
            radius.flat[group[ok]] = 1./divisor[ok]
        self.occiput = self.radii + back*(gaussian_filter(radius,.53)-self.radii)
        self.root = PchipInterpolator(
            [0., .2, .38, .54, .78, .98, 1.06, 1.17, 1.265, 1.56, 1.76, 1.92, 2.06, 2.33, 2.76, PI],
            [.414, .440, .421, .355, .289, .258, .162, -.088, .087, .164, .132, .023, -.377, -.69, -.717, -.68])

    def line(self, a):
        phi = np.arctan2(np.sin(a), np.cos(a))
        if self.female:
            phi = phi + .031*np.sin(2*phi) + .057*np.sin(phi)**6
        temple = np.exp(-((abs(phi)-.889)/.27)**2)
        nape = -.126*ramp((abs(phi)-1.94)*2.41) if self.trim else 0.
        # Set the bed back from the forehead, leaving the brow and the
        # temple recess free. Fringe tips can still cross the skin.
        shape = abs(phi)
        center = .182 if self.female else .276
        peak = -.026 if self.female else .054
        recess = ramp((1.202-shape)/.667)*(center+peak*np.exp(-((shape-.519)/.266)**2))
        return (self.root(shape) + recess + nape + .022*np.sin(a*7+.8) + .012*np.cos(a*17)
                + .006*np.sin(46*a-.9) + (.069 if self.female else .094)*temple
                + .039*np.sin(3*a-.71)*np.exp(-((phi+.06)/.84)**2))

    def scalp(self, d, h):
        lon = np.arctan2(d[...,0], d[...,2])
        lat = np.arcsin(np.clip(d[...,1], -1, 1))
        coord = [144*(lat+1.10)/(PI/2+1.10), 256*(lon+PI)/TAU]
        radius = map_coordinates(self.occiput if self.trim else self.radii, coord, order=1, mode='nearest')
        return self.center + d*(radius+h)[...,None]

    def volume(self, d):
        # Part and occipital volume. Lateral variation follows the skull,
        # instead of widening the entire silhouette uniformly.
        x, y, z = np.moveaxis(d, -1, 0)
        crest = np.exp(-((x-self.part-.07*z)*7.5)**2) * ramp(y*1.5) * ramp((z+.45)*3)
        if self.female:
            return 5 + 6*ramp(y) + 5*ramp(-z) - (.92 if self.gather else 4)*crest
        return 4.1 + 11*ramp(y) + 4*ramp(z)*ramp(x+.37) - 5*crest


class Groom:
    def __init__(self, scalp, near):
        self.skin = copy(scalp)
        self.near = near
        self.color = np.array([.157, .111, .09]) if scalp.female else np.array([.136, .099, .084])
        self.rng = np.random.default_rng(1327 + int(scalp.female))
        self.tied = False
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
        if self.tied:
            radius = (skin.volume(d)-2.66+.53*furrow)*ramp((theta-lip)*4.66)-5.32*(1.-rise)
        if skin.fringe:
            # Let the crown dip through the scalp gradually at the
            # hairline. Keep the part underneath the mobile fringe.
            fore = ramp((np.cos(lon)-.42)/.4)
            sink = (skin.volume(d)-2.8+.53*furrow)*ramp((theta-lip)*3.1)-6.8*(1.-rise)
            radius += fore*(sink-radius)
        if not skin.female:
            # Stop short of the helix. Let the short growing fibres
            # break the edge over the notch in front of the ear.
            turn = ramp((abs(lon)-.84)*4.71)*ramp((1.998-abs(lon))*4.)
            edge = 1.-ramp((theta-lip)/.31)
            radius -= turn*edge*(4.75+1.187*np.cos(lon*24.63))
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
        if self.tied:
            # Project the local guides in the direction of the tie.
            lon = a + s*breadth + (.172*np.sin(a)+.018*np.cos(35.*a)-.025)*t
            theta += -.039+.014*np.cos(58.*a)+.052*np.cos(a*2.)*t
        if skin.fringe:
            forehead = ramp((np.cos(a)-.4)*2.79)
            lon += ((a-lon)+s*breadth+.07*np.sin(a*1.4)*t+.112*t)*forehead
            theta += (.037+.03*np.cos(a*2.1))*(t-.44)*forehead
        d = direction(lon,theta)
        lift = ramp((theta-skin.line(lon))*6)
        r = skin.volume(d)*lift - .52 + 2.16*np.sin(t*PI)
        if self.tied:
            r = -2.11 + (3.68+skin.volume(d)*.51)*ramp(t*1.89)-8.31*ramp((t-.65)*2.45)
        if skin.fringe:
            rolled = -1.29+(4.91+skin.volume(d)*.51)*ramp(t*1.33)-4.93*ramp((t-.64)*2.53)
            r += forehead*(rolled-r)
        if not skin.female:
            turn = ramp((abs(a)-.934)*4.27)*ramp((1.841-abs(a))*3.18)
            # Tilt the small hairs along the upper rim, softening the
            # corner where they meet the longer sweep from above.
            lon -= turn*.062*np.sign(a)*np.cos(11.526*a)*t
            theta += turn*(.041*t-.026+.053*np.sin(55*a))
            d = direction(lon,theta)
            r += turn*(1.32+1.76*t)
        p = skin.scalp(d,r)
        for j in range(count):
            self.patch(p[j],d[j],s[0]*.2+81*a[j],t[0]*34-113,self.rng.uniform(1.25,1.89))

    def nape(self):
        # Taper both edges below the ear. The narrow end hugs the
        # underside of the head while the other end merges into the cap.
        count = 168
        a = np.linspace(1.95,TAU-1.95,count)[:,None,None]
        a += self.rng.uniform(-.008,.008,a.shape)
        t = np.linspace(0,1,7)[None,:,None]
        side = np.array([-1,1])[None,None,:]
        delta = self.rng.uniform(.0018,.0095,a.shape) * (.04+np.sqrt(t))
        if self.skin.trim:
            delta *= .162
        lon = a + side*delta + t*(self.rng.normal(0,.026,a.shape)+.072*np.sin(a))
        lip = self.skin.line(lon)
        theta = lip-self.rng.uniform(.015,.094,a.shape)+t*self.rng.uniform(.178,.322,a.shape)
        if self.skin.trim:
            theta = np.maximum(theta,lip-.072)
        d = direction(lon,theta)
        rise = ramp((theta-lip)*6)
        height = self.skin.volume(d)*rise+.68+2.15*np.sin(PI*t)
        if self.skin.trim:
            height = .46+.88*np.sin(PI*t)+rise*(self.skin.volume(d)-1.81)
        p = self.skin.scalp(d,height)
        # Preserve the seven control pairs at the same stations as the
        # locks above, growing down from the hair bed. This lets the lens
        # preserve the width of a single nape hair against the neck.
        p = p[:,::-1].copy()
        d = d[:,::-1].copy()
        center = p.mean(axis=2,keepdims=True)
        span = p-center
        p = center+span*np.minimum(1,.395/np.maximum(.01,norm(span)))
        for j in range(count):
            self.patch(p[j],d[j],side[0]*.55+83*a[j],t[0]*26-104,self.rng.uniform(.99,1.42))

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
        if self.tied:
            r -= 6.28*curl+2.26*t
        p = skin.scalp(d,r-.93+3.1*t)
        for j in range(count):
            self.patch(p[j],d[j],s[0]*.31+81*a[j],t[0]*34-123,self.rng.uniform(1.15,1.54))

    def knot(self):
        # Lift two adjacent coils over one another. Parameter s runs
        # along each fibre and q goes around the lock. Deliberately
        # stagger the creases to avoid a radially pinched pole.
        rng = np.random.default_rng(531)
        def form(s,q,offset):
            q = q + s*2. + .167*np.sin(3*s)-.223
            r = 25.1 + 2.41*np.cos(2*s-.38)+1.17*np.cos(4*s+1.)
            amp = .81*np.sin(13*q+1.45*np.sin(4*q))+.49*np.cos(23*q+3*s)
            thickness = 19.5+amp+1.3*np.sin(2*s+.73)+offset
            distance = r+thickness*np.cos(q)
            x = distance*np.sin(s)-6 - 1.84*np.cos(q)
            y = 1.034*distance*np.cos(s)+36-2.9*np.sin(s)
            z = -183.+23.8*np.sin(q)+2.*np.sin(3*s)+(offset+amp)*np.sin(q)
            normal = unit(np.stack([np.sin(s)*np.cos(q),np.cos(s)*np.cos(q),np.sin(q)],axis=-1))
            p = np.stack([x,y,z],axis=-1)
            return p,normal
        # Integral winding makes the longitude cut close both in
        # position and in pigment. Wrap UVs at the seam itself.
        n,m = (96,66) if self.near else (42,24)
        s = np.linspace(0,TAU,n+1)[:,None]
        q = np.linspace(0,TAU,m+1)[None,:]
        p,normals = form(s,q,0.)
        # Use a transverse coordinate for widthwise specular response.
        self.patch(p,normals,19.2*q,400.+25.*s,1.06+.135*np.cos(23*q+3*s),True)
        if not self.near:
            return
        for i in range(228):
            u = np.linspace(0,1,7)
            angle = TAU*(i+rng.uniform(-.41,.41))/228.
            bend = .22*rng.uniform(-1.,1.)
            q = angle+(1.-u[:,None])*bend+np.array([-.01,.01])[None,:]
            a = TAU*((i%5)/5+rng.uniform(-.12,.12))
            s = (a+u*rng.uniform(1.17,1.76))[:,None]
            h = (-1.81+rng.uniform(2.56,4.2)*np.sin(PI*u)**.79)[:,None]
            p,normal = form(s,q,h)
            self.strips.append((p,normal,401.+q*23.,u[:,None]*26.-104.,rng.uniform(1.17,1.43)))


# The narrow guides are embedded at the *end* of the same mesh that
# supplies the solid locks. The fallback renderer can still draw ribbons.
# Near and far levels consume the identical guide layout and random draws.
class Locks(Groom):
    def __init__(self, scalp, near, alternate):
        super().__init__(scalp,near)
        self.alternate = alternate
        self.short = not scalp.female and not alternate
        self.bob = scalp.female and alternate
        self.tied = scalp.female and not self.bob
        self.skin.gather = self.tied
        self.skin.fringe = self.alternate
        self.skin.trim = not self.bob
        self.strips = []
        self.rnd = np.random.default_rng(1701 + int(scalp.female) + 17*alternate)

    def lock(self, line, normal, width, gain, quills=5, lift=1.4, droop=.3, bangs=False, veil=1., bound=False):
        """Sweep a rounded ribbon along a centreline in mm."""
        rng = self.rnd
        delta = np.gradient(line, axis=0)
        side = unit(np.cross(normal, delta))
        # Avoid reversing the strip where a small curl turns up.
        for row in range(1,len(line)):
            if np.dot(side[row],side[row-1]) < 0:
                side[row] *= -1
        t = np.linspace(0,1,len(line))
        root = .68+.46*np.sin(PI*t)
        tip = np.maximum(.018,1-t**2.05)**.94
        skirt = self.bob and droop>.5 and not bangs
        if skirt:
            # Keep a rounded section through the jaw, then let the last
            # few millimetres separate into individual fibres.
            tip = .15+.85*(1.-ramp((t-.696)/.304))
        span = width*root*tip
        midpoint = line - normal*(2.5*(1.-ramp(7.*t)))[:,None]
        widthwise = span[:,None]*side
        half = self.near
        s = np.linspace(-1,1,4 if half else 3)[None,:,None]
        inset = np.sin(t*PI)**.6
        roll = (.91+rng.uniform(-.3,.25))*np.sin(3*PI*t+rng.uniform(0,6.28))
        lift_profile = lift*inset[:,None]*normal
        face = midpoint[:,None,:]+widthwise[:,None,:]*s
        face += lift_profile[:,None,:]*(.98-1.2*s*s+roll[:,None,None]*s)
        # Keep the guide tails varied and individually tapered. The
        # centreline is shared, including at the point where it leaves
        # the scalp and where the individual filaments become visible.
        if bangs or droop > .5:
            # End the solid part under the fringe. Only fibres extend
            # across the brow. Use the same break at both distances.
            length = (.748+.151*rng.random()) if bangs else (.861+.068*rng.random())
            if skirt:
                length = .583+.367*length
            target = t*length*veil*18.
            ix = np.minimum(target.astype(int),17)
            face = face[ix]+(face[ix+1]-face[ix])*(target-ix)[:,None,None]
            cap = (1-t**(9 if skirt else 2))**.82
            mid = midpoint+.98*lift_profile
            axis = (mid[ix]+(mid[ix+1]-mid[ix])*(target-ix)[:,None])[:,None,:]
            face = axis+(face-axis)*(.06+.94*cap)[:,None,None]
        if bound:
            # Sink the opaque carrier under the hairs where they
            # meet the skin, and arc to the chignon without a ledge.
            face -= normal[:,None,:]*(3.31+6.03*(1.-ramp(t*4.42)))[:,None,None]
        u0 = rng.uniform(-180,180)
        take = slice(None,None,1 if half else 3)
        brightness = gain*(.874+.219*(1.-s[...,0]**2))*(1.0+.122*t[:,None])
        self.patch(face[take],normal[take,None,:],u0+s[...,0]*width,
                   -72+49*t[take,None],brightness[take])
        for j in range(quills):
            a = (2*(j+rng.random())/quills-1)
            u = np.linspace(0,1,7)
            shift = rng.uniform(-.10,.10)+rng.uniform(-.19,.19)*u
            r = a+shift+.066*np.cos(7*u+rng.random()*6.)
            h = slice(None,None,3)
            root = midpoint[h]+widthwise[h]*r[:,None]
            root += lift_profile[h]*(1.14-1.16*r*r+roll[h]*r)[:,None]
            if bound:
                root += normal[h]*(-.29+.13*np.exp(-((u-.277)/.213)**2))[:,None]
            extension = rng.uniform(.41,2.11)*width
            rattle = rng.uniform(-1.07,1.064)
            spread = side[h]*rattle - np.array([0.,droop,0.])
            if skirt:
                extension *= .53
                spread *= .73
            if bound:
                # Give adjacent stems different approach angles.
                root -= normal[h]*(ramp(1.-u*3.57)*1.51+(.42+.73*abs(a))*np.maximum(0,1.-u*2.9))[:,None]
            root += (u**2)[:,None]*(.56*unit(delta[h])+spread)*extension
            root += normal[h]*(rng.uniform(.1,.94)+rng.uniform(.66,2.26)*u)[:,None]
            root += (0.6*inset[h])[:,None]*side[h]*np.sin(u*6.+a)[:,None]
            diameter = (.27+.69*np.sin(PI*u)**.74)*min(.59,width/quills*.673)
            if (self.tied or self.short) and veil < .71:
                diameter *= .71
            if bangs and veil == 1.:
                # Some of the fibres leave each vane above its tip.
                # Vary both the length and the direction of their exit.
                lean = np.sin(j*5.38+u0*2.18)
                wispy = np.cos(j*1.84+u0*.83)
                clip = ramp((u-.36)/.64)
                clip2 = ramp((u-.24)/.75)
                fan = .592 if self.bob else .914
                breadth = 4.42+2.91*np.sin(u0*1.113)
                root += (fan*clip2*(a*breadth+lean*2.31))[:,None]*side[h]
                root += (fan*clip*(.8+5.38*wispy+2.5*lean))[:,None]*unit(delta[h])
                root += (fan*clip*(3.56+1.47*lean))[:,None]*normal[h]
                diameter *= .93
            bar = diameter[:,None]*side[h]
            p = np.stack([root-bar,root+bar],axis=1)
            # The U island below -0.287 m identifies swept guides in lashMS.
            self.strips.append((p,normal[h,None,:],u0+a*width+np.array([-.2,.2])-(508 if bound else 0),
                                u[:,None]*26.-104.,gain*rng.uniform(1.01,1.55)))

    def crown(self):
        # Overlapping sections radiate from a whorl near the crown.
        skin,rng = self.skin,self.rnd
        t = np.linspace(0,1,19)
        v = t*(1.5-.5*t)
        curl = np.sin(PI*t)
        rings = (44,47,38) if self.short else (42,40,32)
        for layer,num in enumerate(rings):
            for i in range(num):
                a = (i+rng.random()*.64)*TAU/num-PI
                rear = np.clip(-np.cos(a),0,1)
                s = np.tanh(4*(a-skin.part))
                low = skin.line(a)+.096
                if layer==0:
                    end = min(1.21,low+rng.uniform(.42,.87))
                elif layer==1:
                    end = low+rng.uniform(.065,.42)
                else:
                    end = low+rng.uniform(.012,.25)+(abs(a)<1.14)*.094
                start = (1.548,1.25,.861)[layer]+rng.uniform(-.092,.124)
                start = max(start,end+.39)
                drift = (.54,.41,.22)[layer]
                long = a-drift*(1-v)*s - .194*(1-t)*np.cos(a)*(.86+layer*.12)
                long += (.208*s+.132*np.cos(2*a)+rng.uniform(-.098,.098))*curl
                if self.short:
                    long += .132*curl*np.sin(5*t+3*a)
                if self.short and layer==2:
                    end -= rear*.127*(.71+.41*np.cos(13.*a))
                theta = start+(end-start)*v
                d = direction(long,theta)
                g = skin.volume(d)
                rise = ramp((theta-skin.line(long)+.06)*5)
                h = g*rise+rng.uniform(4.1,7.8)*curl
                h += (-3.4+3.1*t)+.4*curl*np.sin(5*t+a*6.)
                if self.short:
                    # Tousled locks rise off the bed and turn over at
                    # the tips, exposing overlapping layers in profile.
                    h += curl*rng.uniform(3.9,8.6)+t*t*rng.uniform(2.1,7.8)
                    h += 1.82*np.sin(9*t+3*a)*t*t
                    h -= rear*(.48+2.42*curl+2.19*t*t)
                    h += (.33+2.41*rear)*np.sin(8.19*a+1.721*layer)*t
                    h -= 5.61*ramp(t*3.)*ramp((theta-.83)*2.43)
                    h -= rear*t*t*4.81
                    h -= ramp((theta-.768)*2.1)*(1.94*curl+5.2*t)+.71*curl
                else:
                    h += 1.84*curl*rear + t*t*rng.uniform(.51,2.7)
                    if skin.female:
                        h -= 5.3*ramp((theta-.69)*3.6)
                p = skin.scalp(d,h)
                # Comb the top layer from the part back towards
                # the ear, where it overlaps the shorter hair below.
                band = ramp((abs(a)-.768)/.58)*ramp((2.112-abs(a))/.481)
                if not skin.female and layer and band > 0:
                    splay = np.sign(a)
                    pth = a - splay*(.727-.169*layer)*(1-v)
                    pth += splay*(.028*layer*curl+.071*v-.061*np.sin(t*5+a))
                    low = .563-.159*layer+.023*np.cos(a*17.+layer)
                    lat = start+(low-start)*(.78*t+.22*ramp(t))
                    longArc = direction(pth,lat)
                    q = skin.scalp(longArc,skin.volume(longArc)*.89+2.8*t+curl*(8.+3.37*np.cos(a*26.)))
                    d = unit(d+(longArc-d)*band)
                    p += (q-p)*band
                self.lock(p,d,rng.uniform(3.84,9.7),rng.uniform(.86,1.23),
                          6 if self.short else 5,rng.uniform(1.25,2.6))

    def fan(self, edges):
        # The same section of the hairline covers a much wider arc as
        # it rises over the temples. Fill the spaces between bundles at
        # each height, including the turns around the back of the ear.
        spans = list(zip(edges[:-1],edges[1:]))
        center = np.stack([np.mean([r[0] for r in self.strips[a:b]],axis=(0,2))
                           for a,b in spans])
        inward = np.stack([np.mean([r[1] for r in self.strips[a:b]],axis=0)
                           for a,b in spans])
        axis = np.arange(7)[:,None]/6
        blend = .041+.928*ramp(axis*6)*ramp((1.-axis)*3.8)
        for j,(start,end) in enumerate(spans):
            for k in range(start,end):
                s = 1.-(k-start+.5)/(end-start)
                prev,nxt = .5*(1-s)**2,.5*s**2
                lo,hi = (j-1)%len(spans),(j+1)%len(spans)
                p,n,u,v,color = self.strips[k]
                offset = (center[lo]-center[j])*prev+(center[hi]-center[j])*nxt
                normal = (inward[lo]-inward[j])*prev+(inward[hi]-inward[j])*nxt
                pos = p+(offset*blend)[:,None]
                self.strips[k] = (pos,unit(n+normal*blend[:,None]),u,v,color)

    def gathered(self):
        # Run all the way from the hairline to the base of the knot.
        # The shortest arc travels above the crown in front, around
        # either side at the temples and upwards from the nape.
        skin,rng = self.skin,self.rnd
        t = np.linspace(0,1,19)
        wave = np.sin(PI*t)
        edges = [len(self.strips)]
        for i in range(149):
            a = -PI+TAU*(i+rng.uniform(.18,.82))/149
            root = direction(a,skin.line(a)+rng.uniform(-.009,.012))
            end = direction(PI+.054+rng.uniform(-.011,.015),.285+rng.uniform(-.016,.019))
            angle = np.arccos(np.clip(root@end,-1,1))
            s = t + (.009*np.cos(31.*a)+.020*np.cos(8.*a))*wave
            # Spend more stations just above the face. They catch
            # the turn at the roots before the long arc starts.
            s = s**(1.+.36*ramp((angle-.9)*.929))
            ray = unit(np.outer(np.sin((1.-s)*angle),root)+np.outer(np.sin(s*angle),end))
            # Lift the arc around the helix. At the nape the locks
            # extend laterally to approach the knot from underneath.
            shoulder = np.exp(-((abs(a)-1.218)/.472)**2)
            crest = np.exp(-((a+.02)/.484)**2)
            behind = ramp((abs(a)-1.83)*.87)
            bow = np.array([-.067*crest+.079*behind*np.sin(a), .17*shoulder-.18*behind,.0])
            d = unit(ray+np.sin(PI*s)[:,None]*bow)
            # Measured along the arc, so a lock at the brow and a
            # shorter one at the nape emerge at the same angle.
            rise = ramp(s*angle*4.73)
            r = (skin.volume(d)-1.51)*rise-2.24*(1.-rise)
            r += np.sin(PI*s)*(rng.uniform(.74,1.46)+.534*np.cos(13*a))+3.19*s*s
            p = skin.scalp(d,r)
            self.lock(p,d,rng.uniform(1.83,2.94),rng.uniform(.913,1.128),
                      9 if i < 12 or i >= 137 else 10,rng.uniform(.39,.86),.039,bound=True)

            edges.append(len(self.strips))
        self.fan(edges)

    def swept(self):
        skin,rng = self.skin,self.rnd
        t = np.linspace(0,1,19)
        wave = np.sin(PI*t)
        # Three satellite groups per side with their own turn and
        # length. Each follows the curvature of the forehead.
        for side in (-1,1):
            for sector in range(3):
                for i in range(3):
                    slide = rng.uniform(-.066,.063)+.022*i
                    start = -.115 + side*(.085+.143*sector+slide)
                    end = side*(.362+.197*sector+.112*side+slide*2.16)
                    lat0 = .775+.038*sector + rng.uniform(-.012,.067)
                    lat1 = .28+.051*sector-.04*side+rng.uniform(-.089,.174)
                    lon = start+(end-start)*t**1.54-.112*side*wave+.023*i*wave
                    lon -= side*(.028+.037*i)*np.sin(t*4.46)*t
                    lat = lat0*(1.-t)+lat1*t-.116*np.sin(t*PI)*t
                    d = direction(lon,lat)
                    r = 2.04+4.71*wave+2.75*np.sin(8.*t+1.13*sector)*t
                    r += (.86*sector+.44*i)*t - 5.8*(1.-ramp(t*4.28))
                    p = skin.scalp(d,r)
                    self.lock(p,d,rng.uniform(.12,.334),rng.uniform(1.,1.51),
                              3,.347,.31,True,veil=.523)

    def temples(self):
        skin,rng = self.skin,self.rnd
        t = np.linspace(0,1,19)
        ease = ramp((t-.24)/.46)
        for side in (-1,1):
            for i in range(12):
                # Swept over the ear, with several short, curved
                # flyaways near the hairline.
                f = (i+rng.random())/12
                a = side*(.837+.354*f-.054*side)
                lat = skin.line(a) + .087-.035*f
                lon = a+side*t*(.90+.454*f)
                theta = (.47+.12*f)*t + lat*(1.-t)
                theta += .038*np.sin(t*PI)*(1.-f)
                d = direction(lon,theta)
                r = skin.volume(d)*ramp(t*6.)-.73-5.2*np.cos(4.4*t+f)
                r += 2.26*np.sin(9.*t+f)*np.sin(PI*t)
                self.lock(skin.scalp(d,r),d,rng.uniform(.41,1.56),
                          rng.uniform(.93,1.24),7,.51,.15,True,veil=.84)
            for i in range(4):
                # A loose pair curls past the zygoma and stops short
                # of the neck. The other pair traces the sideburn.
                short = i > 1
                a = (1.097 if short else .97) + rng.uniform(-.054,.064)
                lat = .53-.84*t
                d = direction(side*a,lat)
                p = skin.scalp(d,skin.volume(d)+np.sin(PI*t)*3.-3.)
                path = 9.*t+.51*i+side*.341
                y = 47.-(66.+i*5. if short else 112.+8*i+7*side)*t
                end = np.stack((side*(74.1+(1.4 if short else 4.15)*np.cos(path)+.96*i),
                                y, -24.-4.36*i+6.9*np.sin(path-.362)-17.9*t),axis=-1)
                p += (end-p)*ease[:,None]
                self.lock(p,d,rng.uniform(.196,.47),rng.uniform(.99,1.45),
                          2,.32,.28,True,veil=.31)

    def forelock(self):
        # Parting to eyebrow. Move the tips to a separate length field
        # rather than trimming all bundles along one horizontal plane.
        skin,rng = self.skin,self.rnd
        t = np.linspace(0,1,19)
        wave = np.sin(t*PI)
        count = 63 if self.short or self.bob else 53
        for i in range(count):
            u = ((i+rng.random()*.87)/count)*2-1
            a = skin.part*.37+1.057*u
            lobe = .5*np.sin(12*u+.74)+.5*np.cos(7*u+.58)
            if self.bob:
                # Soft curved fringe with longer side pieces over the cheek.
                crease = np.tanh((u+.041)*5)
                group = np.sin(19.*u-.16)+.53*np.sin(38.*u+1.22)
                end = .147+.023*lobe-.207*abs(u)**4+rng.uniform(-.026,.033)
                end += .034*np.exp(-((u-.03)/.21)**2)
                root = .147+.617*u
                bend = .061*crease+.013*group-.076
                a += .016*group
            else:
                v,s = abs(u),np.sign(u)
                split = rng.random()-.5
            start = .879+.098*abs(u)+rng.uniform(-.071,.24)
            # Use an unbroken arc through the crown. A lightly swept
            # fringe falls in groups of unequal length. Neighbouring
            # fine hairs each come to rest at a different station.
            flip = rng.uniform(-.092,.136)
            touch = np.sin(i*2.913+.16)
            noise = np.cos(i*1.712+.98)
            drift = np.sin(9.1*u+.67)
            if not self.bob:
                gate = ramp((t-.28)/.72)
                curl = np.sin(PI*t)*t
                fibre = touch+.49*noise+.41*flip+.41*split
                if self.short:
                    divide = np.tanh((u+.159)*5.19)
                    a = 1.132*u-.031+.012*divide-.033*drift
                    root = -.161+.351*u+.064*divide
                    end = .083-.027*drift+.057*abs(u)**3
                    end += .024*np.cos(6.4*u)+.059*fibre+.011
                    end += .016*np.sin(16.42*u+.505)+.06*np.exp(-((u+.06)/.21)**2)
                    lon = root+(a-root)*(.81*t+.19*ramp(t))+.086*curl*divide
                    lon += .017*wave+.045*curl*drift+.058*gate*fibre
                    lon += .031*wave*touch-.027*(.46+noise)*t**4
                else:
                    fly = .5+.5*touch
                    a = -.069+.922*u+.158*s+.025*np.cos(u*8.52)
                    root = -.116+.478*u
                    start += .039+.109*v+.035*fly
                    lon = root+(a-root)*(.721*t+.279*ramp(t))
                    lon += s*(.037*wave-.069*curl+.034*np.sin(u*12)*t)
                    lon += (.044*fibre+.52*flip)*gate+.033*wave*noise
                    lon -= s*(-.036+.028*drift)*t**4+.011*t
                    lon += (.043*noise-.038)*wave*np.exp(-((u+.161)/.27)**2)
                    lon += .038*noise*gate
                    end = .016+.031*np.sin(8.51*u)+.062*fibre-.034*v*v
                    end += .024*np.exp(-((u+.041)/.21)**2)
                end = np.clip(end,-.091,.274)
            else:
                lon = root+(a-root)*t + wave*(bend+.045*np.sin(t*5+u*6))
                lon += flip*t**3
                tip = np.clip((t-.58)/.42,0,1)
                lon += tip**2*(crease*.043-.027+.025*lobe)
                lon += (.016*np.cos(12*u-.42)+.063+.021*np.sin(21*u+1.4))*ramp(t)
                lon -= .067*np.exp(-((u-.14)/.31)**2)*wave
            theta = start+(end-start)*(.737*t+.263*ramp(t))
            d = direction(lon,theta)
            rise = ramp((theta-skin.line(lon)+.036)*6.)
            thick = self.short or self.bob
            arch = rng.uniform(8.,16.8) if thick else rng.uniform(6.8,12.2)
            h = skin.volume(d)*(.56+.44*rise if thick else rise)
            h += -3.1+arch*wave+t*rng.uniform(3.7,6.5)
            h += (1.44+1.16*lobe)*np.sin(2*PI*t+1.32)*t
            if not self.bob:
                # Project over the brow and spare a few light tips
                # between solid sweeps. Preserve the root at the scalp.
                h = (h-3.)*.79+4.74+wave*(3.9*noise+3.81*np.sin(u*12.7))
                h += (1.12+1.36*touch)*wave+1.1*np.sin(5*t+3*noise)
                h -= 4.*ramp(1.-t*1.94)
                if not self.short:
                    h += 1.84+1.71*np.cos(9*u)
                    h -= 5.32*np.exp(-((lon+.113)/.218)**2)*ramp((theta-.389)/.542)
            else:
                h *= .853
                h += 1.96*wave*np.cos(5.1*u+.84)
            p = skin.scalp(d,h)
            width = rng.uniform(2.26,5.8) if thick else rng.uniform(1.82,5.2)
            if self.bob:
                width *= .652+.205*ramp((abs(u)-.48)*2.47)
            else:
                soft = gaussian_filter1d(p,1.42,axis=0,mode='nearest')
                p += ramp(6.*t)[:,None]*ramp(6.*(1.-t))[:,None]*(soft-p)
                width *= (.59 if self.short else .625)*(.923+.252*noise)
            self.lock(p,d,width,
                      rng.uniform(.96,1.45),16 if thick else 14,1.077,.21,True)

    def hem(self):
        # The short styles taper in front of each ear.
        skin,rng = self.skin,self.rnd
        t = np.linspace(0,1,19)
        for side in (-1,1):
            for i in range(12):
                phase = rng.random()
                edge = side*(1.062+.18*(i+phase)/12)
                end = -.093-.048*np.cos(2.81*i+phase)
                lat = rng.uniform(.61,.912)*(1.-t)+(end+rng.uniform(-.065,.153))*t
                a = edge - (.071+.048*phase)*side*np.sin(t*PI)
                a += side*t*t*(.052*np.sin(7*t+1.+phase)-.026)
                d = direction(a,lat)
                h = skin.volume(d)*ramp((lat-skin.line(a)+.084)*6.)
                h += 3.2*np.sin(t*PI)-3.73+t*5.79
                p = skin.scalp(d,h)
                # Below the sweep, let wisps end in front of the
                # ear and follow the curve over its upper edge.
                bias = ramp((i-2)/6)
                splay = (i+phase)/12
                longArc = side*(.74+.261*splay+.071*np.cos(phase*4.)
                                +t*(.257+.55*splay)-.084*np.sin(t*4+phase))
                endAt = .201+.096*splay+.028*np.sin(i*2.44+phase)
                height = (.758+.318*phase)*(1.-t)+endAt*t
                n = direction(longArc,height)
                length = skin.volume(n)*.82+1.84+t*t*1.42+6.7*np.sin(t*PI)
                q = skin.scalp(n,length)
                d = unit(d+(n-d)*bias)
                p += (q-p)*bias
                # Angle the temple tuft forwards below the brow. Block
                # in the narrow gap before the very short sideburn.
                temple = ramp((6.-i)/4)
                flow = .651+.293*splay+.082*np.cos(i+3.726)
                outward = .553*t-.066*np.sin(PI*t)
                fall = direction(side*(flow+outward),
                                 (.971+.38*phase)*(1.-t)+(-.066+.18*phase)*t)
                q = skin.scalp(fall,skin.volume(fall)*.68+3.41*t+5.81*np.sin(PI*t))
                p += (q-p)*temple
                p[:,0] += side*(.92+.74*np.cos(phase*7))*ramp(3.*t-1.2)*temple
                d = unit(d+(fall-d)*temple)
                self.lock(p,d,rng.uniform(.257,.847)*(1.081+1.941*bias+1.311*temple),
                          rng.uniform(.94,1.31),12,.316,.15,True,veil=.589+.08*bias)

    @staticmethod
    def pinna(p):
        # A lock falling down the side of a bob passes around the
        # ear. Its rim may stand farther out than the smooth scalp,
        # especially where the lower helix curls away from the skull.
        x,y,z = np.moveaxis(p,-1,0)
        h = np.abs(x)
        span = (ramp((y+69)/38)*ramp((54-y)/37)*
                ramp((z+125)/35)*ramp((-z-33)/29))
        limit = 90.05-.0018*(y+4)**2-.0054*(z+80)**2
        shift = span*ramp((h-44)/23)*np.logaddexp(0,(limit-h)*.33)/.33
        p[...,0] += np.sign(x)*shift
        return p

    def wrap_chin(self,p,angle):
        # The hair does not stop at the widest part of the head.
        # Sweep the ends under the ear and forward around the mandible.
        front = ramp((np.cos(angle)+.76)/1.247)
        side = np.sin(angle)
        level = np.clip((-p[...,1]-6)/109,0.,1.14)
        inside = level**2
        p[...,0] += (3.*np.sin(PI*level)-inside*(13.+11.9*front))*side
        p[...,2] += (13.*level+13.*level**2)*front+inside*4.6
        p[...,1] += 9.65*inside
        return self.pinna(p)

    @staticmethod
    def frame(p, angle, lining=False, phase=0.):
        # Let a few pieces fall in front of each ear. The front passes
        # the cheek before swinging back to the inward roll at the jaw.
        # This is separate from the radial clearance around the pinna.
        x, y, z = np.moveaxis(p, -1, 0)
        sign = np.sign(x)
        arc = abs(np.arctan2(np.sin(angle), np.cos(angle)))
        left = np.maximum(-sign, 0.)
        face = ramp((1.346-arc)/(.243 if lining else .303))
        arc0 = 1.103 if lining else 1.026
        row = (arc-arc0)/.048
        loose = np.sin(13.*arc+1.72+left*.61)
        movement = 0. if lining else np.cos(2.49*row + left)*2.8 + 1.43*phase
        along = ramp((63.-y)/73.)
        approach = np.exp(-((y+19.)/47.)**2)
        jaw = ramp((-y-36.)/53.)
        wave = 1.76*np.sin(y/21.-.73+left*.81)*loose
        targetX = 61.88+3.83*row+3.55*approach-8.28*jaw+wave+movement
        targetZ = -5.53-4.57*row + 5.1*jaw + 2.65*left - .532*movement
        if lining:
            targetX -= 2.81
            targetZ += 1.13
        scale = face*along*ramp((z+65.)/26.)
        x += sign*(targetX-abs(x))*scale
        z += (targetZ-z)*scale
        y += (6.32*loose+1.24*movement+1.91*left)*scale*jaw
        return p

    def tail(self):
        # Curved layers down to the nape with a tucked lower edge.
        # The lateral clearance accounts for the pinna, excluded by
        # the radial fit. Keep the ends above the shoulder line.
        rng,skin=self.rnd,self.skin
        t = np.linspace(0,1,19)
        # Fill the shadow under the longer layers. This shorter, darker
        # veil runs continuously behind the ears, well inside the loose tips.
        theta=np.linspace(1.103,TAU-1.103,109 if self.near else 51)[None,:]
        u = t[:,None]
        low = -.69+.036*np.cos(12*theta)
        d = direction(theta,1.01+(low-1.01)*u)
        a = direction(theta,.122)
        hem = skin.scalp(a,6.6+np.cos(13*theta)+.56*np.sin(36*theta))
        p = skin.scalp(d,skin.volume(d)-3.7)
        l = ramp((u-.25)/.52)
        p[...,0] += l*(hem[...,0]-p[...,0]-2*u**6*np.sin(theta))
        p[...,2] += l*(hem[...,2]-p[...,2]+3*u**6)
        p[...,1] += (-79-16*ramp((np.cos(theta)+.76)/1.247)+2.8*np.sin(8*theta)+3.8*np.sin(42*theta)-p[...,1])*u**2
        self.patch(self.frame(self.wrap_chin(p,theta),theta,True),d,70*theta,-71+48*u,.778+.097*np.cos(theta*33))
        for i in range(87):
            a=1.026+(TAU-2.052)*(i+.5+rng.uniform(-.46,.46))/87
            side = np.sin(a)
            phase = rng.uniform(-1.,1.)
            lon = a - .204*side*(1.-t)+.149*np.sin(a*2+1.1)*t**2
            lat = (1.282+rng.uniform(-.24,.153))*(1.-t)-.95*t
            d = direction(lon,lat)
            h = skin.volume(d)+12.5*np.sin(PI*t)*(.82+.29*phase)+4.*t-3.
            p = skin.scalp(d,h)
            base = direction(a+.082*side,.156)
            edge = skin.scalp(base[None],np.array([12.4+phase*4.15]))[0]
            flare = ramp((t-.29)/.48)
            roll = ramp((t-.541)/.459)
            p[:,0]+=(edge[0]-p[:,0]-side*11.2*roll+4*phase*roll)*flare
            p[:,2]+=(edge[2]-p[:,2]+8*roll+5*np.cos(4*a))*flare
            p[:,1]+=(-94+rng.uniform(-3.8,4.8)-12.*ramp((np.cos(a)+.76)/1.247)-p[:,1])*t**3
            n = unit(d+np.array([0,1,0])*(np.maximum(-lat,0)*.79)[:,None])
            self.lock(self.frame(self.wrap_chin(p,a),a,phase=phase),n,rng.uniform(5.4,9.75),rng.uniform(1.03,1.38),10,1.38,.79)
            # Keep the mass behind the cheek. Comb a subset of the
            # strands forward from the temple, tapering into the air.
            edge = min(i,86-i)
            if edge < 5:
                left = i>43
                sign = -1. if left else 1.
                strand = np.linspace(0.,1.,7)
                for j in range(4):
                    tress = 2.7*edge+.76*j+left*.51
                    hair = self.strips[-10+2*j][0]
                    root = hair.mean(axis=1)
                    start = root[0]
                    axis = unit(hair[:,1]-root)
                    key = edge+(.3 if left else 0.)
                    x0 = 52.33+key*3.31+np.cos(tress)*2.51
                    z0 = 16.16-key*3.96+1.14*np.sin(tress)
                    end = -43.-11.81*edge+7.63*np.sin(2.38*tress)+8.21*left
                    t0 = strand
                    flight = np.sin(PI*t0)
                    lift = -.82*np.cos(4.77*t0+.63*key)+.37*np.sin(tress)
                    x = x0+4.13*flight+2.11*lift-1.8*t0+1.73*np.sin(6.*t0+.41*edge)
                    y = start[1]+(end-start[1])*(.81*t0+.19*ramp(t0))
                    z = z0-1.14*t0+1.8*np.sin(tress)+2.*np.sin(t0*5.72+1.16*key)
                    gain = ramp((t0-.058)/.49)
                    target = np.stack([sign*x,y,z],axis=1)
                    pos = root+(target-root)*gain[:,None]
                    width = .136+.253*flight
                    hair[:,0] = pos-axis*width[:,None]
                    hair[:,1] = pos+axis*width[:,None]

    def build(self, name):
        self.cap()
        if self.tied:
            self.knot()
            self.gathered()
            self.swept()
            self.temples()
        else:
            self.crown()
            self.forelock()
            if self.bob:
                self.tail()
            else:
                self.hem()
        if self.near:
            tail = len(self.indices)
            self.nape()
            self.roots(584)
            self.tendrils(146)
            for args in self.strips:
                self.patch(*args)
            for patch,verts in zip(self.indices[tail:],self.vertices[tail:]):
                assert len(verts)==14 and len(patch)==12
                assert np.all((verts[:,-1]>-.125)&(verts[:,-1]<-.075))
        v = np.concatenate(self.vertices).astype('<f4')
        i = np.concatenate(self.indices).astype('<u4')
        assert i.max()<len(v) and v.shape[1]==12
        dst = ASSETS / (name+('Spring' if not self.alternate else 'Comb')+('' if self.near else 'Low')+'.mesh')
        dst.write_bytes(struct.pack('<II',len(v),i.size)+v.tobytes()+i.tobytes())
        print(dst.name,len(v),'vertices',len(i),'triangles',len(self.strips),'silk tufts')


if __name__=='__main__':
    for label in ('male','female'):
        scalp = Scalp(label)
        for variant in (False, True):
            for close in (False,True):
                Locks(scalp,close,variant).build(label)
