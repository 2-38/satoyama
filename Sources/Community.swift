import Foundation
struct Taxon:Codable {
    let name,id,group,order:String
    static let south:[Taxon]=assetJSON("HiroshimaSpecies")
    static let north:[Taxon]=assetJSON("HakodateSpecies")
    var guild:Int {
        switch group {
        case "Pinopsida","Magnoliopsida","Liliopsida","Polypodiopsida":return 0
        case "Aves":return ["Anseriformes","Charadriiformes","Suliformes","Pelecaniformes"].contains(order) ? 3:2
        case "Insecta":return order=="Odonata" ? 4:1
        case "Malacostraca","Gastropoda","Elasmobranchii","Cephalopoda","Staurozoa":return name=="Karaftohelix gainesi" || name=="Armadillidium vulgare" ? 6:5
        case "Agaricomycetes","Sordariomycetes","Lecanoromycetes":return 6
        case "unclassified":return ["Sebastes nudus","Physiculus japonicus"].contains(name) ? 5:3
        case "Mammalia":return 7
        default:return 4
        }
    }
}
// Population indices describe local abundance, not field counts or point records.
struct Community:Codable {
    var values=[Float](),north=false
    var taxa:[Taxon] { values.isEmpty ? []:(north ? Taxon.north:Taxon.south) }
    var detritus:Float=0.32
    init(_ area:Int=0){
        north=area==2
        if area>0 { values=(north ? Taxon.north:Taxon.south).indices.map{0.28+0.03*Float($0%8)} }
    }
    mutating func cycle(_ day:Int,_ heat:Float,_ light:Float,_ rain:Bool,_ coast:Bool,_ water:Float,_ era:Int,_ habitat:Float,_ danger:Bool,_ eco:inout Ecology) {
        if values.isEmpty {return}
        var total=[Float](repeating:0,count:8),count=total
        for (i,t) in taxa.enumerated(){total[t.guild]+=values[i];count[t.guild]+=1}
        for j in total.indices { total[j]/=max(1,count[j]) }
        let forest=sat(0.84-0.132*Float(era)+habitat*0.29)
        let summer=smooth(1,22,heat)*sat(light/13)
        let fresh=sat(water/26)
        let abundance:[Float]=[forest*(0.42+summer*0.58)*(rain ? 1.12:1),total[0]*summer,
            forest*(0.4+total[1]+eco.grass*0.004),fresh*(0.3+eco.plankton*0.007),summer*(0.12+total[1])*fresh,
            coast ? 0.73:0,(rain ? 1:0.61)*(0.24+detritus),forest*sat(eco.grass/24)]
        detritus=sat(detritus*0.92+0.09*total[0]-0.043*total[6])
        for (i,t) in taxa.enumerated(){
            let v=values[i],g=t.guild
            let niche=Float((i*17)%37)/37
            var limit=abundance[g]*(0.71+0.48*niche)
            if g==2 && ["Columba livia","Corvus corone","Passer montanus"].contains(t.name) {limit+=0.09*Float(era)}
            if t.order=="Anseriformes" {limit*=1.21-0.74*summer}
            if g==1 {limit-=total[4]*0.18+total[2]*0.061}
            if g==0 {limit-=total[1]*0.052+total[7]*0.063}
            if g==4 && heat<7 {limit*=0.15}
            let recruits=v*max(0,limit-v)*(0.11+niche*0.06)
            let loss=v*max(0,v-limit)*(0.085+niche*0.05)
            values[i]=sat(v+recruits-loss-(danger ? v*0.034:0))
        }
        eco.grass=max(0,min(90,eco.grass+total[0]*0.21-total[7]*0.23))
        eco.plankton=max(0,min(110,eco.plankton+total[6]*0.12-total[3]*0.16))
    }
}
