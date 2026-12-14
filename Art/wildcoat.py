"""Bind poses for the two woodland mammals. All geometry is authored here.

Adult silhouettes in metres after the renderer's scale (.55 / .715).
Nominal lengths, not scans and not measurements of this game's characters.
Japanese hare, species account incl. pinna and hind foot ranges:
https://kankyojoho.pref.aichi.jp/rdb/pdf/animals/species/honyu/%E3%83%8B%E3%83%9B%E3%83%B3%E3%83%8E%E3%82%A6%E3%82%B5%E3%82%AE.pdf
Honshu fox, head/body and tail:
https://www.pref.kyoto.jp/kankyo/rdb/bio/db/man0033.html
"""
import numpy as np
from common import smooth, mix


def form(kind, muscle, face):
    lapine = kind == 'hare'
    if lapine:
        # Hunched pelvis and lower brisket. The heel folds forward beneath
        # the haunch. The ears diverge backwards above a short cranium.
        muscle((0,.287,-.173),(.145,.209,.214),.046,.16)
        muscle((0,.312,-.008),(.127,.169,.233),.052,-.13)
        muscle((0,.30,.131),(.121,.174,.17),.047,.046)
        muscle((0,.385,.188),(.098,.164,.104),.047,-.53)
        muscle((0,.424,.247),(.091,.112,.111),.041)
        muscle((0,.332,.236),(.083,.095,.064),.026)
        face(0,.005,-.018,(.092,.094,.113),.024,-.21)
        face(0,-.024,.034,(.092,.073,.093),.024,-.32)
        face(0,.018,.061,(.056,.042,.088),.017,-.61)
        face(0,-.031,.097,(.049,.041,.065),.012,-.446)
        face(0,-.081,.089,(.047,.025,.049),.009)
    else:
        # A much narrower canid. Crest to chest, lifted abdomen, lean hock.
        muscle((0,.428,-.229),(.100,.136,.151),.034,-.13)
        muscle((0,.456,-.069),(.091,.103,.243),.037)
        muscle((0,.412,.091),(.109,.158,.214),.043,.17)
        muscle((0,.456,.2),(.119,.17,.132),.039,-.34)
        muscle((0,.504,.27),(.108,.163,.102),.035,-.61)
        muscle((0,.56,.31),(.093,.118,.129),.046,-.45)
        # The nasal bridge slopes continuously down from the forehead.
        # Its upper edge is almost straight below the inner canthus.
        face(0,.012,-.026,(.091,.092,.113),.021)
        face(0,-.031,.019,(.094,.067,.089),.021,-.13)
        face(0,.017,.038,(.069,.051,.073),.019,-.57)
        face(0,-.025,.108,(.040,.043,.097),.017,-.42)
        face(0,-.049,.139,(.036,.031,.081),.013,-.197)
        face(0,-.082,.129,(.032,.022,.073),.006,.095)
    for s in (-1,1):
        if lapine:
            face(.061*s,-.042,.034,(.037,.051,.053),.019)
            face(.023*s,-.064,.113,(.033,.033,.045),.009,-.13)
            face(.061*s,.032,.046,(.033,.022,.037),.017,-.27,-s*.21)
            face(.084*s,.011,.056,(.026,.019,.026),.006,subtract=True)
            # Rolled margin and cupped interior, with asymmetrical posture.
            for j in range(19):
                t=j/18
                wide=np.sqrt(max(.01,1-((t-.48)/.56)**2))
                x=s*(.041+.054*t)
                y=.067+(.183+.009*s)*t
                z=-.046-(.083+.015*s)*t+.013*np.sin(t*2.7)
                face(x,y,z,(.037*wide,.027-.008*t,.017*wide+.003),.004,.44,-.29*s)
            for j in range(17):
                t=j/16
                wide=np.sqrt(max(.01,1-((t-.5)/.54)**2))
                x=s*(.052+.043*t)
                y=.096+(.141+.009*s)*t
                z=-.033-(.070+.015*s)*t+.011*np.sin(t*2.7)
                face(x,y,z,(.026*wide,.022,.013),.003,.44,-.29*s,True)
            x=s*.070
            muscle((x,.235,.151),(.045,.14,.064),.029,-.31)
            muscle((x,.114,.163),(.026,.103,.031),.013,-.15)
            muscle((x,.036,.208),(.032,.029,.063),.009)
            # Tucked stifle curves around the long, nearly horizontal tarsus.
            b=s*.103
            muscle((b,.227,-.185),(.064,.174,.144),.038,.54)
            muscle((b,.132,-.153),(.054,.106,.096),.020,-.79)
            # Leave a rounded heel at the end of the tibia. The tarsus
            # is folded underneath here, and extends away during takeoff.
            muscle((b,.099,-.224),(.037,.046,.094),.017,.64)
            muscle((b,.066,-.265),(.032,.036,.039),.010)
            for j in (-1,0,1):
                muscle((x+j*.017,.019,.25-.009*abs(j)),(.014,.018,.035),.003)
        else:
            # Lean muzzle and cheek ruff. Narrow wedge-shaped eye sockets.
            face(s*.069,-.025,.004,(.040,.057,.090),.016,-.22,-.12*s)
            face(s*.054,.022,.057,(.030,.022,.034),.017,-.31,-.41*s)
            face(s*.052,.001,.091,(.023,.016,.019),.007,0,-.38*s,True)
            face(s*.021,-.061,.163,(.022,.024,.047),.011,-.11)
            # Black-backed pinna, with an open concha and a rolled helix.
            for j in range(18):
                t=j/17
                face(s*(.074+.031*t),.054+.151*t,-.021-.023*t,
                     (.056-.049*t*t,.033-.023*t,.034-.023*t),.007)
            face(s*.090,.123,-.002,(.041,.083,.026),.004,.198,-s*.24,True)
            face(s*.061,.078,.002,(.017,.023,.013),.006)
            x=s*.073
            muscle((x,.385,.178),(.047,.141,.074),.035,-.24)
            muscle((x,.305,.154),(.032,.082,.039),.021,-.34)
            muscle((x,.188,.175),(.024,.134,.029),.011,.15)
            muscle((x,.071,.195),(.019,.055,.022),.01,.06)
            muscle((x,.385,-.222),(.051,.164,.092),.038,.35)
            muscle((x,.288,-.164),(.038,.068,.059),.025,-.45)
            muscle((x,.226,-.223),(.029,.120,.036),.018,-.728)
            muscle((x,.147,-.299),(.024,.041,.025),.013)
            muscle((x,.086,-.287),(.020,.072,.022),.010,.16)
            for z in (.216,-.26):
                muscle((x,.033,z),(.032,.028,.048),.011,-.15)
                for j in (-1.5,-.5,.5,1.5):
                    muscle((x+j*.014,.018,z+.043-.009*abs(j)),(.011,.017,.024),.003)


