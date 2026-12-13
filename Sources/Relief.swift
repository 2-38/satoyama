import simd
import Foundation

// Metres. The west boundary slices the far slope of a small scoria cone.
enum Cone {
    static let vent=P(-79,-22)
    static func height(_ p:P)->Float {
        if p.x >= -36 {return ground(p)}
        let q=p-vent,r=length(q),a=atan2(q.y,q.x)
        let flutes=sin(9*a+r*0.126)+0.61*sin(16*a-r*0.16)+0.23*sin(37*a+r*0.27)
        let h=max(0,23.5-0.62*abs(r-4.3)+flutes*smooth(0,14,r)*0.98)
        let base:Float=0.56+smooth(1,11,-36-p.x)*(0.4*sin(p.y*0.5)+0.21*cos(p.x*0.8))
        return base+h*smooth(0,7,h)*smooth(0,8,-36-p.x)-4.2*(1-smooth(0,4.4,r))
    }
    static func point(_ p:P)->V { V(p.x,height(p),p.y) }
    static let paths:[[P]] = {
        var paths=[[P]]()
        for (parent,j,angle,n):(Int,Int,Float,Int) in [(-1,0,0.11,167),(0,37,0.73,82),(0,65,-0.49,77),(1,33,0.25,34),(-1,0,-0.32,92)] {
            var p=parent<0 ? vent+P(cos(angle),sin(angle))*4.36:paths[parent][j]
            var path=[p],heading=angle
            for step in 0..<n {
                let desired=angle+0.17*sin(Float(step)*0.15)
                var best:Float=1000,turn=heading
                for k in -5...5 {
                    let a=heading+Float(k)*0.16
                    let q=p+P(cos(a),sin(a))*0.34
                    let cost=height(q)+0.21*abs(a-desired)+0.042*abs(a-heading)
                    if cost<best {best=cost;turn=a}
                }
                heading=turn;p+=P(cos(turn),sin(turn))*0.34;path.append(p)
            }
            paths.append(path)
        }
        return paths
    }()
    static let delays:[Float]=[0,37,65,70,0]
    static func hits(_ p:P)->Bool { paths.contains{$0.contains{distance_squared($0,p)<14}} }
}

func beach(_ p:P)->Float {
    if p.y >= -29 { return ground(p) }
    let shore:Float = -33.7+0.71*sin(p.x*0.57)+0.51*sin(p.x*0.21)+0.18*sin(1.7*p.x)
    let estuary=bank(p)-0.42*max(0,-p.y-29)
    let channel=smooth(1.4,2.6,estuary)
    let sand=0.26*(p.y-shore)+0.043*sin(3.4*p.x+p.y)
    let top=min(sand,0.57+0.24*sin(p.x*0.84)*cos(p.y))
    let h=max(-0.59,-0.41+(0.41+top)*channel)
    return h+(ground(p)-h)*smooth(-31,-29,p.y)
}
