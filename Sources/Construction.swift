import Foundation
import simd

// The site in a saved world is the source of truth. A reverse seek removes
// courses of a wall or a floor without advancing the simulation's RNG.
extension Mesh {
    func build(_ j:Int,_ world:World) {
        let p=world.site(j),lot=world.lots[j]
        let target=lot.work>0 ? lot.plan:lot.use
        var rng=world.landRandom(216+j)
        let first=world.season?.camp==j
        // Resolving the original style advances the cottage's geometry
        // stream by its historical lottery draw, except at the first home.
        var style=target == .home ? lot.resolvedHomeStyle(first:first,rng:&rng):nil
        let renewal=style == nil ? nil:lot.renewal?.progress
        if renewal != nil {style=world.visibleHomeStyle(at:j)}
        let cottage=style == .thatch
        let detached=style == .modern || style == .twoStorey
        guard lot.damage==0 && (cottage || detached || renewal != nil || lot.work>0) else {
            plot(j,lot,p,Pergola.view(world,j))
            return
        }
        let progress=world.constructed(lot,j)
        let turn:Float=p.y>0 ? .pi:0
        let yaw=cottage ? rng.r(-0.121,0.121):0
        pose(V(p.x,0.56,p.y),turn+yaw)
        defer {pose()}
        if target == .farm {
            seedbed(progress,&rng)
        } else if target == .tower || target == .flat || target == .mill {
            raiseBlock(target,j,progress,&rng)
        } else if detached {
            detachedHome(j,style == .twoStorey,progress,renewal,rng)
        } else if let renewal {
            let traditional=lot.renewal?.target == .tile
            if cottage {
                timberHome(1,true,first,&rng,renewal:renewal)
            } else {
                // The tile house uses the same garden and roof seed as plot.
                var garden=RNG(seed:UInt64(j+112))
                house(false,&garden)
                tileRepair(renewal)
            }
            homeScaffold(renewal,rear:true,cottage:cottage,wood:traditional)
        } else {
            timberHome(progress,cottage,first,&rng)
        }
    }

    func stack(_ p:V,_ cut:Float,_ timber:V,_ rows:Int) {
        for y in 0..<rows {
            for x in 0..<3 {
                let o=p+V(cut*(0.05*Float((x+y)%3)-0.05),0.125*Float(y)+0.07,0.139*Float(x))
                box(o,V(cut,0.12,0.13),timber*(1+0.07*Float(x)),2)
            }
        }
    }

    // Fields start with turned earth. A crop under cultivation never uses
    // the house frame and doesn't provide food before the field is working.
    private func seedbed(_ progress:Float,_ rng:inout RNG) {
        let rows=1+Int(10*progress)
        for k in 0..<rows {
            let x=Float(k-5)*0.6
            for i in 0..<16 {
                let z=Float(i)*0.386-2.895
                let o=V(x+0.023*sin(z*2.7+x),0.008,z)
                let mark=v.count
                oval(o,V(0.32,rng.r(0.12,0.147),0.42),V(repeating:0.73),34,8,0.06)
                for idx in mark..<v.count {
                    v[idx].c.w=smooth(2.81,3.28,abs(v[idx].p.z-base.z))
                }
                if k+3<rows {
                    for side:Float in [-1,1] {
                        let root=o+V(0,0.113,rng.r(-0.07,0.07))
                        blade(root,root+V(side*0.073,rng.r(0.074,0.22),0.04),south*0.026,rgb(0x679138),0.01)
                    }
                }
            }
        }
        for side:Float in [-1,1] {
            for z:Float in [-3.18,3.18] {
                rod(V(3.33*side,-0.06,z),V(3.35*side,0.56,z),0.047,0.032,bark,2,6)
            }
        }
        stack(V(2.32,0,-2.75),1.38,timber,2)
    }

