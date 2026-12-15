// Satoyama | precompute the two pendant visibilities and the short and
// long sky paths in an empty flat. See bake.sh for the generating commands.
// The input is emitted by the same Swift templates used by the game.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <limits>
#include <stdexcept>
#include <string>
#include <vector>
using std::min;
using std::max;

struct V {
    float x,y,z;
    float operator[](int i) const {return i==0?x:(i==1?y:z);}
};
struct Vertex { V p; float s; V n; float mat; V c; float t; };
static_assert(sizeof(Vertex)==48);
V operator-(V a,V b){return {a.x-b.x,a.y-b.y,a.z-b.z};}
V operator+(V a,V b){return {a.x+b.x,a.y+b.y,a.z+b.z};}
V operator*(V a,V b){return {a.x*b.x,a.y*b.y,a.z*b.z};}
V operator*(V a,float b){return a*V{b,b,b};}
float dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float length(V a){return sqrtf(dot(a,a));}
V cross(V a,V b){return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
V smaller(V a,V b){return {min(a.x,b.x),min(a.y,b.y),min(a.z,b.z)};}
V larger(V a,V b){return {max(a.x,b.x),max(a.y,b.y),max(a.z,b.z)};}
struct Ray {
    V origin,dir,inv;
    Ray(V a,V d):origin(a),dir(d),inv{rcp(d.x),rcp(d.y),rcp(d.z)}{}
    static float rcp(float x){return fabsf(x)<1e-11f?copysignf(1e11f,x):1.f/x;}
};
struct Triangle {
    V p,a,b,center;
    bool intersect(const Ray& r,float& limit) const {
        const auto h=cross(r.dir,b);
        float d=dot(a,h);
        if(fabsf(d)<1e-11f)return false;
        const V s=r.origin-p;
        const float u=dot(s,h)/d;
        if(u<0.f || u>1.f)return false;
        const V t=cross(s,a);
        const float v=dot(r.dir,t)/d;
        if(v<0.f || v+u>1.f)return false;
        const float z=dot(b,t)/d;
        if(z<=0.00002f || z>=limit)return false;
        limit=z;
        return true;
    }
};
struct Node {
    V lo={9,9,9},hi={-9,-9,-9};
    int begin,end,first=-1,second=-1,axis=-1;
    bool overlaps(const Ray& r,float stop) const {
        V a=(lo-r.origin)*r.inv,b=(hi-r.origin)*r.inv;
        V start=smaller(a,b),finish=larger(a,b);
        float l=max(max(start.x,start.y),max(start.z,0.f));
        float h=min(min(finish.x,finish.y),min(finish.z,stop));
        return l<=h;
    }
};
struct Room {
    std::vector<Triangle> triangles;
    std::vector<Node> nodes;
    int split(int from,int to) {
        Node n;
        n.begin=from;n.end=to;
        for(int i=from;i<to;i++) {
            auto t=triangles[i];
            n.lo=smaller(n.lo,smaller(t.p,smaller(t.p+t.a,t.p+t.b)));
            n.hi=larger(n.hi,larger(t.p,larger(t.p+t.a,t.p+t.b)));
        }
        n.lo=n.lo-V{1e-6f,1e-6f,1e-6f};
        n.hi=n.hi+V{1e-6f,1e-6f,1e-6f};
        int id=int(nodes.size());
        nodes.push_back(n);
        if(to-from>6) {
            V span=n.hi-n.lo;
            int a=span.x>span.y?0:1;
            if(span.z>span[a])a=2;
            int mid=(from+to)/2;
            std::stable_sort(triangles.begin()+from,triangles.begin()+to,
                 [a](const Triangle& a0,const Triangle& b0){return a0.center[a]<b0.center[a];});
            int left=split(from,mid),right=split(mid,to);
            nodes[id].first=left;
            nodes[id].second=right;
            nodes[id].axis=a;
        }
        return id;
    }
    template<bool nearest>
    bool trace(const Ray& r,int index,float& length)const {
        const auto& n=nodes[index];
        if(!n.overlaps(r,length))return false;
        if(n.first<0) {
            bool hit=false;
            for(int i=n.begin;i<n.end;i++)if(triangles[i].intersect(r,length)){
                if(!nearest)return true;
                hit=true;
            }
            return hit;
        }
        bool rev=r.dir[n.axis]<0.f;
        bool hit=trace<nearest>(r,rev?n.second:n.first,length);
        if(hit&&!nearest)return true;
        return trace<nearest>(r,rev?n.first:n.second,length)||hit;
    }
    explicit Room(const char* file){
        std::ifstream f(file,std::ios::binary);
        uint32_t nv=0,ni=0;
        f.read((char*)&nv,4);
        f.read((char*)&ni,4);
        if(!f || !nv || !ni || ni%3 || nv>500000 || ni>3000000)throw std::runtime_error(file);
        std::vector<Vertex> verts(nv);
        std::vector<uint32_t> faces(ni);
        f.read((char*)verts.data(),nv*sizeof(Vertex));
        f.read((char*)faces.data(),ni*sizeof(uint32_t));
        if(!f || f.peek()!=EOF)throw std::runtime_error("unexpected length");
        for(size_t i=0;i<ni;i+=3) {
            auto &u=verts.at(faces[i]),&v=verts.at(faces[i+1]),&w=verts.at(faces[i+2]);
            if(u.mat==186.f)continue;
            V p=u.p,a=v.p-p,b=w.p-p;
            if(length(cross(a,b))>1e-11f)triangles.push_back({p,a,b,p+(a+b)*(1.f/3.f)});
        }
        split(0,int(triangles.size()));
    }
};
constexpr int nx=184,ny=80,nz=156;
constexpr int nArea=65,nDiffuse=174;
using Pixel=std::array<uint8_t,4>;
uint8_t quant(float a){return uint8_t(fminf(255.f,fmaxf(0.f,a*255.f+.5f)));}
V sphere(int i,int n) {
    float h=(float(i)+.5f)*2.f/float(n)-1.f;
    float t=2.39996323f*float(i);
    float s=sqrtf(1.f-h*h);
    return V{s*sinf(t),h,s*cosf(t)};
}
struct Light {
    V center;
    float extent;
    float openness(V p,const Room& room,const std::array<V,nArea>& area)const {
        int free=0;
        for(auto d:area) {
            V a=center+d*(extent*.69f)-p;
            float t=max(.0001f,length(a));
            float stop=t-extent*.78f;
            if(stop<.03f || !room.trace<false>(Ray{p,a*(1.f/t)},0,stop))free++;
        }
        return float(free)/nArea;
    }
};
int main(int argc,char** argv) try {
    if(argc!=3)throw std::runtime_error("expected lobby, suite or workroom .tri and output path");
    Room room(argv[1]);
    int layout=std::string(argv[1]).find("lobby")!=std::string::npos?1:
        (std::string(argv[1]).find("workroom")!=std::string::npos?2:0);
    std::vector<Pixel> grid(nx*ny*nz);
    std::array<V,nArea> area;
    std::array<V,nDiffuse> incident;
    for(int i=0;i<nArea;i++)area[i]=sphere(i,nArea);
    for(int i=0;i<nDiffuse;i++)incident[i]=sphere(i,nDiffuse);
    Light left{layout==0?V{-2.212,2.102,.343}:V{-1.501,2.14,.86},.182f};
    Light right{layout==0?V{1.353,1.921,.994}:V{1.501,2.14,.86},.307f};
    Light back{layout==1?V{1.721,2.198,-1.528}:V{.44,2.214,-1.528},.238f};
    #pragma omp parallel for schedule(dynamic,1)
    for(int z=0;z<nz;z++) {
        for(int y=0;y<ny;y++)for(int x=0;x<nx;x++) {
            const V p={.032f*(x+.5f)-2.944f,.032f*(y+.5f)+.096f,.032f*(z+.5f)-2.496f};
            bool front=p.z>-.505f;
            float key=(front?right:back).openness(p,room,area);
            float fill=front?left.openness(p,room,area):0.f;
            float shortPath=0,window=0;
            for(auto d:incident) {
                float length=8.f;
                bool blocked=room.trace<true>(Ray{p,d},0,length);
                shortPath+=fminf(1.f,length/.46f);
                if(!blocked)window+=.61f+.39f*d.y;
            }
            grid[(z*ny+y)*nx+x]={quant(key),quant(fill),quant(shortPath/nDiffuse),quant(2.5f*window/nDiffuse)};
        }
    }
    std::ofstream f(argv[2],std::ios::binary);
    f.write(reinterpret_cast<const char*>(grid.data()),grid.size()*4);
    if(!f)throw std::runtime_error("cannot write room light");
    std::cout<<argv[1]<<" "<<room.triangles.size()<<" occluders, "<<grid.size()<<" probes\n";
    return 0;
} catch(const std::exception& e) {
    std::cerr<<e.what()<<"\n";
    return 1;
}
