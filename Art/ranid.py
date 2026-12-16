"""An original pair of ranids, in a resting pose. Build from the repo root.

Hiroshima local accounts (range, length, skin, markings) and photographs:
https://www.cgr.mlit.go.jp/ootagawa/Bio/amphi/index426.htm
https://www.cgr.mlit.go.jp/ootagawa/Bio/amphi/index420.htm
https://www.qsr.mlit.go.jp/chikugo/siryo/02-kawa/01_chikugo/ryouseirui/tonosamagaeru.html

Anatomical proportions, articulation and details are estimates for the game.
Model in mm facing +Z. Share the horizontal blink aperture with Anura.swift.
No reference imagery is embedded.
"""
from common import export, mix, smooth, norm
from sika import Field, step
import numpy as np
import trimesh
from scipy.ndimage import gaussian_filter
from skimage.measure import marching_cubes

# Reuse the distance operators at a fraction of a millimetre per voxel.
unit = step/.1625
sections = np.array([
    [-32,0,10,10], [-30,6,6.9,14], [-26,11.6,5.1,18.1],
    [-20,13.1,3.2,22], [-11,14.3,2.5,24], [-2,14,4.6,25.1],
    [6,13.7,7.4,25.7], [12,14,10.7,26], [17,12.7,13.2,26.1],
    [22,10.5,14.5,24.6], [28,7.7,16,23.2], [31.4,3.4,17,21.9],
    [32,0,19.9,19.9]
])
def spline(p,t):
    pts = np.asarray(p)
    last = len(pts)-1
    f = np.clip(np.asarray(t),0,1)*last
    j = np.minimum(np.asarray(f,dtype=int),last-1)
    u = (f-j)[...,None]
    b,c = pts[j],pts[j+1]
    d0,d1 = (c-pts[np.maximum(j-1,0)])*.5,(pts[np.minimum(j+2,last)]-b)*.5
    return b+(c-b)*u*u*(3-2*u)+(d0*(1-u)-d1*u)*(u*(1-u))

table = spline(sections,np.linspace(0,1,2001))
def fold(t,angle):
    z,r,lo,hi=spline(sections,t)
    return np.array([r*np.sin(angle)*(1+.092*np.cos(angle)**2),
                     .5*(lo+hi+(hi-lo)*np.cos(angle)),z])
def profile(z):
    return tuple(np.interp(z,table[:,0],col) for col in table.T[1:])

def spot(x,y,z,seed=0):
    a=np.sin(.816*x+1.117*y+.794*z+seed)
    b=np.cos(1.26*z+.931*x-1.195*y+.37*seed)
    c=np.sin(2.727*x-1.492*y+2.15*z)
    return a+.81*b+.384*c+.175*np.sin(6.29*x+8.914*z+4.877*y)

