"""Build the portrait relief over the redistributable MPFB head.

Run from the repository root with python3 Art/planes.py after human.py.
Do not run on the posed vertices. The immutable ink chart and all seven
expression channels use the original index order. No photo or scan is input.
Coordinates in this file are millimetres relative to the ocular centres.
"""
from pathlib import Path
import numpy as np


def ramp(a, b, x):
    u = np.clip((x-a)/(b-a), 0., 1.)
    return u*u*(3.-2.*u)


def hill(x, width):
    return np.exp(-np.square(x/width))


def auricle(p, f):
    # Lift the upper helix towards the brow. Roll the lobe inwards
    # and leave a narrower attachment below the concha. Preserve the
    # thin shell by carrying both faces with the same field.
    x = abs(p[:, 0])+(3. if f else 0.)
    y = p[:, 1]+(1. if f else 0.)
    s = (p[:, 2]+(73. if f else 84.))/(.915 if f else 1.)
    scale = .917 if f else 1.
    h = (y+20.)/scale
    skin = (ramp(53., 67., x)*ramp(43., 19., abs(s-3.))
            *ramp(64., 23., h)*ramp(-59., -27., h))
    ear = ramp(66., 81., x)*ramp(29., 15., abs(s-3.))
    lobe = hill(h+22., 9.6)*hill(s-5., 10.)
    border = hill(h+29.6, 4.9)*hill(s-10., 9.9)
    root = hill(h+5., 16.)*hill(s-16., 5.)
    rim = hill(h-14., 11.)*hill(s+8.5, 5.)
    # The antihelix forks into a rounded upper and a pointed lower limb.
    bend = -.96+.014*(h-1.2)**2
    ridge = hill(s-bend, 3.2)*hill(h-3.5, 12.)
    cut = hill(s-bend+3.67, 2.24)*hill(h-.4, 12.4)
    tragus = hill(s-13.4, 3.12)*hill(h+5.57, 4.14)
    neck = hill(h+13.9, 2.8)*hill(s-10.7, 3.85)
    swell = hill(h+11.48-.17*s, 3.46)*hill(s-6., 3.)
    fold = hill(h-5.83-.17*s, 2.69)*hill(s-4., 6.1)
    bowl = hill(h-2.33-.17*s, 2.32)*hill(s-6., 5.3)
    radial = ((1.16 if f else 2.06) + 1.06*rim - (3.32 if f else 2.35)*lobe
              - 2.3*border+1.06*ridge-1.23*cut+1.49*swell-.76*neck)
    width = (radial*ear+1.88*tragus+.74*fold-.62*bowl+.37*root)
    lift = (6.92 if f else 7.5)+.168*h
    lift += 1.36*border + 1.12*lobe - 2.24*hill(h+26., 7.5)*hill(s-5., 6.2)
    back = (.08-.116*h-.067*(s-3.)-.63*rim-1.56*lobe+.96*border)*ear
    back += .74*tragus-.85*neck+1.12*swell
    return np.stack((np.sign(p[:, 0])*width, lift, back), 1)*(skin*scale)[:, None]