def hind_foot():
    """A closed shell centred on the heel, with a moving set of toes.

    The hare folds its long foot flat against its haunch. Meshing them
    together would seal the crease and stretch skin through the air.
    Return the left side in the same space as the original rig.
    """
    import trimesh
    from skimage.measure import marching_cubes

    step=.0013
    x,y,z=np.ogrid[-.05:.051:step,-.012:.12:step,-.331:.018:step]
    phi=np.full((x.size,y.size,z.size),1.,np.float32)
    def add(center,extent,angle,k):
        a,b,c=extent
        q=x-center[0]
        v,w=y-center[1],z-center[2]
        ca,sa=np.cos(angle),np.sin(angle)
        d=np.sqrt((q/a)**2+((v*ca+w*sa)/b)**2+((w*ca-v*sa)/c)**2)
        field=(d-1)*min(extent)
        soft=np.maximum(0,k-np.abs(field-phi))/k
        phi[:]=np.minimum(phi,field)-soft*soft*k*.25
    add((0,.062,-.265),(.028,.031,.036),0,.006)
    add((0,.046,-.207),(.027,.028,.092),.265,.011)
    add((0,.031,-.137),(.031,.027,.058),.107,.008)
    add((0,.025,-.101),(.035,.024,.041),.11,.006)
    for j in (-1,0,1):
        add((j*.020,.019,-.073-abs(j)*.005),(.014,.017,.032),-.064,.0029)
    v,f,_,_=marching_cubes(phi,0)
    foot=trimesh.Trimesh(v*step+np.array([.053,-.012,-.331]),f)
    foot.fix_normals()
    if not foot.is_volume: raise ValueError("open heel")
    return foot


