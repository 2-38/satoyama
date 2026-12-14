import simd
import Foundation

/// Three original vehicles for the last stage of the village. Local +Z
/// points over the bonnet. Panels, seals and glass share their profiles.
struct Coachwork {
    let shop:PanelShop, model:Int
    var m:Mesh {shop.m}
    var level:Int {shop.level}
    var truck:Bool {model==0}
    var bus:Bool {model==2}
    var axles:P {MotorPose.axles(model)}
    let paint=V(repeating:1),seal=rgb(0x201e1e),black=rgb(0x16191a)
    let light=rgb(0xc8c7c2),trim=rgb(0x575552)
    var arch:Float {truck ? 0.302:0.315}
    var belt:Float {truck ? 0.937:bus ? 0.887:0.846}
    var height:Float {truck ? 1.743:bus ? 1.814:1.522}
    var rear:Float {truck ? 0.276:-1.643}
    var windscreen:Float {truck ? 1.558:bus ? 1.447:0.954}
    var corner:Float {truck ? 0.092:0.135}
    var forward:Float {truck ? 1.641:1.637}
    var sill:Float {truck ? 0.23:0.178}
    var hub:Float {RoadWheel.loaded(truck)}
    var inner:Float {truck ? 0.519:0.538}
    func n(_ x:Int,_ y:Int,_ z:Int,_ w:Int)->Int {shop.steps(x,y,z,w)}
    func levels(_ t:Float)->Float {
        let f=Float(n(1,1,2,4))/Float(n(3,5,12,26))
        return t<=f ? sill+(hub-sill)*t/f:hub+(belt-hub)*(t-f)/(1-f)
    }
    func width(_ z:Float,_ h:Float)->Float {
        let below=smooth(0.421,sill,h)
        let beltLine=smooth(belt-0.140,belt-0.062,h)
        let shoulder=smooth(belt-0.052,belt,h)
        let crown=0.008*sin((h-sill)*Float.pi/(belt-sill))
        let inset=0.011*smooth(belt-0.22,belt-0.101,h)
        let swell=0.012*(1-smooth(0.21,0.54,min(abs(z-axles.x),abs(z-axles.y))))
        return 0.719-0.028*below+crown+swell-inset+0.012*beltLine-0.022*shoulder
    }
    func flank(_ s:Float,_ z:Float,_ h:Float,_ gap:Float=0)->V {
        V(s*(width(z,h)+gap),h,z)
    }
    func edge(_ side:Float,_ x:Float,_ y:Float)->Float {
        let z=side>0 ? forward:rear
        let r=max(0,min(corner,abs(x)-(width(z-side*corner,y)-corner)))
        return z+side*(sqrt(max(0,corner*corner-r*r))-corner)
    }
    func shell() {
        let axles=self.axles
        let sides=n(3,5,12,26),barrel=n(6,11,25,52)
        for s:Float in [-1,1] {
            func sheet(_ a:Float,_ b:Float) {
                let pieces=max(1,Int(Float(n(3,6,13,23))*(b-a)))
                shop.skin(pieces,sides,east*s,paint,145){x,y in
                    self.flank(s,a+(b-a)*x,self.levels(y))
                }
            }
            var z=rear+corner
            for c in (truck ? [axles.y]:[axles.x,axles.y]) {
                sheet(z,c-arch)
                func rim(_ a:Float)->P {
                    let theta=a*Float.pi
                    return P(c-arch*cos(theta),hub+arch*sin(theta))
                }
                shop.skin(barrel,sides-n(1,1,2,4),east*s,paint,145){x,y in
                    let q=rim(x)
                    return self.flank(s,q.x,q.y+(self.belt-q.y)*y)
                }
                let start=flank(s,c-arch,sill),end=flank(s,c+arch,sill)
                var lip=[start]
                for i in 0...barrel {
                    let d=rim(Float(i)/Float(barrel))
                    lip.append(flank(s,d.x,d.y))
                }
                lip.append(end)
                for l in 0..<lip.count-1 {
                    let a=lip[l],b=lip[l+1]
                    let aa=V(s*inner,a.y,a.z),bb=V(s*inner,b.y,b.z)
                    let norm=normalize(V(0,-(b.z-a.z),b.y-a.y))
                    m.quad(a,aa,bb,b,black,154,norm)
                    m.i.append(contentsOf:[m.start,m.start+1,m.start+2])
                    for p in [aa,bb,V(s*inner,sill,c)] {m.add(p,east*s,black,154)}
                }
                if level>=1 {
                    shop.cord(lip,truck ? 0.012:0.013,truck ? trim:paint*0.85,truck ? 154:145,n(4,5,9,13))
                    let outer=lip.map {p -> V in
                        let delta=p-V(p.x,hub,c)
                        let d=delta/length(delta)
                        return flank(s,p.z+d.z*0.028,p.y+max(0,d.y)*0.029,0.001)
                    }
                    shop.cord(outer,0.0026,paint,145,n(3,4,6,8))
                }
                z=c+arch
            }
            sheet(z,forward-corner)
            // Front and rear wrap to tangent points on both side panels.
            for d:Float in [-1,1] {
                let end=d>0 ? forward:rear
                shop.skin(n(2,4,9,21),sides,V(s,0,d),paint,145){x,y in
                    let t=x*Float.pi*0.5
                    let h=self.levels(y)
                    let w=self.width(end-d*self.corner,h)
                    return V(s*(w-self.corner*(1-cos(t))),h,end+d*self.corner*(sin(t)-1))
                }
            }
            if !truck {
                let z0=axles.x+arch,z1=axles.y-arch
                shop.stamp(V(0.696*s,0.211,0),south,up,V(z1-z0,0.079,0.038),0.018,seal,154)
                if level>=2 {
                    shop.cord([V(0.72*s,0.233,z0),V(0.72*s,0.233,z1)],0.006,light,146,10)
                }
            }
        }
        for s:Float in [-1,1] {
            let z=s>0 ? forward:rear
            shop.skin(n(1,3,6,10),sides,south*s,paint,145){u,v in
                let h=self.levels(v)
                let w=self.width(z-s*self.corner,h)-self.corner
                return V((2*u-1)*w,h,z)
            }
        }
        // Bonnet turns down over the radiator and up into the cowl.
        if windscreen<forward {
            let sides=n(5,10,24,50)
            shop.skin(sides,n(3,5,10,21),up,paint,145){a,b in
                let x=a*2-1
                let z=self.windscreen+(self.forward-self.windscreen)*b
                let d=max(0,z-(self.forward-self.corner))
                let r=sqrt(max(0,self.corner*self.corner-d*d))
                let w=self.width(min(z,self.forward-self.corner),self.belt)-(self.corner-r)
                let h=self.belt+0.052*(1-x*x*x*x)*(1-b*b)
                return V(w*x,h,z)
            }
            if level>=2 && !truck {
                for x:Float in [-1,1] {
                    var crease=[V]()
                    for i in 0...16 {
                        let t=Float(i)/16,u=0.83-0.134*t
                        let y=belt+0.052*(1-u*u*u*u)*(1-t*t)
                        let z=windscreen+(forward-windscreen)*t
                        crease.append(V(x*u*width(z,belt),y,z))
                    }
                    shop.cord(crease,0.0041,paint*0.54,145,7)
                }
            }
        }
        let middle=truck ? (rear+forward)*0.5:0
        m.box(V(0,0.259,middle),V(1.068,0.208,forward-rear-0.041),seal,154)
        for z in [axles.x,axles.y] {
            m.rod(V(-0.552,hub,z),V(0.552,hub,z),0.053,0.053,black,154,n(6,7,10,15))
        }
    }
    // Windscreen, posts and seals are sections of the same tapered cab.
    // A small crown along both axes keeps highlights continuous.
    func span(_ y:Float)->P {
        let aft=rear+(truck ? 0.054:0.124)+y*(truck ? 0.041:0.135)
        let fore=windscreen-0.046-y*(truck ? 0.238:bus ? 0.309:0.406)
        return P(aft,fore)
    }
    func sideWindow(_ side:Float,_ z:Float,_ v:Float,_ gap:Float=0)->V {
        let h=belt+(height-belt-0.053)*v
        let w=0.689+v*(0.006-0.079*v)+0.005*sin(2.37*z)+gap
        return V(w*side,h,z)
    }
    func shield(_ side:Float,_ a:Float,_ y:Float,_ gap:Float=0)->V {
        let span=self.span(y)
        let z=side<0 ? span.x:span.y
        let curb=sideWindow(1,z,y)
        let x=(a*2-1)
        let bow=(side>0 ? 0.117:0.084)-0.035*y
        let bulge=(1-x*x)*bow
        return V(x*(curb.x-0.054),curb.y+0.019*bulge,z+side*(bulge+0.051+gap))
    }
    func cuts(_ y:Float)->[Float] {
        let s=span(y)
        if truck {return [s.x,s.y]}
        return bus ? [s.x,-0.501,0.416,s.y]:[s.x,-0.947+0.13*y,-0.084-0.041*y,s.y]
    }
    func hood(_ glass:Bool) {
        let steps=n(3,6,14,27),cols=n(4,8,18,37)
        for side:Float in [-1,1] {
            let panes=cuts(0).count-1
            for j in 0..<panes {
                func pane(_ u:Float,_ v:Float)->V {
                    let a=cuts(v)
                    return sideWindow(side,a[j]+(a[j+1]-a[j])*u,v)
                }
                if glass {
                    shop.skin(cols,steps,east*side,V(0.33,0.41,0.48),152,pane)
                } else {
                    let curve=(0...steps).map {Float($0)/Float(steps)}
                    let horizontal=(0...cols).map {Float($0)/Float(cols)}
                    let x=east*side
                    let low=horizontal.map{pane($0,0)}
                    let high=horizontal.map{pane($0,1)}
                    shop.cord(low,0.027,seal,154,n(4,5,8,14),facet:x)
                    shop.cord(high,0.043,light,146,n(4,6,10,14),facet:x)
                    if level>=2 {
                        shop.cord(low.map{$0+x*0.022+up*0.012},0.0053,light,146,8)
                        shop.cord(high.map{$0-up*0.018},0.029,seal,154,8,facet:x)
                    }
                    if j>0 {
                        let line=curve.map{pane(0,$0)}
                        shop.cord(line,0.058,seal,154,n(5,7,12,16),facet:x,flat:0.618)
                        if level>1 {
                            for d:Float in [-1,1] {
                                shop.cord(line.map{$0+south*(d*0.051)+x*0.013},0.006,trim,154,6)
                            }
                        }
                    }
                }
            }
            func glassEdge(_ a:Float,_ b:Float)->V {shield(side,a,b)}
            if glass {
                let tint=side<0 ? V(0.282,0.362,0.388):V(0.394,0.469,0.511)
                shop.skin(cols,steps,south*side,tint,side>0 ? 159+Float(model)*0.1:152,glassEdge)
            } else {
                let line=(0...cols).map{Float($0)/Float(cols)}
                let u0=line.map{shield(side,$0,0)}
                let u1=line.map{shield(side,$0,1)}
                shop.cord(u0,0.039,seal,154,n(4,7,10,14))
                shop.cord(u1,0.036,seal,154,n(4,6,12,18))
                // Close the scuttle under the full bottom seal, including
                // the little triangles between the glass and corner posts.
                let rail=side<0 ? rear+corner:forward-corner
                if side<0 || truck {
                    shop.skin(cols,3,up,paint,145){a,b in
                        let x=(a*2-1)*self.width(rail,self.belt)
                        let z=self.edge(side,x,self.belt)
                        let t=side>0 ? self.windscreen-0.178:self.rear+0.239
                        return V(x,self.belt-0.001+0.009*b,t+(z-t)*b)
                    }
                } else {
                    m.box(V(0,belt-0.024,windscreen-0.039),V(1.362,0.061,0.186),paint,145)
                }
                if level>0 {
                    let line=u0.map{$0+V(0,0.028,side*0.023)}
                    shop.cord(line,0.0078,light,146,n(4,5,8,13))
                }
                for d:Float in [-1,1] {
                    let x:Float=d>0 ? 1:0
                    let sample=(0...steps).map{Float($0)/Float(steps)}
                    let edge=sample.map{shield(side,x,$0)}
                    let post=sample.map{y -> V in
                        let z=side>0 ? span(y).y:span(y).x
                        return sideWindow(d,z,y)
                    }
                    var skin=zip(edge,post).map{($0.0+$0.1)*0.5}
                    let foot=skin[0]-up*0.051
                    skin.insert(foot,at:0)
                    let cap=skin[skin.count-1]+up*0.018
                    skin.append(cap)
                    let direction=normalize(V(d,0,side))
                    shop.cord(skin,side>0 ? 0.067:0.078,paint,145,n(6,9,16,29),facet:direction,flat:0.629)
                    if level>0 {
                        let bead=V(-d*0.032,0,side*0.031)
                        shop.cord(edge.map{$0+bead},0.014,seal,154,n(5,6,9,14))
                        shop.cord(post.map{$0-bead},0.012,seal,154,n(5,6,9,14))
                    }
                    m.oval(foot+up*0.034,V(0.059,0.026,0.064),paint,145,n(6,7,11,17))
                }
            }
        }
        if glass {return}
        let top=span(1)
        let z=(top.x+top.y)/2
        let size=V(1.359,top.y-top.x+0.304,0.108)
        let roof=truck || bus ? paint:light
        shop.stamp(V(0,height-0.052,z),east,south,size,0.123,roof,truck || bus ? 145:146,lip:0.052)
        if level>=1 {
            for s:Float in [-1,1] {
                shop.stamp(V(0.558*s,height+0.003,z),east,south,V(0.029,size.y-0.243,0.018),0.013,trim,154)
            }
            if bus || truck {
                for i in -2...2 {
                    shop.stamp(V(Float(i)*0.185,height,z),east,south,V(0.084,size.y-0.286,0.018),0.036,paint,145)
                }
            }
        }
    }
    func build(_ glass:Bool) {
        hood(glass)
        if glass {return}
        shell()
        panelLines()
        dashboard()
        blades()
        nose()
        if !truck {tail()} else {cargoBed()}
    }
}

extension Mesh {
    func coach(_ level:Int,_ model:Int,_ glass:Bool) {
        Coachwork(shop:PanelShop(self,level),model:model).build(glass)
    }
}
