import simd
import Foundation
extension Mesh {
    func dryNet(_ level:Int) {
        let cols=[12,22,32,44][level],rows=cols/2
        let color=rgb(0x46736b)
        let header=rgb(0xb69d69)
        // Suspended corners and damp folds in the loose skirt. Every
        // knot is shared by the two diagonals; no alpha or flat mesh.
        func knot(_ j:Int,_ k:Int)->V {
            let u=Float(j)/Float(cols),v=Float(k)/Float(rows)
            let sag=4*u*(1-u)
            let drape=sin(7.4*u-0.632)
            let fold=sin(38.6*u+0.315*v)
            let x=2.244*(u-0.5)+v*drape*0.042
            let y = -0.157*sag-v*(1.153-0.153*drape+0.04*fold)
            let z=0.041-sag*0.089+v*(0.078*fold+0.052*drape)
            return V(x,y,z)
        }
        let line=(0...cols).map{knot($0,0)}
        hawser(line,0.0117,header,level)
        let r:Float=level<2 ? 0.0062:0.0037
        for row in 0..<rows {
            let path=(0...cols).map { j->V in
                let p=knot(j,row+j%2)
                if row%2==0 && level>1 && j>0 && j<cols {
                    oval(p,V(0.0075,0.009,0.0068),color*0.91,107,level==3 ? 7:4)
                }
                return p
            }
            strand(path,r,r,color,107,level+3)
            let other=(0...cols).map {knot($0,row+1-$0%2)}
            strand(other,r,r,color*0.93,107,level+3)
        }
        for j in 0..<9 {
            let p=knot(j*cols/8,0)
            let c=rgb(j%4==0 ? 0xc85a32:0xeee2c5)
            oval(p,V(0.052,0.031,0.032),c,111,[5,9,16,24][level])
            if level>1 {
                deckEye(p,east,0.032,0.003,header,107,16,5)
            }
        }
    }

    func weaveBasket(_ level:Int) {
        let verticals=[10,16,26,36][level],layers=[4,9,15,22][level]
        let radius:Float=0.277, height:Float=0.372
        let c=rgb(0xc49055), trim=rgb(0x6e4827)
        let sides=level>=2 ? 8:5
        rod(up*0.002,up*0.032,0.226,0.227,trim,104,verticals)
        func beam(_ v:Float)->Float {radius*(0.795+v*0.169+0.067*sin(.pi*v))}
        if level<2 {
            rod(up*0.028,up*height,0.219,0.266,c*0.842,104,verticals)
            rod(up*(height-0.001),up*(height+0.001),0.264,0.263,trim*0.56,104,verticals)
        }
        for j in 0..<verticals {
            let a=Float(j)*tau/Float(verticals)
            let base=dir(a)
            let path=(0...5).map { k->V in
                let u=Float(k)/5
                return base*beam(u)+up*(0.014+u*(height-0.012))
            }
            let color=c*(0.822+0.135*cos(Float(j)*1.81))
            strand(path,0.0081,0.0073,color,104,sides)
        }
        let steps=level>=2 ? verticals*(level==3 ? 5:3):verticals
        let half=0.337/Float(layers)*0.48
        for j in 0..<layers {
            let v=(Float(j)+0.5)/Float(layers),side:Float=j%2==0 ? 1:-1
            let y=0.025+0.337*v
            let color=c*(0.939+0.078*sin(Float(j)*5.21))
            for k in 0...steps {
                let angle=Float(k)*tau/Float(steps)
                let normal=dir(angle)
                let wiggle=angle*Float(verticals)/2
                let curve=cos(wiggle)*side*0.0096
                let twist=side*sin(wiggle)*0.019*Float(verticals)
                let n=normalize(normal+cross(up,normal)*twist)
                let p=up*y+normal*(beam(v)+curve)
                let b=start
                add(p-up*half,n,color*0.91,104,v,angle)
                add(p+up*(half*0.54)+normal*0.0007,n,color,104,v+half,angle)
                add(p+up*half,normalize(n+up*0.47),color,104,v+half*1.5,angle)
                if k>0 {
                    face(b-3,b-2,b+1,b)
                    face(b-2,b-1,b+2,b+1)
                }
            }
        }
        for h:Float in [0.021,0.359,0.372] {
            deckEye(up*h,up,beam(h/height),0.0128,trim,104,verticals*2,sides)
        }
        for s:Float in [-1,1] {
            for j in -1...1 {
                let path=(0...12).map { k->V in
                    let a=Float(k)*Float.pi/12
                    let b=0.069+Float(j)*0.009
                    return V(0.271*s,0.328-b*sin(a),b*cos(a))
                }
                strand(path,0.0058,0.0058,c,104,sides)
            }
        }
    }
    func glassFloat(_ level:Int) {
        let count=[7,12,23,42][level]
        let rope=rgb(0xc1a770)
        oval(.zero,V(repeating:0.14),V(repeating:1),112,count)
        if level==0 {return}
        for j in 0..<8 {
            let points=(0...count).map { k->V in
                let h=Float(k)*Float.pi/Float(count)
                let a=Float(j)*tau/8+0.152*cos(9*h)
                return (dir(a)*sin(h)-up*cos(h))*0.144
            }
            strand(points,0.006,0.006,rope,107,6)
        }
        for j in 1..<8 {
            let a=Float(j)*Float.pi/8
            deckEye(up*(0.144*cos(a)),up,0.144*sin(a),0.006,rope,107,count+2,6)
        }
        rod(up*0.134,up*0.166,0.026,0.024,rope,107,count)
        deckEye(up*0.194,south,0.034,0.009,rope,107,count,6)
    }
}
