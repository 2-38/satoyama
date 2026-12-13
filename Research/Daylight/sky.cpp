// Satoyama daylight bake. All lengths in km. Approximate clear-sky radiance
// for an observer near sea level, with unit white irradiance at top of atmosphere.
// c++ -O3 -std=c++17 -ffp-contract=off sky.cpp -o sky && ./sky
// Optional -fopenmp parallelises independent cells only.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <exception>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>

namespace air {
using std::sqrt;
using std::max;
using std::min;
using std::exp;
using std::acos;
using std::asin;
using std::sin;
using std::cos;
constexpr double pi=3.14159265358979323846, deg=pi/180.;
constexpr double sea=6371., ceiling=100., radius=sea+ceiling;
constexpr double sunHalf=.266*deg, g=.8;
constexpr int X=96,Y=72,Z=64, TX=224,TY=432,H=40,A=93,K=4;
constexpr double sq(double n) {return n*n;}
constexpr double clamp(double x,double a=0.,double b=1.) {return x<a?a:(x>b?b:x);}
double sinFromCos(double c) {return sqrt(max(0.,1.-c*c));}
double smooth(double x) {x=clamp(x);return x*x*(3.-2.*x);}
struct RGB {
    double r=0.,g=0.,b=0.;
    RGB operator+(const RGB &v) const {return {r+v.r,g+v.g,b+v.b};}
    RGB operator-(const RGB &v) const {return {r-v.r,g-v.g,b-v.b};}
    RGB operator*(double k) const {return {r*k,g*k,b*k};}
    RGB operator*(const RGB &v) const {return {r*v.r,g*v.g,b*v.b};}
    RGB operator/(const RGB &v) const {return {r/v.r,g/v.g,b/v.b};}
    double luma()const{return .2126*r+.7152*g+.0722*b;}
    RGB& operator+=(const RGB &v) {r+=v.r;g+=v.g;b+=v.b;return *this;}
};
constexpr RGB one{1.,1.,1.},greenGround{.125,.16,.105};
constexpr RGB ray{.005802,.013558,.033100},o3{.00065,.001881,.000085};
constexpr double aerosol=.003996, extM=aerosol/.9;
RGB decay(const RGB& v){return {exp(-v.r),exp(-v.g),exp(-v.b)};}
RGB mix(const RGB& a,const RGB& b,double t){return a+(b-a)*t;}
struct Air {
    RGB R, M, extinction;
    explicit Air(double altitude) {
        double h=max(0.,altitude);
        double cloudless=exp(-h/1.2);
        R=ray*exp(-h/8.);
        M=one*(cloudless*aerosol);
        extinction=R+one*(cloudless*extM)+o3*max(0.,1.-std::abs(h-25.)/15.);
    }
};

// Angular domains of three independent grids. Quadratic spacing retains
// precision near the horizon and at low solar elevation without banding noon.
constexpr double scalar(int i,int n){return double(i)/double(n-1);}
double altitudeAt(int i,int n) {return ceiling*sq(scalar(i,n));}
double hCoord(double h,int n) {return sqrt(clamp(h/ceiling))*(n-1);}
double lightAngle(int i,int n) {
    if(i<16) {double t=(16.-i)/16.; return -12.*deg*t*(.25+.75*t);}
    double t=(i-16.)/(n-17.);
    return 90.*deg*t*(.10+.90*t);
}
double azAngle(int i,int n) {return pi*sq(scalar(i,n));}
double viewAngle(int i,int n) {return .5*pi*sq(scalar(i,n));}
// A wider angular domain also sees the sun at the elevated scattering layers.
double slowAngle(int i) {return (-32.+122.*sq(scalar(i,A)))*deg;}
double slowIndex(double sunSine) {
    return (A-1)*sqrt(clamp((asin(clamp(sunSine,-1,1))/deg+32.)/122.));
}
struct Axis {
    int i;double t;
    Axis(double a,int n) {
        a=clamp(a,0.,double(n-1));i=min(int(a),n-2);t=a-i;
    }
};
struct Field {
    int w,h;std::vector<RGB> data;
    Field(int x,int y):w(x),h(y),data(x*y){}
    RGB &at(int x,int y) {return data[y*w+x];}
    RGB sample(double x,double y) const {
        Axis a(x,w), b(y,h);
        const RGB *p=&data[b.i*w+a.i];
        return mix(mix(p[0],p[1],a.t),mix(p[w],p[w+1],a.t),b.t);
    }
};
Field beam(TX,TY);
struct Ray {
    double r,along,dist;bool towardsGround;
    Ray(double alt,double mu): r(sea+alt),along((sea+alt)*mu) {
        double tangent=along*along-(r-sea)*(r+sea);
        towardsGround=along<0 && tangent>=0;
        if(towardsGround)dist=max(0.,-along-sqrt(tangent));
        else dist=max(0.,sqrt((radius-r)*(radius+r)+along*along)-along);
    }
    double height(double s) const {return sqrt(r*r+s*(s+2.*along))-sea;}
};
// Finite disk visibility uses the local dip angle, so ray origins several
// kilometres above the observer can remain sunlit during twilight.
double dip(double h){return std::atan2(sqrt(max(0.,h*(2.*sea+h))),sea);}
void tabulateBeam() {
    #ifdef _OPENMP
    #pragma omp parallel for schedule(static)
    #endif
    for(int i=0;i<TX;i++) {
        double h=altitudeAt(i,TX), aa=dip(h);
        for(int j=0;j<TY;j++){
            double angle=-aa+(.5*pi+aa)*sq(scalar(j,TY));
            Ray path(h,sin(angle+1.e-10));
            RGB depth;
            constexpr int n=216;
            // Splitting near periapsis keeps the long tangential paths smooth.
            double mid=clamp(-path.along,0.,path.dist);
            for(int side=0;side<2;++side) {
                double d=(side?path.dist-mid:-mid);
                if(std::abs(d)<1.e-12)continue;
                for(int k=0;k<n;k++) {
                    double s=mid+d*sq((k+.5)/n);
                    depth+=Air(path.height(s)).extinction*(std::abs(d)*(2.*k+1.)/(n*n));
                }
            }
            beam.at(i,j)=decay(depth);
        }
    }
}
RGB daylight(double h,double mu) {
    double offset=dip(h),a=asin(clamp(mu,-1.,1.))+offset;
    if(a<=-sunHalf)return {};
    double v=sqrt(clamp(a/(pi/2.+offset)))*(TY-1);
    return beam.sample(hCoord(h,TX),v)*smooth((a+sunHalf)/(2.*sunHalf));
}
double phaseR(double c){return (3./(16.*pi))*(1.+c*c);}
double phaseM(double c){
    double den=max(1.e-12,1.+g*g-2.*g*c);
    return (3./(8.*pi))*(1.-g*g)*(1.+c*c)/((2.+g*g)*den*sqrt(den));
}
struct Bounce {
    Field mean=Field(H,A);
    std::array<RGB,A> outgoing{};
    RGB diffuse(double mu)const{
        Axis b(slowIndex(mu),A);
        return mix(outgoing[b.i],outgoing[b.i+1],b.t);
    }
    void accumulate(const Bounce&prev) {
        for(int j=0;j<A;j++) {
            outgoing[j]+=prev.outgoing[j];
            for(int i=0;i<H;i++)mean.at(i,j)+=prev.mean.data[j*H+i];
        }
    }
};
// Midpoint integration with an exact constant-source solution per segment.
// Secondary orders use the directional mean of the previous order at the
// current height and the current solar zenith, not the observer's sun angle.
template<bool primary,bool diffuse>
RGB radiance(double alt,double viewMu,double sunMu,double cosAz,const Bounce& last,int steps) {
    const Ray view(alt,viewMu);
    const double d=clamp(sunMu*viewMu+sinFromCos(sunMu)*sinFromCos(viewMu)*cosAz,-1.,1.);
    const double pr=phaseR(d),pm=phaseM(d);
    if(view.towardsGround&&view.dist<1.e-10){
        if(primary)return daylight(0.,sunMu)*greenGround*(max(0.,sunMu)/pi);
        return last.diffuse(sunMu);
    }
    RGB T=one,L;
    const double closest=clamp(-view.along,0.,view.dist);
    for(int side=0;side<2;side++) {
        // A ray going down must be traversed from its origin, not from
        // periapsis, since the extinction weighting is order-dependent.
        double distance=side?view.dist-closest:closest;
        if(distance<1.e-10) continue;
        double prev=side?closest:0.;
        double offset=prev;
        for(int k=0;k<steps;k++) {
            double t=(k+1.)/steps;
            double end=offset+distance*(side?t*t:(2.-t)*t);
            double s=.5*(prev+end),len=end-prev;prev=end;
            double h=max(0.,view.height(s));
            double cosine=(view.r*sunMu+s*d)/(sea+h);
            const Air atm(h);
            const RGB stepT=decay(atm.extinction*len);
            RGB source;
            if(primary)source+=(atm.R*pr+atm.M*pm)*daylight(h,cosine);
            if(diffuse)source+=(atm.R+atm.M)*last.mean.sample(hCoord(h,H),slowIndex(cosine));
            L+=T*((one-stepT)/atm.extinction)*source;
            T=T*stepT;
        }
    }
    if(view.towardsGround) {
        double groundMu=clamp((view.r*sunMu+view.dist*d)/sea,-1.,1.);
        if(primary)L+=T*greenGround*daylight(0.,groundMu)*(max(0.,groundMu)/pi);
        if(diffuse)L+=T*last.diffuse(groundMu);
    }
    return L;
}

Bounce buildBounceTable() {
    Bounce last,totals;
    // Gauss-Legendre over each half of the sphere; integrate one azimuthal
    // half in view of reflection symmetry. Every ordinate has positive weight.
    constexpr std::array<double,8> mu={
        .0198550717512319,.101666761293187,.237233795041836,.408282678752175,
        .591717321247825,.762766204958164,.898333238706813,.980144928248768};
    constexpr std::array<double,8> wt={
        .0506142681451881,.111190517226687,.156853322938944,.181341891689181,
        .181341891689181,.156853322938944,.111190517226687,.0506142681451881};
    constexpr int azSteps=16;
    for(int order=1;order<K;order++){
        Bounce next;
        #ifdef _OPENMP
        #pragma omp parallel for schedule(dynamic,1)
        #endif
        for(int q=0;q<A;q++){
            double solar=sin(slowAngle(q));
            for(int k=0;k<H;k++){
                double h=altitudeAt(k,H);
                RGB mean,groundLight;
                for(int sign:{-1,1})for(int m=0;m<8;m++)for(int j=0;j<azSteps;j++){
                    double mv=mu[m]*sign;
                    double az=cos(pi*(j+.5)/azSteps);
                    RGB incident=order==1 ? radiance<true,false>(h,mv,solar,az,last,44)
                                          : radiance<false,true>(h,mv,solar,az,last,44);
                    mean+=incident*(.5*wt[m]/azSteps);
                    if(mv>0.&&k==0)groundLight+=incident*(2.*wt[m]*mv/azSteps);
                }
                next.mean.at(k,q)=mean;
                if(k==0)next.outgoing[q]=groundLight*greenGround;
            }
        }
        totals.accumulate(next);
        std::cerr<<"mean incoming order "<<order<<" above ground at noon "<<next.mean.at(0,A-1).luma()<<"\n";
        last=std::move(next);
    }
    return totals;
}

// Round nonnegative values to the nearest half-float, including the dim
// twilight bins. Byte order is explicit so the file is safe to copy to arm64.
uint16_t half(double v) {
    if(!std::isfinite(v)||v<0.||v>65504.)throw std::runtime_error("invalid sky sample");
    if(v<std::ldexp(1.,-14))return uint16_t(std::nearbyint(std::ldexp(v,24)));
    int exponent;
    const double mant=std::frexp(v,&exponent)*2.;
    return uint16_t((exponent+14)*1024+int(std::nearbyint((mant-1.)*1024.)));
}
void write(const std::string& path,const Bounce& integral) {
    std::vector<uint8_t> data(X*Y*Z*8);
    #ifdef _OPENMP
    #pragma omp parallel for schedule(static)
    #endif
    for(int z=0;z<Z;z++) {
        const double sun=sin(lightAngle(z,Z));
        const double diffuseY=(integral.diffuse(sun)/greenGround).luma();
        for(int y=0;y<Y;y++){
            double cosAz=cos(azAngle(y,Y));
            for(int x=0;x<X;x++){
                const double mu=sin(viewAngle(x,X));
                RGB sky=radiance<true,true>(.002,mu,sun,cosAz,integral,96);
                size_t i=8*(x+X*(y+Y*z));
                for(double channel:{sky.r,sky.g,sky.b,diffuseY}) {
                    uint16_t val=half(channel);
                    data[i++]=val&255;data[i++]=(val>>8)&255;
                }
            }
        }
    }
    std::ofstream out(path,std::ios::binary);
    out.write(reinterpret_cast<const char*>(data.data()),std::streamsize(data.size()));
    if(!out)throw std::runtime_error(path);
    std::cout<<std::setprecision(9)<<"sun,view,bearing,r,g,b,diffuseY\n";
    for(double solar:{-12.,-8.,-5.,-3.,0.,2.,6.,12.,23.,40.,67.,90.})
    for(double eye:{0.,5.,20.,45.,90.})
    for(double rel:{0.,45.,90.,135.,180.}){
        double sun=sin(solar*deg);
        RGB v=radiance<true,true>(.002,sin(eye*deg),sun,cos(rel*deg),integral,320);
        std::cout<<solar<<','<<eye<<','<<rel<<','<<v.r<<','<<v.g<<','<<v.b<<','<<(integral.diffuse(sun)/greenGround).luma()<<"\n";
    }
}
}
int main(int argc,char **argv){
    air::tabulateBeam();
    air::Bounce orders=air::buildBounceTable();
    air::write(argc>1?argv[1]:"Daylight.rgba16f",orders);return 0;
}
