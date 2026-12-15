"""Original sika doe in metres. +Z towards nose. Run at the repository root.

Anatomical landmarks and relative proportions were estimated from the
Japanese sika skeleton diagram and field photographs at
https://www.nabunken.go.jp/research/environmental/japanesesikadeer.html
Size / pelage references, no image data embedded:
https://www.env.go.jp/nature/choju/effort/effort5/effort5-r07/kanri/lecture3-1.pdf#page=6
https://www.nies.go.jp/biodiversity/invasive/DB/detail/10340.html

The four distal chains in the RIG1 stream include a fetlock on both
fore- and hindlimbs. Keratin toes, dewclaws, tear ducts, eyelids and the
wet rhinarium are separate moving parts added in Sources/Sika.swift.
"""
from common import export, export_rig, mix, smooth, norm
import numpy as np
import trimesh
from scipy import sparse
from skimage.measure import marching_cubes

step = .0025
head = np.array([0.,1.128,.568])
pitch = .45
nose = np.array([0.,-np.sin(pitch),np.cos(pitch)])
brow = np.array([0.,np.cos(pitch),np.sin(pitch)])
east = np.array([1.,0.,0.])
def skull(x,y,z):
    return head + x*east + y*brow + z*nose

ear0 = skull(.038,.051,-.026)
ear1 = ear0 + [.109,.082,-.044]
pinna = norm(ear1-ear0)
out = norm(np.cross(pinna,[.2,.15,1.]))
cup = norm(np.cross(out,pinna))
front = np.array([[.079,.710,.342],[.086,.536,.246],[.079,.304,.26],
                  [.080,.086,.244],[.081,.012,.283]])
rear = np.array([[.093,.751,-.313],[.092,.581,-.19],[.098,.353,-.355],
                 [.078,.084,-.331],[.079,.013,-.295]])
tail = np.array([[0.,.833,-.362],[0.,.827,-.458],[0.,.815,-.488],
                 [0.,.782,-.500],[0.,.746,-.505]])
nape = np.array([0.,.712,.307])
neck = np.array([0.,.926,.453])

class Field:
    """A soft minimum in a thin band. Keep both halves for a smooth midline."""
    def __init__(self):
        self.origin = np.array([-.24,-.025,-.58])
        self.phi = np.full((193,571,557),.15,np.float32)
    def coords(self,lo,hi):
        bounds = tuple(slice(max(0,a),min(n,b+2)) for a,b,n in
                       zip(np.floor((lo-self.origin)/step).astype(int),
                           np.ceil((hi-self.origin)/step).astype(int),self.phi.shape))
        q = np.ogrid[bounds]
        return self.phi[bounds], [x.astype(np.float32)*step + float(o) for x,o in zip(q,self.origin)]
    def integral(self,a,d,k,cut):
        if cut:
            a *= -1
        a[:] = np.minimum(a,d) - (.25/k)*np.square(np.maximum(k-np.abs(a-d),0))
        if cut:
            a *= -1
    def ell(self,p,r,k,axis=(0,0,1),left=(1,0,0),cut=False):
        p,r = np.asarray(p),np.asarray(r)
        z = norm(np.asarray(axis,dtype=float))
        y = norm(np.cross(z,left))
        rot = np.array([np.cross(y,z),y,z])
        pad = np.linalg.norm((r + k*1.15)[:,None]*rot,axis=0) + k
        a,grid = self.coords(p-pad,p+pad)
        x,y,z = [v-float(t) for v,t in zip(grid,p)]
        u,v,w = [x*float(m)+y*float(n)+z*float(o) for m,n,o in rot]
        xx,yy,zz = [(q/float(b))**2 for q,b in zip((u,v,w),r)]
        length = xx+yy+zz
        grad = np.sqrt(xx/float(r[0]**2)+yy/float(r[1]**2)+zz/float(r[2]**2))
        d = np.sqrt(length)*(np.sqrt(length)-1)/np.maximum(grad,.00001)
        self.integral(a,np.where(length<.01,-float(min(r)*.9),d),k,cut)
    def span(self,p,q,r,s,k):
        p,q = np.asarray(p),np.asarray(q)
        n = q-p
        pad = k+max(r,s)+.005
        a,grid = self.coords(np.minimum(p,q)-pad,np.maximum(p,q)+pad)
        xyz = [v-float(u) for v,u in zip(grid,p)]
        h = np.clip(sum(x*float(c) for x,c in zip(xyz,n))/float(n@n),0,1)
        d = np.sqrt(sum((x-h*float(c))**2 for x,c in zip(xyz,n)))
        self.integral(a,d-(r+(s-r)*h),k,False)

