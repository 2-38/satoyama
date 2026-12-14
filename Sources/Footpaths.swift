import Foundation
import simd

// Worn soil follows the row that a household actually leaves through.
// Each bank starts with a path to water. The bridge links active rows.
// A display-only cache, wholly derived from a frame, also works in reverse.
struct Footpaths {
    static let edge=512
    static let width:Float=72

    struct Layout:Equatable {
        let seed:UInt64
        let parcels:UInt64
        let bridge:Bool
        let harbour:Bool
        init?(_ w:World) {
            guard w.season != nil,w.hasPaths,w.era<3 else {return nil}
            seed=w.setting.seed
            parcels=w.lots.indices.reduce(UInt64(0)){value,j in
                w.lots[j].key==0 ? value:value | (1<<j)
            }
            bridge=w.hasBridge
            harbour=w.hasHarbour && w.setting.coastline
        }
    }

    let layout:Layout
    var distanceField=[UInt8](repeating:0,count:edge*edge)
    init(_ w:World,_ layout:Layout) {
        self.layout=layout
        for bank:Float in [-1,1] {
            var trunk=[Float]()
            if layout.bridge {trunk.append(0)}
            if layout.harbour && bank>0 {
                trunk.append(-30)
                trail(P(Walkway.bankX,-30),P(5,-31.6),0.57,8,0.08)
            }
            for row in -3...3 {
                let z=Float(row)*10
                var doors=[P]()
                for j in w.lots.indices where layout.parcels&(1<<j) != 0 {
                    let door=w.entrance(j)
                    if door.x*bank>0 && Walkway.row(door)==z {doors.append(door)}
                }
                guard !doors.isEmpty else {continue}
                trunk.append(z)
                // The last house or field ends the lane. Never paint a
                // continuation through a vacant wood or to an unused bank.
                let furthest=doors.map{abs($0.x)}.max() ?? Walkway.bankX
                let hub=P(Walkway.bankX*bank,z)
                let key=Int(bank)*13+row+32
                let breadth:Float=doors.count>=2 ? 0.71:0.46
                trail(hub,P(furthest*bank,z),breadth,key,0.32)
                for door in doors {
                    let base=P(door.x-bank*min(1.74,abs(door.x)-4.1),z)
                    let end=door+P(0,(door.y>z ? 0.24:-0.24))
                    trail(base,end,0.44,key+19,0.12)
                }
                if !layout.bridge {
                    let lip=stream(z)+2.18*bank
                    trail(hub,P(lip,z),0.37,key+47,0.15)
                }
            }
            if layout.bridge {
                trail(P(bank*3.16,0),P(bank*Walkway.bankX,0),0.78,17,0)
            }
            if let low=trunk.min(),let high=trunk.max(),low<high {
                for r in Int(low/10)..<Int(high/10) {
                    let z=Float(r)*10
                    trail(P(bank*Walkway.bankX,z),P(bank*Walkway.bankX,z+10),
                          0.43,r+11*Int(bank)+86,0.15)
                }
            }
        }
    }

    private static func pixel(_ value:Float) -> Int {
        min(edge-1,max(0,Int((value/width+0.5)*Float(edge))))
    }

    func removesPlant(_ p:P,_ radius:Float) -> Bool {
        let sample=distanceField[Self.pixel(p.y)*Self.edge+Self.pixel(p.x)]
        return Float(sample)>(0.62-radius)*(255/1.65)
    }

    // Only rebuild stands touched by a changing lane, even on a
    // reverse seek. Nearby changes cannot reseed the rest of the forest.
    func changed(_ j:Int,from old:Footpaths?) -> Bool {
        let p=lotCenter(j)
        let x0=Self.pixel(p.x-4.51),x1=Self.pixel(p.x+4.51)
        for y in Self.pixel(p.y-5)...Self.pixel(p.y+5) {
            let range=(y*Self.edge+x0)...(y*Self.edge+x1)
            let row=distanceField[range]
            if let old {
                if !row.elementsEqual(old.distanceField[range]) {return true}
            } else if row.contains(where:{$0>0}) {return true}
        }
        return false
    }

    private mutating func trail(_ a:P,_ b:P,_ extent:Float,_ key:Int,_ bend:Float) {
        let d=b-a, length=simd_length(d)
        guard length>0.02 else {return}
        let phase=Float((layout.seed &+ UInt64(key)*907)%1877)*0.013
        let n=P(-d.y,d.x)/length
        let count=max(1,Int(ceil(length*1.6)))
        var prev=a
        for k in 1...count {
            let t=Float(k)/Float(count)
            let wave=sin(Float.pi*t)*(0.74*sin(t*length*0.53+phase)+0.26*sin(t*length+phase))
            let p=a+d*t+n*(bend*wave)
            let width=extent*(1+0.12*cos(0.72*t*length+phase))
            paint(prev,p,width)
            prev=p
        }
    }

    private mutating func paint(_ a:P,_ b:P,_ extent:Float) {
        let f=Float(Self.edge)/Self.width
        let offset=P(repeating:Float(Self.edge-1)*0.5)
        let x=a*f+offset,axis=(b-a)*f,y=x+axis
        let margin=P(repeating:(extent+0.65)*f)
        let lo=simd_max(.zero,simd_min(x,y)-margin)
        let hi=simd_min(P(repeating:Float(Self.edge-1)),simd_max(x,y)+margin)
        guard lo.x<=hi.x,lo.y<=hi.y else {return}
        let inv=1/max(0.0001,length_squared(axis))
        for j in Int(lo.y)...Int(hi.y) {
            for i in Int(lo.x)...Int(hi.x) {
                let delta=P(Float(i),Float(j))-x
                let feet=delta-axis*sat(dot(axis,delta)*inv)
                let distance=simd_length(feet)/f-extent
                let pixel=j*Self.edge+i
                let byte=UInt8(sat((0.62-distance)/1.65)*255+0.5)
                distanceField[pixel]=max(distanceField[pixel],byte)
            }
        }
    }
}