class Frog(Field):
    def __init__(self,rugose):
        self.rugose = rugose
        self.origin = np.array([-33.,-1.71,-39.1])*unit
        self.phi = np.full((407,208,451),.15,np.float32)
    def ball(self,o,r,k,axis=(0,0,1),cut=False):
        # Avoid losing a frame axis on almost horizontal cheek folds.
        z=norm(np.asarray(axis))
        side=(1,0,0) if abs(z[0])<.96 else (0,0,1)
        self.ell(np.array(o)*unit,np.broadcast_to(r,(3,))*unit,k*unit,z,side,cut)
    def stroke(self,knots,k,per=1):
        p=np.array(knots)
        if per>1:
            p=spline(p,np.linspace(0,1,per*(len(p)-1)+1))
        for a,b in zip(p,p[1:]):
            self.span(a[:3]*unit,b[:3]*unit,a[3]*unit,b[3]*unit,k*unit)
    def body(self):
        a,grid=self.coords(np.array([-16,1,-32.6])*unit,np.array([16,27,32.5])*unit)
        x,y,z=[q/unit for q in grid]
        w,lo,hi=[q.astype(np.float32) for q in profile(z)]
        u=(y-(lo+hi)*.5)/np.maximum(.08,(hi-lo)*.5)
        v=x/np.maximum(.08,w*(1+.092*u*u))
        d=(np.sqrt(u*u+v*v)-1)*np.maximum(.08,np.minimum(w,.5*(hi-lo)))
        # Fine, sparse relief on top of the unified skin. Preserve the
        # level of the eye cup and the nostrils exactly.
        signal=spot(x*1.2,y*1.2,z*.61,2.67)
        d-=smooth(1.,9.,y)*smooth(16.,5.,z)*signal*(.118 if self.rugose else .042)
        a[:]=np.maximum(d,np.abs(z)-32.)*unit
    def face(self,side):
        def p(x,y,z):
            return np.array([side*x,y,z])
        axis=norm(p(.804,.12,.591))
        centre=p(10.11,24.81,17.61)-axis*.78
        self.ball(centre-p(1.383,1.917,1.84),[6.4,5.79,3.473],2.742,axis)
        self.ball(centre,4.58,1.15)
        # The iris nestles inside an upper and lower orbital fold.
        # Lids blink independently inside this rim.
        right=norm(np.cross([0,1,0],axis))
        sky=np.cross(axis,right)
        rim=[]
        for a in np.linspace(0,2*np.pi,93):
            vec=3.089*right*np.cos(a)+2.782*sky*np.sin(a)
            h=np.sqrt(4.58**2-vec@vec)
            pt=centre+axis*h+vec
            rim.append([*pt,.342+.093*np.sin(a)])
        self.stroke(rim,.196)
        ear=p(13.493,20.538,9.72)
        axis=norm(p(1,.156,.041))
        self.ball(ear-axis*2.024,[4.731,4.024,2.325],1.39,axis)
        self.ball(ear+axis*.914,[2.416,2.423,1.159],.2,axis,True)
        # A fold over the ear grows out of the orbit, past the shoulder.
        self.stroke([[side*11,25.81,15.92,.71],[side*12.8,24.1,11.26,.828],
                     [side*13.41,22.35,7.21,.684],[side*13.41,18.14,5.246,.51]],.894,3)
        nostril=fold(.867,.736)*np.array([side,1,1])
        axis=norm(p(.41,.88,.494))
        self.ball(nostril,[.76,.937,.427],.468,axis)
        self.ball(nostril+.311*axis,[.348,.546,.384],.087,axis,True)
        # A recessed mouth, cut into the head. Continue the seam right
        # across the nose, and keep the lower jaw attached to the throat.
        groove=[]
        for t in np.linspace(0,1,45):
            q=fold(.515+.485*t,1.922-.08*t)
            r=(.112+.129*smooth(0.,.112,t))*(1-.371*t)
            groove.append([q[0]*side,q[1],q[2],r])
        self.phi*=-1
        self.stroke(groove,.039)
        self.phi*=-1
    def limbs(self,side):
        def rod(knots,k):
            self.stroke([[side*x,y,z,r] for x,y,z,r in knots],k,3)
        def mass(x,y,z,r,k,axis):
            self.ball([side*x,y,z],r,k,np.asarray(axis)*[side,1,1])
        # The hip, knee and hock overlap. A narrow fold between the two
        # large muscle groups separates them without splitting the skin.
        mass(12.96,12.83,-20.23,[6.63,6.83,10.14],2.881,[.423,.144,.919])
        mass(16.46,13.92,-14.91,[6.41,6.663,9.96],2.16,[.377,-.015,.914])
        rod([[17.28,14.12,-14.37,5.191],[18.61,13.26,-9.617,4.62],
             [19.967,11.799,-7.95,3.441],[20.725,9.047,-10.69,3.922]],1.14)
        mass(21.477,7.659,-14.417,[4.61,4.842,8.631],1.05,[.206,-.497,-1])
        mass(20.882,5.622,-22.287,[4.926,4.46,9.461],1.489,[.17,.221,1])
        rod([[21.36,5.474,-21,3.914],[19.63,4.821,-28.47,3.717],
             [16.89,3.223,-34.14,2.309],[15.977,2.289,-32.66,1.953]],1.3)
        rod([[16.022,2.411,-32.129,1.894],[16.867,2.112,-25.783,1.944],
             [17.294,1.847,-18.959,1.69],[17.96,1.467,-12.58,1.266],
             [18.61,1.33,-10.27,1.253]],.799)
        # Across the elbow, ulna, radius and palm. The palms and toe
        # pads compress against the rock surface.
        rod([[10.051,15.893,8.91,3.065],[14.641,12.661,6.482,3.188],
             [17.351,9.461,2.85,2.331],[18.07,8.76,2.856,1.942]],1.925)
        mass(14.573,12.656,6.341,[3.611,3.317,5.27],1.392,[.61,-.633,-.579])
        rod([[17.965,8.85,3.13,2.472],[17.471,6.27,8.309,2.445],
             [17.461,3.893,11.233,1.866],[17.968,1.638,14.224,1.466],
             [18.4,1.181,15.827,1.127]],1.012)
        for rear in (True,False):
            x,z=(18.68,-9.3) if rear else (18.4,15.837)
            ends=([[-5.52,6.78],[-1.83,9.69],[2.617,12.661],[9.27,14.572],[10.95,7.33]]
                  if rear else [[-4.489,6.09],[.96,9.55],[6.639,8.56],[6.74,3.861]])
            mass(x,1.124,z,[2.833 if rear else 2.097,1.221,2.813 if rear else 2.716],1.077,[.134,0,1])
            for i,(u,v) in enumerate(ends):
                spread=i-(len(ends)-1)/2
                p=np.array([x+.958*spread,.804,z+.61])
                tip=np.array([x+u,.541,z+v])
                knuckle=.384*p+.616*tip+np.array([.335*spread-.113,.035,-.447])
                q=p+.276*(knuckle-p)
                s=knuckle+.56*(tip-knuckle)-np.array([0,.068,0])
                self.stroke(np.array([[*p,.73],[*q,.694],[*knuckle,.651],[*s,.513],[*tip,.602]])*
                            np.array([side,1,1,1]),.263,3)
    def folds(self):
        for side in (-1,1):
            for main in (True,False):
                if self.rugose and not main:
                    continue
                line=[]
                for u in np.linspace(0,1,32):
                    t=(.089 if main else .127)+(.507 if main else .402)*u
                    a=.899+.061*np.sin(t*7) if main else .494+.04*np.sin(t*8)
                    w=(.49 if self.rugose else .681) if main else .292
                    r=w*(.21+.79*smooth(0,.22,u))
                    q=fold(t,a)
                    line.append([side*q[0]*.988,q[1]-.079,q[2],r])
                self.stroke(line,.511 if main else .268)
        rng=np.random.default_rng(17317)
        for j in range(341 if self.rugose else 138):
            t=rng.uniform(.116,.534)
            a=rng.uniform(.074,1.702)
            if abs(a-.9)<.08 or (not self.rugose and a<1):
                continue
            q=fold(t,a)
            d=fold(t+.015,a)-fold(t-.015,a)
            w=rng.uniform(.217,.783)
            r=[w,.812*w,w*rng.uniform(1.134,3.61 if self.rugose else 1.491)]
            side=1 if j%2 else -1
            self.ball((q-np.array([np.sin(a),np.cos(a),0])*.137)*[side,1,1],
                      r,.309,d*[side,1,1])
    def skin(self):
        self.body()
        for side in [-1,1]:
            self.face(side)
            self.limbs(side)
        self.folds()
        _,grid=self.coords(self.origin,self.origin+np.array(self.phi.shape)*step)
        self.phi=np.maximum(self.phi,-grid[1]-.041*unit)
        v,t,_,_=marching_cubes(gaussian_filter(self.phi,.738),0,spacing=(step,)*3)
        m=trimesh.Trimesh((v+self.origin)/unit,t,process=True)
        parts=m.split(only_watertight=False)
        print('components',sorted([len(a.faces) for a in parts],reverse=True)[:7],flush=True)
        m=max(parts,key=lambda p:len(p.vertices))
        trimesh.repair.fix_normals(m)
        print('base',m.extents,m.is_volume,m.euler_number,m.volume,flush=True)
        return m

