"""Neutral head volumes and undercoat. Dog and cat share a solver and jaw
landmarks but the ears, stop, zygomatic arch and whisker pads are distinct.
Dimensions in metres in bind space before the game's allometry.
"""
import numpy as np
from common import smooth, mix


def head(cat, face):
    # The paired pads overlap at their roots and leave a channel under
    # the nose. The underside stays inside the drinking envelope.
    if cat:
        face(0, .024, -.013, (.113,.096,.109), .036)
        face(0,-.028,  .011, (.105,.077,.087), .031)
        face(0,-.017,  .089, (.023,.056,.040), .015,-.236)
        face(0,-.086,  .080, (.042,.028,.045), .014,-.15)
        face(0,-.095,  .103, (.031,.017,.027), .009)
    else:
        face(0, .020,-.015, (.115,.094,.113), .038)
        face(0,-.030, .014, (.115,.080,.091), .028)
        face(0,-.034, .113, (.038,.032,.067), .015,-.19)
        face(0,-.054, .123, (.051,.030,.064), .018,-.08)
        face(0,-.086, .106, (.048,.029,.065), .011,-.15)
        face(0,-.099, .138, (.036,.017,.034), .009)
    for s in (1,-1):
        if cat:
            face(s*.072,-.022,.036,(.048,.055,.062),.024,.08,-s*.37)
            face(s*.054,-.050,.057,(.050,.037,.051),.015,-.14,s*.16)
            face(s*.057, .019,.058,(.048,.025,.035),.025,.12,-s*.3)
            face(s*.024,-.060,.099,(.033,.031,.042),.009,-.07,-s*.29)
            face(s*.043, .001,.110,(.027,.021,.027),.010,0,-s*.2,subtract=True)
        else:
            # Broad ruff behind the arch, with a break over the jaw.
            face(s*.073,-.024,-.007,(.056,.067,.083),.038,.21,s*.33)
            face(s*.071,-.049,.029,(.050,.043,.066),.020,-.23,-s*.26)
            face(s*.060, .016,.054,(.044,.026,.036),.028,-.1,-s*.28)
            face(s*.038,-.057,.098,(.038,.037,.064),.017,-.17)
            face(s*.028,-.060,.139,(.034,.033,.046),.010,-.10,s*.10)
            face(s*.046, .000,.114,(.024,.018,.026),.017,0,-s*.25,subtract=True)


def ears(cat, grid, lo, step, head, primitives, left, right):
    # One continuous bowl from helix to tip. A subtractive ellipsoid can
    # cut through a thin ear and leave a notch. Here sections perpendicular
    # to the pinna's axis curve forward with a guaranteed inner thickness.
    low = np.maximum(0, np.floor((head+[-.180,.017,-.092]-lo)/step).astype(int))
    high = np.minimum(grid.shape, np.ceil((head+[.180,.224,.115]-lo)/step).astype(int))
    where = tuple(slice(a,b) for a,b in zip(low,high))
    x,y,z = (u*step+r-s for u,r,s in zip(np.ogrid[where],lo,head))
    u = np.clip((y-.066)/(.129 if cat else .126),0,1)
    axis = .076+(.043 if cat else .019)*u+.006*np.sin(u*2.9)
    # Tangent slopes across the root give a slight outward cant.
    width = .062*(1-u**1.68)+.004
    mid = -.028+.010*u+(.017 if cat else .026)*u*u
    across = (np.abs(x)-axis)/np.maximum(width,.011)
    q = np.clip(across,-1.2,1.2)
    spread = (.034 if cat else .031)*(1-u**1.6)
    mid = mid+spread*(q*q-.25*q)+.003*q*np.sin(7*u)
    bound = (np.abs(x)-axis)**2/width**2 + ((y-.082)/.058)**2*(y<.082)
    thick = (.015 if cat else .018)*(1-.58*u)+.003*q*q
    # Round the top so the tips retain a little volume in profile.
    top = .195 if cat else .192
    cap = (np.maximum(0,y-top)/.008)**2
    field = (np.sqrt(bound+cap+((z-mid)/thick)**2)-1.)*np.minimum(width,thick)
    blend = .016-.012*u
    old = grid[where]
    soft = np.maximum(0,blend-np.abs(field-old))/blend
    grid[where] = np.minimum(old,field) - .25*blend*soft**2
    for s,bone in [(1,left),(-1,right)]:
        for a in np.linspace(0,1,7):
            point = [.075+(.043 if cat else .019)*a, .068+.122*a, -.017+.022*a]
            point[0] *= s
            radii = (.050-.041*a, .030-.016*a, .037-.022*a)
            primitives.append((bone, 'muscle', head+point, radii, 0., 0.))


