import MetalKit

final class Atlas {
    static let shared=Atlas()
    let data:Data
    var texture:MTLTexture?
    private var context=[String:MTLTexture]()
    // The central tile still drives generation and archive replay. This outer
    // band is only a geographic context layer while navigating the globe.
    func surroundings(_ g:Globe,_ device:MTLDevice)->MTLTexture? {
        guard abs(g.width-16)<0.0001 else {return nil}
        let key:String
        if abs(g.lat-34.261)+abs(g.lon-132.409)<0.00001 {key="hiroshima"}
        else if abs(g.lat-41.775)+abs(g.lon-140.681)<0.00001 {key="hakodate"}
        else {return nil}
        if let cached=context[key] {return cached}
        let width=1152,height=864
        guard let file=satoyamaBundle.url(forResource:key,withExtension:"coast",subdirectory:"Assets"),
              var data=try? Data(contentsOf:file),data.count==width*height*4 else {return nil}
        // Keep the height bytes linear under bilinear filtering. Fully water
        // cells have signed height -1 and must never interpolate as 65535 m.
        data.withUnsafeMutableBytes{(raw:UnsafeMutableRawBufferPointer) in
            for i in stride(from:0,to:raw.count,by:4) {
                if raw[i+1]>=128 {raw[i]=0;raw[i+1]=0}
                switch raw[i+3] {
                case 10:raw[i+3]=255
                case 40:raw[i+3]=98
                case 50:raw[i+3]=0
                default:raw[i+3]=156
                }
            }
        }
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:width,height:height,mipmapped:false)
        desc.storageMode = .shared
        guard let tile=device.makeTexture(descriptor:desc) else {return nil}
        data.withUnsafeBytes{tile.replace(region:MTLRegionMake2D(0,0,width,height),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:width*4)}
        context[key]=tile
        return tile
    }
    init() {
        let path=satoyamaBundle.url(forResource:"relief",withExtension:"bin",subdirectory:"Assets")!
        data=try! Data(contentsOf:path,options:.mappedIfSafe)
    }
    func global(_ device:MTLDevice,queue:MTLCommandQueue?=nil)->MTLTexture {
        if let texture {return texture}
        #if MOBILE
        // Level 0 of the desktop atlas is wider than the simulator's 8192
        // limit. Start the orbital display at level 1. Keep the original
        // memory-mapped elevations untouched for terrain and replay.
        let width=5400,height=2700
        var pixels=[UInt8](repeating:0,count:width*height)
        data.withUnsafeBytes { raw in
            let src=raw.bindMemory(to:UInt8.self)
            for y in 0..<height {
                let line=y*2*10800
                for x in 0..<width {
                    let i=line+2*x
                    let a=UInt16(src[i])+UInt16(src[i+1])
                    let b=UInt16(src[i+10800])+UInt16(src[i+10801])
                    pixels[y*width+x]=UInt8((a+b+2)/4)
                }
            }
        }
        #else
        let width=10800,height=5400
        let pixels=data
        #endif
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r8Unorm,width:width,height:height,mipmapped:true)
        desc.storageMode = .shared
        let t=device.makeTexture(descriptor:desc)!
        pixels.withUnsafeBytes{t.replace(region:MTLRegionMake2D(0,0,width,height),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:width)}
        if let q=queue ?? device.makeCommandQueue(),let c=q.makeCommandBuffer(),let b=c.makeBlitCommandEncoder() {
            b.generateMipmaps(for:t);b.endEncoding();c.commit()
            if queue==nil {c.waitUntilCompleted()}
        }
        texture=t
        return t
    }
    func tile(_ r:Region,_ device:MTLDevice)->MTLTexture {
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r32Float,width:288,height:144,mipmapped:false)
        desc.storageMode = .shared
        let t=device.makeTexture(descriptor:desc)!
        r.heights.map{Float($0)}.withUnsafeBytes{t.replace(region:MTLRegionMake2D(0,0,288,144),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:288*4)}
        return t
    }
    #if !SAVER && !MOBILE
    func read(_ url:String) async throws -> Data {
        var request=URLRequest(url:URL(string:url)!)
        request.timeoutInterval=12
        let (data,res)=try await URLSession.shared.data(for:request)
        guard (res as? HTTPURLResponse)?.statusCode==200 else {throw URLError(.badServerResponse)}
        return data
    }
    // Fetch only selected tiles, keep the decoded heights with the save.
    func detailed(_ g:Globe) async throws ->Region {
        var result=g.terrain(data)
        if g.preset != nil {return result}
        let latitude=abs(g.lat)
        if latitude<84 && g.width<900 {
            let zoom=min(12,Int(floor(log2(40030*cos(latitude*Double.pi/180)/g.width)))+1)
            let count=1<<zoom
            var tiles=[Int:[UInt8]]()
            var globe=g;globe.zoom=1
            var samples=[Int]()
            for j in 0..<144 {
                for k in 0..<288 {
                    let (lat,lon)=globe.coordinate((Double(k)-143.5)*g.width/(288*6371),(71.5-Double(j))*g.width/(288*6371))!
                    if abs(lat)>85 { throw URLError(.dataNotAllowed) }
                    let dx=Int((lon+180)/360*Double(count)*256)
                    let dy=Int((1-asinh(tan(lat*Double.pi/180))/Double.pi)*Double(count)*128)
                    let key=dy/256*count+dx/256
                    if tiles[key]==nil {
                        if tiles.count>18 {throw URLError(.dataLengthExceedsMaximum)}
                        let bytes=try await read("https://s3.amazonaws.com/elevation-tiles-prod/terrarium/\(zoom)/\(dx/256)/\(dy/256).png")
                        guard let provider=CGDataProvider(data:bytes as CFData),
                              let image=CGImage(pngDataProviderSource:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent) else { throw URLError(.cannotDecodeContentData) }
                        var rgba=[UInt8](repeating:0,count:256*256*4)
                        rgba.withUnsafeMutableBytes{ b in
                            let ctx=CGContext(data:b.baseAddress,width:256,height:256,bitsPerComponent:8,bytesPerRow:1024,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
                            ctx.draw(image,in:CGRect(x:0,y:0,width:256,height:256))
                        }
                        tiles[key]=rgba
                    }
                    let offset=(dy%256*256+dx%256)*4, tile=tiles[key]!
                    let value=Int(tile[offset])*256+Int(tile[offset+1])-32768
                    samples.append(value<=0 ? -1:value)
                }
            }
            result.heights=samples
            result.source="Mapzen Terrarium z\(zoom)"
        }
        let row=Int(round((81.5165277777-g.lat)*30)),column=Int(round((g.lon+179.9834722222)*30))
        if row>=0 && row<4143 && column>=0 && column<10800 {
            func months(_ field:String) async throws -> [Float] {
                let suffix="\(field)[0:1:11][\(row)][\(column)]".addingPercentEncoding(withAllowedCharacters:.urlQueryAllowed)!
                let d=try await read("https://thredds.northwestknowledge.net/thredds/dodsC/TERRACLIMATE_ALL/data/TerraClimate_\(field)_2019.nc.ascii?"+suffix)
                return String(decoding:d,as:UTF8.self).split(separator:"\n").filter{$0.hasPrefix("[")}.compactMap{ line in
                    guard let s=line.split(separator:",").last,let v=Float(s.trimmingCharacters(in:.whitespaces)),v > -32000 else {return nil}
                    return field=="ppt" ? v*0.1:v*0.01-99
                }
            }
            if let hi=try? await months("tmax"),let lo=try? await months("tmin"),let p=try? await months("ppt"),hi.count==12 && lo.count==12 && p.count==12 {
                result.climate=Climate(tmax:hi,tmin:lo,ppt:p)
                result.source=(result.source ?? "")+" / TerraClimate 2019"
            }
        }
        return result
    }
    #endif
}

#if !SAVER && !MOBILE
// Only fixed public coordinates. This test never reads the active player slot.
func coverageStudy() {
    let finished=DispatchSemaphore(value:0)
    Task.detached {
        defer {finished.signal()}
        for (lat,lon) in [(-33.86,151.21),(-16.8,179.99),(87.5,-179.999)] {
            var g=Globe()
            g.center(lat,lon)
            do {
                let r=try await Atlas.shared.detailed(g)
                let decoded=try PropertyListDecoder().decode(Region.self,from:PropertyListEncoder().encode(r))
                Study.require(decoded.lat==lat && abs(decoded.lon-lon)<0.0001 && decoded.heights==r.heights && r.heights.count==41472)
                print("selection",lat,lon,r.source ?? "global",r.heights.min()!,r.heights.max()!,r.climate != nil)
            } catch {print("selection",lat,lon,error.localizedDescription)}
            fflush(stdout)
        }
    }
    if finished.wait(timeout:.now()+150) != .success {print("coverage timeout")}
}
#endif
