import simd

// Only the five inherited appearance traits affect the visible coat.
// The simulation still owns its own growth, reach and temperament.
struct CompanionCoat {
    let size, length, ear, white: Float
    let tint:V
    init(cat: Bool, genes: Inheritance?) {
        let shade = genes?[0] ?? 0.5
        white = genes?[1] ?? 0.5
        size = 0.93 + 0.14*(genes?[2] ?? 0.5)
        ear = 0.31*((genes?[3] ?? 0.5)-0.5)
        length = 0.79 + 0.42*(genes?[4] ?? 0.5)
        let low = cat ? V(0.63,0.58,0.54) : V(0.35,0.43,0.58)
        let high = cat ? V(1.51,1.17,0.92) : V(1.36,1.58,1.84)
        let neutral = V(repeating:Float(1))
        let dark=low+(neutral-low)*smooth(0.08,0.49,shade)
        tint=dark+(high-dark)*smooth(0.51,0.92,shade)
    }

    func color(_ base:V, _ h:V) -> V {
        let pale=smooth(0.50,0.84,base.y)
        let cream=V(0.958,0.899,0.816)
        let blaze=smooth(0.50,0.94,white)*(1-smooth(0.007,0.027,abs(h.x)))
        let chest=smooth(-0.10,-0.002,h.z)*smooth(0.082,0.037,h.y)
        let c=base*(tint+(V(repeating:1)-tint)*pale)
        return c+(cream-c)*blaze*chest*0.98
    }
}

extension Mesh {
    func companionTail(_ cat: Bool, _ coat:CompanionCoat, _ size:Float, _ h:Float,
                       _ t:Float, _ detail:Bool, _ drive:Float, _ gait:Float) {
        let rows=detail ? 34:15, n=detail ? 16:9
        var rings=[(V,Float,Float)]()
        let swing=sin(t*2.17)*0.072+sin(gait+0.27)*0.035*drive
        for i in 0...rows {
            let u=Float(i)/Float(rows)
            let p:V
            let radius:Float
            if cat {
                let curl=0.048*sin(t*1.69+1.3)+0.016*drive
                let bend=smooth(0.62,1,u)
                let x=0.107*sin(t*1.35+3.6*u)*u
                let z = -0.293-0.20*sin(2.64*u)+curl*bend
                p=V(x,h+0.075+u*0.517-0.051*bend,z)
                radius=(0.037-0.014*u)*(1-0.88*smooth(0.93,1,u))
            } else {
                let turn:Float = 5.05*u
                let top=h+0.075+0.151*(1-cos(turn))-0.024*u
                let z = -0.295 - 0.152*sin(turn) + u*0.041
                p=V((0.082+swing)*u,top,z)
                radius=(0.058+0.009*sin(u*Float.pi))*(1-0.93*smooth(0.68,1,u))
            }
            rings.append((p*size,radius*size,radius*size))
        }
        let first=v.count
        let col=cat ? rgb(0x89796b) : rgb(0xa65c29)
        sweep(rings,col,44,n,0)
        for j in first..<v.count {
            let u=Float((j-first)/n)/Float(rows)
            let angle=Float((j-first)%n)*tau/Float(n)
            let pos=v[j].p.xyz
            let out=V(dot(v[j].n.xyz,right),v[j].n.y,dot(v[j].n.xyz,forward))
            var c=col*coat.tint
            if cat {
                let wave=cos((u*7.32*coat.length+sin(angle)*0.090)*tau)
                c*=1-0.47*smooth(-0.13,0.70,wave)-0.24*smooth(0.82,1,u)
            } else {
                let turn:Float=5.05*u
                let under = -out.y*cos(turn) - out.z*sin(turn)
                c+=(V(0.913,0.844,0.73)-c)*(0.87*smooth(0.24,0.85,under)+0.13*u)
            }
            v[j].c=F(c,u)
            v[j].p=F(pos,cos(angle)*0.79+0.37*sin(angle))
        }
        let center=start
        add(rings[rows].0,normalize(rings[rows].0-rings[rows-1].0),v.last?.c.xyz ?? col,44,0,1)
        for a in 0..<n {
            let edge=UInt32(first+rows*n)
            i += [edge+UInt32(a),edge+UInt32((a+1)%n),center]
        }
    }