def pigment(cat, mesh, origin):
    x,y,z = mesh.vertices.T
    a = np.abs(x)
    _,b,c = (mesh.vertices-origin).T
    def oval(u, v, dx, dy):
        return np.exp(-((a-u)/dx)**2-((b-v)/dy)**2)
    h = .344 if cat else .422
    sep = smooth(h-.106,h+.102,y)*smooth(.404,.073,z)
    cream = [.913,.883,.838] if cat else [.921,.857,.764]
    belly = smooth(h-.050,h-.13,y)*smooth(.245,.159,np.abs(z))*smooth(.108,.069,a)
    socks = smooth(.144,.048,y)
    bib = smooth(.177,.286,z)*smooth(-.019,-.11,b)*smooth(.128,.072,a)
    jaw = smooth(.288,.372,z)*smooth(-.033,-.097,b)
    front = smooth(.009,.063,c)
    if cat:
        coat = mix([.543,.499,.455],[.311,.277,.237],.60*sep)
        side = smooth(-.034,-.068,b+.11*(a-.076))*smooth(-.041,.058,c)
        pad = smooth(.086,.125,c)*smooth(-.003,-.035,b)
        coat = mix(coat,cream,np.maximum.reduce((belly,bib,side,pad,jaw,socks)))
        coat = mix(coat,cream,front*np.maximum(.67*oval(.049,-.013,.041,.027),
                                             .42*oval(.035,.023,.017,.013)))
    else:
        coat = mix([.711,.427,.188],[.463,.197,.052],.62*sep)
        # Urajiro rises just under the outer canthus then curls back
        # toward the throat. Keep the nasal bridge darker than the sides.
        edge = b+.009-.007*np.sin(a*28-1.)-.008*smooth(.102,.03,a)*smooth(.118,.074,c)
        side = smooth(.007,-.026,edge)*smooth(-.065,.012,c)*smooth(.036,.063,a)
        pad = smooth(.076,.155,c)*smooth(-.013,-.040,b)
        crescent = oval(.074,-.041,.037,.023)*.82*front
        coat = mix(coat,cream,np.maximum.reduce((belly,bib,side,pad,crescent,jaw,socks)))
        brow = np.exp(-((a-.042)/.016)**2-((b-.036-.26*(a-.045))/.019)**2)
        coat = mix(coat,cream,.61*brow*front)
    eye = np.hypot(a-(.043 if cat else .046),1.54*b)
    coat = mix(coat,[.194,.119,.072],(.57 if cat else .47)*smooth(.029,.014,eye)*front)
    # Pigment on the swept inside of each ear. The inner side faces
    # forwards but is recessed relative to its pale folded edge.
    ear = smooth(.071,.122,b)*smooth(.066,.038,c)
    inside = ear*smooth(-.032,-.009,c)*smooth(.0,.68,mesh.vertex_normals[:,2])
    base = [.206,.179,.157] if cat else [.427,.224,.102]
    rim = [.615,.546,.474] if cat else [.764,.554,.351]
    cup = [.837,.546,.513] if cat else [.532,.325,.243]
    axis = (.081+(.37 if cat else .16)*(b-.072))
    deep = smooth(.039,.017,np.abs(a-axis))*smooth(.194,.144,b)
    coat = mix(coat,base,.64*ear)
    coat = mix(coat,rim,.89*inside)
    return mix(coat,cup,deep*inside)


