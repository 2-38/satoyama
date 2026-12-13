import MetalKit
import simd

// RGBA: lamina brightness, warm tint, branch mask and silhouette.
func leafTexture(_ loader:MTKTextureLoader) throws ->MTLTexture {
    let ctx=CGContext(data:nil,width:512,height:512,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    var rng=RNG()
    func point(_ v:P)->CGPoint { CGPoint(x:CGFloat(v.x),y:CGFloat(v.y)) }
    func line(_ a:P,_ b:P,_ width:CGFloat){
        ctx.setLineWidth(width);ctx.move(to:point(a));ctx.addLine(to:point(b));ctx.strokePath()
    }
    func leaf(_ p:P,_ d:P,_ r:Float){
        let side=P(-d.y,d.x)
        let lum=CGFloat(rng.r(0.52,0.97))
        ctx.setFillColor(red:lum,green:CGFloat(rng.r(0.2,0.9)),blue:0,alpha:1)
        ctx.move(to:point(p))
        var tips=[P]()
        for j in -3...3 {
            let a=Float(j)*0.52
            let f=cos(a)*d+sin(a)*side, w=P(-f.y,f.x)
            let length=r*(1-abs(Float(j))*0.13)
            for (u,v):(Float,Float) in [(0.21,-0.05),(0.56,-0.17),(0.54,-0.12),(0.71,-0.14),(0.66,-0.09),(1,0),(0.66,0.09),(0.71,0.14),(0.54,0.12),(0.56,0.17),(0.21,0.05)] {
                ctx.addLine(to:point(p+(f*u+w*v)*length))
            }
            tips.append(p+f*length*0.83)
        }
        ctx.closePath();ctx.fillPath()
        ctx.setStrokeColor(red:1,green:0.9,blue:0,alpha:0.52)
        for q in tips { line(p,q,0.95) }
    }
    let origin=P(256,0)
    for j in 0..<10 {
        let f=Float(j)/10, s:Float=j%2==0 ? -1:1
        let a=origin+P(0,350*f)
        let b=a+P(s*(155-85*f)*rng.r(0.72,1.08),rng.r(60,102))
        ctx.setStrokeColor(red:0.32,green:0.3,blue:1,alpha:1)
        line(a,a+P(0,35),CGFloat(7-5*f));line(a,b,3)
        for k in 0...4 {
            let p=a+(b-a)*(Float(k)*0.18+0.27)
            let angle=rng.r(-1.7,1.7)
            let d=P(sin(angle),cos(angle))
            ctx.setStrokeColor(red:0.47,green:0.4,blue:1,alpha:1)
            line(p,p+d*19,1.7)
            leaf(p+d*19,d,rng.r(35,68))
        }
    }
    return try loader.newTexture(cgImage:ctx.makeImage()!,options:[.SRGB:false,.generateMipmaps:true])
}

struct Sugi:Decodable {
    let vertices:[[Float]]
    let indices:[UInt32]
    static let near:Sugi=assetJSON("sugi")
    static let distant:Sugi=assetJSON("sugiFar")
}

// Convert the grey/alpha source to linear premultiplied RGBA before filtering.
func cedarTexture(_ loader:MTKTextureLoader) throws ->MTLTexture {
    guard let url=satoyamaBundle.url(forResource:"sugi",withExtension:"png",subdirectory:"Assets"),
          let provider=CGDataProvider(url:url as CFURL),
          let image=CGImage(pngDataProviderSource:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent),
          let ctx=CGContext(data:nil,width:512,height:512,bitsPerComponent:8,bytesPerRow:0,
                            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
    else {throw CocoaError(.fileReadCorruptFile)}
    ctx.draw(image,in:CGRect(x:0,y:0,width:512,height:512))
    guard let rgba=ctx.makeImage() else {throw CocoaError(.fileReadCorruptFile)}
    return try loader.newTexture(cgImage:rgba,options:[.SRGB:false,.generateMipmaps:true])
}
