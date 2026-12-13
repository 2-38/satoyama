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
    head=head.subdivide()
    trimesh.smoothing.filter_laplacian(head,lamb=.48,iterations=3,volume_constraint=False)
    x,y,z=head.vertices.T
    x=np.abs(x)
    c=np.tile([.82,.602,.474],(len(x),1))
    front=smooth(-.008,.014,z)
    c=mix(c,[.79,.423,.347],.45*front*np.exp(-((x-.044)/.019)**2-((y+.024)/.016)**2))
    c=mix(c,[.62,.29,.243],smooth(.025,.013,x)*smooth(.009,.003,abs(y+(.075 if sex=='male' else .068)))*front)
    c=mix(c,[.30,.12,.104],(z<.018)*front*smooth(.024,.012,x)*smooth(.008,.003,abs(y+.075)))
    c=mix(c,[.38,.17,.12],front*smooth(.021,.013,abs(x-.031))*smooth(.011,.002,abs(y+.001))*.48)
    brow=.47*front*smooth(.0038,.001,abs(y-.015+.37*abs(x-.037)))*smooth(.024,.016,abs(x-.034))
    c=mix(c,[.125,.093,.07],brow)
    # Gradual shadow under the nose with two tiny nostril recesses.
    c*=1-(.09*np.exp(-((y+.044)/.009)**2-(x/.016)**2)*front)[:,None]
    c=mix(c,[.25,.112,.085],front*np.exp(-((x-.009)/.0036)**2-((y+.046)/.0028)**2)*.8)
    export(sex,head,c,20)
    def reduced(mesh,colors,name,material):
        from scipy.spatial import cKDTree
        low=mesh.simplify_quadric_decimation(face_count=680)
        export(name+'Low',low,colors[cKDTree(mesh.vertices).query(low.vertices)[1]],material)
    reduced(head,c,sex,20)
    hairline=.049-.013*(x/.056)**2-.145*smooth(-.005,-.094,z)+.002*np.sin(x*218)
    ids=(y>hairline)&(y>-.092)
    hair=head.copy()
    hair.vertices+=head.vertex_normals*(.009+.003*np.sin(z*96+x*60)+.012*smooth(.024,.108,y))[:,None]
    hair.update_faces(ids[hair.faces].all(axis=1))
    hair.remove_unreferenced_vertices()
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
