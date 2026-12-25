import Metal
import simd
import Foundation

// Cut complete branches and their leaves together when looking through
// an open section. Their trunks still cast shadows. Use local slab tests
// so an upper room or a rotated cottage does not lose its far background.
struct SectionSight {
    let origin:V
    let right,axis:V
    let reach:V
    private let lightReach:V
    let eye:V
    init?(_ u:Uniforms,_ lens:V) {
        guard u.sectionOrigin.w>0 else {return nil}
        let h=u.sectionWall.w*0.5
        let p=u.sectionOrigin.xyz+up*h
        let a=V(u.sectionWall.x,0,u.sectionWall.y)
        let b=cross(up,a)
        let vector=lens-p
        origin=p;axis=a;right=b
        reach=V(u.sectionOrigin.w,h,u.sectionWall.z)
        // Conservative world-space bounds of the lamp, including the
        // reveal, floor boards and sill margins of roomLighting.
        let extent=reach+V(0.21,0.23,0.21)
        lightReach=abs(b)*extent.x+up*extent.y+abs(a)*extent.z
        eye=V(dot(vector,b),vector.y,dot(vector,a))
    }
    func lights(_ low:V,_ high:V)->Bool {
        let edge=max(low-origin,origin-high)
        return edge.x<=lightReach.x && edge.y<=lightReach.y && edge.z<=lightReach.z
    }
    func obscures(_ point:V,_ radius:Float)->Bool {
        let p=point-origin
        let here=V(dot(p,right),p.y,dot(p,axis))
        let extent=reach+V(repeating:min(radius,1.39))
        // A ray continuing away from the lens must still meet the box.
        let ray=here-eye
        let a=extent-abs(here)
        if a.x<0 && ray.x*here.x>=0 || a.y<0 && ray.y*here.y>=0 || a.z<0 && ray.z*here.z>=0 {return false}
        var lo:Float=0,hi:Float=Float.greatestFiniteMagnitude
        for k in 0..<3 {
            if abs(ray[k])<0.00001 {if a[k]<0 {return false};continue}
            let x = -here[k]/ray[k],d=extent[k]/abs(ray[k])
            lo=max(lo,x-d);hi=min(hi,x+d)
        }
        return lo<hi
    }
}
// Local axes include physical scale. The camera never moves a root to
// obtain a cheaper model. All levels retain the same placement and seed.
struct Placement {
    var anchor,x,y,z,tint:F
}
enum Piece:Int,CaseIterable {
    case pebble
    case potted,airing
    case landingBay,ceramicGuard,blueGuard,shadeColumn,crownBand,cedarScreen,shadeFin,lightShelf,stonePier
    case vineStock,raceme,pinnae
    case promenade,weatherDeck,guardBay,stairHead,teaLoft,roofArbor,roofBed,roofBirch,roofSeat,pvModule,roofVent,roofStack,roofPipes,roofAerial
    case pane,sitting,suite,lobby,workroom,drape,curtain
    case valve
    case ribbonWeed,gravelBar,baySand,eagleRay,intertidal,eelgrass,kombu
    case dace,finRays,murasoi,isoFins,chigodara,moridFins
    case hewnBowl,kakehi,springWater,streamlet
    case accessCover
    case tarmac,channel,grate,columnLamp
    case carrier,hatch,minibus,carrierGlass,hatchGlass,busGlass
    case castWheel,piercedWheel
    case upperTeeth,lowerTeeth
    case limb
    case undergrass,trefoil,clover
    case shingle
    case dogPads,catPads,wristPad
    case fastener
    case tabi,leatherBoot
    case staves,basinWater
    case yunomi,inside
    case shorePine,oakCopse,reef
    case mountainCedar,mountainBroadleaf
    case quayside
    case mooring,buffer,netting,basket,coil,floatBall
    case wabune,motorLaunch,freight
    case oakPerch,winterPerch,divingPerch
    case roost
    case shelfRock,twig
    case forewing,hindwing
    case kasa
    case board,newel,handrail
    case toro
    case heart,bloom,vessel
    case quarry
    case sward,oat
    case bole,trunk
    case sugi,bough
    case spray
    case windowBay,blindBay,balustrade,outdoor,cistern
    case reedBundle,reedEaves
    case screen,light,firewood,splitLog
    case pantile,eaveTile,crownTile
    case pondFrog,wrinkledFrog,graniteShelf
    case pondTurtle,sliderTurtle,pondSnout,sliderSnout
    case skink,grassLizard,driftwood
    case stripe,snakeBank
    case ezo,winkle
    case peacock,tiger,peacockFront,peacockBack,tigerFront,tigerBack
    case stipes,honeyCap,honeyButton,leafMould
    case bellisStem,bellisHead,bellisLeaves
    case shaga,oni,shagaStem,irisFan,oniStem
    case azaleaWood,azaleaFan,azaleaFlower,hawkTuft,hawkLeaf,hawkHead,hawkBud
    case redClaw,fiddle,bubbler,redSlope,tidalHood,pellets
    case darner,damsel,dragonReed
    case darnerFront,darnerBack,damselFront,damselBack
    case darnerPane,darnerFan,damselPane,damselFan
    case hatCord
    case jack,archFrame,bracePair,walkPlate,guardEnd,starter
    case screenNet,screenHem
    case valleyCedar,valleyOak
    case riverFern,kabuto
    var thinFilm:Bool {wingFilm || self == .screenNet}
    var wingFilm:Bool {
        switch self {
        case .darnerPane,.darnerFan,.damselPane,.damselFan:return true
        default:return false
        }
    }
    // Three breakpoints in projected pixels for the representative feature.
    var transparentWater:Bool {self == .springWater || self == .streamlet}
    var indoors:Bool {
        switch self {
        case .drape,.curtain,.workroom,.suite,.sitting,.lobby:return true
        default:return false
        }
    }
    var bayHabitat:Bool {self == .intertidal || self == .eelgrass || self == .kombu}
    var finWeb:Bool {self == .finRays || self == .isoFins || self == .moridFins}
    var swimming:Bool {self == .dace || self == .murasoi || self == .chigodara || self == .eagleRay || finWeb}
    var glazing:Bool { self == .pane || finWeb || transparentWater || thinFilm || self == .carrierGlass || self == .hatchGlass || self == .busGlass }
    var limits:V {
        switch self {
        case .screenNet:return V(63,227,691)
        case .screenHem:return V(94,247,716)
        case .jack:return V(13,74,193)
        case .archFrame:return V(42,181,395)
        case .bracePair:return V(51,154,439)
        case .walkPlate:return V(39,117,798)
        case .guardEnd:return V(45,147,634)
        case .starter:return V(73,163,654)
        case .pebble:return V(21,58,178)
        case .potted:return V(30,152,499)
        case .airing:return V(53,167,590)
        case .landingBay:return V(42,153,491)
        case .ceramicGuard:return V(33,83,357)
        case .blueGuard:return V(34,105,346)
        case .shadeColumn:return V(47,144,404)
        case .crownBand:return V(34,154,410)
        case .cedarScreen:return V(37,149,394)
        case .shadeFin:return V(42,137,369)
        case .lightShelf:return V(33,111,352)
        case .stonePier:return V(41,138,407)
        case .vineStock:return V(117,403,1337)
        case .raceme:return V(67,243,822)
        case .pinnae:return V(47,148,512)
        case .promenade:return V(126,321,785)
        case .weatherDeck:return V(126,321,785)
        case .guardBay:return V(71,196,402)
        case .stairHead:return V(85,221,437)
        case .teaLoft:return V(85,221,437)
        case .roofArbor:return V(121,332,692)
        case .roofBed:return V(39,109,292)
        case .roofBirch:return V(51,173,388)
        case .roofSeat:return V(78,191,419)
        case .pvModule:return V(87,206,524)
        case .roofVent:return V(54,211,527)
        case .roofStack:return V(96,242,515)
        case .roofPipes:return V(71,192,484)
        case .roofAerial:return V(56,152,324)
        case .pane:return V(1,2,4)
        case .sitting:return V(29,92,207)
        case .suite:return V(29,92,207)
        case .lobby:return V(29,92,207)
        case .workroom:return V(29,92,207)
        case .drape:return V(16,59,226)
        case .curtain:return V(16,59,226)
        case .valve:return V(25,102,357)
        case .ribbonWeed:return V(92,277,874)
        case .eagleRay:return V(52,187,581)
        case .intertidal:return V(61,183,689)
        case .eelgrass,.kombu:return V(82,317,746)
        case .baySand:return V(129,516,1981)
        case .gravelBar:return V(76,207,591)
        case .murasoi,.isoFins,.chigodara,.moridFins:return V(79,216,598)
        case .dace:return V(63,192,641)
        case .finRays:return V(63,192,641)
        case .hewnBowl:return V(58,214,766)
        case .kakehi:return V(26,108,378)
        case .springWater:return V(72,244,702)
        case .streamlet:return V(23,83,304)
        case .accessCover:return V(64,224,558)
        case .tarmac:return V(195,483,1002)
        case .channel:return V(116,268,584)
        case .grate:return V(68,206,495)
        case .columnLamp:return V(95,244,515)
        case .carrier:return V(204,405,872)
        case .hatch:return V(204,405,872)
        case .minibus:return V(204,405,872)
        case .carrierGlass:return V(204,405,872)
        case .hatchGlass:return V(204,405,872)
        case .busGlass:return V(204,405,872)
        case .castWheel:return V(79,169,258)
        case .piercedWheel:return V(79,169,258)
        case .upperTeeth:return V(93,234,510)
        case .lowerTeeth:return V(93,234,510)
        case .limb:return V(28,127,448)
        case .undergrass:return V(54,159,479)
        case .trefoil:return V(58,183,568)
        case .clover:return V(52,170,471)
        case .shingle:return V(13,38,114)
        case .dogPads:return V(33,79,229)
        case .catPads:return V(33,79,229)
        case .wristPad:return V(10,29,83)
        case .fastener:return V(12,46,106)
        case .tabi:return V(36,119,353)
        case .leatherBoot:return V(42,134,385)
        case .staves:return V(53,177,519)
        case .basinWater:return V(47,119,378)
        case .yunomi:return V(38,112,348)
        case .inside:return V(32,122,347)
        case .valleyCedar,.valleyOak:return V(48,113,262)
        case .riverFern:return V(36,122,360)
        case .kabuto:return V(58,196,540)
        case .shorePine:return V(23,66,158)
        case .oakCopse:return V(22,69,168)
        case .mountainCedar:return V(42,92,195)
        case .mountainBroadleaf:return V(42,92,195)
        case .reef:return V(22,79,214)
        case .quayside:return V(25,108,195)
        case .mooring:return V(24,93,297)
        case .buffer:return V(17,68,170)
        case .netting:return V(60,175,715)
        case .basket:return V(33,112,286)
        case .coil:return V(26,66,155)
        case .floatBall:return V(14,59,125)
        case .wabune:return V(68,287,827)
        case .motorLaunch:return V(68,287,827)
        case .freight:return V(23,82,242)
        case .oakPerch:return V(65,174,415)
        case .winterPerch:return V(65,174,415)
        case .divingPerch:return V(65,174,415)
        case .roost:return V(41,114,320)
        case .shelfRock:return V(35,118,295)
        case .twig:return V(22,71,237)
        case .forewing:return V(32,104,361)
        case .hindwing:return V(32,104,361)
        case .kasa:return V(233,639,1265)
        case .hatCord:return V(176,389,887)
        case .board:return V(36,121,305)
        case .newel:return V(23,110,256)
        case .handrail:return V(24,132,295)
        case .toro:return V(45,173,417)
        case .heart:return V(21,92,282)
        case .bloom:return V(21,80,253)
        case .vessel:return V(49,130,302)
        case .quarry:return V(47,159,396)
        case .sward:return V(30,193,819)
        case .oat:return V(29,147,712)
        case .bole:return V(23,112,373)
        case .trunk:return V(23,112,373)
        case .sugi:return V(154,505,1120)
        case .bough:return V(154,505,1120)
        case .spray:return V(171,337,960)
        case .windowBay:return V(40,132,281)
        case .blindBay:return V(40,132,281)
        case .balustrade:return V(39,108,291)
        case .outdoor:return V(30,92,237)
        case .cistern:return V(44,121,247)
        case .reedBundle:return V(23,78,192)
        case .reedEaves:return V(23,69,174)
        case .screen:return V(36,126,355)
        case .light:return V(30,74,174)
        case .firewood:return V(15,48,156)
        case .splitLog:return V(15,48,156)
        case .pantile:return V(18,55,141)
        case .eaveTile:return V(19,47,133)
        case .crownTile:return V(17,43,132)
        case .pondFrog,.wrinkledFrog:return V(45,153,453)
        case .darner,.damsel:return V(59,181,485)
        case .darnerFront,.darnerBack,.damselFront,.damselBack,
             .darnerPane,.darnerFan,.damselPane,.damselFan:return V(47,183,561)
        case .pondTurtle,.sliderTurtle:return V(54,236,679)
        case .pondSnout,.sliderSnout:return V(28,104,338)
        case .skink,.grassLizard:return V(66,234,708)
        case .driftwood:return V(108,377,894)
        case .redClaw,.fiddle,.bubbler:return V(47,163,531)
        case .redSlope,.tidalHood,.pellets:return V(108,366,1071)
        case .ezo,.winkle:return V(54,194,527)
        case .leafMould:return V(133,418,1038)
        case .stipes:return V(57,183,721)
        case .honeyCap,.honeyButton:return V(32,141,786)
        case .bellisStem,.bellisLeaves:return V(52,236,931)
        case .bellisHead:return V(21,84,314)
        case .shaga,.oni:return V(37,136,481)
        case .shagaStem,.irisFan,.oniStem:return V(71,241,812)
        case .azaleaWood,.hawkTuft:return V(74,291,1521)
        case .azaleaFan,.hawkLeaf:return V(54,184,571)
        case .azaleaFlower,.hawkHead,.hawkBud:return V(32,108,481)
        case .peacock,.tiger:return V(42,133,492)
        case .peacockFront,.peacockBack,.tigerFront,.tigerBack:return V(39,164,527)
        case .stripe:return V(57,197,615)
        case .snakeBank:return V(115,469,1274)
        case .dragonReed:return V(33,151,431)
        case .graniteShelf:return V(82,245,612)
        }
    }
    func shape(_ level:Int)->Mesh {
        let m=Mesh()
        switch self {
        case .screenNet:Scaffold(m,level).net()
        case .screenHem:Scaffold(m,level).selvedge()
        case .jack:Scaffold(m,level).baseJack()
        case .archFrame:Scaffold(m,level).standard()
        case .bracePair:Scaffold(m,level).braces()
        case .walkPlate:Scaffold(m,level).walk()
        case .guardEnd:Scaffold(m,level).endGuard()
        case .starter:Scaffold(m,level).dowels()
        case .pebble:m.cobble(level)
        case .potted:m.potted(level)
        case .airing:m.airing(level)
        case .landingBay:m.landingBay(level)
        case .ceramicGuard:m.outerGuard(level,false)
        case .blueGuard:m.outerGuard(level,true)
        case .shadeColumn:m.shadeColumn(level)
        case .crownBand:m.crownBand(level)
        case .cedarScreen:m.cedarScreen(level)
        case .shadeFin:m.shadeFin(level)
        case .lightShelf:m.lightShelf(level)
        case .stonePier:m.stonePier(level)
        case .vineStock:m.vineStock(level)
        case .raceme:m.raceme(level)
        case .pinnae:m.wisteriaLeaves(level)
        case .promenade:m.roofSurface(level,true)
        case .weatherDeck:m.roofSurface(level,false)
        case .guardBay:m.guardBay(level)
        case .stairHead:m.roofAccess(level,false)
        case .teaLoft:m.roofAccess(level,true)
        case .roofArbor:m.roofArbor(level)
        case .roofBed:m.roofBed(level)
        case .roofBirch:m.roofBirch(level)
        case .roofSeat:m.roofSeat(level)
        case .pvModule:m.pvModule(level)
        case .roofVent:m.roofVent(level)
        case .roofStack:m.roofStack(level)
        case .roofPipes:m.roofPipes(level)
        case .roofAerial:m.roofAerial(level)
        case .pane:m.glassUnit()
        case .sitting:m.flatInterior(level,.sitting)
        case .suite:m.flatInterior(level,.suite)
        case .lobby:m.flatInterior(level,.lobby)
        case .workroom:m.flatInterior(level,.workroom)
        case .drape:m.veil(level,false)
        case .curtain:m.veil(level,true)
        case .valve:m.valve(level)
        case .ribbonWeed:m.ribbonWeed(level)
        case .eagleRay:EagleRay(m,level).build()
        case .intertidal:KelpBed(m,level).rock()
        case .eelgrass,.kombu:KelpBed(m,level).canopy(self == .kombu)
        case .baySand:BayFloor.grain(m,level)
        case .gravelBar:m.gravelBar(level)
        case .murasoi,.chigodara:BayFish(m,level,cod:self == .chigodara).solid()
        case .isoFins,.moridFins:BayFish(m,level,cod:self == .moridFins).fins(true)
        case .dace:m.dace(level)
        case .finRays:m.finRays(level)
        case .hewnBowl:m.hewnBowl(level)
        case .kakehi:m.kakehi(level)
        case .springWater:m.springWater(level)
        case .streamlet:m.streamlet(level)
        case .accessCover:m.manhole(level)
        case .tarmac:m.tarmac(level)
        case .channel:m.channel(level,false)
        case .grate:m.channel(level,true)
        case .columnLamp:m.columnLamp(level)
        case .carrier:m.coach(level,0,false)
        case .hatch:m.coach(level,1,false)
        case .minibus:m.coach(level,2,false)
        case .carrierGlass:m.coach(level,0,true)
        case .hatchGlass:m.coach(level,1,true)
        case .busGlass:m.coach(level,2,true)
        case .castWheel:m.roadWheel(level,false)
        case .piercedWheel:m.roadWheel(level,true)
        case .upperTeeth:m.incisors(level,true)
        case .lowerTeeth:m.incisors(level,false)
        case .limb:m.twigMesh(level)
        case .undergrass:m.lawn(level)
        case .trefoil:m.shamrock(level,false)
        case .clover:m.shamrock(level,true)
        case .shingle:m.flake(level)
        case .dogPads:m.pawSole(level,false)
        case .catPads:m.pawSole(level,true)
        case .wristPad:m.carpalPad(level)
        case .fastener:m.fastener(level)
        case .tabi:m.footwear(level,false)
        case .leatherBoot:m.footwear(level,true)
        case .staves:m.washTub(level)
        case .basinWater:m.liquidGrid(level,false)
        case .yunomi:m.kiln(level)
        case .inside:m.liquidGrid(level,true)
        case .valleyCedar,.valleyOak:m.valleyTree(level,self == .valleyCedar)
        case .riverFern:m.riverFern(level)
        case .kabuto:m.kabutoBeetle(level)
        case .shorePine:m.headlandTree(level,true)
        case .oakCopse:m.headlandTree(level,false)
        case .mountainCedar:m.mountainTree(level,true)
        case .mountainBroadleaf:m.mountainTree(level,false)
        case .reef:m.strandRock(level)
        case .quayside:m.stoneSlab(level)
        case .mooring:m.belayingPin(level)
        case .buffer:m.dockRubber(level)
        case .netting:m.dryNet(level)
        case .basket:m.weaveBasket(level)
        case .coil:m.laidCoil(level)
        case .floatBall:m.glassFloat(level)
        case .wabune:m.hull(level,false)
        case .motorLaunch:m.hull(level,true)
        case .freight:m.provisions(level)
        case .oakPerch:m.branchPerch(level,false)
        case .winterPerch:m.branchPerch(level,true)
        case .divingPerch:m.divingPerch(level)
        case .roost:m.roostBole(level)
        case .shelfRock:m.shelfRock(level)
        case .twig:m.perchGrain(level)
        case .forewing:m.scales(true,level)
        case .hindwing:m.scales(false,level)
        case .kasa:m.weaveHat(level)
        case .hatCord:m.weaveCord(level)
        case .board:m.bridgePlank(level)
        case .newel:m.bridgeNewel(level)
        case .handrail:m.bridgeRail(level)
        case .toro:m.gardenLantern(level)
        case .heart:m.heartLeaf(level)
        case .bloom:m.flowerHead(level)
        case .vessel:m.flowerpot(level)
        case .quarry:m.cobble(level,true)
        case .sward:m.sward(level,false)
        case .oat:m.sward(level,true)
        case .bole:m.bole(level,false)
        case .trunk:m.bole(level,true)
        case .sugi:m.branchFan(level,false)
        case .bough:m.branchFan(level,true)
        case .spray:m.mapleSpray(level)
        case .windowBay:m.windowUnit(level,false)
        case .blindBay:m.windowUnit(level,true)
        case .balustrade:m.balconyUnit(level)
        case .outdoor:m.outdoorUnit(level)
        case .cistern:m.waterTank(level)
        case .reedBundle:m.thatch(level,false)
        case .reedEaves:m.thatch(level,true)
        case .screen:m.noren(level)
        case .light:m.chochin(level)
        case .firewood:m.logSection(level)
        case .splitLog:m.logSection(level,true)
        case .pantile:m.kawara(level,false)
        case .eaveTile:m.kawara(level,true)
        case .crownTile:m.ridgeCap(level)
        case .pondFrog,.wrinkledFrog:Anura(m,level,self == .wrinkledFrog).build()
        case .graniteShelf:FrogBank.rock(m,level)
        case .skink,.grassLizard:Lacertid(m,level,self == .skink).build()
        case .driftwood:Driftwood.log(m,level)
        case .redClaw:Decapod(m,level,.red).build()
        case .fiddle:Decapod(m,level,.fiddler).build()
        case .bubbler:Decapod(m,level,.bubbler).build()
        case .redSlope:Decapod(m,level,.red).dune()
        case .tidalHood:Decapod(m,level,.fiddler).dune()
        case .pellets:Decapod(m,level,.bubbler).dune()
        case .ezo:Gastropod(m,level,.ezo).build()
        case .leafMould:Ringless.litter(m,level)
        case .stipes:Fruiting.stem(m,level)
        case .honeyCap:HoneyCap(m,level,false).hood()
        case .honeyButton:HoneyCap(m,level,true).hood()
        case .bellisHead:Bellis(m,level).head()
        case .bellisStem:Bellis(m,level).rosette(true)
        case .bellisLeaves:Bellis(m,level).rosette(false)
        case .shaga:Tepal(m,level).flag()
        case .oni:Tepal(m,level).lily()
        case .shagaStem:Tepal(m,level).branch(.iris)
        case .irisFan:Tepal(m,level).foliage(.iris)
        case .oniStem:Tepal(m,level).branch(.tigerLily)
        case .azaleaWood:Nectar(m,level).plant(.azalea)
        case .azaleaFan:Nectar(m,level).fans(.azalea)
        case .azaleaFlower:Nectar(m,level).corolla()
        case .hawkTuft:Nectar(m,level).plant(.orange)
        case .hawkLeaf:Nectar(m,level).fans(.orange)
        case .hawkHead:Nectar(m,level).hawkweed(false)
        case .hawkBud:Nectar(m,level).hawkweed(true)
        case .peacock:PapilioBody(m,level,.maackii).build()
        case .tiger:PapilioBody(m,level,.xuthus).build()
        case .peacockFront:Tailwing(m,level,true,.maackii).build()
        case .peacockBack:Tailwing(m,level,false,.maackii).build()
        case .tigerFront:Tailwing(m,level,true,.xuthus).build()
        case .tigerBack:Tailwing(m,level,false,.xuthus).build()
        case .winkle:Gastropod(m,level,.batillaria).build()
        case .stripe:StripedSnake(m,level).build()
        case .snakeBank:StripedSnake(m,level).bank()
        case .pondTurtle,.sliderTurtle:Terrapin(m,level,self == .sliderTurtle).body()
        case .pondSnout,.sliderSnout:Terrapin(m,level,self == .sliderSnout).head()
        case .darner,.damsel:Odonate(m,level,self == .damsel).build()
        case .dragonReed:DragonReed.blade(m,level)
        case .darnerFront,.darnerBack,.damselFront,.damselBack:
            let a=self == .damselFront || self == .damselBack
            LaceWing(m,level,a,self == .darnerFront || self == .damselFront).veins()
        case .darnerPane,.darnerFan,.damselPane,.damselFan:
            let a=self == .damselPane || self == .damselFan
            LaceWing(m,level,a,self == .darnerPane || self == .damselPane).membrane()
        }
        return m
    }
}
struct Fitting {
    let shape:Piece
    let transform:Placement
    let size:Float,radius:Float
}
extension Mesh {
    func fit(_ shape:Piece,_ point:V,_ x:V,_ y:V,_ z:V,_ color:V,
             size:Float,bounds:Float,phase:Float=0,wind:Float=0,offset:Float=0,info:Float=0) {
        let t=Placement(anchor:F(base+rotate(point),phase),x:F(rotate(x),wind),y:F(rotate(y),offset),
                        z:F(rotate(z),info),tint:F(color,1))
        parts.append(Fitting(shape:shape,transform:t,size:size,radius:bounds))
    }

