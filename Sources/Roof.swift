import Foundation
import simd

// The top structural slab ends 25 mm above the last storey. All roof
// modules share the next datum at the top of the 96 mm wearing course.
// Keep the layout local to the existing parcel and out of the save file.
enum RoofLayout:Int,CaseIterable {
    case tank,garden,solar,plant,loft,mill
    static func select(_ use:Use,_ plot:Int)->Self {
        if use == .mill {return .mill}
        let k=(plot+3*(plot/7)+2*(plot/12))%5
        if use == .flat && (k==0 || k==3) {return k==0 ? .loft:.garden}
        return RoofLayout(rawValue:k) ?? .plant
    }
    static let floor:Float=0.121
    var publicDeck:Bool {self == .garden || self == .loft}
}

extension Mesh {
    func roof(_ layout:RoofLayout,_ plot:Int,_ height:Float,_ color:V,_ season:Pergola = .absent) {
        let level=up*(height+RoofLayout.floor)
        let one=V(repeating:1),slate=rgb(0x5c6467)
        let flip:Float=plot/5%2==1 ? -1:1
        func place(_ shape:Piece,_ x:Float,_ z:Float,_ metric:Float,_ bound:Float,
                   _ y:Float=0,_ yaw:Float=0,_ stretch:V=V(repeating:1),_ tint:V=V(repeating:1)) {
            let d=dir(yaw)
            let side=V(d.z*flip,0,-d.x)
            fit(shape,level+V(x*flip,y,z),side*stretch.x,up*stretch.y,V(d.x*flip,0,d.z)*stretch.z,
                tint,size:metric,bounds:bound,phase:Float(plot)*7.19)
        }
        place(layout.publicDeck ? .promenade:.weatherDeck,0,0,3.04,4.34)
        // Roof cap and continuous upstand. The handrail starts directly
        // above this edge. It never leaves gaps around the corners.
        for s:Float in [-1,1] {
            let p=level+V(s*3.152,0.111,0)
            box(p,V(0.153,0.413,5.496),color*0.84,64)
            box(p+up*0.213,V(0.194,0.043,5.541),slate,63)
            let q=level+V(0,0.111,s*2.671)
            box(q,V(6.15,0.413,0.154),color*0.88,64)
            box(q+up*0.213,V(6.115,0.043,0.194),slate,63)
            for k in 0..<6 {
                let x=1.048*Float(k)-2.62
                fit(.guardBay,level+V(x,0.342,2.665*s),east*1.048,up,south*s,one,size:0.51,bounds:1.073)
                if k<5 {
                    let z=1.066*Float(k)-2.132
                    fit(.guardBay,level+V(3.144*s,0.342,z),south*1.066,up,east*s,one,size:0.51,bounds:1.073)
                }
            }
        }
        if layout == .mill {
            place(.stairHead,0,-1.304,1.724,3.22)
            for s:Float in [-1,1] {
                place(.roofStack,s*2,0,1.137,5.08)
                place(.outdoor,s*2.023,1.827,0.74,0.71,0.182)
                place(.roofVent,s*1.827,-1.792,0.417,1.086)
            }
            return
        }
        let loft=layout == .loft
        place(loft ? .teaLoft:.stairHead,-1.635,-1.329,1.639,3.52,0,0,one,
              V(repeating:0.761)+0.313*color)
        if layout == .garden {
            let center=Pergola.center
            place(.roofArbor,center.x,center.z,1.59,3.51)
            vine(level+V(center.x*flip,0,center.z),flip,plot,season)
            place(.roofSeat,0.32,1.481,0.741,1.359,0,.pi)
            place(.roofBed,-2.53,1.44,0.62,1.24,0,.pi/2)
            place(.roofBed,2.514,1.23,0.62,1.24,0,-.pi/2)
            place(.roofBed,2.514,-0.16,0.62,1.24,0,-.pi/2)
            place(.roofBirch,1.751,-1.618,1.087,4.154)
            place(.roofBed,0.238,-1.978,0.62,1.24)
        } else if loft {
            place(.roofBed,-1.87,2.047,0.62,1.24)
            place(.roofSeat,0.251,1.665,0.741,1.359,0,.pi)
            place(.roofBirch,2.062,1.363,1.027,3.91,0,2.54,V(0.93,0.93,0.93))
            for x:Float in [0.58,2.23] {place(.pvModule,x,-1.659,1.349,1.281)}
            place(.roofVent,2.27,-0.293,0.401,1.086)
        } else {
            switch layout {
            case .solar:
                for z:Float in [0.289,1.868] {
                    for x:Float in [0.323,2.048] {place(.pvModule,x,z,1.349,1.281)}
                }
                for x:Float in [0.323,2.048] {place(.pvModule,x,-1.374,1.349,1.281)}
                place(.roofVent,-2.113,1.523,0.405,1.086)
            case .tank:
                place(.roofPipes,0.879,-0.39,1.553,3.212)
                place(.cistern,0.879,-0.39,2.02,2.833,0.657)
                for x:Float in [-2.357,-1.494,1.924] {place(.outdoor,x,1.763,0.664,0.705,0.182)}
                place(.roofVent,2.429,-1.929,0.421,1.086)
            default:
                for k in 0..<4 {
                    let z=Float(k)*0.938-1.682
                    for side in [0.48,1.439,2.398] as [Float] {
                        place(.outdoor,side,z,0.797,0.705,0.182)
                    }
                }
                place(.roofVent,-2.35,1.639,0.422,1.086)
                place(.roofVent,-1.346,1.639,0.422,1.086)
                for k in 0..<4 {
                    let h=0.143+Float(k)*0.189
                    box(level+V(1.47*flip,h,1.717),V(2.855,0.105,0.036),slate,63)
                }
                for x:Float in [0.098,1.461,2.823] {
                    box(level+V(x*flip,0.411,1.749),V(0.069,0.822,0.073),slate,63)
                }
            }
            if plot%3 != 2 {place(.roofAerial,-2.041,-1.37,0.803,2.512,2.494)}
        }
    }
}

