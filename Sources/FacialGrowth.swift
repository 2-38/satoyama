import Foundation
import simd

// A 5 mm lattice about the eye centres. The same field deforms the low
// mesh, the close skin and every attachment, including the mouth axes.
// Coordinates in the data are in micrometres, displacements here in m.
struct FacialGrowth:Sendable {
    private static let row=21, plane=21*37, volume=21*37*26
    private static let field:[V]={
        guard let url=satoyamaBundle.url(forResource:"growth",withExtension:"bin",subdirectory:"Assets"),
              let data=try? Data(contentsOf:url),data.count==4*volume*6 else {return []}
        return data.withUnsafeBytes { bytes in
            func metres(_ offset:Int)->Float {
                Float(bytes.loadUnaligned(fromByteOffset:offset,as:Int16.self))*0.000001
            }
            return stride(from:0,to:data.count,by:6).map {i in V(metres(i),metres(i+2),metres(i+4))}
        }
    }()

    // Centred differences at shared corners give a continuous normal
    // field even as a highlighted cheek passes over a cell edge.
    private struct Slope {
        let x,y,z:V
        static func blend(_ a:Slope,_ b:Slope,_ t:Float)->Slope {
            Slope(x:a.x+(b.x-a.x)*t,y:a.y+(b.y-a.y)*t,z:a.z+(b.z-a.z)*t)
        }
    }
    private static let slopes:[Slope]={
        field.indices.map {i in
            let x=i%row,y=i%plane/row,z=i%volume/plane
            func partial(_ step:Int,_ j:Int,_ maxIndex:Int)->V {
                if j==0 || j==maxIndex {return .zero}
                return (field[i+step]-field[i-step])*100
            }
            var across=partial(1,x,20)
            if x==0 {across.x=field[i+1].x*200}
            return Slope(x:across,y:partial(row,y,36),z:partial(plane,z,25))
        }
    }()
    let gain:Float
    private let start:Int
    init?(_ female:Bool,_ age:Int) {
        let child=age<18
        gain=child ? 1-smooth(4,18,Float(age)):smooth(30,84,Float(age))
        guard gain>0 && !Self.field.isEmpty else {return nil}
        start=Self.volume*((female ? 2:0)+(child ? 1:0))
    }

    struct Sample {
        let offset,dx,dy,dz:V
        func transform(_ n:V)->V {
            let x=east+dx,y=up+dy,z=south+dz
            let q=cross(y,z)*n.x+cross(z,x)*n.y+cross(x,y)*n.z
            return length_squared(q)>1e-12 ? normalize(q):n
        }
    }

    func sample(_ p:V,_ needNormal:Bool)->Sample? {
        let r=V(abs(p.x),p.y,p.z)*200+V(0,27,14)
        guard r.x<20,r.y>=0,r.y<36,r.z>=0,r.z<25 else {return nil}
        let x=Int(r.x),y=Int(r.y),z=Int(r.z)
        let k=start+z*Self.plane+y*Self.row+x
        let fx=r.x-Float(x),fy=r.y-Float(y),fz=r.z-Float(z)
        let side:Float=p.x<0 ? -1:1
        let amount=V(side,1,1)*gain
        let xy=Self.plane
        func position(_ i:Int)->V {
            let a=Self.field[i],b=Self.field[i+Self.row]
            let low=a+(Self.field[i+1]-a)*fx
            let high=b+(Self.field[i+Self.row+1]-b)*fx
            return low+(high-low)*fy
        }
        let lo=position(k)
        let d=amount*(lo+(position(k+xy)-lo)*fz)
        if !needNormal {return Sample(offset:d,dx:.zero,dy:.zero,dz:.zero)}
        func derivative(_ i:Int)->Slope {
            let low=Slope.blend(Self.slopes[i],Self.slopes[i+1],fx)
            let high=Slope.blend(Self.slopes[i+Self.row],Self.slopes[i+Self.row+1],fx)
            return Slope.blend(low,high,fy)
        }
        let m=Slope.blend(derivative(k),derivative(k+xy),fz)
        return Sample(offset:d,dx:m.x*amount*side,dy:m.y*amount,dz:m.z*amount)
    }
}
