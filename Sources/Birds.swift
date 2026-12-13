import Foundation
import simd

enum Watch {
    static func scientific(_ north:Bool,_ slot:Int)->String {
        switch slot {
        case 0:return north ? "Sitta europaea":"Alcedo atthis"
        case 1:return "Larus crassirostris"
        case 2:return "Larus schistisagus"
        default:return FieldBird(rawValue:slot)?.name ?? ""
        }
    }
    static func label(_ north:Bool,_ slot:Int)->String {
        if slot==1 {return "ウミネコ"}
        if slot==2 {return "オオセグロカモメ"}
        return BirdForm.table[scientific(north,slot)]?.ja ?? ""
    }
    static func slots(_ w:World)->[Int] {
        guard !w.community.values.isEmpty else {return []}
        let names=w.community.taxa
        return ([0,1,2]+FieldBird.allCases.map{$0.rawValue}).filter{ slot in
            if slot==1 || slot==2 {if !w.setting.coastline {return false}}
            else if w.hour<5.8 || w.hour>18 {
                // A sparrow can still be followed to its roost at dusk.
                if slot != 4 || !w.ecology.animals.contains(where: { $0.flight != nil }) { return false }
            }
            if slot==4 && FieldBird.observed(w)==nil {return false}
            let key=scientific(w.community.north,slot)
            guard let i=names.firstIndex(where:{$0.name==key}),w.community.values.indices.contains(i) else {return false}
            return w.community.values[i] >= (slot==0 ? 0.09:0.072)
        }
    }
    static func flight(_ t:Float,_ j:Int)->(point:V,heading:Float,bank:Float,beat:Float,glide:Float) {
        let phase=t*0.27+Float(j)*1.03
        let beat=sin(t*15.4+Float(j)*3.47)
        let glide=smooth(0.1,0.88,sin(t*1.24+Float(j)*1.5))
        let h=4.8+sin(t*0.64+Float(j))+0.04*beat*glide
        let p=V(17*sin(phase),h,-42+3.1*cos(phase))
        return (p,atan2(17*cos(phase),-3.1*sin(phase)),0.22*sin(phase),beat,glide)
    }
    static func focus(_ w:World,_ t:Float)->V {
        if w.community.north {
            let q=V(-8,ground(P(-8,31)),31)
            return q+V(0,1.53+0.32*cos(2.6*t),-0.16)
        }
        let bird=w.fisher ?? Kingfisher()
        let f=bird.dive(t*10)
        return V(2.68+(bird.point.x-2.68)*f,1.32-1.277*f*f,5.2+(bird.point.y-5.2)*f)
    }
    static func view(_ w:World,_ t:Float,_ slot:Int=0,_ individual:Critter?=nil,
                     after previous:Camera?=nil, elapsed:Float=0, reduced:Bool=false)->Camera {
        if let b=FieldBird(rawValue:slot) {return b.camera(w,t,individual,after:previous,elapsed:elapsed,reduced:reduced)}
        if slot>0 {
            let flight=flight(t,slot-1)
            return Camera(center:flight.point,yaw:0.64+0.26*sin(t*0.35),pitch:0.39,radius:1.69)
        }
        return Camera(center:focus(w,t),yaw:w.community.north ? 2.14:0.04,pitch:w.community.north ? 0.16:0.38,radius:w.community.north ? 0.345:0.56)
    }
    static func title(_ w:World,_ slot:Int=0)->String {
        let region=w.community.north ? "函館湾":"広島湾"
        return region+" ・ "+label(w.community.north,slot)+"　"+scientific(w.community.north,slot)
    }
}
extension Mesh {
    func bird(_ w:World,_ t:Float,_ abundance:Float) {
        let north=w.community.north
        let o=Watch.focus(w,t)
        pose()
        
        if north {
            let p=V(-8,ground(P(-8,31)),31)
            rod(p-up*0.19,p+up*4.26,0.14,0.095,bark,23,18)
            for j in 0..<8 {
                let d=dir(Float(j)*2.4)
                let a=p+up*(2.24+Float(j)*0.23)
                rod(a,a+d*1.2+up*0.43,0.054,0.012,bark,23)
            }
            var rng=RNG(seed:941)
            foliage(p+up*3.65,V(1.66,1,1.66),rgb(0x608042),144,&rng)
        } else {
            rod(V(3.27,0.48,5.17),V(2.59,1.29,5.2),0.047,0.009,bark,23)
        }
        if w.hour<5.8 || w.hour>18 || abundance<0.09 {return}
        pose(o,north ? .pi:-1.57)
        if !north,let f=w.fisher,w.tick-f.lastMeal<21 { oval(V(0,0.011,0.083),V(0.031,0.006,0.006),rgb(0x94b7c6),7) }
        riverBird(north,t,!north && o.y<1.31)
        pose()
    }
    func riverBird(_ north:Bool,_ t:Float,_ spread:Bool) {
        let k=v.count
        let back=rgb(north ? 0x546576:0x126087),belly=rgb(north ? 0xdbc6a9:0xe98427)
        let dark=rgb(0x201c17),pale=rgb(0xf9eed3)
        let form=BirdForm.table[Watch.scientific(north,0)]!
        let beak=form.lengthMM*0.001-0.0695
        let head=V(0,0.014,0.031)
        oval(.zero,V(0.022,0.024,0.046),belly,15,18)
        oval(up*0.009,V(0.022,0.019,0.046),back,15,18)
        oval(head,V(0.02,0.021,0.024),back,15,18)
        rod(head+south*0.015,V(0,0.012,beak),0.006,0.00062,dark,7,12)
        for s:Float in [-1,1] {
            oval(head+V(s*0.013,-0.008,0.005),V(0.007,0.008,0.018),pale,15,12)
            oval(head+V(s*0.018,0.002,0.002),V(0.003,0.004,0.018),north ? dark:belly,15,14)
            oval(head+V(s*0.02,0.003,0.009),V(repeating:0.0038),dark,22,12)
            oval(head+V(s*0.023,0.004,0.01),V(repeating:0.00071),pale,6,8)
            let foot=V(s*0.009,-0.036,0.006)
            rod(foot,V(s*0.008,-0.015,-0.004),0.001,0.0017,rgb(0x9b5028))
            for l in -1...1 {rod(foot,foot+V(Float(l)*0.005,0,0.011),0.0009,0.00033,dark)}
            for j in 0..<9 {
                let q=Float(j)/8
                let shoulder=V(0.018*s,0.008,0.016)
                let flap:Float=spread ? 1:0
                let tip=V(s*(0.019-0.009*q+flap*((form.spanMM!*0.0005-0.01955)-q*0.04)),0.018-q*0.027+flap*sin(t*62)*0.062,-0.051+0.017*q)
                let c=back*(0.62+0.32*q)
                sweep([(shoulder,0.004,0.008),((tip+shoulder)*0.5+east*0.003*s,0.004,0.008),(tip,0.001,0.002)],c,15,7)
                rod(V(s*0.005,0.014,-0.026),V(s*q*0.012,0.012,-0.069),0.004,0.002,back,15,5)
            }
        }
        
        if north && !spread {
            let o=base
            let tilt=simd_quatf(angle:-1.47-0.21*pow(max(0,sin(t*13)),6),axis:east)
            for i in k..<v.count {
                v[i].p=F(o+tilt.act(v[i].p.xyz-o),0)
                v[i].n=F(tilt.act(v[i].n.xyz),v[i].n.w)
            }
        }
        pose()
    }
}
