import Foundation
import simd

// Repeating components of a modern building. Module coordinates face +Z.
// Looking along the wall shows the reveal, gasket, double sash and drip
// edge. Glass composites only after the room behind it has been drawn.
extension Mesh {
    // Extrude a rounded rectangular profile along the first axis. Positions
    // and directions need no lookup and are shared by every occurrence.
    func extrusion(_ o:V,_ a:V,_ b:V,_ c:V,_ radius:Float,_ col:V,_ material:Float,_ steps:Int) {
        if steps==0 {block(o,a,b,c,col,material);return}
        let along=normalize(a),w=length(b),h=length(c)
        let x=b/w,y=c/h,r=min(radius,min(w,h)*0.996)
        let sides=UInt32(4*(steps+1))
        let head=start
        for j in 0..<4 {
            let corner=Float(j)+0.5
            let d=x*((w-r)*(cos(corner*1.570796)>0 ? 1:-1))+y*((h-r)*(sin(corner*1.570796)>0 ? 1:-1))
            for k in 0...steps {
                let angle=(Float(j)+Float(k)/Float(steps))*1.57079633
                let n=x*cos(angle)+y*sin(angle)
                let p=o+d+n*r
                add(p-a,n,col,material)
                add(p+a,n,col,material)
            }
        }
        for j in 0..<sides {
            let k=head+j*2,l=head+2*((j+1)%sides)
            face(k,k+1,l+1,l)
        }
        if steps>=1 {
            for side in 0...1 {
                let first=start
                for j in 0..<sides {
                    let p=v[Int(head+2*j)+side].p.xyz-base
                    let local=V(dot(p,right),p.y,dot(p,forward))
                    add(local,side==0 ? -along:along,col,material)
                }
                for j in 1..<(sides-1) {i += [first,first+j,first+j+1]}
            }
        }
    }

    func windowUnit(_ level:Int,_ blinds:Bool) {
        let metal=rgb(0x556065),silver=rgb(0x9ca1a0),seal=rgb(0x272e2f)
        let fidelity=[0,1,3,6][level]
        if level==0 {
            box(V(0,-0.78,0),V(1.173,0.066,0.235),silver,63)
            box(V(0,0,-0.093),V(0.053,1.55,0.048),metal,63)
            return
        }
        for sign:Float in [-1,1] {
            let upright=V(0.535*sign,0,-0.091)
            let crossbar=V(0,0.758*sign,-0.092)
            extrusion(upright,up*0.794,east*0.034,south*0.085,0.007,metal,63,fidelity)
            extrusion(crossbar,east*0.575,up*0.042,south*0.087,0.006,metal,63,fidelity)
            if level>=2 {
                extrusion(upright-east*(0.029*sign),up*0.714,east*0.012,south*0.047,0.004,seal,63,fidelity)
                extrusion(crossbar-up*(0.038*sign),east*0.501,up*0.011,south*0.037,0.004,seal,63,fidelity)
                extrusion(upright+south*0.091,up*0.721,east*0.022,south*0.012,0.006,silver,63,fidelity)
                extrusion(crossbar+south*0.087,east*0.512,up*0.024,south*0.01,0.003,silver,63,fidelity)
            }
            if level==3 {
                // Pair of sliding tracks, spring catches and latch.
                for i in 0...2 {
                    let h=V(0,sign*0.722,-0.09+0.035*Float(i))
                    extrusion(h,east*0.49,up*0.012,south*0.006,0.003,metal,63,fidelity)
                }
                for s:Float in [-1,1] {
                    let point=V(sign*0.53,0.674*s,-0.019)
                    rod(point,point+south*0.035,0.007,0.007,silver,63,12)
                }
            }
        }
        for x:Float in [-0.018,0.018] {
            let p=V(x,0,x<0 ? -0.047:-0.085)
            extrusion(p,up*0.723,east*0.015,south*0.035,0.006,metal,63,fidelity)
            if level>=2 {extrusion(p+south*0.037,up*0.72,east*0.01,south*0.005,0.002,silver,63,fidelity)}
        }
        extrusion(V(0,-0.808,-0.024),east*0.589,up*0.024,south*0.147,0.009,silver,63,fidelity)
        if level>=2 {
            extrusion(V(0,-0.833,0.12),east*0.591,up*0.021,south*0.006,0.003,metal,63,fidelity)
            extrusion(V(0,0.782,0.024),east*0.584,up*0.019,south*0.071,0.005,silver,63,fidelity)
        }
        if blinds {
            // Open external louvres, in front of the sealed window.
            let count=level>1 ? 11:6
            let pitch:Float=0.474/Float(count)
            for i in 0..<count {
                let center=V(0,0.712-Float(i)*pitch,0.022)
                let transverse=normalize(V(0,1,0.49))
                let depth=normalize(V(0,-0.49,1))
                let c=rgb(0xb4b8af)*(1-0.013*Float(i))
                extrusion(center,east*0.508,transverse*0.004,depth*(0.63*pitch),0.0027,c,63,fidelity)
            }
            for s:Float in [-1,1] {
                rod(V(s*0.474,0.249,0.047),V(s*0.474,0.741,0.047),0.005,0.005,metal,63,6)
            }
        } else if level>=2 {
            extrusion(V(0,0.389,-0.03),east*0.508,up*0.017,south*0.032,0.004,metal,63,fidelity)
        }
    }