    // Equal density across a rounded, weathered stone, including the poles.
    // Map the six faces of a cube to the same continuous displaced surface.
    func cobble(_ level:Int,_ block:Bool=false) {
        let size=block ? [2,5,13,25][level]:[2,4,9,19][level]
        let white=V(repeating:1)
        func position(_ q:V)->V {
            if block {
                // The courses interlock, while the individual blocks vary
                // subtly at the arrises and the highly exposed top corners.
                let q2=q*q, q4=q2*q2
                let d=q/pow(dot(q4,q4),0.125)
                let plane=d.x*5.74+d.z*2.89
                let seam=0.014*abs(sin(plane*3.65+d.y*4))
                let tip=0.93+0.051*cos(plane+d.y*0.84)+seam
                let lip=1-0.071*pow(abs(d.y),7)
                let wear=0.022*sin(11*d.x+4*d.z-1.4*d.y)+0.015*sin(d.y*14+6.56*d.z)
                return d*V(lip+wear,tip,lip-wear)
            }
            let d=normalize(q)
            let r=1+0.075*sin(dot(d,V(3,3,1)))*cos(dot(d,V(4,1,1)))
                   + 0.032*cos(dot(d,V(6,4,5))) + 0.018*sin(dot(d,V(12,-4,6)))
                   + 0.008*sin(dot(d,V(11,21,19)))*cos(18*d.x)
            return V(d.x,d.y*(1.105-0.12*d.y*d.y),d.z)*r
        }
        for (a,b,c) in [(east,up,south),(up,south,east),(south,east,up)] {
            for sign:Float in [-1,1] {
                for v in 0...size {
                    for u in 0...size {
                        let q=a*sign+b*((2*Float(u)/Float(size)-1)*sign)+c*(2*Float(v)/Float(size)-1)
                        let d=normalize(q)
                        let t=normalize(cross(d,abs(d.y)<0.85 ? up:east))
                        let y=cross(d,t)
                        let h:Float=0.013+0.24/Float(size)
                        let du=position(d+t*h)-position(d-t*h)
                        let dv=position(d+y*h)-position(d-y*h)
                        let n=normalize(cross(du,dv))
                        let k=start
                        add(position(q),n,white,block ? 73:50,0,0.82+0.18*d.y)
                        if v>0 && u>0 {
                            let j=k-UInt32(size+1)
                            face(j-1,j,k,k-1)
                        }
                    }
                }
            }
        }
    }
    // Reserve the same 1.16 m lane either side of the stream that the
    // ecology uses, plus the projection of a half-length in a bend.
    // Lower only stones whose ellipsoidal envelope can enter that lane.
    func streamSeat(_ p:V,_ axes:V)->V {
        guard instanced,p.z>1.57,p.z<28.67 else {return p}
        let margin=max(0,abs(p.x-stream(p.z))-1.28)
        let lateral=margin/(max(axes.x,axes.z)*1.28)
        guard lateral<1 else {return p}
        let roof=1.267*axes.y*sqrt(1-lateral*lateral)
        return V(p.x,min(p.y,-0.091-roof),p.z)
    }
    func rock(_ p:V,_ size:V,_ col:V,_ moss:Float,_ legacy:Float) {
        if !instanced {oval(p,size,col,legacy,8,legacy==3 ? 0.25:0.27);return}
        let angle=dot(p,V(10.932,27.727,17.52))
        let z=dir(angle),x=cross(up,z)
        let radius=max(size.x,max(size.y,size.z))
        fit(.pebble,p,x*size.x,up*size.y,z*size.z,col,
            size:radius*2,bounds:radius*1.24,phase:angle,info:moss)
    }
}

