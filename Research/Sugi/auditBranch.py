import json, math, pathlib, struct, hashlib, sys, zlib
from itertools import islice
from math import dist, sqrt
p=pathlib.Path(sys.argv[1])
def norm(p):return math.sqrt(sum(x*x for x in p))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def cross(a,b):return tuple(a[(i+1)%3]*b[(i+2)%3]-a[(i+2)%3]*b[(i+1)%3] for i in range(3))
def dot(a,b):return sum(x*y for x,y in zip(a,b))
for n in ('sugi','sugiFar'):
  m=json.loads((p/(n+'.json')).read_text())
  pts=m['vertices'];i=m['indices']
  assert all(len(s)==9 and all(map(math.isfinite,s)) and abs(norm(s[3:6])-1)<1e-6 and 0<=s[8]<=1 and 0<=s[6]<=1 and math.isclose(s[7],1-s[2]) for s in pts)
  assert len(i)==(36 if n=='sugi' else 12) and set(i)==set(range(len(pts)))
  dots=[]
  for a,b,c in zip(i[::3],i[1::3],i[2::3]):
   aa,bb,cc=pts[a],pts[b],pts[c]
   N=cross(sub(bb[:3],aa[:3]),sub(cc[:3],aa[:3]))
   assert norm(N)>1e-7 and N[1]>0
   dots.extend(dot(N,q[3:6])/norm(N) for q in (aa,bb,cc))
  assert min(dots)>.5 and pts[1][:3]==[0,0,0]
  print(n,'vertices',len(pts),'triangles',len(i)//3,'min dot',round(min(dots),4))
png=(p/'sugi.png').read_bytes();assert png.startswith(b'\x89PNG\r\n\x1a\n')
hdr=struct.unpack('>IIBBBBB',png[16:29])
assert hdr==(512,512,8,4,0,0,0)
pos=8;image=b''
while pos<len(png):
 n=int.from_bytes(png[pos:pos+4],'big');key=png[pos+4:pos+8];value=png[pos+8:pos+8+n]
 assert zlib.crc32(key+value)==int.from_bytes(png[pos+8+n:pos+12+n],'big')
 if key==b'IDAT':image+=value
 pos+=n+12
pixels=zlib.decompress(image)
assert len(pixels)==512*1025
assert all(pixels[t]==0 for t in range(0,len(pixels),1025))
alpha=[x/255 for j in range(512) for x in pixels[j*1025+2:(j+1)*1025:2]]
assert max(alpha[0:512])<.05 and max(alpha[::512])<.05 and max(alpha[511::512])<.05
assert alpha[511*512+256]>.9 and .22<sum(alpha)/len(alpha)<.46
print('png sha256',hashlib.sha256(png).hexdigest())
print("coverage per mip / threshold at constant occupancy")
w=512
while w>=4:
 a=sorted(alpha,reverse=True)
 if w==512:base=sum(x>=.32 for x in a)/len(a)
 print(w,' '.join(str(round(sum(x>=l for x in a)/len(a),3)) for l in (.30,.32,.375,.40,.44,.48,.5,.55,.6)),round(a[int(len(a)*base)],3))
 alpha=[.25*(val+alpha[i+1]+alpha[i+w]+alpha[i+1+w]) for i,val in enumerate(alpha) if i%2==0 and i//w%2==0]
 w//=2
shoots=json.loads((p/'sugiShoots.json').read_text())
assert len(shoots)==897 and shoots[0][:3]==[0,0,0]
assert all(len(s)==12 and all(map(math.isfinite,s)) and
           0<s[10]<s[9]<.01 and 0<s[11]<1 and
           dist(s[:3],s[6:9])>.006 and max(abs(u) for u in s[:9])<=1
           for s in shoots)
print(len(shoots),"individual shoot curves")
