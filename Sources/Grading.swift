import Foundation
import simd
import Metal

/// A road crew makes one local copy whenever its plan changes. Source
/// batches are immutable and immediately available for time travel. Both
/// shadow cascades, the mirror and the fine soil pass use the same cut.
struct Grading {
    let source:MTLBuffer,layout:Paving.Layout?
    let modified:MTLBuffer
    let parcels:[DrawRange]
    init?(_ ground:Batch,_ plan:Paving.Plan?,_ device:MTLDevice) {
        guard let grid=ground.groundGrid,
              let copy=device.makeBuffer(bytes:ground.verts.contents(),length:ground.verts.length) else {return nil}
        let slab=plan?.parts ?? Paving.slabs
        source=ground.verts;layout=plan?.layout
        let size=SoilGrid.side+1,n=SoilGrid.radius
        let dx=SoilGrid.pitch
        let array=copy.contents().bindMemory(to:Vertex.self,capacity:copy.length/MemoryLayout<Vertex>.stride)
        let p=array.advanced(by:grid.vertex)
        let original=source.contents().assumingMemoryBound(to:Vertex.self).advanced(by:grid.vertex)
        for part in slab where !part.stripe {
            let hw=part.size.x*0.5,hh=part.size.z*0.5
            let a=max(1,n+Int(floor((part.center.x-hw-0.56)/dx)))
            let b=min(size-2,n+Int(ceil((part.center.x+hw+0.56)/dx)))
            let c=max(1,n+Int(floor((part.center.z-hh-0.56)/dx)))
            let d=min(size-2,n+Int(ceil((part.center.z+hh+0.56)/dx)))
            guard b>=a,d>=c else {continue}
            for y in c...d {
                for x in a...b {
                    let j=y*size+x
                    let u=p[j].p
                    let edge=max(abs(u.x-part.center.x)-hw,abs(u.z-part.center.z)-hh)
                    if edge>=0.56 {continue}
                    // Store the distance of the closest street, rather
                    // than grading the same corner twice at a crossing.
                    let old=original[j].p.y
                    let next=Paving.formation(old,edge)
                    if abs(next-old)>=abs(u.y-old) {p[j].p.y=next}
                }
            }
        }
        for y in 1..<size-1 {
            for x in 1..<size-1 {
                let i=y*size+x
                if p[i].p.y != original[i].p.y || p[i-1].p.y != original[i-1].p.y ||
                    p[i+1].p.y != original[i+1].p.y || p[i-size].p.y != original[i-size].p.y ||
                    p[i+size].p.y != original[i+size].p.y {
                    let normal=normalize(V(p[i-1].p.y-p[i+1].p.y,2*dx,p[i-size].p.y-p[i+size].p.y))
                    p[i].n=F(normal,p[i].n.w)
                }
            }
        }
        modified=copy
        let end=grid.index+6*SoilGrid.side*SoilGrid.side
        parcels=ground.parcels.map { group in
            if group.end<=grid.index || group.start>=end {return group}
            var a=group.low,b=group.high
            a.y=min(0.526,a.y);b.y=max(0.544,b.y)
            return DrawRange(start:group.start,end:group.end,low:a,high:b,masked:group.masked,basin:group.basin,soil:group.soil)
        }
    }
}