    // Articulated companion tail rooted on the pelvis -> tail0..tail3 bone chain.
    // Preserves Shiba curled profile + cream underside and feline sinuous tapered tabby tail
    // on material 44, following pelvic motion and spring-damper lag without detaching.
    func companionTailRigged(_ cat: Bool, _ coat: CompanionCoat, _ pose: QuadPose, _ size: Float, _ detail: Bool,transport:Bool=false) {
        let rows = detail ? 34 : 15, n = detail ? 16 : 9
        let ctrl: [V] = [
            pose.pos[QuadBone.tail0.rawValue],
            pose.pos[QuadBone.tail1.rawValue],
            pose.pos[QuadBone.tail2.rawValue],
            pose.pos[QuadBone.tail3.rawValue],
            pose.tip[QuadBone.tail3.rawValue]
        ]
        // Evaluate smooth Catmull-Rom spline across the 5 joint control points
        func sampleSpine(_ u: Float) -> V {
            let seg = u * Float(ctrl.count - 1)
            let idx = min(ctrl.count - 2, max(0, Int(floor(seg))))
            let f = seg - Float(idx)
            let p0 = ctrl[max(0, idx - 1)]
            let p1 = ctrl[idx]
            let p2 = ctrl[min(ctrl.count - 1, idx + 1)]
            let p3 = ctrl[min(ctrl.count - 1, idx + 2)]
            let f2 = f * f, f3 = f2 * f
            return 0.5 * ((2 * p1)
                          + (-p0 + p2) * f
                          + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f2
                          + (-p0 + 3 * p1 - 3 * p2 + p3) * f3)
        }
        var rings = [(V, Float, Float)]()
        rings.reserveCapacity(rows + 1)
        for idx in 0...rows {
            let u = Float(idx) / Float(rows)
            let p: V
            let radius: Float
            if cat {
                p = sampleSpine(u)
                radius = (0.036 - 0.013 * u) * (1 - 0.88 * smooth(0.92, 1, u))
            } else {
                // Slight lateral Shiba curl signature along upper half of the tail
                let curlSide = pose.rot[QuadBone.tail1.rawValue] * east * (0.058 * u * u)
                p = sampleSpine(u) + curlSide
                radius = (0.056 + 0.009 * sin(u * Float.pi)) * (1 - 0.93 * smooth(0.68, 1, u))
            }
            rings.append((p * size, radius * size, radius * size))
        }
        let first = v.count
        let col = cat ? rgb(0x89796b) : rgb(0xa65c29)
        sweep(rings, col, 44, n, 0,transport:transport ? pose.rot[QuadBone.tail0.rawValue]*east:nil)
        for j in first..<v.count {
            let u = Float((j - first) / n) / Float(rows)
            let angle = Float((j - first) % n) * tau / Float(n)
            let pos = v[j].p.xyz
            let out = V(dot(v[j].n.xyz, right), v[j].n.y, dot(v[j].n.xyz, forward))
            var c = col * coat.tint
            if cat {
                let wave = cos((u * 7.32 * coat.length + sin(angle) * 0.090) * tau)
                c *= 1 - 0.47 * smooth(-0.13, 0.70, wave) - 0.24 * smooth(0.82, 1, u)
            } else {
                let turn: Float = 5.05 * u
                let under = -out.y * cos(turn) - out.z * sin(turn)
                c += (V(0.913, 0.844, 0.73) - c) * (0.87 * smooth(0.24, 0.85, under) + 0.13 * u)
            }
            v[j].c = F(c, u)
            v[j].p = F(pos, cos(angle) * 0.79 + 0.37 * sin(angle))
        }
        let center = start
        add(rings[rows].0, normalize(rings[rows].0 - rings[rows - 1].0), v.last?.c.xyz ?? col, 44, 0, 1)
        for a in 0..<n {
            let edge = UInt32(first + rows * n)
            i += [edge + UInt32(a), edge + UInt32((a + 1) % n), center]
        }
    }
}
