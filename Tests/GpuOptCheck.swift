#if DETAIL_STUDY
import Foundation
import Metal
import simd

extension DetailCheck {
    // Permanent GPU optimization parity & geometry classification regression check.
    // Verifies that deferred early-Z sky, underwater reflection constant clear,
    // reflection clip-plane culling, DrawRange surface classification, fixedKind
    // specialization, and zero-weight shader skips match the broad/unclipped reference
    // path across coastal, underwater, basin, tabletop, and weather/time scenes.
    static func gpuOptCheck() throws {
        let device=Study.value(MTLCreateSystemDefaultDevice(),"Metal required")
        let renderer=try Renderer(device)
        let w=960,h=540
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
        desc.usage=[.renderTarget,.shaderRead];desc.storageMode = .shared
        let out=Study.value(device.makeTexture(descriptor:desc))

        // 1. Verify DrawRange surface classification matches actual vertex material IDs.
        do {
            let terrainMesh=Mesh(instanced:true);terrainMesh.terrain();terrainMesh.nature()
            let terrainRanges=DrawRange.make(terrainMesh)
            Study.require(terrainRanges.contains{$0.surface == .soil},"terrain must emit .soil DrawRanges")
            for part in terrainRanges where part.surface == .soil {
                for idx in part.start..<part.end {
                    let m=Int(terrainMesh.v[Int(terrainMesh.i[idx])].n.w+0.5)
                    Study.require(m==1,"non-soil vertex \(m) inside .soil DrawRange")
                }
            }
            let bay=Region.japan(false)
            let coastMesh=Mesh(instanced:true)
            _ = coastMesh.coastline(BayRelief(bay),81)
            let coastRanges=DrawRange.make(coastMesh)
            Study.require(coastRanges.contains{$0.surface == .coast},"coastline must emit .coast DrawRanges")
            for part in coastRanges where part.surface == .coast {
                for idx in part.start..<part.end {
                    let m=Int(coastMesh.v[Int(coastMesh.i[idx])].n.w+0.5)
                    Study.require(m==114 || m==116 || m==297,"non-coast vertex \(m) inside .coast DrawRange")
                }
            }
            let volcanoMesh=Mesh(instanced:true);volcanoMesh.mountain(trails:true)
            let volcanoRanges=DrawRange.make(volcanoMesh)
            Study.require(volcanoRanges.contains{$0.surface == .mountain},"mountain must emit .mountain DrawRanges")
            for part in volcanoRanges where part.surface == .mountain {
                for idx in part.start..<part.end {
                    let m=Int(volcanoMesh.v[Int(volcanoMesh.i[idx])].n.w+0.5)
                    Study.require(m==27,"non-mountain vertex \(m) inside .mountain DrawRange")
                }
            }
            // Verify bit-exact cached Basin queries match uncached queries.
            for pt in [P(-600,40),P(-120,-80),P(220,310),P(900,-120),P(-800,520)] {
                let hVal=Cone.height(pt)
                let sVal=Basin.slope(pt)
                Study.require(Basin.beachFactor(pt)==Basin.beachFactor(pt,height:hVal),"beachFactor cache mismatch")
                Study.require(Basin.floorMinY(pt)==Basin.floorMinY(pt,height:hVal),"floorMinY cache mismatch")
                Study.require(Basin.mountainVertexColor(pt)==Basin.mountainVertexColor(pt,height:hVal),"mountainVertexColor cache mismatch")
                Study.require(Basin.isClearedForForest(pt)==Basin.isClearedForForest(pt,slope:sVal),"isClearedForForest cache mismatch")
                Study.require(Basin.isNaturalGlade(pt)==Basin.isNaturalGlade(pt,height:hVal),"isNaturalGlade cache mismatch")
            }
            print("gpu-opt-classify OK soil=\(terrainRanges.filter{$0.surface == .soil}.count) coast=\(coastRanges.filter{$0.surface == .coast}.count) mountain=\(volcanoRanges.filter{$0.surface == .mountain}.count)")
        }

        // 2. Real Metal parity: optimized path vs broad/unclipped reference path.
        func render(_ world:World,_ broad:Bool,_ whole:Bool,_ clip:Bool)->[UInt8] {
            renderer.broadPass=broad
            renderer.wholeScene=whole
            renderer.alwaysClip=clip
            renderer.fittings.rawLeaves=false
            let cmd=renderer.draw(world,out)
            cmd.commit();cmd.waitUntilCompleted()
            Study.require(cmd.status == .completed)
            var px=[UInt8](repeating:0,count:w*h*4)
            out.getBytes(&px,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)
            return px
        }
        func checkParity(_ label:String,_ world:World,fullWhole:Bool=true,underwater:Bool=false) {
            let opt=render(world,false,false,false)
            let ref=render(world,true,fullWhole,fullWhole)
            var maxDiff=0,gt1=0,nearBlack=0
            var sumDiff:Int64=0
            var hist=[Int](repeating:0,count:256)
            for y in 0..<h {
                for x in 0..<w {
                    let i=(y*w+x)*4
                    let db=abs(Int(opt[i])-Int(ref[i]))
                    let dg=abs(Int(opt[i+1])-Int(ref[i+1]))
                    let dr=abs(Int(opt[i+2])-Int(ref[i+2]))
                    let pm=max(dr,max(dg,db))
                    hist[pm]+=1
                    if pm>maxDiff {maxDiff=pm}
                    if pm>1 {gt1+=1}
                    sumDiff+=Int64(dr+dg+db)
                    if underwater && y<h/2 {
                        let lum=0.2126*Double(opt[i+2])+0.7152*Double(opt[i+1])+0.0722*Double(opt[i])
                        if lum<8 {nearBlack+=1}
                    }
                }
            }
            var p99=0,acc=0
            let target=(w*h*99+99)/100
            for v in 0..<256 {acc+=hist[v];if acc>=target {p99=v;break}}
            let mae=Double(sumDiff)/Double(w*h*3)
            print(String(format:"gpu-opt-parity %-22s max=%2d p99=%2d mae=%.6f >1=%d",(label as NSString).utf8String!,maxDiff,p99,mae,gt1))
            Study.require(maxDiff<=2 && p99==0 && mae<0.002,"GPU optimization parity failed for \(label): max=\(maxDiff) p99=\(p99) mae=\(mae)")
            if underwater {
                let ratio=Double(nearBlack)/Double(w*(h/2))
                Study.require(ratio<0.005,"underwater top-half near-black ratio too high for \(label): \(ratio)")
            }
        }
        func prepare(_ key:String,wet:Bool=false,hour:Float?=nil)->World {
            renderer.studySunHour=nil
            var world=setup(key,renderer)
            if let hour {renderer.studySunHour=hour}
            if wet {
                world.rain=true
                var a=world.atmosphere ?? Atmosphere()
                a.cloud=max(a.cloud,5.1);a.wind=max(a.wind,0.82)
                world.atmosphere=a
                world.reservoir.wetTop=max(world.reservoir.wetTop,0.96)
            }
            return world
        }

        checkParity("below-clear",prepare("below"),underwater:true)
        checkParity("below-wet",prepare("below",wet:true),underwater:true)
        do {
            let wAlt=prepare("below")
            renderer.camera.pitch -= 0.14
            renderer.camera.yaw += 0.28
            checkParity("below-alt",wAlt,underwater:true)
        }
        checkParity("island-clear",prepare("island"))
        checkParity("island-wet",prepare("island",wet:true))
        checkParity("island-night",prepare("island",hour:20.5))
        checkParity("islandNorth-clear",prepare("islandNorth"))
        checkParity("northHarbor-clear",prepare("northHarbor"))
        checkParity("northHarbor-wet",prepare("northHarbor",wet:true))
        checkParity("bayside-tabletop",prepare("bayside"),fullWhole:false)
        checkParity("vistaBasin-clear",prepare("vistaBasin"),fullWhole:false)
        checkParity("vistaBasin-dusk",prepare("vistaBasin",hour:17.4),fullWhole:false)
        checkParity("vistaBasin-oblique",prepare("vistaBasin",hour:7.8),fullWhole:false)
        checkParity("urban-clear",prepare("urban"))
        checkParity("urban-night",prepare("urban",hour:20.5))

        renderer.broadPass=false;renderer.wholeScene=false;renderer.alwaysClip=false;renderer.fittings.rawLeaves=false
        print("gpu-opt-check OK")
    }
}
#endif
