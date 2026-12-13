import Foundation
import simd

extension Mesh {
    // Select regional representatives and vary their abundance by habitat.
    func regional(_ w:World,_ t:Float) {
        let community=w.community
        if community.values.isEmpty {return}
        localBirds(w,t)
        let north=community.north
        var rng=RNG(seed:w.setting.seed)
        for (j,taxon) in community.taxa.enumerated(){
            let v=community.values[j]
            if v<0.072 {continue}
            let index=Float(j)
            let x=5+index.truncatingRemainder(dividingBy:5)*1.04
            let phase=t*1.8+index
            let p=P(x,1.71+0.18*sin(index))
            let shell=rgb(0x78684f),stem=rgb(0x49712e)
            let first=self.v.count
            switch taxon.name {
            case "Sitta europaea","Alcedo atthis":bird(w,t,v)
            case "Cervus nippon":
                let p=P(-9+3*sin(t*0.29),31.23)
                pose(pos(p),cos(t*0.29)>0 ? .pi/2:-Float.pi/2)
                let chest=rgb(0x986037)
                oval(up*0.89,V(0.21,0.29,0.66),chest,15,16)
                let head=V(0,1.42+0.076*sin(t),0.69)
                rod(V(0,0.87,0.34),head,0.141,0.098,chest,15)
                oval(head,V(0.127,0.139,0.211),chest,15,14)
                oval(head+V(0,-0.043,0.196),V(0.072,0.062,0.059),bark,15)
                for s:Float in [-1,1] {
                    oval(head+V(s*0.113,0.027,0.081),V(repeating:0.019),rgb(0x0b0a0a),22)
                    let a=head+V(s*0.076,0.097,-0.032)
                    rod(a,a+V(s*0.181,0.19,-0.091),0.058,0.012,chest,15)
                    for f:Float in [-1,1] {
                        let leg=V(0.12*s,0.82,0.407*f)
                        let knee=leg+V(0,-0.43,-0.06*f)
                        let hoof=V(s*0.12,0.034+max(0,sin(t*4)*s*f)*0.068,0.407*f+cos(t*4)*0.157*s*f)
                        rod(leg,knee,0.091,0.044,chest,15)
                        rod(knee,hoof,0.038,0.026,chest,15)
                        oval(hoof,V(0.036,0.032,0.057),bark)
                    }
                    for _ in 0..<22 {
                        let z=rng.r(-0.47,0.47), y=rng.r(0.015,0.211)
                        let x=sqrt(max(0,1-z*z/0.4356-y*y/0.084))*0.21
                        oval(V(s*x,0.89+y,z),V(repeating:0.017),rgb(0xe7d4ac),15,6)
                    }
                }
            case "Glandirana rugosa","Pelophylax nigromaculatus":
                let z=3.4+Float(j%5)*0.26
                let p=P(stream(z)+2.14,z)
                let hop=max(0,sin(phase))*0.12
                pose(pos(p)+up*hop,phase*0.1)
                let c=taxon.name.hasPrefix("G") ? rgb(0x716148):rgb(0x63863d)
                oval(up*0.036,V(0.046,0.034,0.076),c,15)
                for s:Float in [-1,1] {
                    oval(V(s*0.029,0.064,0.043),V(repeating:0.011),bark,22)
                    rod(V(0,0.028,-0.031),V(s*0.069,0.01,-0.061-hop*0.45),0.019,0.009,c)
                }
            case "Plestiodon japonicus","Takydromus tachydromoides","Elaphe quadrivirgata":
                let snake=taxon.name.hasPrefix("Elaphe")
                let q=P(5.4+1.4*sin(t*0.29),1.39+0.13*cos(index))
                pose(pos(q)+up*0.024,1.57)
                let c=north ? rgb(0x609a45):rgb(0x67513a)
                for k in 0..<15 {
                    let u=Float(k)*0.0667
                    let p=V(0.036*sin(phase*3+u*8),0,u*(snake ? 0.81:0.3))
                    oval(p,V(0.022,0.017,snake ? 0.052:0.025)*(0.35+u*0.72),k<6 && !snake ? rgb(0x327c98):c)
                }
            case "Chiromantes haematocheir","Scopimera globosa","Austruca lactea","Batillaria multiformis","Karaftohelix gainesi":
                let q=P(3.2+0.27*sin(phase),-34+Float(j%3)*0.16)
                pose(pos(q)+up*0.041)
                if taxon.group=="Gastropoda" {
                    for k in 0..<6 { oval(up*Float(k)*0.012,V(repeating:0.037-Float(k)*0.005),shell*(k%2==0 ? 1:0.7),3) }
                } else {
                    let c=taxon.name.hasPrefix("Ch") ? rgb(0xb2391a):rgb(0xae7947)
                    oval(.zero,V(0.056,0.031,0.042),c,7)
                    for s:Float in [-1,1] {
                        for k in -1...2 {rod(.zero,V(0.093*s,-0.033,Float(k)*0.028),0.009,0.003,c)}
                        oval(V(s*0.067,0.02,0.05),V(0.022,0.016,0.032),c,7)
                    }
                }
            case "Papilio maackii","Papilio xuthus","Paracercion calamorum","Anax parthenope":
                if w.rain || w.hour<6 || w.hour>18 {continue}
                let butterfly=taxon.name.hasPrefix("Papilio")
                pose(pos(p)+V(sin(phase)*0.52,0.72+sin(t*4)*0.24,cos(phase)*0.35),phase)
                rod(-south*0.062,south*0.041,0.004,0.008,rgb(0x203344))
                for s:Float in [-1,1] {
                    let tip=V(s*0.079,sin(t*21)*0.051,0)
                    let c=butterfly ? (north ? rgb(0xf2dc7d):rgb(0x16688a)):rgb(0x93afc2)
                    let d=south*(butterfly ? 0.043:0.011)
                    quad(.zero,tip+d,tip-d,-d,rgb(0x1a2326),4,up)
                    quad(up*0.003,tip*0.81+d*0.73+up*0.003,tip*0.77-d*0.68+up*0.003,-d*0.64+up*0.003,c,4,up)
                }
            case "Desarmillaria tabescens":
                for _ in 0..<9 {
                    let q=P(-3.6+rng.r(-0.2,0.2),-4.66+rng.r(-0.2,0.2))
                    pose(pos(q));let height=rng.r(0.064,0.15)
                    rod(.zero,up*height,0.016,0.01,rgb(0xe3c697))
                    oval(up*height,V(0.074,0.032,0.074),rgb(0xc68542),3)
                }
            case "Iris japonica","Rhododendron reticulatum","Lilium lancifolium","Trifolium repens","Pilosella aurantiaca","Bellis perennis":
                let c=rgb(["Iris japonica":0xb3a4ec,"Rhododendron reticulatum":0xc55288,"Lilium lancifolium":0xef6b19,"Pilosella aurantiaca":0xecac29][taxon.name] ?? 0xf3eddb)
                for _ in 0..<Int(v*42) {
                    let q=p+P(rng.r(-0.5,0.5),rng.r(-0.16,0.16))
                    pose(pos(q));let high:Float=taxon.name=="Lilium lancifolium" ? 0.81:0.32
                    let top=up*high*rng.r(0.67,1.14)
                    rod(.zero,top,0.005,0.003,stem,4,4)
                    for k in 0..<6 {
                        let d=dir(Float(k)*1.047)
                        blade(top,top+(d+up*0.32)*0.077,cross(up,d)*0.021,c,0.006)
                        blade(.zero,d*0.13+top*0.66,cross(up,d)*0.03,stem,0.007)
                    }
                }
            case "Sebastes nudus","Physiculus japonicus","Aetobatus narutobiei":
                if !w.setting.coastline {continue}
                pose(V(sin(phase*0.28)*13,w.tide+0.006,-43+sin(phase)*0.8),1.57)
                let ray=taxon.group=="Elasmobranchii"
                oval(.zero,V(ray ? 0.47:0.052,0.035,ray ? 0.39:0.18),rgb(0x335854))
                rod(-south*0.1,-south*(ray ? 0.83:0.26),0.031,0.009,shell)
            case "Mauremys reevesii","Trachemys scripta":
                let z=2.45+Float(j%4)*0.29
                pose(pos(P(stream(z)+2.08,z))+up*0.045)
                oval(.zero,V(0.104,0.074,0.147),shell,3)
                oval(south*0.16,V(0.033,0.029,0.056),stem)
            default:continue
            }
            let factor:Float
            switch taxon.name {
                case "Glandirana rugosa","Pelophylax nigromaculatus":factor=0.41
                case "Chiromantes haematocheir":factor=0.31
                case "Scopimera globosa","Austruca lactea":factor=0.14
                case "Batillaria multiformis","Karaftohelix gainesi":factor=0.36
                case "Papilio maackii","Papilio xuthus":factor=0.64
                case "Paracercion calamorum":factor=0.31
                case "Anax parthenope":factor=0.63
                case "Plestiodon japonicus","Takydromus tachydromoides":factor=0.51
                default:continue
            }
            rescale(first,V(repeating:factor))
        }
        pose()
    }
}
