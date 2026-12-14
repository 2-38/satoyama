import Metal

// Compare the streaming kernel to all possible intervals on small textures.
// No .app, preferences, screen capture, or save is needed.
@main struct PixelCheck {
    static func main() {
        Study.run { try check() }
    }
    static func check() throws {
        guard let device=MTLCreateSystemDefaultDevice() else {Study.fail("Metal required")}
        let queue=Study.value(device.makeCommandQueue())
        let w=19,h=13,n=w*h
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,
                                                           width:w,height:h,mipmapped:false)
        desc.storageMode = .shared
        desc.usage = .shaderRead
        let texture=Study.value(device.makeTexture(descriptor:desc))
        let probe=try PixelProbe(device)
        var instant:UInt32=0
        var random:UInt32=95
        func next()->Int {
            random=random &* 1664525 &+ 1013904223
            return Int(random>>8)
        }
        var times=[UInt32]()
        var signals=Array(repeating:[(y:Int,peak:Int)](),count:n)
        for i in 0..<47 {
            times.append(instant)
            var bytes=[UInt8]()
            for pixel in 0..<n {
                let gray:Int
                switch pixel {
                case 0:gray=0
                case 1:gray=255
                case 2:gray=[64,72,64,63,71][i%5]
                case 3:gray=[151,159,160,168,169][i%5]
                case 4:gray=i==46 ? 255:20
                case 5:gray=160
                case 6:gray=64+(i%9)
                case 7:gray=255-(i%10)
                default:gray=pixel%3==0 ? next()%256 : 60+(next()%14)
                }
                let rgb:(Int,Int,Int)
                if pixel==8 {rgb=(255,0,0)}
                else if pixel==9 {rgb=(0,0,255)}
                else if pixel==10 {rgb=i%2==0 ? (0,162,0):(163,0,0)}
                else if pixel>10 && pixel%5==0 {rgb=(next()%256,next()%256,next()%256)}
                else {rgb=(gray,gray,gray)}
                let (r,g,b)=rgb
                bytes.append(contentsOf:[UInt8(b),UInt8(g),UInt8(r),255])
                let y=(54*r+183*g+19*b+128)/256
                signals[pixel].append((y,max(r,g,b)))
            }
            bytes.withUnsafeBytes {
                texture.replace(region:MTLRegionMake2D(0,0,w,h),mipmapLevel:0,
                                withBytes:$0.baseAddress!,bytesPerRow:4*w)
            }
            let cmd=Study.value(queue.makeCommandBuffer())
            probe.encode(texture,on:cmd,at:Double(instant)/1_000_000)
            cmd.commit()
            cmd.waitUntilCompleted()
            Study.require(cmd.status == .completed)
            instant+=UInt32(next()%1_600_000+19_000)
        }
        for (pixel,frames) in signals.enumerated() {
            var best=[UInt32](repeating:0,count:4),end=best
            for a in times.indices {
                var lo=255,hi=0,peak=255
                for b in (a+1)..<times.count {
                    let f=frames[b-1]
                    lo=min(lo,f.y);hi=max(hi,f.y);peak=min(peak,f.peak)
                    let span=times[b]-times[a]
                    let conditions=[hi-lo<=8, hi-lo<=8 && lo>=64, lo>=160, peak>=160]
                    for k in 0..<4 where conditions[k] && span>best[k] {
                        best[k]=span;end[k]=times[b]
                    }
                }
            }
            for k in 0..<4 {
                let gpu=probe.record(at:pixel,metric:k)
                Study.require(gpu.span==best[k] && gpu.end==end[k],
                             "pixel \(pixel) \(PixelProbe.names[k]): \(gpu) vs \(best[k]), \(end[k])")
            }
        }
        probe.report(samples:times.count)
        print("full-resolution Metal and exhaustive intervals agree",n*4,"checks")
    }
}
