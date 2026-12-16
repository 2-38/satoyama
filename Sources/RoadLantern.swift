import Foundation
import simd

extension Mesh {
    func columnLamp(_ level:Int) {
        let press=PanelShop(self,level)
        let pole=rgb(0x51585c),zinc=rgb(0x9b9a8e),iron=rgb(0x323739),lens=rgb(0xb4ad96)
        let base=up*(-1.91),head=base+up*3.7+south*0.747
        let n=press.steps(6,11,19,36)
        // A cast shoe, tapered galvanized standard, cable access plate,
        // and a gooseneck over the road. Origin is at the centre of mass.
        if level==0 {
            rod(base-up*0.071,base+up*3.7,0.061,0.032,pole,165,6)
            rod(base+up*3.7,head,0.032,0.026,pole,165,6)
            box(head,V(0.218,0.104,0.393),pole,165)
            box(head-up*0.054,V(0.168,0.018,0.31),lens,166)
            return
        }
        press.stamp(base+up*0.014,east,south,V(0.297,0.297,0.168),0.032,rgb(0x79766e),163,lip:0.009)
        press.stamp(base+up*0.105,east,south,V(0.238,0.238,0.021),0.036,iron,165)
        let taper=[P(0.11,0.077),P(0.121,0.077),P(0.143,0.069),P(0.468,0.063),
                   P(0.497,0.061),P(0.501,0.056),P(0.526,0.056),P(0.53,0.052),
                   P(3.377,0.034),P(3.412,0.033)]
        press.spun(base,up,taper,pole,165,n)
        var bow=[V]()
        let bends=press.steps(3,5,10,21)
        for i in 0...bends {
            let a=Float(i)*Float.pi*0.5/Float(bends)
            bow.append(base+V(0,3.397+0.303*sin(a),0.303*(1-cos(a))))
        }
        bow.append(head-south*0.108)
        press.cord(bow,0.033,pole,165,n,facet:east)
        press.spun(head,south,[P(-0.277,0.033),P(-0.271,0.042),P(-0.197,0.042),P(-0.154,0.057)],iron,165,n)
        for s:Float in [-1,1] {
            for f:Float in [-1,1] {
                let foot=base+V(0.079*s,0.115,0.079*f)
                press.spun(foot,up,[P(0,0.019),P(0.002,0.019),P(0.0021,0.013)],zinc,165,n)
                press.spun(foot,up,[P(0.001,0.014),P(0.013,0.014),P(0.014,0.009)],pole,165,6)
                press.spun(foot,up,[P(0.012,0.009),P(0.022,0.009),P(0.023,0.00001)],zinc,165,n)
            }
        }
        let hatch=base+south*0.065+up*0.302
        press.stamp(hatch,east,up,V(0.078,0.243,0.012),0.032,iron,165)
        press.stamp(hatch+south*0.002,east,up,V(0.069,0.235,0.011),0.029,pole*1.18,165)
        for s:Float in [-1,1] {
            let o=hatch+up*(s*0.091)+south*0.007
            press.spun(o,south,[P(0,0.006),P(0.003,0.005),P(0.003,0.00001)],zinc,165,n)
        }
        press.stamp(head,east,south,V(0.222,0.406,0.09),0.054,pole,165,lip:0.023)
        press.stamp(head-up*0.043,east,south,V(0.219,0.401,0.017),0.051,iron,165,lip:0.006)
        press.stamp(head-up*0.053,east,south,V(0.188,0.342,0.013),0.042,zinc,165)
        if level<2 {
            press.stamp(head-up*0.059,east,south,V(0.156,0.317,0.008),0.035,lens,166)
            return
        }
        for j in -5...5 {
            let top=head+south*(Float(j)*0.029)+up*0.05
            press.stamp(top,east,up,V(0.183-0.0015*Float(j*j),0.031,0.005),0.009,pole,165,lip:0.001,2)
        }
        for row in -3...3 {
            for col in -1...1 {
                let p=head+V(Float(col)*0.051,-0.059,Float(row)*0.044)
                press.spun(p,-up,[P(0,0.021),P(0.003,0.0195),P(0.006,0.0175),
                                  P(0.003,0.013),P(0.002,0.01)],iron,165,n)
                press.spun(p,-up,[P(0.003,0.016),P(0.008,0.013),
                                  P(0.011,0.009),P(0.0122,0.00001)],lens,167,n)
            }
        }
    }
}