// Spatial bins belong to the same lifetime as their parcel. A rebuild of
// one lot never invalidates the assemblies in another one.
final class Parts {
    struct Chunk {
        let start,end:Int
        let center:V
        let radius:Float
    }
    let items:[Fitting],chunks:[Chunk]
    let transforms:MTLBuffer
    let spans:[(Int,Int,Piece)]
    let bounds:Chunk
    let forestOnly:Bool
    private var paved:Parts?
    private var layout:Paving.Layout?
    private var checkedRoad=false
    private lazy var grass=spans.contains{Parts.verge($0.2)}
    static func verge(_ shape:Piece)->Bool {
        switch shape {
        case .sward,.oat,.shingle,.trefoil,.undergrass,.clover,.riverFern:return true
        default:return false
        }
    }
    // Old short-cycle worlds reuse their original lawn through all
    // eras. Keep its buffers intact so going back in time restores it.
    // Only refresh the clips when construction actually reaches a lane.
    func besideRoad(_ plan:Paving.Plan?,_ device:MTLDevice)->Parts? {
        if !grass {return self}
        if checkedRoad && layout==plan?.layout {return paved ?? (hidden ? nil:self)}
        layout=plan?.layout;checkedRoad=true
        paved=nil;hidden=false
        let remain=items.filter{!RoadBed.prunes($0,plan)}
        if remain.count==items.count {return self}
        if remain.isEmpty {hidden=true;return nil}
        paved=Parts(remain,device)
        return paved
    }
    private var hidden=false
    init(_ src:[Fitting],_ device:MTLDevice) {
        struct Bin:Hashable {
            let shape:Piece
            let cell:SIMD3<Int32>
        }
        var buckets=[Bin:Int](),groups=[[Fitting]]()
        for item in src {
            let step:Float = (item.shape == .mountainCedar || item.shape == .mountainBroadleaf) ? 32:3
            let key=Bin(shape:item.shape,cell:SIMD3<Int32>(floor(item.transform.anchor.xyz/step)))
            if let i=buckets[key] {groups[i].append(item)}
            else {buckets[key]=groups.count;groups.append([item])}
        }
        var list=[Fitting](),bounds=[Chunk](),pieces=[(Int,Int,Piece)]()
        var totalA=V(repeating:1e6),totalB = -totalA
        list.reserveCapacity(src.count)
        for shape in Piece.allCases {
            let head=list.count
            for group in groups where group.first?.shape==shape {
                let first=list.count
                var a=V(repeating:1e6),b = -a
                for s in group {
                    let c=s.transform.anchor.xyz
                    a=min(a,c-s.radius); b=max(b,c+s.radius)
                    list.append(s)
                }
                totalA=min(totalA,a); totalB=max(totalB,b)
                bounds.append(Chunk(start:first,end:list.count,center:(a+b)*0.5,radius:length(b-a)*0.5))
            }
            if head<list.count {pieces.append((head,list.count-head,shape))}
        }
        items=list;chunks=bounds;spans=pieces
        self.bounds=list.isEmpty ? Chunk(start:0,end:0,center:.zero,radius:0)
            : Chunk(start:0,end:list.count,center:(totalA+totalB)*0.5,radius:length(totalB-totalA)*0.5)
        forestOnly = !pieces.isEmpty && pieces.allSatisfy{$0.2 == .mountainCedar || $0.2 == .mountainBroadleaf}
        transforms=device.makeBuffer(bytes:list.map{$0.transform},length:list.count*MemoryLayout<Placement>.stride)!
    }
}