def paw(cat, muscle, x, z, front, bone):
    # The four weight-bearing digits share one continuous skin. The
    # medial pair lead by a little, with the fifth digit tucked back.
    # These dimensions match the soles in Sources/PawPads.swift.
    scale = .838 if cat else 1.
    def add(dx, y, dz, axes, k, angle=0., roll=0.):
        sign = np.sign(x)
        muscle((x+sign*dx*scale, scale*y, z+dz*scale), tuple(np.array(axes)*scale),
               k*scale, angle, roll*sign, bone=bone)

    add(0, .041, -.009, (.035, .032, .046), .013, .029)
    add(.0004, .035, .018, (.036, .024, .027), .011, .252)
    if front:
        add(-.019, .095, -.034, (.009, .014, .011), .005, -.45)
    for j, offset in enumerate([.031, .041, .039, .028]):
        side = j - 1.5
        outer = abs(side)>1
        add(side*.01755, .034, offset-.011, (.0123, .024 if not outer else .021,
            .027), .0038, .32, -.14*side)
        add(side*.0196, .025, offset+.006, (.0124, .0174, .021),
            .0027, .18, -.081*side)


def toe_shade(cat, pos):
    x,y,z = pos.T
    front = z > 0
    scale = .838 if cat else 1.
    dx = (np.abs(x)-((np.where(front,.068,.07)) if cat else np.where(front,.085,.086)))/scale
    dz = (z - np.where(front,.236,-.246 if cat else -.252))/scale
    height = y/scale
    spread = .0158+.0042*smooth(.015,.051,dz)
    dist = np.minimum(np.abs(dx),np.abs(np.abs(dx)-spread))
    crease = (1-smooth(.00042,.0055,dist))*smooth(.01,.052,dz)*smooth(.064,.031,height)
    under = smooth(.035,.007,height)
    return (1-.54*crease)*(1-.35*under)


def bite(x,z):
    # Upper and lower lip meet slightly behind the whisker pad.
    pad = np.sin(np.pi*np.clip(np.abs(x)/.055,0.,1.))
    return -.085 - .0022*pad + .022*smooth(.174,.084,z)


def aperture(grid,lo,step,head):
    # Cut only the close mesh, leaving the two lips connected along
    # their curved commissure. Give the remesher a few voxels of clearance.
    low = np.maximum(0,np.floor((head+[-.179,-.151,.047]-lo)/step).astype(int))
    high = np.minimum(grid.shape,np.ceil((head+[.179,-.023,.217]-lo)/step).astype(int))
    where = tuple(slice(a,b) for a,b in zip(low,high))
    x,y,z = (u*step+r-s for u,r,s in zip(np.ogrid[where],lo,head))
    field = np.maximum(.11+.01*(x/.095)**2-z,np.abs(y-bite(x,z))-.0053)
    prev = grid[where]
    k = .0059
    soft = np.maximum(0,k-np.abs(prev+field))/k
    grid[where] = np.maximum(prev,-field) + soft**2*k*.25


def muzzle(m,colour,head):
    x,y,z = (m.vertices-head).T
    cut = .11+.01*(x/.095)**2
    d = y-bite(x,z)
    # Neutral seal. Do not collapse the two surfaces to the same plane.
    w = smooth(cut-.006,cut+.002,z)
    m.vertices[:,1] -= .00482*np.clip(d/.0054,-1.,1.)*smooth(.029,.012,np.abs(d))*w
    # The small fold at the root of the mouth must participate gradually.
    # The bottom teeth and tongue will rotate about the same hinge.
    jaw = smooth(.047,cut+.006,z)*smooth(.0045,-.0045,d)*smooth(.153,.101,np.abs(x))
    pigment = smooth(.0085,.0056,np.abs(d))*smooth(cut-.009,cut+.006,z)
    c = mix(colour,[.143,.087,.084],pigment)
    return jaw,c