    func balconyUnit(_ level:Int) {
        let color=rgb(0x545e60),light=rgb(0xacb3b0)
        let s=[0,1,2,4][level]
        extrusion(up*1.073,east*0.538,up*0.027,south*0.034,0.013,light,63,s)
        extrusion(up*0.092,east*0.538,up*0.024,south*0.031,0.008,color,63,s)
        let post=V(-0.531,0.52,0)
        extrusion(post,up*0.54,east*0.024,south*0.034,0.007,color,63,s)
        for j in 1...9 {
            let p=V(Float(j)*0.1062-0.531,0.58,0)
            if level==0 {quad(p-up*0.48-east*0.012,p-up*0.48+east*0.012,
                              p+up*0.48+east*0.012,p+up*0.48-east*0.012,color,63,south)}
            else {extrusion(p,up*0.469,east*0.009,south*0.019,0.006,color,63,s)}
        }
        if level>0 {
            box(post-up*0.509,V(0.104,0.036,0.12),color,63)
            for u:Float in [-1,1] {
                let p=post+V(u*0.031,-0.495,0.039)
                rod(p,p+up*0.009,0.01,0.01,light,63,6)
            }
        }
    }
    func modernRooms(_ use:Use,_ floors:Int,_ tone:V,_ plot:Int,_ rng:inout RNG) {
        let height=Float(floors)*2.85
        let cool=rgb(0x465251),metal=rgb(0x899393)
        // Keep the path and top of each storey fixed, including save replays.
        var flats=RNG(seed:UInt64(12587+223*plot))
        let decks=(plot%3==0 && use == .tower) || use == .flat
        var options=RNG(seed:UInt64(plot+18872))
        for f in 0..<floors {
            let y=Float(f)*2.85
            let dwelling:Piece=use == .mill ? .workroom:f==0 ? .lobby:flats.r()>0.43 ? .suite:.sitting
            let flip:Float=flats.r()<0.5 ? 1 : -1
            let furnish=rgb([0xfff6e9,0xf9f4ff,0xf3ffeb,0xffead8][(plot+f)%4])
            let household=f==0 ? Float(0.229):flats.r()
            fit(dwelling,up*y,east*flip,up,south,furnish,size:0.744,bounds:4.731,phase:household,
                offset:use == .mill ? 2:f==0 ? 1:dwelling == .sitting ? 3:0)
            box(up*(y+2.78),V(6.52,0.19,5.62),tone*0.86,64)
            box(up*(y+2.655),V(6.385,0.061,5.462),cool,63)
            for s:Float in [-1,1] {
                for side in [false,true] {
                    let axis=side ? east*s:south*s
                    let x=cross(up,axis)
                    let a:Float=side ? 2.71:3.17
                    let b:Float=side ? 3.17:2.71
                    let pitch:Float=side ? 1.01:1.21
                    let limit:Float=side ? 0.914:plot%2==0 ? 1.118:0.862
                    let tall:Float=side ? (plot%2==0 ? 1.51:2.08):(plot%3==0 ? 1.48:1.986)
                    let entry=f==0 && !side && s>0
                    let balcony=decks && !side && s>0 && f>0
                    func wall(_ from:Float,_ to:Float,_ low:Float,_ high:Float) {
                        if high-low<0.006 || to-from<0.006 {return}
                        let c=axis*(b-0.129)+x*((to+from)/2)+up*(y+(low+high)/2)
                        block(c,x*((to-from)*0.5),up*((high-low)/2),axis*0.13,tone,64)
                    }
                    for k in -2...2 {
                        let j=Float(k)
                        let origin=x*(pitch*j)+axis*b+up*y
                        let door=k==0 && entry
                        let slider=k%2==0 && balcony
                        let beside=entry && abs(k)==1
                        let span=door || slider ? 1.14:beside ? 0.78:limit
                        let h:Float=door ? 2.306:slider ? 2.202:tall
                        let low:Float=door ? 0.127:slider ? 0.211:1.46-h*0.5
                        let high=low+h
                        let left=k == -2 ? -a:pitch*(j-0.5)
                        let right=k==2 ? a:pitch*(j+0.5)
                        let aa=pitch*j-span*0.5
                        let bb=pitch*j+span*0.5
                        wall(left,aa,0,2.673)
                        wall(bb,right,0,2.673)
                        wall(aa,bb,0,low)
                        wall(aa,bb,high,2.673)
                        let seed=options.r()
                        let louvre=seed>0.67 && !door
                        let glass=rgb([0x415969,0x465756,0x36485b][plot%3])*options.r(0.86,1.14)
                        let point=origin+up*(low+h/2)
                        fit(louvre ? .blindBay:.windowBay,point,x*(span/1.118),up*(h/1.594),axis,glass,
                            size:h,bounds:1.491,phase:seed,offset:j,info:household)
                        fit(.pane,point,x*(span/1.118),up*(h/1.594),axis,glass,
                            size:h,bounds:1.491,phase:seed,offset:j,info:household)
                        if f>0 && !louvre && use != .mill && seed>0.185 {
                            let textile=rgb([0xfbf0d2,0xa7b6aa,0xb77057,0xc9b09a][(plot+f+(s<0 ? 0:1))%4])
                            let drawn=seed>0.517 && (k != 0 || side)
                            fit(drawn ? .curtain:.drape,point,x*(span/1.118),up*(h/1.594),axis,textile,
                                size:span*0.341,bounds:1.491,phase:household)
                        }
                        if door {entryway(origin,tone)}
                    }
                }
                for _ in 0..<5 {_=rng.r()}
            }
            if decks && f>0 {
                let center=V(0,y+0.111,3.122)
                for j in 0..<6 {
                    let x=Float(j)*1.06-2.65
                    let p=V(x,y+0.014,3.215)
                    box(p,V(1.052,0.023,0.743),timber,2)
                    if j%2==1 {
                        rod(p-up*0.033,p,0.052,0.052,cool,63)
                        rod(p-up*0.041,p-up*0.032,0.039,0.039,rgb(0xffeba6),6)
                    }
                }
                box(center,V(6.54,0.176,0.961),tone*1.07,64)
                box(center+V(0,-0.088,0.396),V(6.55,0.041,0.161),metal,63)
                for j in 0..<6 {
                    let q=center+V((Float(j)-2.5)*1.062,0.083,0.391)
                    fit(.balustrade,q,east,up,south,V(repeating:1),size:1.12,bounds:1.244)
                }
                for sign:Float in [-1,1] {
                    let q=center+V(sign*3.186,0.083,-0.016)
                    fit(.balustrade,q,south*0.769,up,east*sign,V(repeating:1),size:0.89,bounds:1.205)
                    box(q+V(0,0.526,0.404),V(0.052,1.06,0.066),cool,63)
                }
                if f%3 != 2 {
                    let side:Float=f%2==0 ? -1:1
                    for k in 0...1 {
                        let a=V(side*(2.853-Float(k)*0.414),y+0.19,3.083)
                        let h=options.r(0.22,0.36)
                        rod(a,a+up*h,0.129,0.18,rgb(0xa36947),64,10)
                        rod(a+up*h,a+up*(h+0.045),0.187,0.187,rgb(0xbd8865),64,12)
                        foliage(a+up*(h+0.143),V(0.297,0.401,0.309),rgb(0x6d803e),9,&options,depth:0.19)
                    }
                }
            }
        }
        // A continuous drainage stack and brackets down each gable.
        for s:Float in [-1,1] {
            let p=V(s*3.252,0,-2.53)
            rod(p,p+up*(height+0.22),0.061,0.061,metal,63,12)
            for j in 0..<floors {
                let o=p+up*(Float(j)*2.85+0.588)
                rod(o,o+up*0.062,0.071,0.071,cool,63,12)
                box(o-east*(0.09*s),V(0.19,0.059,0.051),cool,63)
            }
        }
    }
    private func entryway(_ p:V,_ tone:V) {
        let black=rgb(0x363637),trim=rgb(0xa5a291)
        // Granite landing. Keep the projecting parts out of the lane.
        for k in -3...3 {
            let width:Float=0.908
            let o=p+V(Float(k)*(width+0.008),-0.016,0.361)
            box(o,V(width,0.084,0.731),rgb(0x868381),64)
        }
        var plants=RNG(seed:UInt64(abs(base.x*171+base.z*77)))
        for sign:Float in [-1,1] {
            let bed=p+V(sign*2.209,0.161,0.357)
            box(bed,V(1.276,0.29,0.433),rgb(0x766659),64)
            box(bed+up*0.148,V(1.304,0.044,0.454),rgb(0x9a8c77),64)
            box(bed+up*0.167,V(1.238,0.024,0.381),bark,2)
            for j in 0...4 {
                let o=bed+V((Float(j)-2)*0.214,plants.r(0.187,0.331),plants.r(-0.1,0.087))
                let leaves=rgb(j%2==0 ? 0x64803e:0x879943)
                foliage(o,V(0.277,0.194,0.221),leaves,18,&plants,depth:0.253)
            }
        }
        box(p+V(0,0.041,0.586),V(2.23,0.077,0.45),tone,64)
        box(p+V(0,0.065,0.144),V(2.071,0.136,0.47),tone,64)
        box(p+V(0,0.142,0.174),V(1.053,0.017,0.365),black)
        box(p+V(0,2.51,0.36),V(2.078,0.131,0.892),black,63)
        box(p+V(0,2.433,0.36),V(1.891,0.028,0.82),timber,2)
        for s:Float in [-1,1] {
            let low=p+V(0.116*s,0.904,-0.052)
            let handle=low+south*0.139
            rod(handle,handle+up*0.491,0.018,0.018,trim,63,13)
            for y:Float in [0.023,0.466] {rod(low+up*y,handle+up*y,0.012,0.012,trim,63,9)}
            let o=p+V(s*0.687,2.391,0.568)
            rod(o,o+up*0.053,0.072,0.072,black,63)
            rod(o-up*0.007,o,0.058,0.058,rgb(0xffdea4),6)
        }
        // Recessed timber jambs, grooves under the handrail and brass caps.
        for side:Float in [-1,1] {
            for j in 0...3 {
                let q=p+V(side*(0.624+Float(j)*0.051),1.243,0.043)
                extrusion(q,up*1.197,east*0.021,south*0.058,0.003,timber*1.27,2,2)
            }
            let post=p+V(side*0.932,1.206,0.631)
            extrusion(post,up*1.217,east*0.041,south*0.039,0.007,timber,2,3)
            box(post-up*1.058,V(0.094,0.261,0.096),trim,63)
        }
        box(p+V(0.707,1.303,0.133),V(0.134,0.256,0.068),black,63)
        box(p+V(0.707,1.329,0.168),V(0.105,0.116,0.006),trim,63)
        rod(p+V(0.707,1.233,0.172),p+V(0.707,1.233,0.187),0.022,0.022,trim,63)
    }