def sculpt():
    f = Field()
    ell,span = f.ell,f.span
    # Long barrel with a flatter loin, sloping shoulder and a slight abdominal tuck.
    ell([0,.706,.031],[.103,.144,.370],.014,[0,-.121,1])
    ell([0,.748,-.244],[.097,.120,.192],.037,[0,.103,1])
    ell([0,.678,.210],[.092,.145,.195],.042,[0,-.025,1])
    ell([0,.711,.325],[.085,.098,.169],.042,[0,.85,.23])
    span([0,.833,-.334],[0,.802,.268],.04,.039,.023)
    ell([0,.825,.252],[.051,.042,.101],.03)
    # Flexible neck, breast and projecting windpipe.
    span([0,.731,.305],[0,1.092,.544],.076,.053,.034)
    ell([0,.824,.358],[.068,.082,.198],.021,[0,.82,.55])
    span([0,.798,.421],[0,1.051,.584],.031,.024,.024)
    # Braincase, cheek, taper of the bridge, upper lip and lower jaw.
    ell(skull(0,.006,.002),[.064,.07,.087],.027,nose)
    ell(skull(0,-.024,.025),[.061,.051,.076],.015,nose)
    ell(skull(0,.005,.081),[.04,.042,.084],.014,nose-.10*brow)
    ell(skull(0,-.005,.143),[.034,.033,.041],.01,nose)
    ell(skull(0,-.042,.086),[.035,.023,.083],.007,nose+.151*brow)
    ell(skull(0,-.033,.148),[.026,.018,.025],.005,nose)
    for s in (-1,1):
        sym = np.array([s,1,1])
        ell(skull(s*.048,.026,.026),[.024,.019,.04],.011,nose-.18*brow)
        ell(skull(s*.041,-.016,.022),[.023,.034,.046],.008,nose)
        ell(skull(s*.065,.009,.035),[.016,.012,.019],.003,nose,cut=True)
        ell(skull(s*.054,.003,.067),[.007,.006,.014],.003,nose,cut=True)
        ell(skull(s*.028,-.024,.14),[.015,.003,.033],.0017,nose-.065*brow,cut=True)
        # Each shell is backed by a roll of cartilage. Scoop from the front
        # instead of joining a flat, disconnected inner triangle.
        span(sym*ear0,sym*(ear0+.073*pinna),.021,.022,.009)
        ell(sym*(ear0+.079*pinna),[.04,.022,.073],.01,sym*pinna,sym*out)
        ell(sym*(ear0+.097*pinna+.020*cup),[.032,.022,.065],.004,sym*pinna,sym*out,True)
        # Shoulders and haunches share the same skin as the body.
        a,b,c,d,h = front*sym
        ell(a+[s*.008,.003,-.056],[.041,.078,.155],.024,[0,.86,-.44])
        ell(a+[s*.002,-.055,-.029],[.040,.052,.109],.019,b-a)
        span(a,b,.039,.030,.021)
        span(b,c,.028,.019,.013)
        ell(b+.25*(c-b),[.028,.033,.090],.011,c-b)
        ell(c,[.021,.026,.035],.008,c-b)
        span(c,d,.017,.014,.009)
        span(c+[0,0,-.015],d+[0,0,-.009],.007,.008,.005)
        a,b,c,d,h = rear*sym
        ell(a+[s*.001,-.028,-.012],[.045,.109,.155],.027,[0,.93,-.39])
        ell(a+[s*.006,-.077,.028],[.043,.069,.177],.026,b-a)
        ell(a+[s*.007,-.085,-.038],[.043,.057,.137],.024,b-a)
        span(b,c,.048,.020,.018)
        ell(b+.34*(c-b),[.035,.052,.132],.016,c-b)
        span(b+[0,-.002,-.091],c+[0,.019,-.022],.026,.011,.014)
        ell(c+[0,.009,-.007],[.023,.032,.042],.008,c-b)
        span(c,d,.018,.014,.009)
        span(c+[0,0,-.015],d+[0,0,-.009],.008,.007,.005)
        for pts in (front,rear):
            a,b,c,d,h = pts*sym
            ell(d,[.020,.023,.024],.009,h-d)
            span(d,h+.30*(d-h),.016,.019,.006)
            ell(h+.36*(d-h),[.021,.026,.018],.003,h-d)
    span(tail[0],tail[1],.045,.026,.019)
    ell([0,.795,-.375],[.062,.081,.062],.03,[0,-.12,1])
    ell(tail[2],[.034,.031,.074],.01,tail[4]-tail[1])
    span(tail[3],tail[4],.026,.014,.006)
    from scipy.ndimage import gaussian_filter
    gaussian_filter(f.phi,1.18,output=f.phi)
    v,t,_,_ = marching_cubes(f.phi,level=0,spacing=(step,)*3,allow_degenerate=False)
    m = trimesh.Trimesh(v+f.origin,t,process=True)
    m = max(m.split(only_watertight=False),key=lambda part: len(part.vertices))
    trimesh.repair.fix_normals(m)
    assert m.is_volume and m.euler_number == 2 and .028 < m.volume < .070
    print('extent',m.extents,'litres',m.volume*1e3,flush=True)
    return m