extension Mesh {
    // A narrow channel against the parapet receives the edge of every
    // board or tile. Both surfaces meet at the door threshold.
    func roofSurface(_ level:Int,_ timber:Bool) {
        let steel=rgb(0x545758),floor=timber ? rgb(0xb0805b):rgb(0x96968c)
        let m:Float=timber ? 194:193
        box(V(0,-0.067,0),V(6.159,0.058,5.196),steel,63)
        if level==0 {box(V(0,-0.022,0),V(5.983,0.044,5.011),floor,m);return}
        var rng=RNG(seed:57428)
        let steps=[0,0,1,3][level]
        if timber {
            for j in 0..<34 {
                let center=V(0,-0.021,Float(j)*0.1474-2.4321)
                let split=rng.r(-1.38,1.38)
                for k:Float in [-1,1] {
                    let half=(2.991-split*k)*0.5
                    let p=center+east*(split+k*half)
                    extrusion(p,east*(half-0.0024),up*0.021,south*0.0714,0.005,floor*rng.r(0.82,1.126),m,steps)
                    if level==3 {
                        for end:Float in [-1,1] {
                            let a=p+east*(end*(half-0.049))+up*0.021
                            for sign:Float in [-1,1] {
                                let b=a+south*(sign*0.0378)
                                rod(b-up*0.001,b+up*0.0005,0.004,0.0036,steel,63,9)
                            }
                        }
                    }
                }
            }
        } else {
            for j in 0..<10 {for k in 0..<12 {
                let p=V((Float(k)-5.5)*0.499,-0.022,(Float(j)-4.5)*0.501)
                let tone=floor*rng.r(0.903,1.059)
                if level==1 {box(p,V(0.494,0.044,0.496),tone,m)}
                else {PanelShop(self,level).stamp(p,east,south,V(0.493,0.495,0.044),0.005,tone,m,lip:0.004,steps)}
            }}
        }
        for side:Float in [-1,1] {
            for d in [east,south] {
                let a=cross(up,d)
                let h:Float=d==east ? 2.551:3.036
                let span:Float=d==east ? 3.069:2.494
                let o=a*(side*h)-up*0.017
                for sign:Float in [-1,1] {
                    extrusion(o+a*(sign*0.0365),d*span,up*0.014,a*0.006,0.0019,steel,63,steps)
                }
                if level>=2 {
                    let n=Int(span*43)
                    for k in 0..<n {
                        let q=o+d*(span*(2*(Float(k)+0.5)/Float(n)-1))+up*0.003
                        extrusion(q,a*0.036,d*0.004,up*0.01,0.002,rgb(0x969a95),63,level==3 ? 1:0)
                    }
                }
            }
        }
    }
    func guardBay(_ level:Int) {
        let steel=rgb(0x626b6a),light=rgb(0xb5b9ad)
        let steps=[0,1,2,4][level]
        extrusion(up*0.832,east*0.5,south*0.037,up*0.025,0.012,light,63,steps)
        let p=V(-0.5,0,0)
        extrusion(p+up*0.408,up*0.41,east*0.026,south*0.031,0.008,steel,63,steps)
        if level==0 {return}
        let plate=PanelShop(self,level)
        plate.stamp(p+up*0.009,east,south,V(0.119,0.13,0.023),0.012,steel,63)
        for j in 0...6 {
            let q=V(0,Float(j)*0.104+0.096,0)
            extrusion(q,east*0.5,up*0.0065,south*0.008,0.004,light,63,steps)
        }
        for x:Float in [-0.04,0.04] {for z:Float in [-0.046,0.046] {
            let q=p+V(x,0.021,z)
            rod(q,q+up*0.012,0.01,0.01,light,63,6)
            if level==3 {plate.spun(q,up,[P(0,0.014),P(0.002,0.014),P(0.003,0.009)],steel,63,12)}
        }}
    }

