import numpy as np
def export(name,mesh,color,material):
    v=np.asarray(mesh.vertices)
    pos=np.column_stack((v,np.zeros(len(v))))
    n=np.column_stack((mesh.vertex_normals,np.broadcast_to(material,len(v))))
    c=np.column_stack((color,np.ones(len(v))))
    with open('Assets/'+name+'.mesh','wb') as f:
        f.write(np.array([len(v),mesh.faces.size],'<u4').tobytes())
        f.write(np.column_stack((pos,n,c)).astype('<f4').tobytes())
        f.write(np.asarray(mesh.faces,'<u4').tobytes())
def mix(a,b,w):
    return np.asarray(a)+(np.asarray(b)-np.asarray(a))*np.asarray(w)[:,None]
def norm(x):
    return x/np.linalg.norm(x)
def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)
