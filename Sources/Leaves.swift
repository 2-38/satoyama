import MetalKit
import simd

// RGBA: lamina brightness, warm tint, branch mask and silhouette.
func leafTexture(_ loader:MTKTextureLoader) throws ->MTLTexture {
    let ctx=CGContext(data:nil,width:512,height:512,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    func point(_ v:P)->CGPoint { CGPoint(x:CGFloat(v.x),y:CGFloat(v.y)) }
    func line(_ a:P,_ b:P,_ width:CGFloat){
        ctx.setLineWidth(width);ctx.move(to:point(a));ctx.addLine(to:point(b));ctx.strokePath()
    }
    func leaf(_ p:P,_ d:P,_ r:Float,_ lum:Float,_ hue:Float){
        let side=P(-d.y,d.x)
        ctx.setFillColor(red:CGFloat(lum),green:CGFloat(hue),blue:0,alpha:1)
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
    maplePattern({a,b,width in
        if width<2 {ctx.setStrokeColor(red:0.47,green:0.4,blue:1,alpha:1)}
        else {ctx.setStrokeColor(red:0.32,green:0.3,blue:1,alpha:1)}
        line(a,b,CGFloat(width))
    },leaf)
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