    private func raiseBlock(_ kind:Use,_ j:Int,_ progress:Float,_ rng:inout RNG) {
        // Match the footprint and floor count of the completed mesh.
        var final=RNG(seed:UInt64(j+112))
        let floors=storeys(kind,j,&final)
        let color=kind == .mill ? rgb(0x915c44):
            rgb([0x455565,0xc9b39a,0xe5e1da,0x687278,0x95847a][j%5])*final.r(0.84,1)
        if instanced {
            structuralFrame(kind,j,floors,progress,color)
            return
        }
        let steel=rgb(0x55616a), slab=rgb(0xa39986)
        let barrier=rgb(0xd39145)
        box(up*0.02,V(6.56,0.2,5.65),stone,24)
        let built=min(floors,Int(progress*Float(floors+1)))
        let closed=max(0,built-1)
        let pitch:Float=2.85
        if closed>0 {
            let height=Float(closed)*pitch
            box(up*(height/2),V(6.34,height,5.42),color)
        }
        for f in 0..<built {
            let y=Float(f)*pitch
            box(up*(y+2.78),V(6.52,0.19,5.62),f<closed ? color*0.8:slab)
            for s:Float in [-1,1] {
                if f<closed {
                    for k in -2...2 {
                        let x=Float(k),c=rgb(0x465460)*rng.r(0.62,0.97)
                        box(V(x*1.21,y+1.48,s*2.73),V(j%2==0 ? 1.13:0.81,j%3==0 ? 1.41:1.99,0.06),c,7)
                        box(V(s*3.19,y+1.48,x*1.01),V(0.06,j%2==0 ? 1.51:2.08,0.93),c,7)
                    }
                } else {
                    for x:Float in [-2.98,-1.04,1.04,2.98] {
                        box(V(x,y+1.41,s*2.53),V(0.24,pitch,0.24),slab)
                    }
                    box(V(s*2.98,y+1.41,0),V(0.24,pitch,0.24),slab)
                    box(V(0,y+2.49,s*2.52),V(6.23,0.38,0.36),slab)
                }
            }
        }
        if built>0 {
            box(V(-0.66,Float(built)*1.425,0.51),V(2.27,Float(built)*pitch,1.96),slab)
        }
        let y=Float(built)*pitch+0.08
        for s:Float in [-1,1] {
            // The rebar and temporary edge protection are gone on completion.
            for k in -4...4 {
                let o=V(0.741*Float(k),y-0.04,s*2.65)
                let h:Float=k%2==0 && built<floors && progress>0.04 ? 2.45:1.05
                rod(o,o+up*h,0.039,0.035,steel,7,5)
            }
            for height:Float in [0.55,0.98] {
                box(V(0,y+height,s*2.65),V(6.12,0.078,0.05),barrier)
                box(V(s*2.98,y+height,0),V(0.05,0.078,5.39),barrier)
            }
            for z:Float in [-2,0,2] {
                rod(V(s*2.98,y-0.04,z),V(s*2.98,y+1.05,z),0.043,0.04,steel,7,5)
            }
        }
        stack(V(0.58,y,0.82),3.55,timber,4)
        // A single scaffold run on the side facing the entrance.
        if built==0 {return}
        for x in 0...4 {
            let left=Float(x)*1.55-3.1
            for z:Float in [2.9,3.3] {
                let o=V(left,0,z)
                rod(o,o+up*(y+1.06),0.039,0.036,steel,7,5)
            }
            if x==4 {continue}
            for f in 0..<built {
                let a=V(left,Float(f)*pitch,3.3)
                rod(a,a+V(1.55,pitch,0),0.021,0.02,steel,7,5)
                rod(a+east*1.55,a+up*pitch,0.021,0.02,steel,7,5)
                box(a+V(0.775,pitch,-0.22),V(1.54,0.087,0.46),slab)
            }
        }
    }