    // Compressor housing, fan, slats and cage. Body centre is the anchor.
    func outdoorUnit(_ level:Int) {
        let dark=rgb(0x343a38),shell=rgb(0xb2b4a8),metal=rgb(0x858f8e)
        let steps=[0,1,2,4][level]
        let facets=[9,16,32,62][level]
        extrusion(.zero,east*0.39,up*0.18,south*0.353,0.021,shell,64,steps)
        let foot=up*0.181
        rod(foot,foot+up*0.009,0.288,0.286,dark,63,facets)
        if level==0 {return}
        for side:Float in [-1,1] {
            let front=south*(0.35*side)
            box(front,V(0.531,0.29,0.012),dark,63)
            for k in -6...6 {
                let p=front+V(0,Float(k)*0.022,side*0.009)
                extrusion(p,east*0.263,up*0.004,south*0.012,0.0023,metal,63,max(0,steps-2))
            }
            box(V(side*0.26,-0.189,0),V(0.097,0.055,0.747),dark,63)
        }
        let hub=up*0.212
        for j in 0..<6 {
            let a=tau*Float(j)/6
            let d=dir(a),x=cross(up,d)
            for k in 0...5 {
                let u=Float(k)*0.2
                let c=hub+d*(0.056+0.21*u)+x*(0.081*u*u)
                let width=x*(0.023+0.056*u)+up*(0.01-0.007*u)
                let i=start
                for sign:Float in [-1,1] {add(c+width*sign,normalize(up-x*0.3),metal*0.78,63)}
                if k>0 {face(i-2,i-1,i+1,i)}
            }
        }
        rod(hub-up*0.025,hub+up*0.018,0.069,0.061,metal,63,facets)
        let rings=level==3 ? 9:level==2 ? 5:2
        let sides=level==3 ? 42:level==2 ? 19:12
        for ring in 1...rings {
            let o=up*(0.259-Float(ring)*0.0005)
            let r=0.049+Float(ring)*0.239/Float(rings)
            for j in 0..<sides {
                let a=dir(tau*Float(j)/Float(sides)),b=dir(tau*Float(j+1)/Float(sides))
                rod(o+a*r,o+b*r,0.0037,0.0037,metal,63,level==3 ? 6:3)
            }
        }
        for j in 0..<8 {rod(up*0.249,up*0.247+dir(tau*Float(j)/8)*0.309,0.005,0.005,metal,63,5)}
    }
    func waterTank(_ level:Int) {
        let metal=rgb(0x94958c),trim=rgb(0x55605e),top=up*2.03
        let n=[12,25,49,86][level]
        rod(.zero,top,0.804,0.792,metal,63,n)
        for i in 0...6 {
            let p=up*(Float(i)*0.309+0.069)
            rod(p,p+up*0.047,0.83,0.828,trim,63,n)
            if level>=2 {rod(p+up*0.039,p+up*0.051,0.833,0.832,metal,63,n)}
        }
        rod(top,top+up*0.193,0.816,0.205,metal,63,n)
        rod(top+up*0.175,top+up*0.256,0.243,0.243,trim,63,n)
        if level>0 {
            for x:Float in [-0.178,0.178] {
                let p=V(x,0,0.975)
                rod(p-up*0.151,p+up*2.441,0.023,0.023,metal,63,10)
                for y:Float in [0.219,1.865] {rod(p+up*y,p+up*y-south*0.218,0.029,0.029,trim,63,9)}
            }
            for j in 0..<10 {
                let p=V(0,0.011+Float(j)*0.238,0.975)
                rod(p-east*0.178,p+east*0.178,0.018,0.018,metal,63,9)
            }
        }
    }

}