def bind():
    bones = []
    def bone(i,h,t,r=.03):
        bones.append(('',i,np.array(h),np.array(t),r))
    bone(-1,[0,.758,-.267],[0,.75,-.135],.131)
    bone(0,bones[0][3],[0,.738,.102],.14)
    bone(1,bones[1][3],nape,.119)
    bone(2,nape,neck,.081)
    bone(3,neck,head,.061)
    bone(4,head,skull(0,0,.174),.054)
    for s in (-1,1):
        bone(5,ear0*[s,1,1],ear1*[s,1,1])
    for leg in (front,rear):
        for s in (-1,1):
            for k,(h,t) in enumerate(zip(leg,leg[1:])):
                bone(len(bones)-1 if k else (2 if leg is front else 0),
                     h*[s,1,1],t*[s,1,1],(.047,.026,.016,.017)[k])
    for k,(h,t) in enumerate(zip(tail,tail[1:])):
        bone(len(bones)-1 if k else 0,h,t)
    return bones

def skin(m):
    v = np.asarray(m.vertices)
    x,y,z = v.T
    weights = np.zeros((len(v),28))
    mid = smooth(-.279,-.035,z)
    weights[:,0] = 1-mid
    weights[:,2] = smooth(.02,.239,z)
    weights[:,1] = mid-weights[:,2]
    def layer(base,t,w):
        d = t[:,None]*w
        weights[:] *= 1.-t[:,None]
        weights[:,base:base+w.shape[1]] += d
    height = y + (z-.36)*.42
    neck_w = smooth(.719,.943,height)*smooth(.164,.328,z)
    bend = smooth(.878,1.060,height)
    jaw = smooth(1.011,1.097,y+.487*(z-.534))
    layer(3,neck_w,np.c_[1-bend,bend*(1-jaw),bend*jaw])
    for j,s in enumerate((-1,1)):
        sym = np.array([s,1,1])
        ears = smooth(.004,.037,(v*sym-ear0)@pinna)
        layer(6+j,ears*smooth(1.14,1.205,y)*smooth(.002,.028,x*s),np.ones((len(v),1)))
        for leg,b in [(front,8),(rear,16)]:
            a,el,knee,ankle,h = leg
            sw = smooth(-.014,.036,x*s)
            if leg is front:
                # The brisket projects beyond the shoulder. Limit elbow
                # influence to its own column instead of stretching the
                # whole chest when reaching forward.
                center = .246+.46*np.clip(y-.536,0,.158)
                high = smooth(.757,.478,y)*smooth(.114,.038,abs(z-center))
            else:
                high = smooth(.796,.495,y)*smooth(.074,.205,-z)
            leg_w = sw*np.maximum(smooth(.53,.442,y)*smooth(.0,.132,np.sign(h[2])*z),
                                 high*smooth(.033,.077,abs(x)))
            u = smooth(el[1]+.065,el[1]-.053,y)
            q = smooth(knee[1]+.042,knee[1]-.039,y)
            r = smooth(ankle[1]+.022,ankle[1]-.019,y)
            layer(b+4*j,leg_w,np.c_[1-u,u-q,q-r,r])
    u = smooth(-.436,-.49,z)
    t1 = smooth(.863,.809,y)
    t2 = smooth(.836,.791,y)
    t3 = smooth(.809,.758,y)
    layer(24,u,np.c_[1-t1,t1-t2,t2-t3,t3])
    # Diffuse on the actual surface. A leg flexing at the hip must not
    # transfer weights to its opposite number through the air gap.
    row = m.edges_sorted
    a = sparse.csr_matrix((np.ones(len(row)),row.T),shape=(len(v),len(v)))
    a += a.T
    count = a.sum(axis=1).A
    for _ in range(4 if len(v)>10000 else 1):
        weights = .55*weights+.45*(a@weights)/count
    assert weights.min()>=-1e-8
    j = np.argsort(-weights,axis=1,kind='stable')[:,:4]
    w = np.take_along_axis(weights,j,axis=1)
    w = np.floor(w*(255/w.sum(axis=1))[:,None]).astype(int)
    w[:,0] += 255-w.sum(axis=1)
    return j,w

