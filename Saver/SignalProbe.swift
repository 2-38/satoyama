import AppKit
import Metal
import ScreenSaver

// Test host only. Read the primary saver drawable after its post-processing
// pass, before the compositor, without sampling another window or the desktop.
// Each byte is a 6x6 area average of the encoded RGB signal, not display nits.
final class SignalProbe:NSObject,@unchecked Sendable {
    private let pipeline:MTLComputePipelineState
    private let detail:PixelProbe?
    private let frames:FileHandle
    private let times:FileHandle
    private var size:(Int,Int)?
    private var records=0
    private var previous = -1.0
    private let lock=NSLock()
    private static let code="""
    #include <metal_stdlib>
    using namespace metal;
    kernel void brightness(texture2d<float,access::read> source [[texture(0)]],
                           device uchar *dest [[buffer(0)]],uint2 p [[thread_position_in_grid]]) {
        uint2 sz=uint2(source.get_width(),source.get_height());
        uint3 color=uint3(0);
        uint n=0;
        for(uint y=p.y*6;y<min(p.y*6+6,sz.y);y++)
            for(uint x=p.x*6;x<min(p.x*6+6,sz.x);x++) {
                color+=uint3(round(source.read(uint2(x,y)).rgb*255.0));
                n++;
            }
        uint3 avg=(color+n/2)/n;
        dest[p.y*((sz.x+5)/6)+p.x]=uchar((54*avg.r+183*avg.g+19*avg.b+128)>>8);
    }
    """
    init(_ primary:ScreenSaverView,pixels:Bool=false) throws {
        let device=Study.value(MTLCreateSystemDefaultDevice(), "Metal required")
        detail=pixels ? try PixelProbe(device):nil
        let library=try device.makeLibrary(source:Self.code,options:nil)
        pipeline=try device.makeComputePipelineState(function:Study.value(library.makeFunction(name:"brightness")))
        func newFile(_ path:String)throws ->FileHandle {
            let url=URL(fileURLWithPath:path)
            try Data().write(to:url,options:.withoutOverwriting)
            return try FileHandle(forWritingTo:url)
        }
        frames=try newFile("frames.y8");times=try newFile("times.tsv")
        super.init()
        NotificationCenter.default.addObserver(self,selector:#selector(read(_:)),
            name:Notification.Name("run.kan.satoyama.testDrawable"),object:primary)
    }
    @objc private func read(_ note:Notification) {
        guard let command=note.userInfo?["buffer"] as? MTLCommandBuffer,
              let texture=note.userInfo?["texture"] as? MTLTexture,
              let instant=note.userInfo?["clock"] as? Double else {Study.fail("invalid probe")}
        let w=(texture.width+5)/6,h=(texture.height+5)/6
        if let size {Study.require(size.0==w && size.1==h)} else {size=(w,h)}
        let data=Study.value(texture.device.makeBuffer(length:w*h,options:.storageModeShared))
        let e=Study.value(command.makeComputeCommandEncoder())
        e.setComputePipelineState(pipeline)
        e.setTexture(texture,index:0);e.setBuffer(data,offset:0,index:0)
        e.dispatchThreads(MTLSize(width:w,height:h,depth:1),threadsPerThreadgroup:MTLSize(width:8,height:8,depth:1))
        e.endEncoding()
        detail?.encode(texture,on:command,at:instant)
        command.addCompletedHandler { [self] completed in
            Study.require(completed.status == .completed)
            lock.lock();defer{lock.unlock()}
            Study.require(instant>previous)
            previous=instant
            Study.run {
                try frames.write(contentsOf:Data(bytesNoCopy:data.contents(),count:w*h,deallocator:.none))
                try times.write(contentsOf:Data("\(records)\t\(instant)\t\(w)\t\(h)\n".utf8))
            }
            records+=1
        }
    }
    func finish() throws {
        NotificationCenter.default.removeObserver(self)
        lock.lock();defer{lock.unlock()}
        try frames.close();try times.close()
        Study.require(records>20)
        detail?.report(samples:records)
        print("source samples",records,"duration",previous)
    }
}