    private func timberHome(_ t:Float,_ cottage:Bool,_ first:Bool,_ rng:inout RNG,renewal:Float?=nil) {
        let x:Float=cottage ? rng.r(2.18,first ? 2.49:2.81):3
        let z:Float=cottage ? rng.r(1.81,2.03):2.25
        let plate:Float=cottage ? rng.r(2.29,2.59):2.83
        let pitch:Float=cottage ? rng.r(1.89,2.48):1.84
        let slat=rgb([0x714c33,0x785033,0x58443c,0x8d6744][Int(rng.r(0,4))])
        let plaster=rgb([0xcdb591,0xc2ab83,0xa89a7d,0xd7c7a6][Int(rng.r(0,4))])
        let thatch=rgb([0x99774b,0x85613f,0xa17d4f,0x806446][Int(rng.r(0,4))])
        let doorSide:Float=rng.r()>0.5 ? 1:-1
        // Separate ornament randomness from the structure so the ridges
        // and sill stones do not move when walls and fittings arrive.
        var finish=rng
        if t<0.13 {
            for side:Float in [-1,1] {
                for sign:Float in [-1,1] {
                    let p=V(side*x,0,sign*z)
                    rod(p-up*0.13,p+up*0.71,0.041,0.055,bark,2,6)
                }
                rod(V(-x,0.41,side*z),V(x,0.41,side*z),0.009,0.009,thatch,0,4)
                rod(V(side*x,0.41,-z),V(side*x,0.41,z),0.009,0.009,thatch,0,4)
            }
            stack(V(-x+0.83,0,-z-0.68),3.03,slat,5)
            for i in 0..<16 {
                let p=V(x*0.51+Float(i%4)*0.47,0.08,Float(i/4)*0.42)
                stonework(p,V(0.23,0.14,0.21),stone,&rng)
            }
            return
        }
        for side:Float in [-1,1] {
            for i in -2...2 {
                let a=x*Float(i)*0.5
                stonework(V(a,0.115,z*side),V(0.21,0.15,0.18),stone,&rng)
                if t>=0.24 {
                    box(V(a,plate*0.5+0.1,side*z),V(0.127,plate-0.16,0.14),slat,2)
                }
            }
            box(V(0,0.284,side*z),V(2*x+0.33,0.168,0.17),slat,2)
            box(V(side*x,0.284,0),V(0.17,0.168,2*z+0.33),slat,2)
        }
        if t<1 {
            stack(V(0.57,0,2.68),2.23,slat,t<0.56 ? 4:2)
            stack(V(-x+0.37,0,-z-0.68),2.86,slat,t<0.56 ? 6:2)
        }
        guard t>=0.24 else {return}
        let n=Int(z*14)
        for j in 0..<n {
            let step=z*2/Float(n)
            box(V(0,0.331,(Float(j)+0.5)*step-z),V(x*2,0.094,step-0.009),slat*rng.r(0.88,1.2),2)
        }
        for s:Float in [-1,1] {
            box(V(0,plate,s*z),V(2*x+0.4,0.17,0.16),slat,2)
            box(V(s*x,plate,0),V(0.16,0.17,2*z+0.4),slat,2)
            if t<0.76 {rod(V(-x*s,0.32,z+0.106),V(0,plate,z+0.106),0.041,0.041,timber,2,5)}
        }
        guard t>0.39 else {return}
        let height=plate+pitch
        let halfWidth=x+(cottage ? 0.47:0.62)
        let halfDepth:Float=cottage ? 2.88:3.34
        let edge=plate-0.075
        let heel=height-(height-edge)*z/halfDepth
        for s:Float in [-1,1] {
            box(V(0,heel-0.073,s*z),V(halfWidth*2,0.164,0.17),slat,2)
            box(V(0,(heel+height)*0.5-0.078,s*z*0.5),V(halfWidth*2,0.154,0.144),slat,2)
            for i in -2...2 {
                let station=x*Float(i)*0.5
                box(V(station,(heel+plate)*0.5,s*z),V(0.129,heel-plate,0.137),slat,2)
                rod(V(station,plate,s*(z-0.71)),V(station,heel-0.078,s*z),0.056,0.063,bark,2,5)
            }
        }
        for i in -2...2 {
            let station=x*Float(i)*0.5
            box(V(station,plate,0),V(0.112,0.136,2*z+0.55),timber,2)
            box(V(station,plate+pitch*0.5,0),V(0.14,pitch,0.16),timber,2)
            for s:Float in [-1,1] {
                rod(V(station,edge,s*halfDepth),V(station,height,0),0.087,0.084,bark,2,7)
            }
        }
        box(up*height,V(halfWidth*2,0.135,0.15),slat,2)
        if t>=0.54 {
            if cottage {
                let strip=(renewal ?? 0)>=0.23
                reedRoof(halfWidth,halfDepth,edge,height,thatch,t>=0.7 && !strip,&rng)
                if let renewal,strip {
                    // The lower courses remain in place. Batten the felt
                    // onto the exposed boards, tucked under the last row.
                    let eave=V(0,edge,halfDepth)
                    let rafter=up*height-eave
                    let slope=normalize(rafter)
                    let normal=cross(east,slope)
                    let origin=eave+rafter*0.748+normal*0.078
                    roofSheet(origin,slope,normal,halfWidth*(0.21+renewal),length(rafter)*0.246,rgb(0xb09365))
                }
            } else {roof(plate,halfWidth,halfDepth,pitch,&rng)}
        }
        guard t>=0.69 else {return}
        let beam=plate*0.36
        for s:Float in [-1,1] {
            let side=s*x
            let boardHeight=plate-0.39
            box(V(side,0.35+boardHeight*0.5,0),V(0.088,boardHeight,z*2-0.1),plaster,19)
            for k in -11...11 {
                let a=Float(k)*(z/11)
                let h=(height-edge)*(1-abs(a)/halfDepth)
                box(V(side,plate+h*0.5,a),V(0.098,h+0.09,z/11+0.006),timber*rng.r(0.84,1),2)
                if k%4==0 {box(V(side,plate*0.5+0.12,a),V(0.177,plate-0.24,0.1),slat,2)}
                box(V(side+s*0.064,0.37+beam*0.5,a),V(0.054,beam,z/11-0.011),slat*rng.r(0.72,1),2)
            }
            box(V(side,beam+0.37,0),V(0.18,0.101,2*z),slat,2)
            let wallZ=s*z
            box(V(0,0.36+boardHeight*0.5,wallZ-0.046*s),V(x*2,boardHeight,0.08),plaster,19)
            for i in 0..<4 {
                let a=Float(i)*0.5*x-0.75*x
                let entrance=s>0 && abs(a-0.25*x*doorSide)<0.1
                let bottom:Float=entrance ? 0.375:0.91
                let tall=plate-0.28-bottom
                box(V(a,0.5*tall+bottom,wallZ+0.014*s),V(0.5*x-0.1,tall,0.053),
                    entrance ? bark:rgb(0xe5cfa8),t>=1 && !entrance ? 5:2)
                let width=x*0.5-0.13
                for l in 1...6 {
                    let column=a-width*0.5+width*Float(l)/7
                    box(V(column,bottom+tall*0.5,wallZ+0.06*s),V(0.029,tall,0.043),slat,2)
                }
                for l in 0...3 {
                    let h=bottom+tall*Float(l)/3
                    box(V(a,h,wallZ+0.061*s),V(width,0.05,0.054),slat,2)
                }
            }
        }
        if t<1 {return}
        // Narrow porch and stepping stones meet the actual lane. The
        // covered wood pile, plantings and light are confined to the site.
        let limit=EntranceClearance.cottage(base.z,x,z,forward.x)
        let corner=EntranceClearance.usable(base.z)-z-(x+0.21)*abs(forward.x)
        let landing=min(0.825,limit-0.288)
        for j in 0...5 {
            let board=slat*finish.r(0.82,1.22)
            if accessibleEntry {
                let pitch=(min(corner,landing)-0.057)/6
                box(V(0,0.304,z+0.057+(Float(j)+0.5)*pitch),V(2*x+0.21,0.104,pitch-0.005),board,2)
            } else {
                box(V(0,0.304,z+0.12+0.131*Float(j)),V(2*x+0.21,0.104,0.126),board,2)
            }
        }
        for s:Float in [-1,1] {
            let a=V(x*s,0,z+(accessibleEntry ? min(0.697,corner-0.22):0.697))
            stonework(a+up*0.111,V(0.20,0.136,0.186),stone,&finish)
            rod(a+up*0.127,a+up*plate,0.064,0.061,slat,2,7)
        }
        for i in 0..<3 {
            let a=x*0.25*doorSide+0.394*Float(i-1)
            let inset:Float=accessibleEntry ? min(1.02,limit-0.27):1.02
            stonework(V(a,0.087,z+inset),V(0.21,0.137,0.23),stone,&finish)
        }
        let lantern=V(-doorSide*(x-0.27),plate-0.36,z+0.62)
        rod(lantern,lantern+up*0.53,0.016,0.012,slat)
        if instanced {
            fit(.light,lantern,east*0.836,up*0.72,south*0.836,rgb(0xf6c37a),size:0.39,bounds:0.32)
            var logs=finish
            woodPile(V(-doorSide*(x-0.62),0.386,z+0.424),0.785,&logs)
        } else {
            oval(lantern,V(0.163,0.25,0.163),rgb(0xf2a951),6,12)
            for side:Float in [-1,1] {
                rod(lantern+up*side*0.194,lantern+up*side*0.241,0.121,0.116,bark,2,9)
            }
            stack(V(-doorSide*(x-0.62),0.36,z+0.238),0.92,slat,3)
        }
        for s:Float in [-1,1] {
            for i in 0..<5 {
                let p=V((x+0.36)*s,0.38,Float(i)*0.762-1.99)
                foliage(p,V(0.31,finish.r(0.39,0.81),0.4),rgb(0x668740),18,&finish)
            }
        }
    }

