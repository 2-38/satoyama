import Foundation
import simd

// Five 1.21 m units across the street front. Use the storey index for
// steps in the profile. No door can open onto an absent terrace, even
// for the simplified shadow model or when visiting an earlier replay.
enum Frontage:Int,CaseIterable {
    case atelier,terrace,tile,screen,glass,frame
    init(_ use:Use,_ plot:Int) {
        if use == .mill {self = .atelier}
        else if use == .flat {self = .terrace}
        else {
            let block=plot/6
            let code=(plot+block+2*(block/3)+plot/11)%4
            self=[.tile,.screen,.glass,.frame][code]
        }
    }
    struct Deck {
        let bays:ClosedRange<Int>
        let barrier:Piece
        let columns:Bool
        var right:Float {1.21*(Float(bays.upperBound)+0.5)}
        var start:Float {1.21*(Float(bays.lowerBound)-0.5)}
    }
    func deck(_ plot:Int,_ storey:Int,_ back:Bool=false)->Deck? {
        guard storey>0 else {return nil}
        let open=Piece.balustrade,blue=Piece.blueGuard,masonry=Piece.ceramicGuard
        let left=(plot+storey/2)%2==0
        let wing:ClosedRange<Int> = left ? -2...0:0...2
        let recess:ClosedRange<Int> = left ? -2...1:(-1)...2
        if back {
            if self == .screen && storey%3==1 {return Deck(bays:wing,barrier:open,columns:false)}
            if self == .tile && storey%2==1 {return Deck(bays:recess,barrier:masonry,columns:false)}
            return nil
        }
        switch self {
        case .atelier:return nil
        case .terrace:
            let guardRail=plot%3==0 ? masonry:plot%3==1 ? open:blue
            return Deck(bays:-2...2,barrier:guardRail,columns:false)
        case .tile:
            return Deck(bays:storey%3==2 ? wing:recess,barrier:masonry,columns:true)
        case .screen:
            return Deck(bays:plot%2==0 ? -2...0:0...2,barrier:open,columns:false)
        case .glass:
            return Deck(bays:-2...2,barrier:storey%4==0 ? open:blue,columns:false)
        case .frame:
            return storey%3==1 ? Deck(bays:-1...1,barrier:blue,columns:false):nil
        }
    }

    func screened(_ plot:Int,_ bay:Int)->Bool {
        self == .screen && (plot%2==0 ? bay>0:bay<0)
    }
    func trim(_ tone:V)->V {
        switch self {
        case .atelier:return tone
        case .tile:return rgb(0xdfd3c1)*0.73+tone*0.36
        case .terrace:return rgb(0xd1b89b)*0.43+tone*0.64
        case .glass:return rgb(0x99a0aa)*0.45+tone*0.65
        case .frame:return rgb(0xc7b9a8)*0.67+tone*0.42
        case .screen:return rgb(0x46413f)+tone*0.38
        }
    }
}

// Projections stay within x ±3.60, z ±3.89 relative to the lot. Even for
// two adjacent buildings at the largest offsets the eaves stay separate.
extension Mesh {
    func frontage(_ style:Frontage,_ plot:Int,_ floor:Int,_ floors:Int,_ tone:V) {
        guard style != .atelier else {return}
        let y=Float(floor)*2.85
        let white=V(repeating:1),cool=rgb(0x4b5359),trim=style.trim(tone)
        let roof=floor+1==floors
        func part(_ piece:Piece,_ o:V,_ face:V,_ shade:V,_ metric:Float,_ bound:Float,
                  _ scale:V=V(repeating:1)) {
            fit(piece,o+up*y,cross(up,face)*scale.x,up*scale.y,face*scale.z,shade,
                size:metric,bounds:bound,phase:Float(plot)*1.315+Float(floor))
        }
        for sign:Float in [-1,1] {
            let z=south*sign
            let x=east*sign
            let wall=z*2.71
            let side=x*3.17
            if let deck=style.deck(plot,floor,sign<0) {
                household(deck,plot,floor,sign)
                let outer=wall+z*0.981+up*0.195
                for bay in deck.bays {
                    let t=Float(bay)*1.21
                    let rail=deck.barrier
                    part(.landingBay,wall+x*t,z,trim,0.885,1.314)
                    let span:Float=rail == .balustrade ? 1.21/1.062:1
                    part(rail,outer+x*t,z,white,0.936,1.301,V(span,1,1))
                }
                for s:Float in [-1,1] {
                    let end=s<0 ? deck.start:deck.right
                    let point=wall+x*end
                    let post=point+z*0.981
                    if deck.columns {
                        part(.shadeColumn,point,z,trim,1.14,2.946)
                    } else {
                        // The negative local X of the template carries a
                        // full post. Fit the other end at the wall or the
                        // return corner, even on the mirrored face.
                        let inner=point+z*0.088
                        let v=(post+inner)*0.5+up*0.195
                        part(.balustrade,v,x*s,white,0.876,1.25,V(0.893/1.062,1,1))
                        if s>0 || deck.barrier != .balustrade {
                            let foot=(s<0 ? post:inner)+up*(y+0.195)
                            box(foot+up*0.542,V(0.052,1.11,0.068),cool,63)
                            box(foot+up*0.013,V(0.111,0.03,0.117),cool,63)
                        }
                    }
                }
                // A deep cap closes the ends of the concrete box when
                // the storey above it steps away from either cheek.
                if deck.columns || roof {
                    for bay in deck.bays {
                        let point=wall+x*(Float(bay)*1.21)
                        part(.crownBand,point+up*2.74,z,trim,0.977,1.313)
                    }
                }
            }
            if style == .screen {
                if floor>0 {
                    if sign>0 {
                        for k in -2...2 where style.screened(plot,k) {
                            part(.cedarScreen,wall+x*(1.21*Float(k)),z,white,1.031,2.91)
                        }
                    }
                    // The stack on the back of the gable stays exposed.
                    for k:Float in [-1,0,1] where k != (floor%4==0 ? 1:-1)*sign {
                        part(.cedarScreen,side-south*(1.01*k*sign),x,white,1.019,2.91,V(0.8347,1,1))
                    }
                }
            } else if style == .glass {
                for k:Float in [-2,-1,0,1,2] where sign*k<2 {
                    part(.lightShelf,side-south*sign*(1.01*k)+up*2.653,x,white,0.541,0.771,V(0.8347,1,1))
                }
            } else if style == .frame && floor>0 {
                for k:Float in [-1.5,-0.5,0.5,1.5] {
                    part(.shadeFin,side-south*sign*(1.01*k),x,white,0.753,2.92)
                    if sign<0 {part(.shadeFin,wall+x*(1.21*k),z,white,0.765,2.92)}
                }
            }
            if style == .tile || style == .terrace {
                for k:Float in [-2,-1,0,1,2] where floor>0 && k*sign<1 {
                    part(.lightShelf,side-south*sign*(1.01*k)+up*2.598,x,trim,0.534,0.734,V(0.8347,1,0.77))
                }
            }
            if style == .frame || style == .glass || style == .screen {
                for s:Float in [-1,1] {
                    let p=wall+x*(s*3.135)
                    part(.stonePier,p,z,trim,1.16,2.87)
                }
            }
        }
    }
}
