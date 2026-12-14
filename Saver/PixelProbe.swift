import Metal

// Command-line tests and dedicated viewer only. Examine every post-processed pixel, with no capture
// of the desktop and no storage proportional to the number of frames.
final class PixelProbe {
    private static let code = """
    #include <metal_stdlib>
    using namespace metal;

    struct History {
        uint since[9];
        uint y;
        uint highY;
        uint highRGB;
        uint best[4];
        uint end[4];
    };
    static_assert(sizeof(History) == 20*sizeof(uint), "History layout changed");

    kernel void samplePixel(texture2d<float,access::read> image [[texture(0)]],
                            device History *history [[buffer(0)]],
                            constant uint2 &clock [[buffer(1)]],
                            uint2 p [[thread_position_in_grid]]) {
        uint slot=p.y*image.get_width()+p.x;
        uint3 rgb=uint3(round(image.read(p).rgb*255.f));
        uint y=(54*rgb.r+183*rgb.g+19*rgb.b+128)>>8;
        uint peak=max(rgb.r,max(rgb.g,rgb.b));
        uint now=clock.x;
        const uint off=0xffffffffu;
        History h={};
        if (clock.y==0) {
            for (int k=0;k<9;k++) h.since[k]=now;
            h.highY=off;
            h.highRGB=off;
        } else {
            h=history[slot];
            // Half-open intervals. The previous pixel lasted until now.
            // A stable interval fits in at least one of the nine integer
            // bands [oldY-k, oldY-k+8] that contain the previous sample.
            uint oldest=now, lit=now, next[9];
            for (int k=0;k<9;k++) {
                oldest=min(oldest,h.since[k]);
                if (int(h.y)-k>=64) lit=min(lit,h.since[k]);
                // Keep the band with exactly the same lower bound, or
                // start a new interval when the old value lay outside it.
                int j=int(h.y)-int(y)+k;
                next[k]=(j>=0 && j<9) ? h.since[j]:now;
            }
            for (int k=0;k<9;k++) h.since[k]=next[k];
            uint first[4]={oldest,lit,min(now,h.highY),min(now,h.highRGB)};
            for (int k=0;k<4;k++) {
                uint span=now-first[k];
                if (span>h.best[k]) {h.best[k]=span;h.end[k]=now;}
            }
        }
        h.highY=y>=160 ? min(now,h.highY):off;
        h.highRGB=peak>=160 ? min(now,h.highRGB):off;
        h.y=y;
        history[slot]=h;
    }
    """
    private let pipeline: MTLComputePipelineState
    private var history: MTLBuffer?
    private var shape = SIMD2<Int>.zero
    private var last: UInt32?
    private var count = 0
    private static let words = 20
    static let names = ["range<=8", "range<=8+min>=64", "Y>=160", "maxRGB>=160"]

    init(_ device: MTLDevice) throws {
        let library=try device.makeLibrary(source:Self.code,options:nil)
        pipeline=try device.makeComputePipelineState(function:Study.value(library.makeFunction(name:"samplePixel")))
    }

    func encode(_ texture: MTLTexture, on command: MTLCommandBuffer, at seconds: Double) {
        let size=SIMD2(texture.width,texture.height)
        let now=Study.value(UInt32(exactly:(seconds*1_000_000).rounded()), "out-of-range probe clock")
        if let last {Study.require(last<now && size==shape)}
        if history==nil {
            shape=size
            let bytes=shape.x*shape.y*Self.words*MemoryLayout<UInt32>.stride
            history=Study.value(texture.device.makeBuffer(length:bytes,options:.storageModeShared))
        }
        var stamp=SIMD2<UInt32>(now,last==nil ? 0:1)
        let pass=Study.value(command.makeComputeCommandEncoder())
        pass.setComputePipelineState(pipeline)
        pass.setTexture(texture,index:0)
        pass.setBuffer(history,offset:0,index:0)
        pass.setBytes(&stamp,length:MemoryLayout.size(ofValue:stamp),index:1)
        pass.dispatchThreads(MTLSize(width:size.x,height:size.y,depth:1),
                             threadsPerThreadgroup:MTLSize(width:8,height:8,depth:1))
        pass.endEncoding()
        last=now
        count+=1
    }

    // Only after the last GPU command completed. Each field is in microseconds.
    func record(at pixel: Int, metric: Int) -> (span: UInt32, end: UInt32) {
        let start=pixel*Self.words+12+metric
        let values=Study.value(history).contents().assumingMemoryBound(to:UInt32.self)
        return (values[start],values[start+4])
    }

    func report(samples: Int) {
        Study.require(count==samples && count>1)
        print("full-frame",shape.x,shape.y,"samples",samples)
        for (index,name) in Self.names.enumerated() {
            var longest:UInt32=0,until:UInt32=0,whereAt=0,ever=0
            for pixel in 0..<(shape.x*shape.y) {
                let (span,end)=record(at:pixel,metric:index)
                if span>=15_000_000 {ever+=1}
                if span>longest {longest=span;until=end;whereAt=pixel}
            }
            print("pixel",name,"max-us",longest,"start-us",until-longest,
                  "xy",whereAt%shape.x,whereAt/shape.x,"ever-15s",ever)
        }
    }
}