def coat(m):
    v = np.asarray(m.vertices)
    x,y,z = v.T
    a = abs(x)
    u,h = (v-head)@nose,(v-head)@brow
    belly = smooth(.689,.533,y-.17*z)*smooth(.385,.222,z)*smooth(-.265,-.105,z)
    def bell(x):
        return np.exp(-x*x)
    c = np.tile([.675,.392,.227],(len(x),1))
    c = mix(c,[.569,.345,.221],smooth(.698,.866,y))
    c = mix(c,[.78,.528,.329],smooth(.803,.632,y))
    shin = smooth(.62,.397,y)
    c = mix(c,[.652,.469,.335],shin)
    c = mix(c,[.91,.815,.671],np.maximum(.9*belly,shin*smooth(.076,.034,a)))
    c = mix(c,[.36,.243,.181],smooth(.117,.026,y))
    breast = smooth(.213,.365,z)*smooth(.68,.88,y)
    c = mix(c,[.511,.358,.246],breast)
    c = mix(c,[.768,.616,.445],bell((z-.41-.588*(y-.746))/.052)*breast)
    c = mix(c,[.86,.779,.658],smooth(.735,.572,y)*smooth(.28,.381,z))
    # A dark dorsal stripe interrupting the two upper dotted lines. On the
    # back of the croup a black horseshoe frames the white rump.
    c = mix(c,[.261,.172,.138],bell(x/.023)*smooth(.796,.869,y)*smooth(.452,.16,z))
    ring = np.sqrt((a/.117)**2+((y-.685)/.151)**2)
    c = mix(c,[.172,.127,.113],smooth(-.318,-.399,z)*smooth(1.325,1.038,ring))
    white = smooth(-.337,-.412,z)*smooth(1.043,.902,ring)
    c = mix(c,[.961,.915,.805],np.maximum(white,smooth(-.434,-.484,z)*.96))
    # Eyeliner and pale rim, eyebrow, charcoal nose bridge, chin.
    face = smooth(1.021,1.088,y+.33*(z-.56))
    c = mix(c,[.566,.367,.233],face)
    c = mix(c,[.872,.702,.48],face*bell((h-.018-.139*(u-.034))/.022)*bell((a-.04)/.018))
    c = mix(c,[.288,.190,.135],face*bell(a/.025)*smooth(-.016,.118,u))
    c = mix(c,[.259,.161,.115],face*smooth(.041,.082,h)*smooth(.059,.014,a))
    chin = smooth(-.014,-.04,h)*smooth(-.055,.099,u)
    throat = bell((u-.013)/.053)*bell((h+.092)/.05)
    c = mix(c,[.967,.867,.693],np.maximum(chin,throat*.85)*face)
    eye = np.hypot((u-.037)/.028,(h-.01)/.019)
    c = mix(c,[.925,.772,.564],face*bell((eye-1.1)/.57)*smooth(.02,.051,a))
    c = mix(c,[.17,.105,.074],face*smooth(1.12,.627,eye))
    lip = bell((h+.024+.049*(u-.142))/.0027)*smooth(.103,.13,u)
    c = mix(c,[.133,.089,.076],lip*face)
    q = np.c_[a,y,z]-ear0
    s,t,r = q@pinna,q@out,q@cup
    mask = smooth(.005,.043,s)*smooth(1.137,1.194,y)
    c = mix(c,[.233,.166,.135],mask)
    c = mix(c,[.843,.74,.612],mask*smooth(-.009,.007,r))
    c = mix(c,[.584,.384,.287],mask*smooth(-.014,.002,r)*bell(t/.019)*bell((s-.091)/.043))
    # Blotches follow the flank rather than projecting disconnected spheres.
    # They have left/right asymmetry, irregular row spacing and a soft border.
    spots = np.zeros(len(v))
    rng = np.random.default_rng(678)
    for sign in [-1,1]:
        for row in range(6):
            k = -.320+rng.uniform(-.018,.021)
            while k<.296:
                radius = rng.uniform(.008,.019)
                delta_z = z-k
                dy = y - (.813-.034*row+.027*np.sin(k*8.9-1.1)+rng.uniform(-.011,.011))
                if not row:
                    dy = a-.051-rng.uniform(-.008,.008)
                size = np.hypot(delta_z/(radius*1.103),(dy-.204*delta_z)/(radius*.73))
                if rng.random()<.92-.051*row:
                    spots = np.maximum(spots,smooth(1.3,.5,size)*smooth(.028,.047,x*sign)*
                                       smooth(.528+.218*(row==0),.591+.217*(row==0),y))
                k += rng.uniform(.042,.072)
    grain = .028*np.sin(y*191.+z*82.)*np.cos(z*149.-y*9.)+.036*np.sin(a*149.+z*65.)
    return c*(.992+grain[:,None]),spots

def write(mesh,tier,count):
    m = mesh.simplify_quadric_decimation(face_count=count)
    # Suppress voxel-sized creases without changing overall volume.
    trimesh.smoothing.filter_taubin(m,lamb=.5,nu=.44,iterations=10 if tier=='Near' else 2)
    assert m.is_volume and m.euler_number==2 and np.isfinite(m.vertex_normals).all()
    j,w = skin(m)
    name = 'sika'+tier
    c,spots = coat(m)
    export(name,m,np.clip(c,0,1),220,spots)
    export_rig(name,bind(),j,w)
    print(name,len(m.faces),'triangles',len(m.vertices),'vertices')

if __name__=='__main__':
    model = sculpt()
    write(model,'Near',108000)
    write(model,'Far',4080)
