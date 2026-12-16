"""Extract the head and hands only from MPFB core assets. CC0, see Credits."""
import numpy as np, gzip, pathlib,sys
import trimesh
root=pathlib.Path(sys.argv[1])
v=[]
groups={}
for line in open(root/'base.obj'):
    l=line.strip().split()
    if not l: continue
    if l[0]=='v': v.append(list(map(float,l[1:])))
    if l[0]=='g':
        faces=groups.setdefault(l[1],[])
    if l[0]=='f':
        ids=[int(q.split('/')[0])-1 for q in l[1:]]
        for j in range(1,len(ids)-1):faces.append([ids[0],ids[j],ids[j+1]])
for sex in ('male','female'):
    p=np.array(v)
    for line in gzip.open(root/('asian-'+sex+'-young.target.gz')):
        if line.startswith(b'#'):continue
        a=line.split()
        p[int(a[0])]+=np.array(a[1:],float)
    p*=0.1
    body=np.array(groups['body'])
    p[:,1]-=p[body][:,:,1].min()
    joints={k[6:]:p[np.unique(g)].mean(axis=0) for k,g in groups.items() if k.startswith('joint-')}
    from common import export,mix,norm,smooth
    eye=joints['l-eye'].copy()
    eye[0]=0
    q=(p-eye)*(1.045 if sex=='male' else 1.09)
    mask=(q[:,1]>-.14)&(abs(q[:,0])<.103)
    head=trimesh.Trimesh(q,body[mask[body].all(axis=1)])
    head=max(head.split(only_watertight=False),key=lambda x:len(x.faces))
    raw=head.copy()
    head=head.subdivide()
    trimesh.smoothing.filter_laplacian(head,lamb=.48,iterations=3,volume_constraint=False)
    x,y,z=head.vertices.T
    x=np.abs(x)
    c=np.tile([.82,.602,.474],(len(x),1))
    front=smooth(-.008,.014,z)
    c=mix(c,[.79,.423,.347],.45*front*np.exp(-((x-.044)/.019)**2-((y+.024)/.016)**2))
    lip=.075 if sex=='male' else .068
    bow=y+lip-.0025*(x/.02)**2+.0013*np.cos(x*340)
    c=mix(c,[.77,.37,.328],np.exp(-(x/.019)**4-(bow/.007)**2)*front)
    c=mix(c,[.40,.188,.137],np.exp(-(x/.019)**4-(bow/.0018)**2)*front*.7)
    orbit=front*np.exp(-((x-.033)/.019)**4-((y+.0008)/.009)**2)
    c=mix(c,[.57,.293,.198],orbit*.32)
    ridge=.016+.0038*np.exp(-((x-.040)/.013)**2)-.003*smooth(.04,.055,x)
    brow=front*np.exp(-((y-ridge)/(.0028 if sex=='female' else .0034))**2-((x-.034)/.018)**4)
    c=mix(c,[.19,.12,.078],brow*.91)
    # Gradual shadow under the nose with two tiny nostril recesses.
    c*=1-(.09*np.exp(-((y+.044)/.009)**2-(x/.016)**2)*front)[:,None]
    c=mix(c,[.25,.112,.085],front*np.exp(-((x-.009)/.0036)**2-((y+.046)/.0028)**2)*.8)

    def reduced(mesh,colors,name,material):
        from scipy.spatial import cKDTree
        low=mesh.simplify_quadric_decimation(face_count=680)
        export(name+'Low',low,colors[cKDTree(mesh.vertices).query(low.vertices)[1]],material)

    hairline=.058-.021*(x/.061)**2-.113*smooth(-.027,-.112,z)+.003*np.sin(x*88)
    hairline=np.maximum(hairline,-.074)
    # Keep the helix and earlobe clear of the generated hair cap.
    earCenter=-.076 if sex=='female' else -.085
    ear=np.clip(1-((z-earCenter)/.038)**2,0,1)**.45
    hairline=np.maximum(hairline,-.075+.108*ear*smooth(.048,.069,x))
    # Pull the open boundary to the surface, avoiding a hanging sheet at the ears.
    weight=smooth(.0,.037,y-hairline)
    c=mix(c,[.168,.12,.084],smooth(-.003,.008,y-hairline))
    from expression import bake
    export(sex,head,bake(root,sex,q,raw,head,c),20)
    from contour import finish
    finish(sex)
    # The small face also needs the final lips, with a sealed mouth.
    from distance import bake as distant
    distant(sex)
    ids=(y>hairline)&(y>-.092)
    hair=head.copy()
    hair.vertices+=head.vertex_normals*(.0017+weight*(.008+.002*np.sin(z*96+x*60)+.014*smooth(.024,.108,y)))[:,None]
    hair.vertices[:,1]-=(1-weight)*(y-hairline)*.92*(1-.84*ear)
    hair.update_faces(ids[hair.faces].all(axis=1))
    hair.remove_unreferenced_vertices()
    trimesh.smoothing.filter_laplacian(hair,lamb=.37,iterations=3,volume_constraint=False)
    x,y,z=hair.vertices.T
    c=np.array([.144,.107,.086])[None,:]*(1+.21*np.sin(x*551+y*33))[:,None]
    export(sex+'Hair',hair,c,21)
    reduced(hair,c,sex+'Hair',21)
    hand=joints['l-hand']
    arm=norm(joints['l-finger-3-4']-hand)
    side=norm(np.cross(arm,[0,0,1]))
    mat=np.array([side,-arm,np.cross(side,-arm)])
    q=(p-hand)@mat.T
    mask=(q[:,1]<.032)&(q[:,1]>-.23)&(np.linalg.norm(q,axis=1)<.25)&(p[:,0]>.30)
    hand=trimesh.Trimesh(q,body[mask[body].all(axis=1)])
    export(sex+'Hand',hand,np.tile([.783,.551,.424],(len(hand.vertices),1)),20)
