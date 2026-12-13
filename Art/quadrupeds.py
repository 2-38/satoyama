"""Implicit anatomy, in metres in the dog's bind space. Exports a watertight skinned surface."""
import numpy as np, trimesh, sys
from skimage.measure import marching_cubes
from common import export,smooth,mix
step=.004
lo=np.array([-.192,-.04,-.44])
def make(kind):
    cat=kind=='cat'
    hare=kind=='hare'
    fox=kind=='fox'
    dog=kind=='dog'
    slim=cat or fox
    h=.344 if cat else .347 if hare else .422
    head=np.array([0,h+(.146 if cat else .177),.352 if not hare else .245])
    grid=np.ones((96,280,305),np.float32)
    def muscle(center,size,k=.019,angle=0,roll=0,subtract=False):
        center=np.asarray(center)
        d=max(size)+k
        low=np.maximum(0,np.floor((center-lo-d)/step).astype(int))
        high=np.minimum(grid.shape,np.ceil((center-lo+d)/step).astype(int))
        slices=tuple(slice(a,b) for a,b in zip(low,high))
        x,y,z=np.ogrid[slices]
        x=x*step+lo[0]-center[0]
        y=y*step+lo[1]-center[1]
        z=z*step+lo[2]-center[2]
        if angle:y,z=y*np.cos(angle)-z*np.sin(angle),y*np.sin(angle)+z*np.cos(angle)
        if roll:x,y=x*np.cos(roll)-y*np.sin(roll),x*np.sin(roll)+y*np.cos(roll)
        field=(np.sqrt((x/size[0])**2+(y/size[1])**2+(z/size[2])**2)-1)*min(size)
        old=grid[slices]
        if subtract:old=-old
        soft=np.maximum(0,k-np.abs(field-old))/k
        grid[slices]=(np.minimum(old,field)-soft**2*k*.25)*(-1 if subtract else 1)
    # pelvis, lumbar spine, rib cage and shoulder girdle
    width=.101 if slim else .124
    muscle((0,h,-.224),(width,.149,.148),.049)
    muscle((0,h+.009,-.063),(width*.86,.127,.243),.061)
    muscle((0,h-.012,.127),(width,.166,.211),.056,.06)
    muscle((0,h+.087,.239),(width*.81,.197,.103),.055,.54)
    muscle((0,h+.096,.286),(width*.82,.132,.139),.036)
    if hare: muscle((0,h,-.092),(.156,.206,.27),.06)
    def face(x,y,z,size,*args,**kwargs):
        muscle(head+[x,y,z],size,*args,**kwargs)
    face(0,.019,-.019,(.114 if cat else .107,.114,.123),.032)
    face(0,-.037,.027,(.116 if cat else .104,.083,.092),.031)
    nose=.121 if cat or hare else .238 if fox else .205
    face(0,-.055,nose*.52,(.052,.048,nose*.48),.023,-.16)
    face(0,-.089,nose*.53,(.052,.026,nose*.41),.017,-.17)
    for s in [-1,1]:
        face(s*.028,-.066,nose-.038,(.037,.034,.042),.012)
        face(s*.054,.018,.077,(.049,.035,.039),.013)
        face(s*.047,-.002,.101,(.022,.016,.023),.006,subtract=True)
        if hare:face(s*.077,.141,-.017,(.046,.209,.035),.015,-.14,-s*.28)
        else:
            for i in range(9):
                u=i/8
                face(s*(.069+.04*u),.078+.119*u,-.014-.02*u,(.059-.053*u,.039-.03*u,.039-.033*u),.008)
        face(s*.09,.16,.014,(.033,.19 if hare else .082,.025),.008,-.14,-s*.28,subtract=True)

        # forelimb and hindlimb, metacarpals and individual toes
        x=s*(.073 if slim else .087)
        muscle((x,h-.016,.191),(.048,.148,.079),.037,.24)
        muscle((x,h-.104,.166),(.042,.093,.048),.023,-.39)
        muscle((x,h*.45,.192),(.032,h*.31,.036),.017,-.185)
        muscle((x,.099,.212),(.024,.079,.025),.011,.14)
        muscle((x,h-.041,-.211),(.058,.158,.088),.036,-.48)
        muscle((x,h-.14,-.177),(.046,.103,.054),.018,.36)
        muscle((x,h*.464,-.238),(.033,.105,.037),.016,.69)
        muscle((x,.102,-.288),(.025,.101,.028),.012,-.11)
        for z in [.236,-.263]:
            muscle((x,.04,z),(.039,.034,.06),.012)
            for j in [-1,0,1]:
                muscle((x+j*.021,.022,z+.036-.01*abs(j)),(.017,.021,.032),.004)
    v,f,_,_=marching_cubes(grid,0)
    mesh=trimesh.Trimesh(v*step+lo,f)
    mesh=max(mesh.split(only_watertight=False),key=lambda m:len(m.faces))
    mesh.fix_normals()
    for level,count in [('Near',30000),('Far',2200)]:
        m=mesh.simplify_quadric_decimation(face_count=count)
        x,y,z=m.vertices.T
        ax=abs(x)
        dx,dy,dz=(m.vertices-head).T
        c=np.tile([.71,.419,.184] if dog else [.528,.462,.38] if cat else [.77,.343,.118] if fox else [.54,.446,.339],(len(v:=x),1))
        c*= (1-.21*smooth(h,h+.16,y)*(z<.215))[:,None]
        cream=np.array([.926,.851,.729])
        ventral=smooth(h-.061,h-.142,y)*smooth(.255,.17,abs(z))*smooth(.104,.065,ax)
        bib=smooth(.21,.31,z)*smooth(-.018,-.09,dy)
        cheek=smooth(-.02,-.062,dy)*smooth(.239,.455,z)*smooth(.082,.047,abs(dx))
        c=mix(c,cream,np.maximum.reduce([ventral,bib,cheek,smooth(.156,.062,y)]))
        c=mix(c,cream,.79*np.exp(-((ax-.047)/.023)**2-((dy-.034)/.011)**2)*smooth(.024,.066,dz))
        c=mix(c,[.276,.181,.127],smooth(.029,.015,np.sqrt((ax-.047)**2+dy**2))*smooth(.045,.08,dz))
        c=mix(c,[.46,.253,.209],smooth(.095,.16,dy)*smooth(-.014,.001,dz))
        if cat:
            bars=.6+.4*smooth(-.62,.23,np.cos(z*62+y*16+np.sin(x*56)*.8))
            c*= (1-(1-bars)*smooth(.23,.43,y)*smooth(.379,.243,z))[:,None]
        export(kind+level,m,c,15)
        print(kind,level,len(m.vertices),m.bounds)
for name in sys.argv[1:]:make(name)
