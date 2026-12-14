import Foundation
import simd

extension Mesh {
    // A compact wheelhouse with a cambered roof, an open aft well
    // and a forward screen leaned back to follow the two mullions.
    func pilotHouse(_ level:Int) {
        let top=level>=2,sides=[5,8,14,23][level]
        let white=rgb(0xf4efdb),teal=rgb(0x205569),pane=rgb(0x1f4247)
        let black=rgb(0x1d2426),steel=rgb(0x989e9d),red=rgb(0xc13e25)
        box(V(0,0.587,-0.004),V(1.148,0.702,1.316),white,105)
        box(V(0,0.53,0),V(1.165,0.059,1.33),teal,105)
        box(V(0,0.92,0),V(1.19,0.062,1.342),white,105)
        func glass(_ a:V,_ b:V,_ c:V,_ d:V,_ normal:V,_ seal:Bool) {
            let k=start
            add(a,normal,pane,106,0,0);add(b,normal,pane,106,1,0)
            add(c,normal,pane,106,1,1);add(d,normal,pane,106,0,1)
            face(k,k+1,k+2,k+3)
            if level>0 && seal {
                let loop=[a,b,c,d,a].map{$0+normal*0.004}
                for j in 0...3 {
                    rod(loop[j],loop[j+1],0.012,0.012,black,111,sides)
                }
            }
        }
        for s:Float in [-1,1] {
            let a=V(0.547*s,0.938,0.633), b=V(0.507*s,1.653,0.453)
            let f=V(0.547*s,0.938,-0.602), g=V(0.507*s,1.653,-0.579)
            let c=V(0,0.938,0.633),d=V(0,1.653,0.453)
            let n=normalize(V(0,0.18,0.715))
            glass(c,a,b,d,n,true)
            let vertical=normalize(V(s,0.055,0))
            let e=f+(a-f)*0.47,h=g+(b-g)*0.47
            glass(f,e,h,g,vertical,true)
            glass(e,a,b,h,vertical,true)
            glass(f,V(0,0.938,-0.602),V(0,1.653,-0.579),g,-south,true)
            for (bottom,upper) in [(a,b),(f,g),(e,h)] {
                rod(bottom,upper,0.039,0.038,white,105,sides)
            }
            if top {
                // Stainless arm, offset hinge, black rubber blade.
                let pin=c+east*(0.245*s)+n*0.026
                let socket=pin+up*0.038,nut=socket+n*0.037
                let anchor=pin+east*(s*0.11)+V(0,0.261,-0.034)
                rod(socket,nut,0.025,0.023,black,111,14)
                rod(nut,anchor,0.007,0.006,black,111,9)
                let edge=V(s*0.138,0.065,-0.016)
                rod(anchor-edge,anchor+edge,0.009,0.009,black,111,9)
                let track=east*s*0.56+up*1.531
                rod(track-south*0.551,track+south*0.445,0.008,0.008,steel,109,sides)
                for t:Float in [-0.496,-0.122,0.325] {
                    let eye=track+south*t
                    rod(eye,eye-east*s*0.063,0.011,0.01,steel,109,9)
                }
            }
            if level>0 {
                let l=V(0.444*s,1.787,0.212)
                rod(l,l+up*0.022,0.061,0.062,black,111,sides)
                rod(l+up*0.022,l+up*0.091,0.052,0.048,rgb(s<0 ? 0xd72523:0x15816b),110,sides)
                rod(l+up*0.091,l+up*0.1,0.056,0.056,black,111,sides)
            }
            // Curved bow and stern safety rails are joined to the gunwale.
            for (begin,last) in [(Float(0.034),Float(0.282)),(0.663,0.972)] {
                let count=level==0 ? 4:top ? 28:12
                var rail=[V]()
                for k in 0...count {
                    let u=begin+(last-begin)*Float(k)/Float(count)
                    let foot=Lines.frame(u,1,s)-east*(s*0.016)
                    let p=foot+up*(0.302+0.112*smooth(0.69,0.922,u))
                    if k%(count/4)==0 {
                        rod(foot,p,0.013,0.013,steel,109,sides)
                        if top {rod(foot,foot+up*0.054,0.029,0.024,steel,109,sides)}
                    }
                    rail.append(p)
                }
                strand(rail,0.015,0.015,steel,109,sides)
            }
            if top {
                let rubber=rgb(0xe5ded0)
                for u:Float in [0.411,0.59] {
                    let p=Lines.frame(u,1,s)
                    let f=p+V(0.116*s,-0.149,0)
                    hawser([p-east*(0.041*s),p+V(0.049*s,0.071,0),f+up*0.118],0.0075,rubber,level)
                    rod(f-up*0.106,f+up*0.106,0.061,0.061,rubber,111,sides)
                    for d:Float in [-1,1] {
                        let q=f+up*(0.106*d)
                        oval(q,V(0.061,0.042,0.061),teal,111,sides)
                        if d>0 {deckEye(q+up*0.044,south,0.011,0.005,teal,111,14,7)}
                    }
                }
                // Twin ventilation grilles and recessed handles.
                for k in 0..<6 {
                    let p=V(0.581*s,0.654+Float(k)*0.032,-0.419)
                    box(p,V(0.018,0.022,0.277),teal,105)
                    box(p+up*0.009,V(0.026,0.015,0.295),white,105)
                }
                let handle=V(0.61*s,0.72,0.456)
                let grab=[V(-0.041*s,-0.112,0),V(0,-0.082,0),V(0,0.083,0),V(-0.041*s,0.123,0)]
                strand(grab.map{handle+$0},0.011,0.011,steel,109,sides)
            }
        }
        rod(V(0,0.938,0.633),V(0,1.653,0.453),0.032,0.031,white,105,sides)
        rod(V(0,0.938,-0.602),V(0,1.643,-0.579),0.038,0.036,white,105,sides)
        box(V(0,1.653,-0.06),V(1.20,0.079,1.48),teal,105)
        let count=top ? 36:8
        for j in 0..<count {
            func arc(_ i:Int)->V {
                let v=2*Float(i)/Float(count)-1
                return V(v*0.627,1.826-0.111*v*v,-0.042)
            }
            let a=arc(j),b=arc(j+1),w=south*0.787
            let tangent=normalize(b-a)
            quad(a-w,a+w,b+w,b-w,white,105,cross(south,tangent))
            for d:Float in [-1,1] {
                let c=a+w*d,e=b+w*d
                quad(c,e,V(e.x,1.672,e.z),V(c.x,1.672,c.z),white,105,south*d)
            }
        }
        for s:Float in [-1,1] {
            box(V(s*0.619,1.689,-0.042),V(0.017,0.066,1.572),white,105)
        }
        let pole=V(0,1.81,0.258)
        rod(pole,pole+up*0.642,0.024,0.012,steel,109,sides)
        rod(pole+up*0.629,pole+up*0.725,0.034,0.03,white,110,sides)
        rod(pole+up*0.719,pole+up*0.734,0.031,0.031,teal,105,sides)
        if level>0 {
            rod(pole+up*0.238-east*0.151,pole+up*0.238+east*0.151,0.009,0.009,steel,109,sides)
            let mast=V(0.35,1.785,-0.431)
            rod(mast,mast+up*0.593-south*0.266,0.014,0.004,black,111,sides)
            let life=V(-0.237,0.745,-0.711)
            deckEye(life,south,0.188,0.045,red,105,top ? 64:22,sides)
            deckEye(life,south,0.272,0.007,white,107,top ? 43:22,6)
            for d in [east,up,-east,-up] {
                let f=cross(south,d)
                let p=life+d*0.188
                rod(p-0.034*f,p+0.034*f,0.0465,0.0465,white,105,sides)
                rod(p+d*0.031,p+d*0.088,0.016,0.009,white,107,9)
            }
        }
        engine(level)
    }
    func engine(_ level:Int) {
        let n=[5,8,12,24][level]
        let grey=rgb(0x3a434b),black=rgb(0x212224), metal=rgb(0xbbc0b9)
        let center=V(0,0.592,-2.193)
        let shape:[V]=[V(0.118,-0.212,0.139),V(0.172,-0.113,0.174),V(0.191,0.027,0.214),
                        V(0.184,0.061,0.21),V(0.186,0.197,0.205),V(0.149,0.247,0.166),V(0.014,0.261,0.023)]
        for j in shape.indices {
            let q=shape[j]
            for k in 0..<n {
                let angle=Float(k)*tau/Float(n)
                let a=dir(angle)
                let v=center+V(a.x*q.x,q.y,a.z*q.z)
                let normal=normalize(a+up*(j==0 ? -0.72:j>=5 ? 1.46:0.049))
                add(v,normal,j==3 ? metal:grey,105)
                if j>0 {
                    let h=start-1,k=h+1-(k==n-1 ? UInt32(n):0)
                    face(h-UInt32(n),k-UInt32(n),k,h)
                }
            }
        }
        rod(center-up*0.18,center-up*0.731,0.123,0.079,grey,105,n)
        box(center+V(0,-0.28,0.11),V(0.197,0.197,0.223),black,111)
        if level>1 {
            for s:Float in [-1,1] {
                let joint=center+V(0.044*s,-0.139,0.141)
                let pipe=[V.zero,V(0.024*s,0.16,0.13),V(0.051*s,0.132,0.281),V(0.087*s,-0.135,0.294)]
                strand(pipe.map{joint+$0},0.016,0.015,black,111,10)
            }
        }
    }
}