def pigment(kind, m, head, ventral):
    x,y,z=m.vertices.T
    a=abs(x)
    _,v,u=(m.vertices-head).T
    def bell(x):return np.exp(-x*x)
    if kind=='hare':
        c=np.tile([.528,.379,.244],(len(x),1))
        light=np.array([.841,.765,.646])
        c=mix(c,[.386,.276,.198],.92*smooth(.34,.51,y)*smooth(.29,.05,z))
        bib=smooth(.175,.303,z)*smooth(-.032,-.151,v)
        c=mix(c,light,np.maximum.reduce([ventral,bib,smooth(.15,.032,y)*.75]))
        c=mix(c,light,smooth(-.05,-.088,v)*smooth(.03,.116,u)*.76)
        lid=np.hypot(a-.084,v-.011)
        c=mix(c,light,.74*smooth(.054,.028,lid)*smooth(.0,.033,u))
        c=mix(c,[.332,.224,.131],.61*bell(a/.013)*smooth(.092,.142,u))
        c=mix(c,[.238,.147,.098],.81*smooth(.027,.011,lid)*smooth(.0,.034,u))
        ear=smooth(.057,.1,v)
        inside=ear*smooth(-.053,-.025,u+.4*(v-.085))*bell((a-.045-.29*(v-.065))/.026)
        c=mix(c,[.73,.491,.384],inside)
        rim=smooth(.194,.267,v)
        c=mix(c,[.167,.117,.099],rim)
    else:
        c=np.tile([.653,.360,.161],(len(x),1))
        c=mix(c,[.448,.293,.207],smooth(.44,.59,y)*smooth(.28,-.02,z))
        chest=smooth(.21,.32,z)*smooth(-.049,-.147,v)*smooth(.178,.29,y)
        jaw=smooth(-.012,-.048,v+.28*(u-.05)-.245*(a-.04))*smooth(-.072,.067,u)
        c=mix(c,[.942,.866,.748],np.maximum.reduce([jaw,chest,ventral*.79]))
        boot=smooth(.295,.112,y)*smooth(.08,.161,abs(z))*smooth(.025,.062,a)
        c=mix(c,[.149,.119,.102],boot*.94)
        cheek=bell((v+.026+.14*(u-.02))/.025)*smooth(.049,.106,a)
        c=mix(c,[.948,.793,.622],cheek*.64)
        brow=bell((a-.054)/.029)*bell((v-.029)/.016)*smooth(.015,.074,u)
        c=mix(c,[.882,.675,.439],brow*.67)
        orbit=bell((a-.052)/.026)*bell((v-.003)/.012)*smooth(.036,.069,u)
        stripe=bell((v+.002+.61*(u-.093))/.0061)*smooth(.089,.10,u)*smooth(.147,.097,u)
        c=mix(c,[.161,.104,.074],np.maximum(.93*orbit,stripe*.85)*smooth(.014,.042,a))
        # Light lateral fringe around the darker interior.
        e=smooth(.086,.116,v)
        surround=smooth(-.025,-.003,u+.2*(v-.104))
        c=mix(c,[.185,.123,.096],e*smooth(.058,.108,a))
        c=mix(c,[.946,.811,.638],e*surround)
        pocket=smooth(-.011,-.029,u+.21*(v-.124))*bell((a-.09)/.043)
        c=mix(c,[.467,.267,.208],e*pocket*smooth(.200,.13,v))
        rim=bell((a-.104+.19*(.21-v))/.037)
        c=mix(c,[.198,.149,.118],smooth(.175,.21,v)*rim)
    return c
