"""Implicit anatomy, in metres in the dog's bind space. Exports a watertight skinned surface."""
import numpy as np, trimesh, sys
from skimage.measure import marching_cubes
from common import export,smooth,mix
lo=np.array([-.192,-.04,-.44])
def make(kind):
    cat=kind=='cat'
    hare=kind=='hare'
    fox=kind=='fox'
    dog=kind=='dog'
    slim=cat or fox
    h=.344 if cat else .347 if hare else .422
    head=np.array([0,h+(.146 if cat else .177),.352 if not hare else .245])
    companion=dog or cat
    # Both LODs sample the same continuous field. Leave the other species alone.
    step=.0028 if companion else .004
    grid=np.ones(tuple(np.ceil((np.array([.192,1.08,.78])-lo)/step).astype(int)),np.float32)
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
    if companion:
        muscle((0,h+.068,.221),(width*.88,.17,.108),.058,.48)
        muscle((0,h+.06,.253),(width*.77,.137,.122),.055)
    else:
        muscle((0,h+.087,.239),(width*.81,.197,.103),.055,.54)
        muscle((0,h+.096,.286),(width*.82,.132,.139),.036)
    if hare: muscle((0,h,-.092),(.156,.206,.27),.06)
    def face(x,y,z,size,*args,**kwargs):
        muscle(head+[x,y,z],size,*args,**kwargs)
    if companion:
        # Skull, zygomatic arches and the lower jaw are not a second ribcage.
        # A short, high stop on the cat breaks into paired whisker pads.
        face(0,.024,-.006,(.112,.106,.111) if cat else (.112,.108,.114),.037)
        face(0,-.036,.012,(.105,.071,.077) if cat else (.108,.082,.083),.035)
        if cat:
            face(0,-.019,.087,(.028,.053,.043),.014,-.29)
            face(0,-.091,.074,(.043,.026,.049),.014,-.08)
        else:
            face(0,-.039,.12,(.045,.035,.082),.019,-.205)
            face(0,-.058,.117,(.057,.038,.084),.026,-.16)
            face(0,-.093,.116,(.046,.026,.076),.012,-.15)
    else:
        face(0,.019,-.019,(.107,.114,.123),.032)
        face(0,-.037,.027,(.104,.083,.092),.031)
        nose=.121 if hare else .238
        face(0,-.055,nose*.52,(.052,.048,nose*.48),.023,-.16)
        face(0,-.089,nose*.53,(.052,.026,nose*.41),.017,-.17)
    for s in [-1,1]:
        if companion:
            # Cheek, orbit, brow. A shallow socket keeps a continuous surface
            # underneath the animated lids, including at their closed position.
            face(s*.060,-.031,.047,(.052 if cat else .055,.049,.056),.031)
            face(s*.049,.017,.068,(.044,.030,.032),.027,0,-s*.21)
            if cat:
                face(s*.022,-.061,.099,(.032,.030,.039),.008)
                face(s*.043,.001,.112,(.029,.023,.026),.013,0,-s*.19,subtract=True)
            else:
                face(s*.026,-.057,.155,(.035,.036,.047),.013,-.11)
                face(s*.046,.000,.11,(.027,.020,.023),.012,0,-s*.14,subtract=True)
            # Fold a hollow pinna with a rolled outside edge and a smaller
            # inner ridge. The base blends into the crown.
            for j in range(17):
                u=j/16
                x=.071+(.042 if cat else .024)*u+.007*np.sin(2.5*u)
                y=.074+(.117 if cat else .109)*u
                z=-.008-.014*u+.016*np.sin(u*2.3)
                face(s*x,y,z,(.058-.051*u,.034-.022*u,.033-.024*u),.006)
            face(s*(.094 if cat else .084),.130,.022,(.027,.053,.024),.004,-.13,-s*(.29 if cat else .18),subtract=True)
            face(s*.060,.101,.013,(.010,.035,.011),.006,-.14,-s*.19)
        else:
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
        if companion:
            # In the implicit field a positive pitch tilts the top towards
            # -z. Connect stifle to hock, then hock to paw, along that axis.
            # Using the inverse pitch here leaves a spur below the knee.
            muscle((x,h-.014,.191),(.048,.148,.079),.037,-.224)
            muscle((x,h-.104,.166),(.041,.088,.047),.025,-.39)
            muscle((x,h*.45,.192),(.031,h*.31,.036),.019,.18)
            muscle((x,.099,.212),(.025,.079,.027),.011,.14)
            muscle((x,h-.039,-.209),(.058,.158,.088),.037,.315)
            stifle=0.646*h
            hock=0.32*h
            muscle((x,stifle,-.178),(.043,.070,.056),.026,-.45)
            angle=-np.arctan2(.109,stifle-hock)
            mid=(stifle+hock)/2
            length=.5*np.hypot(.109,stifle-hock)
            muscle((x,mid,-.232),(.034,length+.039,.039),.017,angle)
            muscle((x,hock,-.284),(.029,.046,.033),.013,-.27)
            muscle((x,(hock+.04)/2,-.277),(.024,(hock-.04)/2+.032,.026),.012,.152)
        else:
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
    for level,count in [('Near',35500 if companion else 30000),('Far',2600 if companion else 2200)]:
        m=mesh.simplify_quadric_decimation(face_count=count)
        if companion:
            m=max(m.split(only_watertight=False),key=lambda part:len(part.faces))
            m.fix_normals()
            if not (m.is_watertight and m.is_winding_consistent):
                raise ValueError("invalid coat topology")
        x,y,z=m.vertices.T
        ax=abs(x)
        dx,dy,dz=(m.vertices-head).T
        ventral=smooth(h-.061,h-.142,y)*smooth(.255,.17,abs(z))*smooth(.104,.065,ax)
        if not companion:
            c=np.tile([.77,.343,.118] if fox else [.54,.446,.339],(len(x),1))
            c*= (1-.21*smooth(h,h+.16,y)*(z<.215))[:,None]
            cream=np.array([.926,.851,.729])
            bib=smooth(.21,.31,z)*smooth(-.018,-.09,dy)
            cheek=smooth(-.02,-.062,dy)*smooth(.239,.455,z)*smooth(.082,.047,abs(dx))
            c=mix(c,cream,np.maximum.reduce([ventral,bib,cheek,smooth(.156,.062,y)]))
            c=mix(c,cream,.79*np.exp(-((ax-.047)/.023)**2-((dy-.034)/.011)**2)*smooth(.024,.066,dz))
            c=mix(c,[.276,.181,.127],smooth(.029,.015,np.sqrt((ax-.047)**2+dy**2))*smooth(.045,.08,dz))
            c=mix(c,[.46,.253,.209],smooth(.095,.16,dy)*smooth(-.014,.001,dz))
        else:
            def bell(x):return np.exp(-x*x)
            ear=smooth(.060,.11,dy)*smooth(.029,.011,dz)
            inside=ear*smooth(-.012,.003,dz)*bell((ax-.092)/.038)
            # Undercoat, guard hair and a pale countershaded belly. Colour is
            # stored in the vertex colour space. Fine bands belong to the shader.
            sep=np.clip((y-h+.08)/.20,0.,1.)
            c=np.tile([.634,.37,.178] if dog else [.509,.459,.412],(len(x),1))
            c=mix(c,[.452,.211,.067] if dog else [.32,.269,.24],
                  .62*sep*smooth(.37,.07,z))
            cream=np.array([.913,.831,.72] if dog else [.879,.853,.803])
            bib=smooth(.22,.325,z)*smooth(-.025,-.101,dy)*smooth(.118,.067,ax)
            cheek=smooth(-.015,-.066,dy+.14*(ax-.075))*smooth(.0,.060,dz)*smooth(.15,.094,ax)
            stop=smooth(.120,.193,dz)*smooth(-.019,-.06,dy) if dog else smooth(.087,.132,dz)*smooth(-.009,-.057,dy)
            jaw=smooth(.301,.378,z)*smooth(-.044,-.096,dy)
            c=mix(c,cream,np.maximum.reduce([ventral,bib,cheek,stop,jaw,smooth(.146,.047,y)]))
            if dog:
                c=mix(c,cream,.83*bell((ax-.053)/.019)*bell((dy-.032-.132*(ax-.05))/.011)*smooth(.038,.067,dz))
            else:
                c=mix(c,cream,.74*bell((ax-.042)/.028)*bell((dy+.011)/.029)*smooth(.045,.079,dz))
            orbit=np.hypot(ax-(.046 if dog else .043),dy+.001)
            c=mix(c,[.19,.103,.066],.79*smooth(.034,.011,orbit)*smooth(.045,.078,dz))
            c=mix(c,[.239,.116,.067] if dog else [.246,.199,.171],.80*ear)
            c=mix(c,[.775,.486,.315] if dog else [.818,.539,.513],inside)
            # Sample ambient occlusion on a hemisphere of short rays through
            # the same distance field, independent of the world light.
            from scipy.ndimage import map_coordinates
            normal=m.vertex_normals
            origin=m.vertices
            ao=np.zeros(len(origin))
            total=np.zeros(len(origin))
            for ray in range(32):
                a=2.39996323*ray; b=1-2*(ray+.5)/32; r=np.sqrt(1-b*b)
                d=np.array([np.cos(a)*r,b,np.sin(a)*r])
                cosine=np.maximum(0,normal@d)
                weight=np.zeros(len(origin))
                for reach in [.010,.024,.051,.092]:
                    sample=(origin+normal*.003+reach*d-lo)/step
                    sdf=map_coordinates(grid,sample.T,order=1,cval=.1)
                    weight=np.maximum(weight,smooth(.005,-.004,sdf)*(1-reach/.133))
                total+=cosine
                ao+=weight*cosine
            if total.min()<.01:raise ValueError("zero normal")
            c*=(1-.69*(ao/total))[:,None]
        export(kind+level,m,c,15)
        print(kind,level,len(m.vertices),m.bounds)
for name in sys.argv[1:]:make(name)