    private func reedRoof(_ width:Float,_ depth:Float,_ eaves:Float,_ ridge:Float,
                          _ color:V,_ covered:Bool,_ rng:inout RNG) {
        let length=hypot(depth,ridge-eaves)
        for sign:Float in [-1,1] {
            let low=V(0,eaves,sign*depth)
            let axis=(up*ridge-low)/length,n=V(0,depth,sign*(ridge-eaves))/length
            block(low+axis*length*0.5,east*width,n*0.069,axis*length*0.5,bark,2)
            var bedding=RNG(seed:rng.seed ^ 0xB0AF1101)
            for k in 0..<8 {
                let shade=color*rng.r(0.94,1.04)
                if k>=4 && !covered {continue}
                let u=Float(k)/8
                let middle=low+axis*(u+0.065)*length+n*(0.123+0.097*u)
                if instanced {
                    let span=width+0.046-0.07*u
                    let number=Int(round(2*span/0.284))
                    let w=span*2/Float(number)
                    let z=length/8
                    for j in 0..<number {
                        let x=(Float(j)+0.5)*w-span
                        let foot=low+axis*(u*length+bedding.r(-0.033,0.035))+east*x
                        let seed=bedding.r(0,tau)
                        let dither:Float=0.007*sin(6.4*x+2*u)+bedding.r(-0.0042,0.0046)
                        let point=foot+n*(0.296+0.097*u+dither)
                        let reedTint=shade*bedding.r(0.948,1.056)*(1.0-u*0.162)
                        fit(k==0 ? .reedEaves:.reedBundle,point,east*(w/0.284*(j%2==0 ? 1:-1)),n,
                            axis*(z/0.456),reedTint,size:0.345,bounds:0.733,phase:seed,info:k==0 ? 1:0)
                    }
                }
                let first=v.count
                block(middle,east*(width+0.046-0.07*u),n*0.17,axis*(0.072*length),shade*(instanced ? V(0.823,0.815,0.804):V(repeating:1)),47)
                for index in first..<v.count {
                    let d=v[index].p.xyz-base
                    v[index].p.w=dot(d,right)
                    v[index].c.w=dot(d,forward)
                }
            }
            let count=Int(width*86)
            for k in 0...count {
                let x=Float(k)/Float(count)*width*2-width
                let fringe=0.018*sin(3.64*x)+rng.r(0.067,0.18)
                let o=low+east*x-axis*fringe+n*rng.r(0.012,0.238)
                let shade=color*rng.r(0.36,0.97)
                if !instanced {rod(o,o+axis*0.41+n*0.026,0.017,0.024,shade,0,4)}
                let top=low+east*x-axis*fringe+n*0.266
                let d=axis*rng.r(0.18,0.27)+n*rng.r(-0.021,0.015)
                let across=east*rng.r(0.012,0.028)
                if !instanced {quad(top-across,top+across,top+d+across,top+d-across,shade,0,n)}
            }
            if covered {
                for k in -3...3 {
                    let o=east*Float(k)*0.54+up*(ridge+0.526)
                    let bar=n*0.061+V(0,-0.496,sign*0.6)
                    rod(o,o+bar,0.05,0.045,timber,2,instanced ? 14:6)
                    if instanced {
                        for j in 0...5 {
                            let v=o+bar*(0.083+Float(j)*0.014)
                            rod(v,v+bar*0.011,0.054,0.054,color*(0.75+0.048*Float(j)),0,12)
                        }
                    }
                }
            }
        }
        if covered {
            box(up*(ridge+0.375),V(2*width+0.05,0.29,0.445),bark,2)
            rod(up*(ridge+0.49)-east*width,up*(ridge+0.49)+east*width,0.114,0.114,timber,2,8)
        }
    }
}
