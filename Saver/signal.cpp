// Analyse the dedicated viewer's encoded RGB brightness sample after every
// render. Intervals are half-open and end at the next frame's draw timestamp.
// No final-frame duration is invented. These are image values, not panel nits.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <deque>
#include <fstream>
#include <stdexcept>
#include <string>
#include <vector>

struct Longest {
    double duration=0,when=0;
    int pixel=0,level=0;
    void record(double start,double end,int p,int sample) {
        if(end-start>duration) {duration=end-start;when=start;pixel=p;level=sample;}
    }
    void report(const char *name,int width) const {
        printf("%s %.6f s start %.6f xy %d %d first %d\n", name,duration,when,pixel%width,pixel/width,level);
    }
};

int main(int argc,char **argv) try {
    if(argc!=2) throw std::runtime_error("usage: signal <directory with frames.y8 and times.tsv>");
    std::string dir=std::string(argv[1])+"/";
    std::ifstream times(dir+"times.tsv"),frames(dir+"frames.y8",std::ios::binary|std::ios::ate);
    std::vector<double> t;
    int n,w,h,width=0,height=0;
    double stamp,largest=0;
    while(times>>n>>stamp>>w>>h) {
        if(!n) {width=w;height=h;}
        if(n!=int(t.size()) || !std::isfinite(stamp) || w!=width || h!=height || w<1 || h<1 ||
           w>320 || h>180 || n>12000 || (n && stamp<=t.back())) throw std::runtime_error("invalid sample");
        if(n) largest=std::max(largest,stamp-t.back());
        t.push_back(stamp);
    }
    const int count=int(t.size()),pixels=width*height;
    const size_t bytes=size_t(pixels)*count;
    if(count<2 || !times.eof() || frames.tellg()!=std::streampos(bytes)) throw std::runtime_error("incomplete probe");
    std::vector<uint8_t> image(bytes);
    if(!frames.seekg(0).read(reinterpret_cast<char*>(image.data()),bytes)) throw std::runtime_error("read error");
    printf("%d x %d samples %d span %.6f s largest gap %.6f s\n",width,height,count,t.back()-t.front(),largest);
    Longest quiet,visible,light,high;
    std::vector<int> area(count),lit(count);
    double maxMean=0,sum=0;
    // Sliding minima/maxima bound the longest window ending at each frame.
    // Transpose small strips so the queues read neighbouring bytes.
    const int strip=128;
    std::vector<uint8_t> columns(strip*count);
    for(int base=0;base<pixels;base+=strip) {
        const int k=std::min(pixels-base,strip);
        for(int i=0;i<count;i++) for(int j=0;j<k;j++) columns[j*count+i]=image[i*pixels+base+j];
        for(int j=0;j<k;j++) {
            const auto y=&columns[j*count];
            int start=0,lastDark=0,above=0,bright=0;
            std::deque<int> lo,hi;
            double integral=0;
            for(int i=0;i+1<count;i++) {
                const auto v=y[i];
                const double end=t[i+1];
                integral+=v*(end-t[i]);
                while(!lo.empty() && y[lo.back()]>=v) lo.pop_back();
                while(!hi.empty() && y[hi.back()]<=v) hi.pop_back();
                lo.push_back(i);hi.push_back(i);
                while(y[hi.front()]-y[lo.front()]>8) {
                    start=1+std::min(hi.front(),lo.front());
                    if(hi.front()<start) hi.pop_front();
                    if(lo.front()<start) lo.pop_front();
                }
                if(v<64) lastDark=i+1;
                if(v<160) above=i+1;
                if(v<180) bright=i+1;
                const int first=std::max(start,lastDark);
                quiet.record(t[start],end,base+j,y[start]);
                visible.record(t[first],end,base+j,y[first]);
                light.record(t[above],end,base+j,y[above]);
                high.record(t[bright],end,base+j,y[bright]);
                if(end-t[start]>=15) area[i]++;
                if(end-t[first]>=15) lit[i]++;
            }
            const double mean=integral/(t.back()-t.front());
            sum+=mean;maxMean=std::max(maxMean,mean);
        }
    }
    quiet.report("range<=8",width);
    visible.report("range<=8 and min>=64",width);
    light.report("continuous>=160",width);
    high.report("continuous>=180",width);
    printf("mean %.4f max-pixel-mean %.4f\n",sum/pixels,maxMean);
    if(t.back()-t.front()>=15) {
        auto peak=std::max_element(area.begin(),area.end());
        printf("15s max %d (%.6f%%) earliest end %.6f min>=64 max %d\n",
               *peak,100.0*(*peak)/pixels,*peak ? t[1+int(peak-area.begin())]:0,*std::max_element(lit.begin(),lit.end()));
    }
    return 0;
} catch(const std::exception &e) {fprintf(stderr,"%s\n",e.what());return 1;}
