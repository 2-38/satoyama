import Foundation
import simd

// Read only the placements already used for the current frame. Choosing
// another subject must be reversible in both a live and a replayed garden.
enum CloseLook:Int,CaseIterable {
    case bloom=53,clover,pool,wood,tiles,window
    var title:String {
        switch self {
        case .bloom:return "草花"
        case .clover:return "シロツメクサ"
        case .pool:return "水たまり"
        case .wood:return "薪の木口"
        case .tiles:return "軒の瓦"
        case .window:return "窓辺"
        }
    }
    var shape:Piece? {
        switch self {
        case .bloom:return .bloom
        case .clover:return .clover
        case .pool:return nil
        case .wood:return .firewood
        case .tiles:return .eaveTile
        case .window:return .windowBay
        }
    }
    func camera(_ pose:Placement)->Camera? {
        let start=pose.anchor.xyz
        let z=normalize(pose.z.xyz)
        let toward=atan2(z.x,z.z)
        switch self {
        case .bloom:
            let r=length(pose.y.xyz)
            let n=normalize(pose.y.xyz)
            return Camera(center:start+pose.y.xyz*0.23,
                          yaw:atan2(n.x,n.z)+0.29,pitch:0.94,radius:4.45*r)
        case .clover:
            let h=Trefoil.head
            let head=start+pose.x.xyz*h.x+pose.y.xyz*h.y+pose.z.xyz*h.z
            return Camera(center:head,yaw:1.75,pitch:0.21,radius:0.088)
        case .wood:
            return Camera(center:start+pose.z.xyz*0.985,yaw:toward+0.312,pitch:0.19,radius:0.86)
        case .tiles:
            return Camera(center:start+pose.z.xyz*0.092,yaw:toward+Float.pi+0.86,pitch:0.49,radius:1.1)
        case .window:
            return Camera(center:start,yaw:toward-0.319,pitch:0.172,radius:2.52)
        case .pool:return nil
        }
    }
}
extension Renderer {
    func closeLooks(_ w:World,_ entry:CloseLook) -> [Camera] {
        guard !w.setting.volcano else {return []}
        var results=[Camera]()
        if let shape=entry.shape {
            func gather(_ parts:Parts?) {
                guard let parts,let span=parts.spans.first(where:{$0.2==shape}) else {return}
                // Use a different parcel or patch on each turn. Two cameras
                // fixed to adjacent tiles would have almost identical views.
                let all=parts.items[span.0..<(span.0+span.1)]
                var candidates=[Camera]()
                for item in all {
                    guard let c=entry.camera(item.transform) else {continue}
                    if entry == .clover {results.append(c);continue}
                    if entry == .window && c.center.y<4 {continue}
                    candidates.append(c)
                }
                if !candidates.isEmpty {results.append(candidates[candidates.count/2])}
            }
            if entry == .clover {gather(currentGarden)}
            else {for i in w.lots.indices {gather(tiles[i]?.1.parts)}}
        } else {
            for point in standingWater(w) {
                results.append(Camera(center:point,yaw:1.29,pitch:0.249,radius:1.174))
            }
        }
        return results.sorted { x,y in
            let dx=length_squared(x.center),dy=length_squared(y.center)
            if dx != dy {return dx<dy}
            if x.center.x != y.center.x {return x.center.x<y.center.x}
            return x.center.z<y.center.z
        }
    }
}
