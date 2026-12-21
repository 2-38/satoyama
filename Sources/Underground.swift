import Foundation
import simd
struct Subsurface: Codable {
    var mode=0,cut:Float=4,depth:Float=7,progress:Float=0.5,yaw:Float=0,pitch:Float=0
    var branch=false
    var meters:Float {
        let mapping:[(Float,Float)]=[(0,0),(13,13),(18,35000),(32,2900000),(42,5150000),(47,6371000)]
        for j in 1..<mapping.count where depth<=mapping[j].0 {
            let (a,b)=mapping[j-1],(c,d)=mapping[j]
            return b+(d-b)*(depth-a)/(c-a)
        }
        return 6371000
    }
    var label:String {
        if mode==2 {return "洞窟内　スクロールで移動　ドラッグで見回す　Tab 分岐　G 地上"}
        let layer=depth<1.2 ? "表土":depth<4 ? "堆積層":depth<13 ? "岩盤・地下水":depth<18 ? "地殻":depth<32 ? "マントル":depth<42 ? "外核・液体":"内核・固体"
        let distance=meters>1000 ? String(format:"%.1f km",meters/1000):String(format:"%.1f m",meters)
        return layer+"　深度 "+distance+"　"+(depth>13 ? "深部・非線形圧縮":"浅部")+"　横ドラッグで切断位置　I 洞窟　G 地上"
    }
    var camera:Camera {
        if mode==1 {return Camera(center:V(0,-depth,cut),yaw:0.001,pitch:0.048,radius:52)}
        let path:[V]=[V(28.1,-0.22,6.65),V(23,-4,6),V(17,-5.3,4)]+(branch ? [V(9,-6,-9),V(-14,-5,-13),V(-20,-8,2)]:[V(9,-7,1),V(3,-7,1),V(-16,-7,1)])
        let f=min(4.999,max(0,progress*5))
        let i=Int(f)
        let d=path[i+1]-path[i]
        let eye=path[i]+d*(f-Float(i))
        let heading=atan2(-d.x,-d.z)+yaw
        let angle=max(-1.46,min(1.46,pitch+asin(-normalize(d).y)))
        return Camera(center:eye-(dir(heading)*cos(angle)+up*sin(angle)),yaw:heading,pitch:angle,radius:1)
    }
}

#if os(iOS)
import UIKit
#else
import AppKit
#endif
import MetalKit
extension Renderer {
    func scaleOverlay(_ w:Int,_ h:Int,_ world:World)->MTLTexture {
        let depth = !caption.isEmpty ? caption.hashValue:showWater ? -world.tick/10-1:Int((underground.depth*10).rounded())
        if let (key,texture)=legend,key==depth && texture.width==w && texture.height==h {return texture}
        let ratio=CGFloat(h)/1080
        let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x:ratio,y:ratio)
        #if os(iOS)
        UIGraphicsPushContext(ctx)
        let font=UIFont.monospacedDigitSystemFont(ofSize:22,weight:.semibold)
        let attrs:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:UIColor.white]
        #else
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx,flipped:false)
        let font=NSFont.monospacedDigitSystemFont(ofSize:22,weight:.semibold)
        let attrs:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:NSColor.white]
        #endif
        func entry(_ text:String,_ y:CGFloat,_ gold:Bool=false){
            let rect=CGRect(x:50,y:y-21,width:375,height:42)
            ctx.setFillColor(red:0.045,green:0.061,blue:0.078,alpha:0.81)
            ctx.addPath(CGPath(roundedRect:rect,cornerWidth:8,cornerHeight:8,transform:nil))
            ctx.fillPath()
            ctx.setFillColor(red:1,green:gold ? 0.75:1,blue:gold ? 0.31:1,alpha:0.94)
            ctx.fill(CGRect(x:425,y:y-1,width:gold ? 99:47,height:2))
            (text as NSString).draw(at:CGPoint(x:64,y:y-14),withAttributes:attrs)
        }
        let layers:[(Float,String)]=[(0,"地表　0 m"),(4,"岩盤と地下水　4 m"),(13,"13 m 以下は縮尺を圧縮"),(18,"地殻 → マントル　35 km"),(32,"外核・液体　2,900 km"),(42,"内核・固体　5,150 km"),(47,"地球中心　6,371 km")]
        for (d,title) in layers where caption.isEmpty {
            let y=540-1155/CGFloat(camera.radius)*CGFloat(d-underground.depth)
            if y>74 && y<950 && abs(y-540)>39 {entry(title,y)}
        }
        if !caption.isEmpty {
            ctx.setFillColor(red:0.02,green:0.035,blue:0.05,alpha:0.71)
            ctx.addPath(CGPath(roundedRect:CGRect(x:46,y:55,width:560,height:67),cornerWidth:12,cornerHeight:12,transform:nil));ctx.fillPath()
            (caption as NSString).draw(at:CGPoint(x:72,y:74),withAttributes:attrs)
        } else {
        let title=underground.label.components(separatedBy:"　").prefix(2).joined(separator:"　")
        entry(title,540,true)
        entry(underground.depth<13 ? "浅部　1 目盛り 約 1 m":"深部　区間ごとに縮尺を圧縮",1010)
        for j in 0..<47 {
            let y=540-1155/CGFloat(camera.radius)*CGFloat(Float(j)-underground.depth)
            if y>80 && y<950 {
                ctx.setFillColor(red:1,green:1,blue:1,alpha:0.67)
                ctx.fill(CGRect(x:38,y:y,width:j%5==0 ? 11:5,height:2))
            }
        }
        if showWater {
            let a=world.atmosphere ?? Atmosphere()
            entry(String(format:"経過 %d 秒　蒸発散 %.3f",world.tick/10,a.evaporation),928)
            entry(String(format:"水蒸気 %.2f　雲 %.2f",a.low+a.high,a.cloud),876)
            entry(String(format:"土壌 %.2f　滴下 %.3f",world.reservoir.soil,world.reservoir.flux),824)
            entry(String(format:"自然降水の海由来分 %.2f",a.fromSea),772)
        }
        }
        #if os(iOS)
        UIGraphicsPopContext()
        #else
        NSGraphicsContext.restoreGraphicsState()
        #endif
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:w,height:h,mipmapped:false)
        desc.storageMode = .shared
        let tex=device.makeTexture(descriptor:desc)!
        tex.replace(region:MTLRegionMake2D(0,0,w,h),mipmapLevel:0,withBytes:ctx.data!,bytesPerRow:w*4)
        legend=(depth,tex)
        return tex
    }
}
