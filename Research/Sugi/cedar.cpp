// Satoyama • cedar shoot study. Procedural geometry & orthographic optical mask.
// c++ -O2 -std=c++17 -ffp-contract=off cedar.cpp -lz -o cedar && ./cedar
// No downloaded artwork or image dependencies. Local metre frame X across, Y up, Z tip.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>
#include <zlib.h>
using namespace std;

static constexpr int width = 512, quality = 4, rasterSide = width*quality;
static constexpr double span = .60, pi = 3.141592653589793;
struct Vec {
    double x,y,z;
    Vec operator+(Vec b) const { return {x+b.x,y+b.y,z+b.z}; }
    Vec operator-(Vec b) const { return {x-b.x,y-b.y,z-b.z}; }
    Vec operator*(double t) const { return {x*t,y*t,z*t}; }
    double dot(Vec b) const { return x*b.x+y*b.y+z*b.z; }
    Vec cross(Vec b) const { return {y*b.z-z*b.y,z*b.x-x*b.z,x*b.y-y*b.x}; }
    Vec unit() const { return (*this)*(1./sqrt(max(1e-18,dot(*this)))); }
};
static constexpr Vec sky{0,1,0};
static uint32_t state=37;
double uniform(double a,double b) {
    state^=state<<13; state^=state>>17; state^=state<<5;
    return a+(b-a)*(state*(1./4294967296.));
}
const double tau=2*pi;
double sat(double t) {return clamp(t,0.,1.);}
double smooth(double t) {t=sat(t);return t*t*(3.-2.*t);}
double sx(double x) {return rasterSide*(.5+x/span);}
double sy(double z) {return rasterSide*(1.-z);}
struct Sample {float y=-10, colour=0;};
static vector<Sample> raster(rasterSide*rasterSide);
static unsigned leafCount=0, twigCount=0;

// Analytic tapered short segment in the XZ plane. Resolve highest projected Y.
void rod(Vec a,Vec b,double r0,double r1,double l0,double l1) {
    double radius=max(r0,r1);
    int x1=max(0,int(floor(sx(min(a.x,b.x)-radius)))),x2=min(rasterSide-1,int(ceil(sx(max(a.x,b.x)+radius))));
    int y1=max(0,int(floor(sy(max(a.z,b.z)+radius)))),y2=min(rasterSide-1,int(ceil(sy(min(a.z,b.z)-radius))));
    double dx=b.x-a.x,dz=b.z-a.z,inv=1./max(1.e-15,dx*dx+dz*dz);
    for(int j=y1;j<=y2;j++) {
        double z=1.-(j+.5)/rasterSide-a.z;
        for(int i=x1;i<=x2;i++) {
            double x=((i+.5)/rasterSide-.5)*span-a.x;
            double f=sat((x*dx+z*dz)*inv),r=r0+f*(r1-r0),u=x-dx*f,v=z-dz*f;
            double rest=r*r-(u*u+v*v);
            if(rest<0) continue;
            double lift=sqrt(rest);
            Sample &p=raster[j*rasterSide+i]; double depth=a.y+f*(b.y-a.y)+lift;
            if(depth<=p.y)continue;
            p.y=float(depth);
            p.colour=float((l0+f*(l1-l0))*(.82+.18*lift/max(1.e-7,r)));
        }
    }
}