def shape(p, f):
    # The two meshes share a topology in the central mask, but their lip
    # commissures, orbits and angles of the mandible are at different levels.
    sign = np.sign(p[:, 0])
    x = abs(p[:, 0])
    y, z = p[:, 1], p[:, 2]
    front = ramp(-44., 7., z)
    down = -y * (1.087 if f else 1.)
    face = ramp(-97., -39., z)*ramp(136., 119., -y)
    def lobe(a, b, w, h):
        return hill(x-a, w)*hill(down-b, h)

    # Break up the flat side wall between the malar eminence and the angle
    # of the jaw. A thicker pad overlies a narrowing arch, with a shallow
    # indentation on the lower edge of the cheekbone.
    arch = lobe(49., 31., 17., 20.)
    pad = lobe(32., 41., 14.5, 18.)
    hollow = lobe(47., 62.-.19*(x-41.), 14., 17.)
    ramus = hill(z+45., 31.)*hill(down-63., 29.)
    jowl = lobe(47., 83., 18., 26.)*hill(z+10., 39.)
    angle = lobe(59., 74., 13., 21.)*hill(z+43., 32.)
    width = (1.02*arch+1.08*pad - (.26 if f else .83)*hollow)*face
    width += ramp(23., 48., x)*(.97*ramus + (4.53 if f else 1.69)*jowl - 1.45*angle)
    lift = .91*arch - .56*pad + 1.92*angle
    depth = (2.63*pad + 1.76*arch - 1.05*hollow)*face
    depth += .9*jowl
    # Roll the mandible into the chin and soften the horizontal shelf
    # below the lower lip. The low strip next to the neck stays fixed.
    chin = down-105.
    drape = ramp(127., 110., down)
    width += (4.36 if f else 1.93)*hill(x-34., 20.)*hill(chin+2., 24.)*ramp(-76., -4., z)
    depth += (2.33 if f else 2.66)*lobe(0., 105., 26., 12.)*drape*front
    depth += (2.3 if f else 1.6)*lobe(39., 81., 13., 22.)*ramp(-43., -6., z)
    depth -= (.71*lobe(0., 93.2, 20.3, 4.3)+.38*lobe(14., 93., 7., 7.))*front
    lift += -1.54*lobe(0., 115., 26., 9.)*front

    # The bridge leaves the glabella between the sockets rather than
    # starting at the tip. Keep both eyelid margins on the globe.
    inner = ramp(19., 11., x)
    fold = lobe(14., 14., 5., 7.)
    nasal = ramp(0., 12., z)
    archway = lobe(0., 2., 7., 15.)*inner
    bridge = lobe(0., 20., 6.2, 14.)*inner
    depth += nasal*((.64 if f else .88)*archway+1.06*bridge-.58*fold)
    depth -= .89*lobe(8.6, 25., 4.7, 14.)*nasal
    width += (.47*archway-.67*lobe(7.8, 23., 4., 13.))*nasal
    # A pair of alar domes, a flattened interdomal trough and a curved
    # supratip break, then the crease where the ala turns into the cheek.
    n = y+(37.9 if f else 40.6)
    domes = hill(x-3.15, 4.16)*hill(n, 5.3)
    break_line = hill(x, 6.7)*hill(n-8.1, 3.8)
    ala = hill(x-14., 4.2)*hill(n+2.67, 5.3)
    crease = hill(x-18.+.055*(n+2.)**2, 2.14)*hill(n+3., 6.2)
    cavity = hill(n+6.-.076*(x-10.), 3.6)*hill(x-10., 6.3)
    tip = hill(x, 9.3)*hill(n, 7.1)
    wing = hill(x-15., 7.2)*hill(n+2.57, 9.)
    nose = ramp(5., 19., z)
    depth += nose*(.74*domes+(.31 if f else .36)*tip-.51*break_line
                   +.52*ala-1.11*crease-.44*cavity)
    width += nose*((.46 if f else .77)*wing+.35*tip-.63*cavity)
    lift += nose*((.98 if f else 1.)*tip+.77*ala+.61*cavity)

    # Turn the mobile rim about the long axis of the alar opening.
    # Round the floor into the sill before the lip starts. Both sides
    # of the recess follow the same section; avoid a hard cut in albedo.
    outward = x-(9.01 if f else 9.87)
    wall = (y+(42.55 if f else 46.95))-.13*outward
    rim = hill(outward,5.8)*hill(wall,5.21)
    arch = z-(25.52 if f else 27.56)+.128*outward
    turn = (ramp(-3.81,2.79,arch)-.327)*ramp(-8.,-4.,arch)
    lift += (-.88 if f else 1.35)*rim*turn
    track = hill(arch-2.34,4.15)*rim
    depth += (.32 if f else -.18)*track

    # Roll the central strip into the rounded foot of the nose.
    collar = y+(45.31 if f else 49.86)
    neck = hill(collar,4.31)*hill(z-(27.69 if f else 29.76),4.57)
    lift += neck*(.32 if f else .66)*hill(x,3.37)
    width += neck*hill(x-2.83,2.22)*(.28 if f else .42)
    depth -= neck*.31*hill(x,4.41)

    # Curve of the nasolabial fold. Two different falloffs on the cheek
    # and the mouth side. Soften it before it reaches the corner of the lips.
    t = np.clip((down-43.)/35., 0., 1.)
    route = 17.+10.7*(1.-(1.-t)**1.83)
    channel = hill(down-55., 17.)*ramp(38., 48., down)
    depth += front*channel*(.88*hill(x-route-4.71, 6.32)-.65*hill(x-route, 2.5))

    # Round the transition through subnasale and into the upper lip.
    # The upper tubercle and the two lower mounds have different depths.
    l = y+(68.54 if f else 76.78)
    border = ramp(25., 11., x)
    labial = ramp(-7., 14., z)*ramp(30., 13., abs(l))
    crest = hill(l-9., 5.9)
    col = hill(x-(3.05+.216*(14.-l)), 1.8)
    gutter = hill(x, 2.7)
    relief = (.44*col-.24*gutter)*hill(l-14., 5.)
    upper = (2.89 if f else 2.38)*hill(x, 16.5)*crest
    # A central point dips into the lower lip. The notch either side
    # of it turns the slit upwards before dropping into each corner.
    bow = .49*hill(x-7.44, 5.21)-.19*hill(x, 4.44)-.23*hill(x-16.8, 4.84)
    lift += labial*bow*hill(l, 9.22)
    depth += labial*(.54*hill(x, 4.3)-.29*hill(x-7.3, 4.2))*hill(l-2.44, 3.1)
    depth += labial*hill(x-4.63, 2.15)*hill(l-8.2, 3.1)*.28
    lower = ((1.20 if f else .81)-.43*hill(x-6., 4.4))*hill(l+5., 6.9)*border
    depth += (relief-upper-lower+.42*lobe(1., 75., 6., 3.))*labial
    # Corners have a shallow dimple and rise gently towards the commissure.
    corner = (21. if f else 22.8)
    depth -= 1.17*hill(x-corner-1.75, 3.1)*hill(l-.5, 3.99)*labial
    lift += (.32*hill(x-corner, 5.03)+.11*hill(x, 5.0))*hill(l, 8.8)*labial
    lift -= 1.23*hill(l-9.3, 4.97)*border*labial
    width += (1.38 if f else 1.81)*hill(x-19., 11.4)*labial

    # All sculpting fields have compact support before the sides of the
    # neck. A zero slope at the centre keeps the commissures continuous.
    cap = face*ramp(77., 57., x)*ramp(47., 27., y)
    width *= ramp(0., 4.5, x)
    plane = np.stack((sign*width, lift, depth), axis=1)*cap[:, None]
    return plane+auricle(p, f)