    func roofAccess(_ level:Int,_ loft:Bool) {
        let wall=rgb(loft ? 0xc4b699:0xbfc3bc),paint=rgb(loft ? 0x916c4c:0x718184)
        let steel=rgb(0x596365),shade=rgb(0x232c2f),shine=rgb(0xb6bcb4),warm=rgb(0xffebbf)
        let n=[0,1,3,5][level],kit=PanelShop(self,level)
        let h:Float=loft ? 2.151:2.371
        let x:Float=loft ? 1.143:1.02
        let z:Float=loft ? 0.993:0.905
        let door=V(-0.18,1.052,z)
        box(V(0,h*0.5,-0.011),V(2*x,h,z*2-0.022),wall,64)
        box(up*0.071,V(2*x+0.089,0.142,z*2+0.061),steel,193)
        for side:Float in [-1,1] {
            let a=V(side*(x*0.5+0.158)-0.09,h/2,z-0.009)
            box(a,V(x-0.315,h,0.034),wall,64)
        }
        kit.stamp(door,east,up,V(0.993,2.093,0.164),0.011,steel,63)
        kit.stamp(door+south*0.082,east,up,V(0.899,2.036,0.039),0.006,shade,63)
        kit.stamp(door+south*0.102,east,up,V(0.875,2.019,0.028),0.008,paint,loft ? 194:63)
        if loft {
            for s:Float in [-1,1] {
                let d=normalize(V(s,-0.65,0)),t=normalize(V(0.65*s,1,0))
                let edge=V(0,h+0.75,0)
                let a=edge+d*0.738
                extrusion(a,south*(z+0.17),d*0.753,t*0.051,0.009,steel,63,n)
                let top=V(0,h+0.733,0)
                for e:Float in [-1,1] where s>0 {
                    let p=south*(z-0.015)*e
                    let k=start,normal=south*e
                    for q in [p+V(-x,h-0.005,0),p+V(x,h-0.005,0),p+top] {add(q,normal,wall,64)}
                    i += [k,k+1,k+2]
                }
                for j in 0...9 {
                    let p=a+t*0.063+south*((Float(j)-4.5)*0.249)
                    extrusion(p,d*0.749,t*0.019,south*0.015,0.003,steel*0.706,63,n)
                }
            }
            extrusion(up*(h+0.819),south*(z+0.175),east*0.069,up*0.043,0.017,steel,63,n)
        } else {
            kit.stamp(up*2.424,east,south,V(2.24,2.014,0.14),0.017,steel,63,lip:0.008)
            extrusion(V(0,2.286,1.044),east*0.934,south*0.327,up*0.034,0.014,paint,63,n)
        }
        let lamp=V(0.652,1.939,z+0.066)
        kit.stamp(lamp,east,up,V(0.226,0.127,0.119),0.025,steel,63)
        kit.stamp(lamp+V(0,-0.034,0.021),east,up,V(0.199,0.09,0.096),0.019,warm,6)
        if level==0 {return}
        let handle=door+V(0.372,-0.053,0.119)
        let face=door+V(-0.206,0.412,0.12)
        kit.stamp(face,east,up,V(0.214,0.742,0.022),0.019,steel,63)
        kit.stamp(face+south*0.007,east,up,V(0.167,0.679,0.018),0.011,shade,159)
        kit.stamp(handle,east,up,V(0.074,0.264,0.038),0.034,steel,63)
        kit.cord([handle,handle+south*0.046,handle+V(-0.012,0,0.065),handle+V(-0.119,0,0.066)],0.011,shine,63,n*4+4)
        let vent=door+V(0,-0.701,0.126)
        kit.stamp(vent,east,up,V(0.607,0.27,0.035),0.011,shade,63)
        for j in 0..<9 {
            let o=vent+V(0,Float(j-4)*0.028,0.021)
            extrusion(o,east*0.295,V(0,0.008,-0.017),V(0,0.004,0.002),0.002,paint,63,n)
        }
        for y:Float in [-0.801,0,0.801] {
            let hinge=door+V(-0.443,y,0.126)
            rod(hinge-up*0.071,hinge+up*0.071,0.012,0.012,shine,63,7+3*n)
        }
        for side:Float in [-1,1] {
            let o=V(x*side,1.61,0.01)
            kit.stamp(o,south*side,up,V(1.16,0.546,0.084),0.033,steel,63)
            if loft {
                kit.stamp(o+east*(side*0.047),south*side,up,V(1.092,0.471,0.022),0.01,shade,159)
                for j in -3...3 {
                    let p=o+east*(side*0.069)+south*(Float(j)*0.148)
                    extrusion(p,up*0.262,south*0.016,east*0.036,0.003,paint,194,n)
                }
            } else {
                kit.stamp(o+east*(side*0.038),south,up,V(1.111,0.51,0.017),0.017,shade,63)
                for j in -6...6 {
                    let l=o+V(side*0.065,Float(j)*0.038,0)
                    extrusion(l,south*0.55,V(0.021*side,-0.01,0),V(0.002*side,0.0042,0),0.002,shine,63,n)
                }
            }
            if level>1 {
                let drain=V((x-0.113)*side,0,-z-0.072)
                kit.cord([drain,drain+up*(h-0.212),drain+up*(h-0.098),drain+up*(h-0.042)+south*0.022,
                          drain+up*h+south*0.08],0.038,steel,63,4*n)
                for j in 0...3 {
                    let p=drain+up*(0.172+Float(j)*0.513)
                    rod(p,p+up*0.026,0.043,0.043,shine,63,n*5)
                    box(p+south*0.05,V(0.089,0.023,0.07),steel,63)
                }
            }
        }
    }
}