struct ViewCone {
    let eye,direction,across,vertical:V
    let width,height,side,top,scale,refraction:Float
    init(_ camera:Camera,_ w:Int,_ h:Int,_ shift:V,extra:Float=1,refraction:Float=0,magnification:Float=1) {
        self.refraction=refraction
        eye=camera.eye+shift
        direction=normalize(camera.center-camera.eye)
        across=normalize(cross(direction,up))
        vertical=cross(across,direction)
        width=extra*Float(w)/Float(h)/2.14/magnification
        height=extra/2.14/magnification
        side=sqrt(1+width*width);top=sqrt(1+height*height)
        scale=Float(h)*1.07*magnification
    }
    func sees(_ displacement:V,_ distance:Float,_ r:Float)->Bool {
        let lift=refraction*min(0.58,max(0,r-eye.y-displacement.y))
        let bound=r+lift
        return distance+bound>0 && abs(dot(displacement,across))<=width*distance+bound*side
            && abs(dot(displacement,vertical))<=height*distance+bound*top
    }
}

final class DetailLibrary {
    let device:MTLDevice
    let surface,shadow,solid,straw,leaf,growth,roof,submerged,weed,weedClip,forest,forestClip,pebble,pebbleClip,headland,headlandClip,coast,coastClip:MTLRenderPipelineState
    #if DETAIL_STUDY
    var rawLeaves=false
    #endif
    private var growthDraws=Set<Int>()
    private var submergedDraws=Set<Int>()
    private var weedDraws=Set<Int>()
    private var roofDraws=Set<Int>()
    private var forestDraws=Set<Int>()
    private var pebbleDraws=Set<Int>()
    private var headlandDraws=Set<Int>()
    private var coastDraws=Set<Int>()
    private var closedDraws=Set<Int>()
    private var leafDraws=Set<Int>()
    private var solidDraws=Set<Int>()
    private var template=[Int:Batch]()
    private var distantTemplate=[Piece:Batch]()
    private var fringes=[Int:Batch]()
    private var close=[[Placement]](repeating:[],count:Piece.allCases.count*4)
    private var main=[(Batch,MTLBuffer,Int,Int)]()
    private var litByRoom=Set<Int>()
    private var visitingRoom=false
    private var directL0=[(MTLBuffer,Int,Int,Int,Bool)]()
    private var backdrop=[Parts]()
    private var mirror=[(Batch,MTLBuffer,Int,Int)]()
    private var reflected=[[Placement]](repeating:[],count:Piece.allCases.count*2)
    private var hasShelf=false
    private var droplets:Batch?
    private(set) var rainTriangles=0
    func windowPlane(_ view:ViewCone)->F {
        var best=F.zero
        var lead:Float=0,runnerUp:Float=0
        for i in 0..<4 {
            for b in close[4*Piece.pane.rawValue+i] {
                let n=b.z.xyz
                let weight = -dot(view.direction,n)
                guard weight>0.046 else {continue}
                let center=b.anchor.xyz-n*0.128
                let d=center-view.eye
                let z=dot(view.direction,d)
                guard z>0, z<10.6, dot(n,d) < -0.033 else {continue}
                let u=max(0,abs(dot(d,view.across))-0.452*length(b.x.xyz))
                let v=max(0,abs(dot(d,view.vertical))-0.699*length(b.y.xyz))
                let aim=max(u/(z*view.width),v/(z*view.height))
                let pixels=view.scale*length(b.x.xyz)*weight/z
                let area=smooth(92,247,pixels)*(1-smooth(0.64,1.09,aim))
                let visible=area*smooth(0.033,0.395,-dot(n,d))*(1-smooth(7.1,10.58,z))
                if visible<=0 {continue}
                let priority=visible*(0.2+weight)/(z+0.9)/(0.86+aim)
                let w=dot(center,n)
                let same=dot(n,V(best.x,0,best.z))>0.998 && abs(best.w-w)<0.012
                if priority>lead {
                    if !same {runnerUp=lead}
                    best=F(n.x,visible,n.z,w)
                    lead=priority
                } else if !same {runnerUp=max(runnerUp,priority)}
            }
        }
        best.y*=smooth(0,0.36,(lead-runnerUp)/max(lead,0.0001))
        return best
    }
    // The reflection is only sampled through actual panes or open bowls.
    // Bound every consumer on this plane, not just the one which won it.
    // The tide, roads and shallow puddles use different distortion ranges.
    func closeMirrorWindow(_ vp:M,_ u:Uniforms,_ width:Int,_ height:Int)->MTLScissorRect {
        let full=MTLScissorRect(x:0,y:0,width:width,height:height)
        var low=P(repeating:1),high=P.zero
        let windows=u.pane.y>0
        if !windows && u.wash.y<0.64 {return full}
        let pad:Float=windows && u.time.y>0 ? 0.42:0
        let blurred=P(repeating:pad)
        let axis=V(u.pane.x,0,u.pane.z)
        func cover(_ o:V,_ x:V,_ y:V,_ z:V) {
            // Four homogeneous interval bounds, including points close
            // enough to the eye that division could change sign.
            let m=vp*F(o,1)
            let r=abs(vp*F(x,0))+abs(vp*F(y,0))+abs(vp*F(z,0))
            if m.w+r.w<0.0001 {return}
            let a=P(m.x,-m.y)
            let b=P(r.x,r.y)
            let edge=b+(m.w+r.w+0.0001)
            if any(abs(a) .> edge) {return}
            if m.w-r.w<0.002 {low = .zero;high=P(repeating:1);return}
            let near=m.w-r.w,far=m.w+r.w
            let p=a-b,q=a+b
            low=min(low,0.5+0.5*min(p/near,p/far)-blurred)
            high=max(high,0.5+0.5*max(q/near,q/far)+blurred)
        }
        for level in 0...3 {
            if windows {
                for item in close[Piece.pane.rawValue*4+level] {
                    let z=item.z.xyz
                    let o=item.anchor.xyz-z*0.128
                    if dot(z,axis)<0.992 || abs(dot(o,axis)-u.pane.w)>0.025 {continue}
                    cover(o,item.x.xyz*0.537,item.y.xyz*0.757,z*0.001)
                }
            } else {
                // |reflect(a,n)-reflect(a,up)| <= 2. The fragment programs
                // project this difference by up to 116 mm into the mirror.
                for shape in [Piece.basinWater,.springWater] {
                    for item in close[shape.rawValue*4+level] {
                        var o=item.anchor.xyz
                        if abs(o.y-u.wash.y)>0.032 {continue}
                        o.y=u.wash.y
                        let r:Float=shape == .springWater ? 0.477:0.398
                        cover(o,east*r,up*0.234,south*r)
                    }
                }
            }
            if all(low .<= P.zero) && all(high .>= P(repeating:1)) {return full}
        }
        if any(low .> high) {return full}
        let x=max(0,(Int(max(0,low.x)*Float(width)) & ~7)-8)
        let y=max(0,(Int(max(0,low.y)*Float(height)) & ~7)-8)
        let x1=min(width,(Int(min(1,high.x)*Float(width)) & ~7)+16)
        let y1=min(height,(Int(min(1,high.y)*Float(height)) & ~7)+16)
        guard x1>x,y1>y else {return full}
        return MTLScissorRect(x:x,y:y,width:x1-x,height:y1-y)
    }
    func glaze(_ e:MTLRenderCommandEncoder,_ state:MTLRenderPipelineState,fins:Bool=false) {
        var ready=false
        for (model,buffer,n,j) in main where Piece.allCases[j/4].glazing && Piece.allCases[j/4].finWeb==fins {
            if !ready {e.setRenderPipelineState(state);ready=true}
            e.setVertexBuffer(model.verts,offset:0,index:0)
            e.setVertexBuffer(buffer,offset:0,index:3)
            e.drawIndexedPrimitives(type:.triangle,indexCount:model.count,indexType:.uint32,
                indexBuffer:model.indices,indexBufferOffset:0,instanceCount:n)
        }
    }
    // Share both the culling decision and placements with the ear.
    func bristles(_ e:MTLRenderCommandEncoder,_ state:MTLRenderPipelineState) {
        for level in [2,3] {
            let slot=Piece.oat.rawValue*4+level
            guard !close[slot].isEmpty,let fringe=fringes[slot],
                  let (_,buffer,n,_)=main.first(where:{$0.3==slot}) else {continue}
            e.setRenderPipelineState(state)
            e.setVertexBuffer(fringe.verts,offset:0,index:0)
            e.setVertexBuffer(buffer,offset:0,index:3)
            e.drawIndexedPrimitives(type:.triangle,indexCount:fringe.count,indexType:.uint32,
                indexBuffer:fringe.indices,indexBufferOffset:0,instanceCount:n)
        }
    }
    func scatterRain(_ e:MTLRenderCommandEncoder,_ state:MTLRenderPipelineState,_ view:ViewCone,_ rain:Float) {
        rainTriangles=0
        if rain<=0.001 {return}
        var wet=[Placement]()
        for var place in close[Piece.spray.rawValue*4+3] {
            let z=place.z.xyz
            let delta=place.anchor.xyz+z*0.39-view.eye
            let width=length(z)
            let d=length(delta)
            if d>1.47 || !view.sees(delta,dot(delta,view.direction),width*0.733+0.165) {continue}
            let pixels=view.scale*width/max(0.046,d)
            let visibility=smooth(1460,3060,pixels)*(1-smooth(0.89,1.47,d))*rain
            if visibility<=0.001 {continue}
            place.anchor.w=visibility
            wet.append(place)
        }
        guard !wet.isEmpty else {return}
        if droplets==nil {
            let m=Mesh()
            m.mapleSpray(3,beads:true)
            droplets=Batch(m,device,template:true)
        }
        guard let model=droplets,
              let instances=device.makeBuffer(bytes:wet,length:MemoryLayout<Placement>.stride*wet.count) else {return}
        e.setRenderPipelineState(state)
        e.setVertexBuffer(instances,offset:0,index:3)
        e.setVertexBuffer(model.verts,offset:0,index:0)
        e.drawIndexedPrimitives(type:.triangle,indexCount:model.count,indexType:.uint32,indexBuffer:model.indices,
            indexBufferOffset:0,instanceCount:wet.count)
        rainTriangles=wet.count*model.count/3
    }
    private(set) var submitted=[Int](repeating:0,count:Piece.allCases.count*4)
    init(_ device:MTLDevice,_ surface:MTLRenderPipelineState,_ shadow:MTLRenderPipelineState,
         _ solid:MTLRenderPipelineState,_ straw:MTLRenderPipelineState,_ leaf:MTLRenderPipelineState,
         _ growth:MTLRenderPipelineState,_ roof:MTLRenderPipelineState,_ submerged:MTLRenderPipelineState,
         _ weed:MTLRenderPipelineState,_ weedClip:MTLRenderPipelineState,_ forest:MTLRenderPipelineState,_ forestClip:MTLRenderPipelineState,
         _ pebble:MTLRenderPipelineState,_ pebbleClip:MTLRenderPipelineState,
         _ headland:MTLRenderPipelineState,_ headlandClip:MTLRenderPipelineState,
         _ coast:MTLRenderPipelineState,_ coastClip:MTLRenderPipelineState) {
        self.device=device;self.surface=surface;self.shadow=shadow
        self.solid=solid;self.straw=straw;self.leaf=leaf;self.growth=growth;self.roof=roof
        self.submerged=submerged;self.weed=weed;self.weedClip=weedClip
        self.forest=forest;self.forestClip=forestClip
        self.pebble=pebble;self.pebbleClip=pebbleClip
        self.headland=headland;self.headlandClip=headlandClip
        self.coast=coast;self.coastClip=coastClip
    }
    func distantModel(_ piece:Piece)->Batch {
        if let mesh=distantTemplate[piece] {return mesh}
        let m=Mesh()
        m.distantMountainTree(piece == .mountainCedar)
        let b=Batch(m,device,template:true)
        distantTemplate[piece]=b
        return b
    }
    func model(_ index:Int)->Batch {
        if let mesh=template[index] {return mesh}
        let piece=Piece.allCases[index/4]
        let model=piece.shape(index%4)
        if !model.v.contains(where:{DrawRange.masked($0.n.w)}) {solidDraws.insert(index)}
        if !model.v.isEmpty && model.v.allSatisfy({let m=Int($0.n.w+0.5);return m==14 || m==18}) {
            leafDraws.insert(index)
        }
        // The near maple and cedar templates need just four materials.
        // Check the actual mesh: lower levels can contain cut-out cards.
        if !model.v.isEmpty && model.v.allSatisfy({$0.n.w>=65 && $0.n.w<=68}) {
            growthDraws.insert(index)
        }
        if !model.v.isEmpty && model.v.allSatisfy({v in
            v.n.w==7 || v.n.w==56 || v.n.w==61
        }) {roofDraws.insert(index)}
        if !model.v.isEmpty && model.v.allSatisfy({v in
            v.n.w==182 || (v.n.w>=281 && v.n.w<=296)
        }) {submergedDraws.insert(index)}
        if !model.v.isEmpty && model.v.allSatisfy({Int($0.n.w+0.5)==181}) {
            weedDraws.insert(index)
        }
        if !model.v.isEmpty && model.v.allSatisfy({let m=Int($0.n.w+0.5);return m==97 || m==98}) {
            forestDraws.insert(index)
        }
        if !model.v.isEmpty && model.v.allSatisfy({Int($0.n.w+0.5)==50}) {
            pebbleDraws.insert(index)
        }
        if !model.v.isEmpty && model.v.allSatisfy({let m=Int($0.n.w+0.5);return m==115 || m==117}) {
            headlandDraws.insert(index)
        }
        if !model.v.isEmpty && model.v.allSatisfy({let m=Int($0.n.w+0.5);return m==114 || m==116 || m==297}) {
            coastDraws.insert(index)
        }
        if piece == .mountainBroadleaf || (piece == .mountainCedar && index%4 == 0) {
            closedDraws.insert(index)
        }
        let b=Batch(model,device,template:true)
        if let g=model.gauze,!g.i.isEmpty {fringes[index]=Batch(g,device,template:true)}
        template[index]=b
        return b
    }
    private func offshore(_ shape:Piece)->Bool {
        switch shape {
        case .shorePine,.oakCopse,.valleyCedar,.valleyOak,.reef:return true
        default:return false
        }
    }
    func prepare(_ batches:[Batch],_ view:ViewCone,shelf:Float?,urban:Bool=false,plan:Paving.Plan?=nil,outerShore:Bool=true,section:SectionSight?=nil) {
        hasShelf=shelf != nil
        mirror.removeAll(keepingCapacity:true)
        for j in reflected.indices {reflected[j].removeAll(keepingCapacity:true)}
        main.removeAll(keepingCapacity:true)
        visitingRoom=section != nil
        litByRoom.removeAll(keepingCapacity:true)
        directL0.removeAll(keepingCapacity:true)
        backdrop.removeAll(keepingCapacity:true)
        for j in close.indices {close[j].removeAll(keepingCapacity:true);submitted[j]=0}
        func skipApron(_ shape:Piece,_ p:V)->Bool {
            !outerShore && offshore(shape) && (abs(p.x)>36.001 || p.z < -84.001 || p.z > -47.999)
        }
        for batch in batches {
            guard let parts=urban ? batch.parts?.besideRoad(plan,device):batch.parts else {continue}
            backdrop.append(parts)
            if parts.forestOnly {
                let cp=parts.bounds.center-view.eye
                let cz=dot(cp,view.direction)
                if !view.sees(cp,cz,parts.bounds.radius) {continue}
                let farDist=17.0*view.scale/20.0
                let l0Dist=17.0*view.scale/42.0
                if cz-parts.bounds.radius > l0Dist {
                    let ultraFar = cz-parts.bounds.radius > farDist
                    for (first,count,shape) in parts.spans {
                        let j=shape.rawValue*4
                        directL0.append((parts.transforms,first,count,j,ultraFar))
                        let triCount = (ultraFar ? distantModel(shape) : model(j)).count/3
                        submitted[j] += triCount*count
                    }
                    continue
                }
            }
            for bin in parts.chunks {
                let p=bin.center-view.eye
                // The virtual eye below the water sees different patches
                // of forest. Keep those which lie outside the main lens.
                let shape=parts.items[bin.start].shape
                if let tide=shelf, offshore(shape) {
                    let reflection=V(1,-1,1)
                    let offset=up*(2*tide)-view.eye
                    let v=bin.center*reflection+offset
                    if view.sees(v,dot(v,view.direction),bin.radius) {
                        for k in bin.start..<bin.end {
                            let item=parts.items[k]
                            if skipApron(item.shape,item.transform.anchor.xyz) {continue}
                            let d=item.transform.anchor.xyz*reflection+offset
                            let z=dot(d,view.direction)
                            if view.sees(d,z,item.radius) {
                                let detail=view.scale*item.size>max(0.05,z)*44
                                reflected[shape.rawValue*2+(detail ? 1:0)].append(item.transform)
                            }
                        }
                    }
                }
                let bz=dot(p,view.direction)
                if !view.sees(p,bz,bin.radius) {continue}
                // Far mountain-forest chunks are guaranteed L0: issue directly from static GPU buffer.
                if (shape == .mountainCedar || shape == .mountainBroadleaf) &&
                   bz-bin.radius > 17.0*view.scale/shape.limits.x {
                    let ultraFar = bz-bin.radius > 17.0*view.scale/20.0
                    let j=shape.rawValue*4
                    let count=bin.end-bin.start
                    if let last=directL0.last, last.0 === parts.transforms && last.3 == j && last.4 == ultraFar && last.1+last.2 == bin.start {
                        directL0[directL0.count-1].2 += count
                    } else {
                        directL0.append((parts.transforms,bin.start,count,j,ultraFar))
                    }
                    let triCount = (ultraFar ? distantModel(shape) : model(j)).count/3
                    submitted[j] += triCount*count
                    continue
                }
                for k in bin.start..<bin.end {
                    let item=parts.items[k]
                    if skipApron(item.shape,item.transform.anchor.xyz) {continue}
                    let d=item.transform.anchor.xyz-view.eye
                    let z=dot(d,view.direction)
                    if !view.sees(d,z,item.radius) {continue}
                    if let section {
                        switch item.shape {
                        case .bough,.sugi,.spray,.twig,.trunk,.bole,.limb:
                            if section.obscures(item.transform.anchor.xyz,item.radius) {continue}
                        default:break
                        }
                    }
                    // Millimetre gravel merges with the textured floor
                    // beyond the close stream lens. Submerged rosettes
                    // retain a small silhouette from above.
                    if item.shape == .gravelBar && z>4 {continue}
                    if item.shape.bayHabitat && z>7.85 {continue}
                    // A branch may extend a whole metre toward the lens.
                    // Its terminal growth gets the same detail as its stem.
                    let along:Float
                    switch item.shape {
                    case .ribbonWeed:along=min(0,dot(item.transform.z.xyz,view.direction))*0.41
                    case .spray,.sugi,.bough:
                        along=min(0,dot(item.transform.z.xyz,view.direction))*0.74
                    default:along=0
                    }
                    let pixels=view.scale*item.size/max(0.05,z+along)
                    let lod=item.shape.limits
                    let level=pixels<lod.x ? 0:pixels<lod.y ? 1:pixels<lod.z ? 2:3
                    let j=item.shape.rawValue*4+level
                    if let section,!litByRoom.contains(j) {
                        let p=item.transform.anchor.xyz,d=V(repeating:item.radius*1.5+0.18)
                        if section.lights(p-d,p+d) {litByRoom.insert(j)}
                    }
                    close[j].append(item.transform)
                }
            }
        }
        for j in reflected.indices where !reflected[j].isEmpty {
            let idx=(j/2)*4+j%2
            let item=model(idx),n=reflected[j].count
            let bytes=device.makeBuffer(bytes:reflected[j],length:n*MemoryLayout<Placement>.stride)!
            mirror.append((item,bytes,n,idx))
        }
        for j in close.indices where !close[j].isEmpty {
            let item=model(j),n=close[j].count
            let bytes=device.makeBuffer(bytes:close[j],length:n*MemoryLayout<Placement>.stride)!
            main.append((item,bytes,n,j))
            submitted[j]=(item.count+(fringes[j]?.count ?? 0))/3*n
        }
    }
    func cast(_ e:MTLRenderCommandEncoder,_ frame:NearSun,_ all:Bool,_ view:ViewCone) {
        e.setRenderPipelineState(shadow)
        // The camera frustum is the wrong volume here. A roof, tree or
        // moving sail outside the lens can still shade the subject.
        for parts in backdrop {
            e.setVertexBuffer(parts.transforms,offset:0,index:3)
            var first=0,last=0,index = -1
            func issue() {
                guard last>first else {return}
                let b=model(index)
                guard b.count>0 else {return}
                e.setVertexBuffer(b.verts,offset:0,index:0)
                e.drawIndexedPrimitives(type:.triangle,indexCount:b.count,indexType:.uint32,
                    indexBuffer:b.indices,indexBufferOffset:0,instanceCount:last-first,baseVertex:0,baseInstance:first)
            }
            for bin in parts.chunks {
                if !all && !frame.sees(bin.center,bin.radius) {continue}
                let item=parts.items[bin.start],kind=item.shape
                if offshore(kind) || kind.transparentWater || kind.thinFilm || kind == .gravelBar || kind == .baySand {continue}
                let lod=kind.limits
                // Clusters span several metres. For a shell in front of
                // the lens even a one-texel offset in the shadow mesh
                // looks like a chip of missing stone. Use the actual
                // receiver level, even when the next rock is much larger.
                if kind.bayHabitat {
                    for k in bin.start..<bin.end {
                        let r=parts.items[k],p=r.transform.anchor.xyz
                        if !all && !frame.sees(p,r.radius) {continue}
                        let d=p-view.eye
                        let pixels=view.scale*r.size/max(0.05,dot(d,view.direction))
                        let level=pixels<lod.x ? 0:pixels<lod.y ? 1:pixels<lod.z ? 2:3
                        let j=kind.rawValue*4+level
                        if last != k || index != j {
                            issue();first=k;index=j
                        }
                        last=k+1
                    }
                    continue
                }
                let pixels=item.size/frame.settings.x
                let level:Int
                switch kind {
                case .eaveTile,.pantile,.crownTile,.pondFrog,.wrinkledFrog,.graniteShelf,
                     .pondTurtle,.sliderTurtle,.pondSnout,.sliderSnout,
                     .skink,.grassLizard,.driftwood,.stripe,.snakeBank,.ezo,.winkle,
                     .redClaw,.fiddle,.bubbler,.redSlope,.tidalHood,.pellets,
                     .murasoi,.chigodara,.eagleRay,.stipes,.honeyCap,.honeyButton,.leafMould,
                     .bellisHead,.bellisStem,.bellisLeaves,.shaga,.oni,.shagaStem,.irisFan,.oniStem,
                     .azaleaFlower,.hawkHead,.hawkBud,
                     .peacock,.tiger,.peacockFront,.peacockBack,.tigerFront,.tigerBack,
                     .darner,.damsel,.dragonReed,.kabuto:
                    // A coarse cross-section can cut across a fine one
                    // by several mm. A sub-mm shadow texel can resolve
                    // that difference as a triangle on the glaze.
                    level=pixels>lod.z ? 3:pixels>lod.y ? 2:pixels>lod.x ? 1:0
                case .reedBundle,.reedEaves:
                    level=pixels>lod.y ? 2:pixels>lod.x ? 1:0
                case .tabi,.leatherBoot,.yunomi,.inside,.staves,.vessel,.fastener,.kasa,.hatCord,.newel,.handrail,.hewnBowl,.kakehi:
                    level=pixels>lod.y ? 2:pixels>lod.x ? 1:0
                default:level=pixels>lod.x ? 1:0
                }
                let j=kind.rawValue*4+level
                if last != bin.start || index != j {
                    issue();first=bin.start;index=j
                }
                last=bin.end
            }
            issue()
        }
    }
    func encode(_ e:MTLRenderCommandEncoder,primary:Bool,depth:Bool=false,cut:Bool=false,dive:Bool=false,reflection:MirrorLens?=nil,shadowCenter:V = .zero,shadowReach:Float = 0) {
        if backdrop.isEmpty {return}
        e.setRenderPipelineState(depth ? shadow:surface)
        #if DETAIL_STUDY
        let foliage=rawLeaves ? surface:leaf
        #else
        let foliage=leaf
        #endif
        func issue(_ b:Batch,_ n:Int,_ from:Int) {
            e.setVertexBuffer(b.verts,offset:0,index:0)
            e.drawIndexedPrimitives(type:.triangle,indexCount:b.count,indexType:.uint32,indexBuffer:b.indices,
                indexBufferOffset:0,instanceCount:n,baseVertex:0,baseInstance:from)
        }
        var cullMode:MTLCullMode = .none
        func setCull(_ mode:MTLCullMode) {
            if cullMode != mode {cullMode=mode;e.setCullMode(mode)}
        }
        defer { if cullMode != .none {e.setCullMode(.none)} }
        if primary {
            var current=surface
            for (model,buffer,n,index) in main where !Piece.allCases[index/4].glazing {
                let state=leafDraws.contains(index) ? foliage:cut || litByRoom.contains(index) || !solidDraws.contains(index) ? surface:
                          forestDraws.contains(index) ? forest:
                          headlandDraws.contains(index) ? headland:
                          coastDraws.contains(index) ? coast:
                          pebbleDraws.contains(index) ? pebble:
                          weedDraws.contains(index) ? weed:
                          growthDraws.contains(index) ? growth:roofDraws.contains(index) ? roof:
                          visitingRoom ? surface:submergedDraws.contains(index) ? submerged:(index/4==Piece.kasa.rawValue ? straw:solid)
                if state !== current {current=state;e.setRenderPipelineState(state)}
                setCull(closedDraws.contains(index) ? .back : .none)
                e.setVertexBuffer(buffer,offset:0,index:3)
                issue(model,n,0)
            }
            for (_,buffer,n,index) in main {
                let piece=Piece.allCases[index/4]
                guard (piece == .valleyOak || piece == .valleyCedar),let canopy=fringes[index] else {continue}
                if foliage !== current {current=foliage;e.setRenderPipelineState(foliage)}
                setCull(.none)
                e.setVertexBuffer(buffer,offset:0,index:3)
                issue(canopy,n,0)
            }
            for (buffer,from,n,index,ultraFar) in directL0 {
                let state = cut ? surface : forest
                if state !== current {current=state;e.setRenderPipelineState(state)}
                setCull(.back)
                e.setVertexBuffer(buffer,offset:0,index:3)
                let b = ultraFar ? distantModel(Piece.allCases[index/4]) : model(index)
                issue(b,n,from)
            }
        } else {
            // Coarse silhouettes keep the shadow and the planar reflection
            // independent of the primary lens, including off-camera casters.
            var current=surface
            for p in backdrop {
                if depth && p.forestOnly && shadowReach>0 {
                    let dx=p.bounds.center.x-shadowCenter.x,dz=p.bounds.center.z-shadowCenter.z
                    let maxD=shadowReach*1.65+p.bounds.radius
                    if dx*dx+dz*dz>maxD*maxD {continue}
                }
                if let lens=reflection,!depth {
                    if p.forestOnly {
                        let cellSide=lens.relation(p.bounds)
                        if cellSide<0 {continue}
                        if cellSide==1 {
                            e.setVertexBuffer(p.transforms,offset:0,index:3)
                            let state = cut ? forestClip : forest
                            if state !== current {current=state;e.setRenderPipelineState(state)}
                            // The trunk ends are open. In reflected views the slant
                            // from a treetop down to a cut end can expose its inner wall.
                            setCull(.none)
                            for (first,count,shape) in p.spans {
                                // Match the three-tier L0 crown and trunk used by the
                                // unculled pass. An ultra-far proxy loses a tier in still water.
                                issue(model(shape.rawValue*4),count,first)
                            }
                            continue
                        }
                    }
                    e.setVertexBuffer(p.transforms,offset:0,index:3)
                    // Keep the original instance ordering, including coplanar
                    // features. Join consecutive bins with the same coverage.
                    var first=0,last=0,index = -1,masked=false
                    func emit() {
                        guard last>first else {return}
                        let piece=Piece.allCases[index/4]
                        let isMountainTree = piece == .mountainCedar || piece == .mountainBroadleaf
                        let b = model(index)
                        let state:MTLRenderPipelineState
                        if isMountainTree {
                            state = (masked || cut) ? forestClip : forest
                        } else if leafDraws.contains(index) {
                            state = foliage
                        } else if !solidDraws.contains(index) {
                            state = surface
                        } else if pebbleDraws.contains(index) {
                            state = (masked || cut) ? pebbleClip : pebble
                        } else if weedDraws.contains(index) {
                            state = (masked || cut) ? weedClip : weed
                        } else if !masked && !cut && submergedDraws.contains(index) {
                            state = submerged
                        } else if headlandDraws.contains(index) {
                            state = (masked || cut) ? headlandClip : headland
                        } else if coastDraws.contains(index) {
                            state = (masked || cut) ? coastClip : coast
                        } else if !masked && !cut && roofDraws.contains(index) {
                            state = roof
                        } else if !masked && !cut && growthDraws.contains(index) {
                            state = growth
                        } else {
                            state = masked ? surface : solid
                        }
                        if state !== current {current=state;e.setRenderPipelineState(state)}
                        setCull(.none)
                        issue(b,last-first,first)
                    }
                    for bin in p.chunks {
                        let side=lens.relation(bin)
                        if side<0 {continue}
                        let shape=p.items[bin.start].shape
                        if shape.indoors || shape.transparentWater || shape.thinFilm || (hasShelf && offshore(shape)) {continue}
                        if shape == .gravelBar || (shape == .baySand && !dive) || (shape == .ribbonWeed && !dive) {continue}
                        if shape.bayHabitat && !dive {continue}
                        if lens.vessel && shape == .basinWater {continue}
                        let fish=shape.swimming
                        let j=shape.rawValue*4+(dive && fish ? 1:0)
                        // The two-sided noren filters the crest and seam with fwidth.
                        // Keep the reference pipeline's derivative coverage even when
                        // the whole bin clears the water plane. Roads also test wetness.
                        let test=cut || side==0 || shape == .screen || (lens.vessel && bin.center.y-bin.radius<0.71)
                        if index != j || last != bin.start || test != masked {
                            emit();first=bin.start;index=j;masked=test
                        }
                        last=bin.end
                    }
                    emit()
                    setCull(.none)
                    continue
                }
                e.setVertexBuffer(p.transforms,offset:0,index:3)
                setCull(.none)
                for (first,n,shape) in p.spans {
                    if shape.indoors || shape.transparentWater || shape.thinFilm || (hasShelf && !depth && offshore(shape)) {continue}
                    if shape == .gravelBar || (shape == .baySand && !dive) || (shape == .ribbonWeed && !depth && !dive) {continue}
                    let fish=shape.swimming
                    if shape.bayHabitat && !depth && !dive {continue}
                    let index=shape.rawValue*4+(dive && fish ? 1:0)
                    let b=model(index)
                    if !depth {
                        let state=leafDraws.contains(index) ? foliage:surface
                        if state !== current {current=state;e.setRenderPipelineState(state)}
                    } else if shadowReach>0 && (shape == .mountainCedar || shape == .mountainBroadleaf) {
                        // Cull distant mountain-forest chunks outside the directional shadow volume.
                        let limit=shadowReach*1.65
                        var runStart=0,runEnd=0
                        func flush() {
                            if runEnd>runStart {issue(b,runEnd-runStart,runStart)}
                        }
                        for bin in p.chunks where bin.start>=first && bin.end<=first+n {
                            let dx=bin.center.x-shadowCenter.x,dz=bin.center.z-shadowCenter.z
                            let maxD=limit+bin.radius
                            if dx*dx+dz*dz>maxD*maxD {continue}
                            if runEnd != bin.start {flush();runStart=bin.start}
                            runEnd=bin.end
                        }
                        flush()
                        continue
                    }
                    issue(b,n,first)
                }
            }
            if !depth {
                setCull(.none)
                for (item,buffer,count,index) in mirror {
                    let state=headlandDraws.contains(index) ? headlandClip:
                              coastDraws.contains(index) ? coastClip:surface
                    if current !== state {current=state;e.setRenderPipelineState(state)}
                    e.setVertexBuffer(buffer,offset:0,index:3)
                    issue(item,count,0)
                }
            }
        }
    }
}
