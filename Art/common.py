import numpy as np
def export(name,mesh,color,material,signal=0):
    v=np.asarray(mesh.vertices)
    pos=np.column_stack((v,np.broadcast_to(signal,len(v))))
    n=np.column_stack((mesh.vertex_normals,np.broadcast_to(material,len(v))))
    c=np.column_stack((color,np.ones(len(v))))
    with open('Assets/'+name+'.mesh','wb') as f:
        f.write(np.array([len(v),mesh.faces.size],'<u4').tobytes())
        f.write(np.column_stack((pos,n,c)).astype('<f4').tobytes())
        f.write(np.asarray(mesh.faces,'<u4').tobytes())
def export_rig(name,bones,joints,weights):
    import struct
    assert len(joints)==len(weights)
    with open('Assets/'+name+'.rig','wb') as f:
        f.write(b'RIG1')
        f.write(struct.pack('<III',len(bones),len(joints),0))
        for b in bones:
            parent,head,tail,rad=b[1],b[2],b[3],b[4]
            f.write(struct.pack('<ifffffff',int(parent),
                                float(head[0]),float(head[1]),float(head[2]),
                                float(tail[0]),float(tail[1]),float(tail[2]),float(rad)))
        j=np.asarray(joints,dtype=np.uint8)
        w=np.asarray(weights,dtype=np.uint8)
        assert j.shape==(len(joints),4) and w.shape==(len(weights),4)
        assert np.all(w.sum(axis=1)==255), "skin weights must sum to 255"
        packed=np.empty((len(joints),8),dtype=np.uint8)
        packed[:,0:4]=j
        packed[:,4:8]=w
        f.write(packed.tobytes())
def mix(a,b,w):
    return np.asarray(a)+(np.asarray(b)-np.asarray(a))*np.asarray(w)[:,None]
def norm(x):
    return x/np.linalg.norm(x)
def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)
