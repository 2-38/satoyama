import Foundation
import simd

extension Mesh {
    // Select regional representatives and vary their abundance by habitat.
    func regional(_ w:World,_ t:Float,_ fraction:Float=1) {
        let community=w.community
        if community.values.isEmpty {return}
        localBirds(w,t)
        let north=community.north
        var rng=RNG(seed:w.setting.seed)
        for (j,taxon) in community.taxa.enumerated(){
            let v=community.values[j]
            if taxon.name=="Glandirana rugosa" || taxon.name=="Pelophylax nigromaculatus" {
                let frog:FrogBank=taxon.name=="Glandirana rugosa" ? .wrinkled:.pond
                frog.place(self,w,fraction,v>=0.072)
                continue
            }
            if taxon.name=="Anax parthenope" || taxon.name=="Paracercion calamorum" {
                let insect:Dragon=taxon.name=="Anax parthenope" ? .darner:.damsel
                insect.place(self,w,fraction,v>=0.072)
                continue
            }
            if taxon.name=="Mauremys reevesii" || taxon.name=="Trachemys scripta" {
                let turtle:RiverTurtle=taxon.name=="Mauremys reevesii" ? .pond:.slider
                turtle.place(self,w,fraction,v>=0.072)
                continue
            }
            if taxon.name=="Plestiodon japonicus" || taxon.name=="Takydromus tachydromoides" {
                let lizard:SunLizard=taxon.name=="Plestiodon japonicus" ? .skink:.grass
                lizard.place(self,w,fraction,v>=0.072)
                continue
            }
            if taxon.name==CoilBank.stripe.taxon {
                CoilBank.stripe.place(self,w,fraction,v>=0.072)
                continue
            }
            if let crab=Crab.allCases.first(where:{$0.taxon==taxon.name}) {
                crab.place(self,w,fraction,v>=0.072)
                continue
            }
            if let snail=Snail.allCases.first(where:{$0.taxon==taxon.name}) {
                snail.place(self,w,fraction,v>=0.072)
                continue
            }
            if v<0.072 {continue}
            let index=Float(j)
            let x=5+index.truncatingRemainder(dividingBy:5)*1.04
            let phase=t*1.8+index
            let p=P(x,1.71+0.18*sin(index))
            let shell=rgb(0x78684f),stem=rgb(0x49712e)
            switch taxon.name {
            case "Sitta europaea","Alcedo atthis":bird(w,t,v)
            case "Cervus nippon":
                sika(w,Sika.time(w,fraction))
                // Keep the old draw stream stable for later taxa.
                for _ in 0..<88 {_=rng.r()}
            case "Papilio maackii","Papilio xuthus":
                let butterfly:Papilio=north ? .xuthus:.maackii
                butterfly.place(self,w,fraction,true)
            case "Desarmillaria tabescens":
                for _ in 0..<9 {
                    let q=P(-3.6+rng.r(-0.2,0.2),-4.66+rng.r(-0.2,0.2))
                    pose(pos(q));let height=rng.r(0.064,0.15)
                    rod(.zero,up*height,0.016,0.01,rgb(0xe3c697))
                    oval(up*height,V(0.074,0.032,0.074),rgb(0xc68542),3)
                }
            case "Rhododendron reticulatum","Pilosella aurantiaca":
                let stand:Nectar.Stand=north ? .orange:.azalea
                stand.place(self,w,fraction,v)
                for _ in 0..<(Int(v*42)*3) {_=rng.r()}
            case "Iris japonica","Lilium lancifolium":
                let flowers:BankFlower=north ? .tigerLily:.iris
                flowers.place(self,w,fraction,v)
                for _ in 0..<(Int(v*42)*3) {_=rng.r()}
            case "Trifolium repens","Bellis perennis":
                let c=rgb(0xf3eddb)
                for _ in 0..<Int(v*42) {
                    let q=p+P(rng.r(-0.5,0.5),rng.r(-0.16,0.16))
                    pose(pos(q));let high:Float=0.32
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
            default:continue
            }
        }
        pose()
    }
}
