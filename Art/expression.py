"""Bake sparse head-only blend shapes and vertex paint. See Research/Portraits.md."""
import io, zipfile
from scipy.spatial import cKDTree
from PIL import Image
import numpy as np
import trimesh

def bake(root, sex, q, raw, head, paint):
    # Preserve source topology through the exact same subdivision as the hair cap.
    nearest=cKDTree(q).query(raw.vertices)[1]
    scale=.1045 if sex=='male' else .109
    def delta(name):
        directory='visemes02/targets/visemes' if name.startswith('viseme') else 'faceunits01/targets/faceunits'
        d=np.loadtxt(root/directory/(name+'.target'))
        a=np.zeros_like(q)
        a[d[:,0].astype(int)]=d[:,1:]*scale
        return a
    def both(key):
        return delta(key+'Left')+delta(key+'Right')
    shapes=np.stack([both('eyeBlink'),both('mouthSmile')*.67+both('cheekSquint')*.28,
                       both('mouthFrown')*.5+delta('browInnerUp')*.34,
                       delta('viseme_aa'),delta('viseme_O'),delta('viseme_I'),
                       delta('browInnerUp')*.65+both('browOuterUp')*.43],axis=1)
    uv=[]
    coords=np.zeros((len(q),2))
    for line in open(root/'base.obj'):
        if line.startswith('vt '):uv.append(list(map(float,line.split()[1:3])))
        if line.startswith('g '):body=line.split()[1]=='body'
        if line.startswith('f ') and body:
            for item in line.split()[1:]:
                i,j=map(int,item.split('/')[:2])
                coords[i-1]=uv[j-1]
    raw.vertex_attributes['uv']=coords[nearest]
    raw.vertex_attributes['motion']=shapes[nearest].reshape(len(nearest),-1)
    sub=raw.subdivide()
    # Smooth deltas with the same operator used for the neutral face.
    lap=trimesh.smoothing.laplacian_calculation(sub)
    def smooth(a):
        for _ in range(3):a=a*.52+.48*(lap@a)
        return a
    assert np.max(abs(smooth(sub.vertices)-head.vertices))<1e-6
    motion=smooth(sub.vertex_attributes['motion']).reshape(len(head.vertices),-1,3)
    package='skins02' if sex=='male' else 'skins01'
    with zipfile.ZipFile(root/(package+'.zip')) as z:
        path=next(n for n in z.namelist() if '/toigo_light_skin_'+sex+'_bronze/' in n and n.endswith('.png') and 'diffuse' in n)
        img=Image.open(io.BytesIO(z.read(path)))
        u,v=sub.vertex_attributes['uv'].T
        rgb=np.array([img.getpixel((int(a*(img.width-1)),int((1-b)*(img.height-1))))[:3] for a,b in zip(u,v)])/255.
    x,y,z=head.vertices.T
    x=abs(x)
    ref=np.median(rgb[(y>.028)&(y<.046)&(x<.033)&(z>0)],axis=0)
    ratio=np.clip(rgb/ref,.19,1.32)
    curvature=np.sum((lap@head.vertices-head.vertices)*head.vertex_normals,axis=1)
    shade=np.clip(1.-140*curvature,.57,1.04)
    weight=np.clip((z+.11)*12,0,1)*np.clip((y+.129)*28,0,1)
    near=paint*(1-weight[:,None]*.7)+np.array([.83,.614,.49])*ratio*(weight[:,None]*.7)
    # Keep hair roots dark, and recesses of the mouth out of direct light.
    near=np.where((y>.039)[:,None],np.minimum(near,paint*1.05),near)
    near*=shade[:,None]
    line=.076 if sex=='male' else .069
    recess=np.exp(-((y+line)/.006)**2-(x/.017)**4)*np.clip((.024-z)*180,0,1)*np.clip((z+.012)*80,0,1)
    near*=1-.70*recess[:,None]
    nostril=np.exp(-((y+.044)/.009)**2-(x/.016)**4)*np.clip(z*85,0,1)
    near+=(np.minimum(near,paint)-near)*nostril[:,None]*.67
    print(sex,ref,near.min(),near.max(),motion.min(),motion.max())
    # Mapped triangular strands already follow the eyelid and the brow.
    # Keep only a fraction of independent strands; export compact disconnected faces.
    parts=[]
    for group in ['eyebrows','eyelashes']:
        folder=root/(group+'01')/group/('mindfront_'+group+'_01')
        spec=next(folder.glob('*.mhclo')).read_text()
        assert '# license CC0' in spec
        a=np.loadtxt(io.StringIO(spec.split('verts 0')[1]))
        ix=a[:,:3].astype(int)
        w=a[:,3:6]
        xyz=np.einsum('ij,ijk->ik',w,q[ix])+a[:,6:]*scale
        shift=np.einsum('ij,ijkl->ikl',w,shapes[ix])
        tris=[]
        for line in next(folder.glob('*.obj')).read_text().splitlines():
            if line.startswith('f '):
                vs=[int(t.split('/')[0])-1 for t in line.split()[1:]]
                for j in range(1,len(vs)-1):tris.append([vs[0],vs[j],vs[j+1]])
        mesh=trimesh.Trimesh(xyz,tris,process=False)
        comp=trimesh.graph.connected_component_labels(mesh.edges,node_count=len(xyz))
        keep=comp%(3 if group=='eyebrows' else 4)==0
        select=np.flatnonzero(keep)
        idx=np.cumsum(keep)-1
        faces=idx[mesh.faces[keep[mesh.faces].all(axis=1)]]
        compact=trimesh.Trimesh(xyz[select],faces,process=False)
        print(group,len(select),compact.bounds)
        if group=='eyebrows':
            # Hair diameter is subpixel at normal conversation distance.
            # Bake a soft root shadow from the density of all strands.
            dist=cKDTree(xyz[:,:2]).query(head.vertices[:,:2],k=18)[0]
            density=np.exp(-(dist/.0029)**2).mean(axis=1)*(z>0)
            near*=1-.28*density[:,None]
        parts.append(compact)
        motion=np.concatenate([motion,shift[select]])
    import common
    strands=trimesh.util.concatenate(parts)
    common.export(sex+'Lids',strands,np.tile([.159,.102,.084],(len(strands.vertices),1)),21)
    # Quantize positional deltas to 0.05mm. Store normal deltas on the face only.
    with open('Assets/'+sex+'.pose','wb') as f:
        for channel in motion.transpose(1,0,2):
            posed=trimesh.Trimesh(head.vertices+channel[:len(head.vertices)],head.faces,process=False)
            dn=np.zeros_like(channel)
            dn[:len(head.vertices)]=posed.vertex_normals-head.vertex_normals
            data=np.rint(np.column_stack((channel*20000,dn*4096)))
            ids=np.flatnonzero((abs(data[:,:3])>=1).any(axis=1)|(abs(data[:,3:])>=128).any(axis=1))
            assert max(ids)<32768 and np.max(abs(data))<32768
            f.write(np.array([len(ids)],'<u2').tobytes())
            f.write(np.column_stack((ids,data[ids])).astype('<i2').tobytes())
    return near