def rgb(i):
    return np.array([i>>16,(i>>8)&255,i&255],float)/255

def paint(mesh,rugose):
    v=mesh.vertices
    x,y,z=v.T
    r=np.abs(x)
    ny=mesh.vertex_normals[:,1]
    earth=rgb(0x85674b if rugose else 0x8b9053)
    gold=rgb(0xc59e72 if rugose else 0xdec586)
    cream=rgb(0xd7bc95 if rugose else 0xe5d5ae)
    ink=rgb(0x37231a if rugose else 0x221e12)
    green=rgb(0x927354 if rugose else 0x899b47)
    dark=spot(x*.792,y,z*.746,6.73)
    back=spot(x*.945,y*.693,z*.516,1.88)
    head=smooth(7,17,z)
    chin=smooth(22.25,18,y)
    flank=smooth(-.14,-.78,ny)
    ochre=earth*(.967+.115*back[:,None])
    dorsal=mix(ochre,green,smooth(-.15,1.1,ny+.403*back))
    ventral=np.maximum(smooth(0,.8,-ny-.17*dark)*(1-head),head*chin)
    c=mix(dorsal,cream,ventral)
    d=dark+(back-dark)*smooth(.19,.506,ny)
    pattern=smooth(-.844,-.285,ny+.146*back)*(1-head)
    c=mix(c,cream,.76*smooth(.436,.862,d)*pattern)
    c=mix(c,ink,smooth(.797,1.126,d)*pattern*(.59 if rugose else 1))
    band=smooth(2.71,.9,abs(y-21.19-.087*z))*head
    c=mix(c,ink,band*(.47+.28*flank))
    if not rugose:
        stripe=smooth(.778,.527,abs(x+.08*np.sin(2*z)))
        spine=smooth(.67,.923,ny)*smooth(17,9,z)
        c=mix(c,rgb(0xe0cf62),stripe*spine)
    c*=.55+.45*smooth(1.94,11,y[:,None])

    # Limb patterns wrap the elbow, knee and shin without a seam.
    f=spot(r*1.06,y*1.06,z*1.06,5.61)
    upper=smooth(9.7,13.2,y)
    hind=smooth(2,-3,z)
    shin=-.3*r-.273*y+.569*z+.2
    thigh=.333*r+.091*y+.494*z+2.25
    wrist=.23*r+.259*y+.678*z+1.196
    arm=.461*r-.424*y-.28*z+.252
    def banded(t):
        return smooth(.418,.832,np.cos(t+f*.384))
    stripe=(banded(shin)*(1-upper)+upper*banded(thigh))*hind
    stripe+=(1-hind)*(banded(wrist)*(1-upper)+banded(arm)*upper)
    pale=cream*.61+earth*.39
    limbs=mix(earth,pale,.322+.194*f)
    limbs=mix(limbs,ink,stripe*(.484 if rugose else .778))
    limbs=mix(limbs,pale,smooth(-.247,-.88,ny+f*.17))
    palm=smooth(4.03,1.37,y)
    limbs=mix(limbs,mix(cream,earth,.39+.09*f),palm)
    limbs*=.546+.454*smooth(0,6.2,y[:,None])
    junction=r+smooth(8,-12,z)*smooth(6,16,y)*1.943-smooth(13,18,y)*smooth(3,12,z)*5.5
    c=mix(c,limbs,smooth(12.71,15.44,junction))

    # The lower lip catches the light; an incised line continues right
    # around the tip of the nose, including the last rounded section.
    u=np.interp(z,table[:,0],np.linspace(0,1,len(table)))
    angle=1.922-.08*np.clip((u-.515)/.485,0,1)
    w,lo,hi=profile(z)
    seam=y-.5*(lo+hi+(hi-lo)*np.cos(angle))
    muzzle=smooth(.51,.613,u)*smooth(2.2,.93,r-w)
    edge=smooth(.749,.158,abs(seam+.709))*muzzle
    c=mix(c,cream,.735*edge)
    c=mix(c,ink,smooth(.523,.097,np.abs(seam))*muzzle)
    p=np.array([r,y,z]).T
    ear=p-[13.493,20.538,9.72]
    eh=ear@norm(np.array([1,.156,.041]))
    rad=np.sqrt(np.maximum(0,np.sum(ear*ear,axis=1)-eh**2))
    earSkin=mix(earth,ink,.212+.173*spot(r,y,z,1.22))
    earSkin=mix(earSkin,gold,smooth(2.023,1.324,rad)*.347)
    earSkin=mix(earSkin,ink,smooth(.416,.061,abs(rad-2.348))*.738)
    earSkin=mix(earSkin,gold,smooth(.426,.087,abs(rad-2.924))*.66)
    c=mix(c,earSkin,smooth(3.438,2.801,rad)*smooth(-1.12,-.21,eh))
    axis=norm(np.array([.804,.12,.591]))
    eye=p-([10.11,24.81,17.61]-axis*.78)
    arc=smooth(.519,.844,eye@axis/4.58)
    cheek=mix(earth,gold,.975*arc)*(.92+.12*spot(x,y,z,2.182))[:,None]
    c=mix(c,cheek,smooth(5.43,4.55,np.linalg.norm(eye,axis=1)))
    right=norm(np.cross([0,1,0],axis))
    sky=np.cross(axis,right)
    ring=np.hypot(eye@right,1.11*(eye@sky))
    include=smooth(1.8,2.69,eye@axis)
    c=mix(c,ink,include*smooth(.514,.071,abs(ring-3.654))*.861)
    c=mix(c,gold,include*smooth(.398,.059,abs(ring-3.188))*.891)
    c=mix(c,ink,include*smooth(3.014,2.801,ring)*.822)
    nostril=fold(.867,.736)
    around=p-nostril-.246*norm(np.array([.41,.88,.494]))
    dist=np.linalg.norm(around,axis=1)
    c=mix(c,gold,smooth(.99,.561,dist)*.576)
    c=mix(c,ink*.33,smooth(.548,.318,dist))
    return np.clip(c,.009,1)