def bake(name):
    data = Path('Assets', name+'.mesh').read_bytes()
    size = int.from_bytes(data[:4], 'little')
    verts = np.frombuffer(data, dtype='<f4', count=size*12, offset=8).reshape(-1, 12)
    tri = np.frombuffer(data, dtype='<u4', offset=8+48*size).reshape(-1, 3)
    v = verts[:, :3].astype(float)*1000.
    n = verts[:, 4:7].astype(float)
    f = name.startswith('female')
    delta = shape(v, f)
    # Transport the original normal by the inverse transpose of the local
    # warp. Preserve specular continuity between the high and low surfaces.
    h = .01
    g = np.stack([(shape(v+d, f)-shape(v-d, f))/(2.*h) for d in np.eye(3)*h], 1)
    J = g+np.eye(3)
    normal = np.linalg.solve(J, n[:, :, None])[:, :, 0]
    normal /= np.maximum(1.e-12, np.linalg.norm(normal, axis=1))[:, None]
    assert np.isfinite(normal).all() and np.linalg.det(J).min() > .15
    take = (np.max(abs(delta),axis=1)>.0005) | (np.max(abs(g),axis=(1,2))>.0005)
    rows = np.column_stack((np.arange(size), np.rint(delta*1000), np.rint(normal*32764)))[take]
    assert size < 32768 and abs(rows).max() < 32768
    target = Path('Assets', name+'.form')
    target.write_bytes(np.array([size, len(rows)], dtype='<i2').tobytes()+rows.astype('<i2').tobytes())
    print(name, len(rows), 'moved, max mm', np.round(np.max(abs(delta),axis=0), 3),
          'min local volume ratio', round(np.linalg.det(J).min(), 3))
    if name.endswith('Lids'):
        return
    # Also test the actual triangles, including the narrow turn inside
    # the nostrils. A positive Jacobian alone does not guarantee this.
    def area(vertices):
        a, b, c = vertices[tri].transpose(1, 0, 2)
        return np.cross(b-a, c-a)
    old = area(v)
    scaled = area(v+np.round(delta,3))
    a = (old*old).sum(1)
    ok = a>.000001
    ratios = (old*scaled).sum(1)[ok]/a[ok]
    print('min projected area', np.min(ratios), 'below zero', np.sum(ratios<0.))
    assert ratios.min() > .05


if __name__=='__main__':
    for sex in ('male', 'female'):
        for part in ('', 'Low', 'Lids'):
            bake(sex+part)
