import simd
import Foundation

extension Mesh {
    // 13 mm four-hole button. Each quadrant has one through-bore, with
    // the axis cuts welded in position and a raised lip around the face.
    func fastener(_ level:Int) {
        let mesh=Mesh()
        let cuts=[2,5,11,23][level]
        let color=V(repeating:Float(1))
        if level==0 {
            mesh.oval(V(0,0,1.86),V(6.49,6.49,1.66),color,129,8)
            specimen(mesh,1)
            return
        }
        let count=4*cuts
        let inner:Float=4.87
        let radii:[P]=[P(inner,2.29),P(5.07,2.36),P(5.28,2.85),P(5.54,3.016),P(6.11,3.016),
                       P(6.41,2.84),P(6.51,2.37),P(6.49,1.32),P(6.29,0.82),P(5.85,0.59),P(inner,0.59)]
        let sectors=level<3 ? 1:3
        let hub=P(1.482,1.482)
        for side in 0..<4 {
            func axis(_ q:P)->P {
                switch side {
                case 1:return P(-q.y,q.x)
                case 2:return -q
                case 3:return P(q.y,-q.x)
                default:return q
                }
            }
            func point(_ q:P,_ depth:Float)->V {
                let d=axis(q)
                return V(d.x,d.y,depth)
            }
            func put(_ q:P,_ depth:Float,_ normal:V,_ light:Float) {
                let p=point(q,depth)
                mesh.add(p,normal,color*light,129,p.x,p.y)
            }
            for j in 0...count {
                let angle=Float(j)*Float.pi/(2*Float(count))
                let v=P(cos(angle),sin(angle))
                for k in radii.indices {
                    let a=radii[max(0,k-1)],b=radii[min(radii.count-1,k+1)]
                    let dir=normalize(point(v*(a.y-b.y),b.x-a.x))
                    put(v*radii[k].x,radii[k].y,dir,k==0 ? 0.84:k==1 ? 0.91:1)
                    if j>0 && k>0 {
                        let w=UInt32(radii.count),m=mesh.start-1
                        mesh.face(m-w-1,m-1,m,m-w)
                    }
                }
            }
            let width:UInt32=UInt32(6+2*sectors)
            for j in 0...(2*count) {
                // Include the origin once on each axis. The circular
                // boundary of the face uses exactly the rim's angular grid.
                let v:P
                if j<=2*cuts {
                    v=P(inner*Float(j)/Float(2*cuts),0)
                } else if j<=6*cuts {
                    let a=Float(j-2*cuts) * .pi/(2*Float(count))
                    v=P(cos(a),sin(a))*inner
                } else {
                    v=P(0,inner*Float(8*cuts-j)/Float(2*cuts))
                }
                let n=normalize(v-hub)
                let bore=hub+n*0.803
                let wall=point(-n,0)
                for k in 0...sectors {
                    let u=Float(k)/Float(sectors)
                    put(v+(bore-v)*u,2.29,south,1-0.12*u)
                }
                put(hub+n*0.676,2.19,normalize(wall+south),0.77)
                put(hub+n*0.671,2.01,wall,0.46)
                put(hub+n*0.671,0.87,wall,0.37)
                put(hub+n*0.676,0.71,normalize(wall-south),0.39)
                for k in 0...sectors {
                    let u=Float(k)/Float(sectors)
                    put(bore+(v-bore)*u,0.59,-south,0.6)
                }
                if j>0 {
                    let m=mesh.start-width
                    for t in 1..<width {mesh.face(m+t-width-1,m+t-width,m+t,m+t-1)}
                }
            }
        }
        for k:Float in [-1,1] {
            let n=[0,2,5,10][level],span=V(1.482,1.482*k,0)
            for line:Float in [-1,1] {
                var path=[V]()
                let x=normalize(V(k,-1,0))*line*0.184
                path.append(x-span-south*0.7)
                path.append(x-span+south*1.99)
                for j in -n...n {
                    let u=Float(j)/Float(n)
                    let up:Float=2.69+(k>0 ? 0.47*(1-u*u):0)
                    path.append(x+span*(u*(1.35-0.41*u*u))+south*(up-0.38*pow(u,6)))
                }
                path.append(x+span+south*1.99)
                path.append(x+span-south*0.7)
                mesh.strand(path,0.205,0.203,color,130,[3,4,7,11][level])
            }
        }
        specimen(mesh,1)
    }
}
