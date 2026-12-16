import Foundation
import simd

// The bundled catalogue contains more species than the field models.
// Resolve Latin names once and preserve array order. Observation indices
// in the simulation and in existing archives must never be renumbered.
private enum RegionalForm {
    case frog(FrogBank),dragon(Dragon),turtle(RiverTurtle),lizard(SunLizard)
    case stripe,crab(Crab),snail(Snail),perch,deer
    case swallowtail(Papilio),stand(Nectar.Stand),flower(BankFlower)
    case fungi,clover,daisy,ray,fish(Isoya)
    private static let byName:[String:RegionalForm] = {
        var names:[String:RegionalForm]=[
            CoilBank.stripe.taxon:.stripe,"Sitta europaea":.perch,"Alcedo atthis":.perch,
            "Cervus nippon":.deer,Ringless.taxon:.fungi,BayRay.taxon:.ray,
            "Rhododendron reticulatum":.stand(.azalea),"Pilosella aurantiaca":.stand(.orange),
            "Trifolium repens":.clover,"Bellis perennis":.daisy,
            Isoya.rockfish.taxon:.fish(.rockfish),Isoya.morid.taxon:.fish(.morid)
        ]
        for x in FrogBank.allCases {names[x.taxon] = .frog(x)}
        for x in Dragon.allCases {names[x.taxon] = .dragon(x)}
        for x in RiverTurtle.allCases {names[x.taxon] = .turtle(x)}
        for x in SunLizard.allCases {names[x.taxon] = .lizard(x)}
        for x in Crab.allCases {names[x.taxon] = .crab(x)}
        for x in Snail.allCases {names[x.taxon] = .snail(x)}
        for x in Papilio.allCases {names[x.taxon] = .swallowtail(x)}
        for x in BankFlower.allCases {names[x.taxon] = .flower(x)}
        return names
    }()
    static let south=resolve(Taxon.south),north=resolve(Taxon.north)
    private static func resolve(_ taxa:[Taxon])->[(Int,RegionalForm)] {
        taxa.indices.compactMap {i in byName[taxa[i].name].map{(i,$0)}}
    }
}

extension Mesh {
    func regional(_ w:World,_ t:Float,_ fraction:Float=1) {
        let community=w.community
        if community.values.isEmpty {return}
        localBirds(w,t)
        let entries=community.north ? RegionalForm.north:RegionalForm.south
        for (j,form) in entries where j<community.values.count {
            let v=community.values[j],active=v>=0.072
            // Keep rocks, reeds and log perches when an inhabitant is
            // absent. The remaining models are only drawn when present.
            switch form {
            case .frog(let frog):frog.place(self,w,fraction,active)
            case .dragon(let insect):insect.place(self,w,fraction,active)
            case .turtle(let turtle):turtle.place(self,w,fraction,active)
            case .lizard(let lizard):lizard.place(self,w,fraction,active)
            case .stripe:CoilBank.stripe.place(self,w,fraction,active)
            case .crab(let crab):crab.place(self,w,fraction,active)
            case .snail(let snail):snail.place(self,w,fraction,active)
            case _ where !active:continue
            case .perch:bird(w,t,v)
            case .deer:sika(w,Sika.time(w,fraction))
            case .swallowtail(let butterfly):butterfly.place(self,w,fraction,true)
            case .fungi:Ringless().place(self,w,v)
            case .stand(let stand):stand.place(self,w,fraction,v)
            case .flower(let flowers):flowers.place(self,w,fraction,v)
            case .daisy:BankDaisy().place(self,w,fraction,v)
            case .clover:BankDaisy.clover(self,w,v)
            case .ray:
                if w.setting.coastline {BayRay().place(self,w,fraction)}
            case .fish(let swimmer):
                if w.setting.coastline {swimmer.place(self,w,fraction)}
            }
        }
        pose()
    }
}