// A curving, spirally set needle. Young shoots tend to be paler at the tip.
// Working distributions refer to historical FFPRI table 4, not a species classifier.
struct Shoot {
    Vec base, d, side;
    double len, drift, lift, turn;
    Vec at(double t)const {
        return base+d*(len*t)+side*(len*t*t*drift)+sky*(len*t*t*lift);
    }
    Vec tangent(double t) const {
        return (d+side*(2*t*drift)+sky*(2*t*lift)).unit();
    }
};
Shoot branch(Vec base, Vec direction, double length, double curvature, double rise, double phase) {
    Vec d=direction.unit();return {base,d,sky.cross(d).unit(),length,curvature,rise,phase};
}
void needles(const Shoot& s,double start,double light,double age) {
    twigCount++;
    double angle=s.turn;
    const double spacing=uniform(.00105,.00133);
    const double average=uniform(.0093,.0133)*age;
    const double div=uniform(27.,41.)*(pi/180.);
    for(double f=start;f<1.;f+=spacing*uniform(.87,1.15)/s.len) {
        Vec tangent=s.tangent(f);
        Vec right=sky.cross(tangent).unit(), up=tangent.cross(right);
        angle+=2.39996323+uniform(-.15,.15);
        Vec radial=right*cos(angle)+up*sin(angle);
        double tip=1.-.42*smooth((f-.86)/.14);
        double size=average*tip*uniform(.82,1.20);
        double theta=div*uniform(.78,1.23);
        double thick=uniform(.00059,.00091)*tip;
        double c=light*uniform(.88,1.15)*(.99+.16*radial.y+.16*f);
        Vec pos=s.at(f)+radial*(.00072*(1.-.50*f));
        Vec mid=pos+(tangent*cos(theta)+radial*sin(theta))*(size*.58);
        Vec apex=mid+(tangent*cos(.47*theta)+radial*sin(.47*theta))*(size*.42);
        rod(pos,mid,thick,thick*.77,c*.82,c);
        rod(mid,apex,thick*.77,thick*.11,c,c*1.22);
        leafCount++;
    }
}
// Export the quadratic skeleton before projecting it onto the optical
// mask. Keep the generator's random stream and mask identical.
static ofstream skeleton;
static size_t shafts=0;
void shaft(const Shoot &s,double r0,double r1,double colour) {
    skeleton<<(shafts++?",\n  [":"[\n  [");
    for(Vec a:{s.at(0),s.at(.5),s.at(1)}) skeleton<<a.x<<','<<a.y<<','<<a.z<<',';
    skeleton<<r0<<','<<r1<<','<<colour<<']';
    for(int i=0;i<12;i++) {
        double a=i/12.,b=(i+1)/12.;
        rod(s.at(a),s.at(b),r0+(r1-r0)*a,r0+(r1-r0)*b,colour*(.83+.21*a),colour*(.83+.21*b));
    }
}
void terminal(const Shoot&s,double light,double age) {
    shaft(s,.00145,.00041,light*.7);
    needles(s,.04,light,age);
}
void spray(const Shoot&s,double shade) {
    shaft(s,.00225,.00072,shade*.48);
    double phi=s.turn;int flip=uniform(0,1)<.5?1:-1;
    for(double f=uniform(.13,.26);f<.87;f+=uniform(.014,.027)/s.len) {
        phi+=uniform(1.77,2.57);
        flip*=-1;
        Vec d=s.tangent(f);
        Vec rad=s.side*(flip*uniform(.53,.96))+sky*(.44*sin(phi));
        Vec dir=(d*uniform(.63,1.05)+rad).unit();
        double len=min(s.len*(1.-.66*f)*.63,uniform(.043,.085));
        len*=uniform(.78,1.1);
        double rise=uniform(.045,.26),bend=-flip*uniform(.02,.19);
        Shoot t=branch(s.at(f),dir,len,bend,rise,phi);
        if(abs(t.at(1).x)>.282 || t.at(1).z>.977) continue;
        double lum=shade*uniform(.85,1.12)*(.94+.12*dir.y);
        terminal(t,lum,uniform(.88,1.04));
        if(uniform(0,1)<.43 && len>.043) {
            double dz=uniform(-.67,.46),dx=uniform(-1.,1.);
            Shoot sub=branch(t.at(.46),dir*1.24+t.side*dx+sky*dz,len*.51,.09,.09,phi*.36);
            if(abs(sub.at(1).x)<.282 && sub.at(1).z<.977) terminal(sub,lum*1.08,.91);
        }
    }
    needles(s,.13,shade*1.10,.96);
}
// The fan of branches is irregular in azimuth, inclination, spread and light.
void grow() {
    Shoot trunk=branch({},Vec{.002,0,1},.981,-.003,.034,1.26);
    shaft(trunk,.0061,.00086,.316);
    const double phase=uniform(-.6,.6);
    double rot=uniform(0.,tau);
    int sign=1;
    for(double p=.071;p<.949;p+=uniform(.020,.047)) {
        sign=-sign;rot+=uniform(2.,2.8);
        double fan=.265*(.48+.52*smooth(p/.24))*pow(1.-p,.91)+.061;
        double reach=min(fan*uniform(.86,1.20),(.98-p)*1.17);
        double angle=uniform(.61,1.28)+.10*cos(.47*p+phase);
        Vec d={sign*sin(angle),uniform(-.25,.34),cos(angle)};
        double twist=-sign*uniform(.0,.19),rise=uniform(-.02,.21);
        Shoot b=branch(trunk.at(p),d,reach,twist,rise,rot);
        if(abs(b.at(1).x)>.27) b.len*=.27/abs(b.at(1).x);
        double glow=(.465+.28*p+.085*sin(5*p))*(1.+.24*d.y);
        shaft(b,.0044*(1.-.37*p),.00062,glow*.57);
        int side=1;
        for(double q=uniform(.09,.21);q<.94;q+=uniform(.016,.039)/b.len) {
            side*=-1;
            double tendency=uniform(.56,1.16)*side;
            Vec forward=b.tangent(q);
            Vec dir=forward+sky*uniform(-.44,.59)+b.side*tendency;
            double reach2=min(uniform(.073,.135)*(1.-.46*q),reach*.71);
            double curve=uniform(-.16,.16)-.066*side, lift=uniform(.055,.28);
            Shoot twig=branch(b.at(q),dir,reach2,curve,lift,rot*2.2+q);
            if(abs(twig.at(1).x)>.276 || twig.at(1).z>.979 || twig.at(1).z<.028)continue;
            if(q<.31 && uniform(0,1)<.32)continue;
            spray(twig,glow*uniform(.90,1.17)*(.86+.24*q));
        }
        needles(b,.2,glow*1.15,.98);
    }
    for(double p=.085;p<.97;p+=uniform(.012,.036)) {
        rot+=uniform(1.4,3.0);
        Vec d{.76*cos(rot),.52+.41*sin(rot),.79};
        double size=min(.977-p,uniform(.086,.219)*(1.-p*.36));if(size<.01)continue;
        Shoot t=branch(trunk.at(p),d,size,.15*cos(rot),.08,rot);
        spray(t,uniform(.58,.79));
    }
    // The tip is still growing, so the axis ends in several fine shoots.
    for (int i=0; i<9; ++i) {
        double f=.863+i*.0127; rot+=2.40;
        Vec d{cos(rot)*.60,.61*sin(rot),1.};
        Shoot t=branch(trunk.at(f),d,.074-.006*i,.022,.14,rot);
        terminal(t,uniform(.72,.87),.91);
    }
    needles(trunk,.135,.69,1.);
}
// Plain, non-premultiplied grey/alpha. Downsample coverage separately from luminance.
using Bytes=vector<unsigned char>;
static void u32(Bytes& out,uint32_t n){for(int b=24;b>=0;b-=8)out.push_back((n>>b)&255);}
void chunk(Bytes& out,const string& tag,const Bytes& b) {
    u32(out,uint32_t(b.size()));size_t head=out.size();
    out.insert(out.end(),tag.begin(),tag.end());out.insert(out.end(),b.begin(),b.end());
    u32(out,uint32_t(crc32(0,&out[head],unsigned(b.size()+4))));
}
void mask(const string& name) {
    Bytes file={137,'P','N','G',13,10,26,10},header;
    u32(header,width);u32(header,width);header.insert(header.end(),{8,4,0,0,0});chunk(file,"IHDR",header);
    Bytes data;vector<double>a(width*width,0);
    double total=0,ink=0;
    for(int j=0;j<width;j++) {
        data.push_back(0);
        for(int i=0;i<width;i++) {
            double n=0,brightness=0;
            for(int y=0;y<quality;y++)for(int x=0;x<quality;x++) {
                auto p=raster[(j*quality+y)*rasterSide+i*quality+x];if(p.y<-9) continue;
                brightness+=sat(p.colour+clamp(.25*p.y,-.045,.05));n++;
            }
            double alpha=n/(quality*quality),colour=n>0?brightness/n:.5;
            total+=alpha;ink+=alpha*colour;
            data.push_back(int(.5+255*colour));
            data.push_back(int(.5+255*alpha));a[j*width+i]=alpha;
        }
    }
    Bytes z(compressBound(data.size()));uLongf size=z.size();
    if(compress2(z.data(),&size,data.data(),data.size(),9)!=Z_OK)throw runtime_error("deflate failed");
    z.resize(size);chunk(file,"IDAT",z);chunk(file,"IEND",{});
    ofstream output(name,ios::binary);output.write((char*)file.data(),streamsize(file.size()));
    if(!output)throw runtime_error(name);
    cout<<"shoots "<<twigCount<<" needles "<<leafCount<<" opacity "<<total/(width*width)<<" mean grey "<<ink/total<<"\n";
    for(int w=width;w>=4;w/=2) {
        int n=0;for(auto v:a)n+=(v>.32);
        cout<<"mip "<<w<<" area "<<n/(w*double(w))<<"\n";
        vector<double> next(w*w/4);
        for(int j=0;j<w;j++)for(int i=0;i<w;i++)next[(j/2)*(w/2)+i/2]+=.25*a[j*w+i];
        a.swap(next);
    }
}
Vec pos(double u,double z) {
    double x=span*(u-.5);
    double sag=-.048*sin(pi*z)+.048*z*z*z;
    double fall=.10+.19*sin(pi*z+.23);
    return {x,sag-abs(x)*fall+x*(.075+.18*z),z};
}
void mesh(const string&name, const vector<double>& steps) {
    ofstream out(name);out<<setprecision(8)<<"{\n  \"vertices\":[";
    vector<int> faces;
    int a=0;
    for(double t:steps){
        for(double u:{0.,.5,1.}) {
            Vec p=pos(u,t);
            double e=.0001;
            Vec n=(pos(u,t+e)-pos(u,t-e)).cross(pos(u+e,t)-pos(u-e,t)).unit();
            n=(n*.72+sky*.28+Vec{(u-.5)*.44,0,.27+.18*t}).unit();
            double flex=t*(.26+.74*t);
            if(a>0)out<<",";
            out<<"\n    ["<<p.x<<","<<p.y<<","<<t<<","<<n.x<<","<<n.y<<","<<n.z<<","<<u<<","<<1.-t<<","<<flex<<"]";
            if(a>=3 && u!=1.) faces.insert(faces.end(),{a-3,a,a-2,a-2,a,a+1});
            ++a;
        }
    }
    out<<"\n  ],\n  \"indices\":[";
    for(size_t i=0;i<faces.size();i++)out<<(i?",":"")<<faces[i];
    out<<"]\n}\n";
    if(!out)throw runtime_error(name);
}
int main(int argc,char**argv) {
    const string stem=argc>=2?argv[1]:"sugi";
    if(argc>=3)state=(uint32_t)strtoul(argv[2],nullptr,10);
    if(state==0)throw runtime_error("seed must be positive");
    skeleton.open(stem+"Shoots.json");
    skeleton<<setprecision(7);
    grow();
    skeleton<<"\n]\n";
    skeleton.close();
    if(!skeleton || !shafts)throw runtime_error("could not write skeleton");
    mask(stem+".png");mesh(stem+".json",{0.,.34,.72,1.});
    mesh(stem+"Far.json",{0.,1.});return 0;
}