if __name__=='__main__':
    for rugose,code in [(False,'P'),(True,'W')]:
        shape=Frog(rugose).skin()
        trimesh.smoothing.filter_taubin(shape,lamb=.5,nu=.43,iterations=6)
        for level,faces in enumerate([1456,6740,33472,204864]):
            mesh=shape.simplify_quadric_decimation(face_count=faces)
            # Collapse can pinch off two coincident, opposing faces.
            # Keep only the connected manifold. Fail on any other loss.
            components=sorted(mesh.split(only_watertight=False),key=lambda p:-len(p.faces))
            assert all(len(c.faces)==2 and len(c.vertices)==3 for c in components[1:])
            mesh=components[0]
            # A decimated sole must not sink through the plateau.
            mesh.vertices[:,1]=np.maximum(mesh.vertices[:,1],-.044)
            assert mesh.is_volume and mesh.euler_number==2 and mesh.area_faces.min()>1e-6
            assert np.isfinite(mesh.vertex_normals).all()
            assert np.all(np.linalg.norm(mesh.vertex_normals,axis=1)>.999)
            print(code,level,len(mesh.faces),mesh.is_volume,mesh.euler_number,
                  len(mesh.split(only_watertight=False)),mesh.area_faces.min(),mesh.bounds[:,1],
                  np.sum(mesh.vertices[:,1]<.1),flush=True)
            color=paint(mesh,rugose)
            mesh.apply_scale(.001)
            export('ranid'+code+str(level),mesh,color,224.1 if rugose else 224)
