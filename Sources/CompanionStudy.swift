import MetalKit

// Neutral anatomy plates. No user archive, windows, notification requests or
// changes to the simulation. Compare the same pose, light and lens in both builds.
func companionStudy(_ renderer: Renderer) throws {
    let args = CommandLine.arguments
    if args.contains("--family") { return try companionFamily(renderer) }
    if args.contains("--sweep") { return reachSweep() }
    if args.contains("--contact") { return try sipStudy(renderer) }
    let movieWanted = args.contains("--turn")
    let p = P(6.3, 0.04)
    var scene = Archive().world
    for (species, name) in [(1, "dog"), (2, "cat")] {
        let pet = Person(species: species, p: p, goal: p)
        scene.people = [pet]
        let z: Float = species == 1 ? 0.439 : 0.431
        let head = scene.footing(p) + V(0, species == 1 ? 0.616 : 0.509, z) * pet.animalScale(0)
        let lens: Float = species == 1 ? 0.365 : 0.277
        let body = scene.footing(p) + V(0, species == 1 ? 0.32 : 0.244, 0)
        let distance: Float = species == 1 ? 1.18 : 0.87
        func pose(_ angle: Float, _ pitch: Float = 0.025, _ far: Float = 0) -> Camera {
            Camera(center: head + (body-head)*far, yaw: angle, pitch: pitch, radius: lens + (distance-lens)*far)
        }
        if args.contains("--cost") {
            renderer.camera = pose(0.46)
            try pictureCost(renderer, scene, name + "-head")
            renderer.camera = pose(1.04, 0.14, 1)
            try pictureCost(renderer, scene, name + "-side")
            continue
        }
        renderer.studySunHour = 9.45
        scene.tick = 0
        scene.rain = false
        renderer.fraction = 1
        if movieWanted {
            try movie(renderer, name + "-turn", 195) { k in
                let u = Float(k) / 194
                let far = smooth(0.54, 1, u)
                renderer.camera = pose(-0.55 + 1.72*smooth(0, 1, u), 0.085+0.06*far, far)
                scene.tick = k/3
                renderer.fraction = 1 + Float(k%3)/3
                return scene
            }
        } else {
            let plates: [(String, Camera)] = [
                ("front",pose(0)), ("turn",pose(0.72)), ("profile",pose(1.46)),
                ("coat",pose(1.19,0.12,1))]
            for (label, camera) in plates {
                renderer.camera = camera
                try capture(renderer, scene, name+"-"+label+".png", 1440, 900)
            }
            if !args.contains("--quick") {
                renderer.camera = pose(-0.37,0.065,0.13)
                renderer.studySunHour = 17.7
                try capture(renderer,scene,name+"-sunset.png",1440,900)
                scene.rain = true
                renderer.studySunHour = 11
                try capture(renderer,scene,name+"-rain.png",1440,900)
            }
        }
    }
}

// Serialize submissions. Individual GPU elapsed times, CPU encoding time
// and wall time are distinct measurements. This does not measure presentation.
func pictureCost(_ renderer: Renderer, _ world: World, _ label: String) throws {
    let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                       width:3840, height:2160, mipmapped:false)
    desc.storageMode = .private
    desc.usage = [.renderTarget, .shaderRead]
    let target = Study.value(renderer.device.makeTexture(descriptor:desc))
    var gpu = [Double](), cpu = [Double](), wall = [Double]()
    let start = renderer.camera
    let frames = CommandLine.arguments.contains("--quick") ? 30 : 120
    for k in -12..<frames {
        try autoreleasepool {
            renderer.camera.yaw = start.yaw + 0.07*sin(Float(k)*0.018)
            renderer.fraction = Float((k+12)%6)/6
            var w = world
            w.tick += (k+12)/6
            let begin = CACurrentMediaTime()
            let cmd = renderer.draw(w, target)
            let encoded = CACurrentMediaTime()
            cmd.commit()
            cmd.waitUntilCompleted()
            let done = CACurrentMediaTime()
            if let error = cmd.error { throw error }
            if k >= 0 {
                Study.require(cmd.gpuEndTime > cmd.gpuStartTime)
                cpu.append((encoded - begin)*1000)
                gpu.append((cmd.gpuEndTime - cmd.gpuStartTime)*1000)
                wall.append((done - begin)*1000)
            }
        }
    }
    renderer.camera = start
    func summary(_ times: [Double]) -> String {
        let values = times.sorted()
        return [0.5,0.95,0.99].map { q in
            String(format: "%.3f", values[Int(ceil(q*Double(values.count)))-1])
        }.joined(separator:"/")
    }
    print(label, "4k", frames, "p50/95/99 ms", "encode", summary(cpu), "GPU", summary(gpu), "wall", summary(wall))
}

// Compare the geometry of the actual animal to the simulated water surface.
// All positions are in world metres. Verify the *mesh*, not the IK target.
private struct MuzzleMeasurement {
    var nose=Float.infinity, tongue=Float.infinity, reach=Float.infinity
    var lowestCoat=Float.infinity, rim=Float.infinity
    init(_ mesh:Mesh, _ bowl:V, _ verify:Bool) {
        if verify {
            Study.require(!mesh.i.isEmpty && mesh.i.count%3==0)
            Study.require(mesh.i.allSatisfy{Int($0)<mesh.v.count})
            for j in stride(from:0,to:mesh.i.count,by:3) {
                let m=mesh.v[Int(mesh.i[j])].n.w.rounded()
                for k in 1...2 {
                    Study.require(mesh.v[Int(mesh.i[j+k])].n.w.rounded()==m,"mixed triangle")
                }
            }
        }
        for v in mesh.v {
            if verify {
                for q in [v.p,v.n,v.c] {
                    Study.require(q.x.isFinite && q.y.isFinite && q.z.isFinite && q.w.isFinite,
                                  "nonfinite companion vertex")
                }
            }
            let p = v.p.xyz - bowl
            let radial = length(P(p.x,p.z))
            switch v.n.w.rounded() {
            case 22:
                if p.y < tongue {tongue=p.y;reach=radial}
            case 43: nose=min(nose,p.y)
            case 39,40:
                if radial<0.158 { lowestCoat=min(lowestCoat,p.y) }
                else if radial<0.172 { rim=min(rim,p.y-0.012) }
            default: break
            }
        }
    }
}

private func sipStudy(_ renderer: Renderer) throws {
    let film = CommandLine.arguments.contains("--turn")
    var baseline=Archive()
    for _ in 0..<488 {baseline.forward()}
    for (id,name) in [("pet:4","cat"),("pet:5","dog")] {
        var a=baseline
        func index(_ w:World) -> Int { Study.value(w.people.firstIndex{$0.actorKey==id}) }
        let p=a.world.people[index(a.world)].p
        let bowl=Study.value(a.inject(2,p,request:"rim",recipient:id),"cannot place bowl")
        var samples=[a.world]
        for _ in 1...53 {a.forward(); samples.append(a.world)}
        let sip=Study.value(a.world.sips?.first{$0.actor==id && $0.request=="rim" && $0.selected==true})
        let when=sip.tick-baseline.world.tick
        Study.require(samples.indices.contains(when))
        let at=samples[when]
        let pos=index(at), subject=at.people[pos]
        Study.require(subject.atCup?.hold==7 && subject.pace==0 && sip.before>sip.after)
        let water=at.footing(bowl)+up*0.075
        var minNose=Float.infinity,minTongue=Float.infinity,maxTongue = -Float.infinity
        var minCoat=Float.infinity, submerged=0, seen=0
        for step in samples.indices {
            let w=samples[step], person=w.people[index(w)]
            guard let visit=person.atCup, visit.hold>=7, (visit.leaving ?? 0)==0 else { continue }
            let mesh=Mesh()
            mesh.pose(w.footing(person.p),person.heading)
            mesh.companion(person,index(w),w,1,true)
            let measured=MuzzleMeasurement(mesh,water,step==when)
            minNose=min(minNose,measured.nose)
            minTongue=min(minTongue,measured.tongue)
            maxTongue=max(maxTongue,measured.tongue)
            minCoat=min(minCoat,measured.lowestCoat)
            seen+=1
            if measured.tongue<=0 {submerged+=1}
            if step==when {
                print(id, w.tick, "first sip, mm", "lowest nose", measured.nose*1000,
                      "tongue", measured.tongue*1000, "radial", measured.reach*1000,
                      "chin", measured.lowestCoat*1000)
                Study.require(measured.tongue<0 && measured.reach<0.128 && measured.nose>0,
                              "muzzle misses bowl")
            }
        }
        print(id, "swallows",seen,"tongue at or below water",submerged,
              "tongue range mm",minTongue*1000,maxTongue*1000,
              "lowest coat/nose mm",minCoat*1000,minNose*1000)
        Study.require(minNose>0 && minCoat>0 && minTongue > -0.007 && maxTongue>0 && maxTongue.isFinite)
        let data=try PropertyListEncoder().encode(a)
        var loaded=try PropertyListDecoder().decode(Archive.self,from:data)
        loaded.snapshots=[]
        let encoder=JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let expected=try encoder.encode(a.world)
        let observed=try encoder.encode(loaded.past(a.world.tick).world)
        Study.require(expected==observed,"fresh replay disagrees")
        print(id, "thirst",sip.before,"to",sip.after,"saved and replayed",a.world.tick)
        let scale=subject.animalScale(at.tick)
        let focus=water-dir(subject.heading)*(0.095+0.13*scale)+up*(0.105*scale)
        let yaw=subject.heading
        renderer.fraction=1
        func lens(_ angle:Float,_ near:Float=1) -> Camera {
            let r=Float(0.76)*scale
            return Camera(center:focus-dir(yaw)*0.135*(1-near)+up*(1-near)*0.084,
                          yaw:yaw+angle,pitch:0.14+0.12*(1-near),
                          radius:r+(1-near)*0.60)
        }
        let side:Float = name=="cat" ? -1 : 1
        if film {
            renderer.camera=lens(side*1.27,0.48)
            try movie(renderer,name+"-drink",150) { k in
                let s=k/3+1, f=Float(k%3)/3
                renderer.fraction=f
                let relative=Float(k-3*when)/3
                let near=smooth(-12,0,relative)*(1-smooth(Float(seen)-3,Float(seen)+9,relative))
                renderer.camera=lens(side*1.27,near*0.72)
                return samples[s].interpolated(from:samples[s-1],f)
            }
        } else {
            for (label,angle) in [("sip",side*1.27),("other",-side*1.22),("paws",side*1.43)] {
                renderer.camera=lens(angle,label=="paws" ? 0:1)
                try capture(renderer,at,name+"-"+label+".png",1440,900)
            }
        }
    }
}

// Use the first pair and child recorded by normal births for each species.
// Reposition the actual three subjects only for the comparison photographs.
private func companionFamily(_ r:Renderer) throws {
    var w=World(seed:81)
    var photographed=Set<Int>()
    for k in 1...24000 {
        w.step()
        if k%20 != 0 { continue }
        for child in w.people where child.species>0 && !photographed.contains(child.species) {
            guard let pet=child.pet, pet.mother>0, pet.father>0, let traits=pet.genes,
                  let mother=w.people.first(where:{$0.pet?.id==pet.mother}),
                  let father=w.people.first(where:{$0.pet?.id==pet.father}),
                  let dam=mother.pet?.genes, let sire=father.pet?.genes else { continue }
            var matched=0
            for j in 0..<8 {
                for (parent,index) in [(dam,2*j),(sire,2*j+1)] {
                    let allele=traits.genes[index]
                    if allele==parent.genes[j*2] || allele==parent.genes[j*2+1] {matched+=1}
                }
            }
            Study.require(matched==16 || traits.mutated)
            let dog=child.species==1
            let kind=dog ? "dog":"cat"
            print(kind,k,"child",pet.id,"parents",pet.mother,pet.father,"matches",matched,
                  "mutated",traits.mutated)
            r.studySunHour=9.45
            r.fraction=1
            let p=P(6.3,0.04)
            // Match framing in a neutral village. No alterations to genotype,
            // generation, growth or the original world.
            for (role,a) in [("mother",mother),("father",father),("young",child)] {
                var study=Archive().world
                var b=a
                b.p=p;b.goal=p;b.heading=0;b.gait=0;b.pace=0
                b.atCup=nil;b.intent="散歩"
                study.tick=k
                study.people=[b]
                let scale=b.animalScale(k)
                let dna=Study.value(b.pet?.genes)
                let coat=CompanionCoat(cat:!dog,genes:dna)
                let actual=scale*coat.size
                print(kind,role,"scale",actual,"appearance",(0..<5).map{dna[$0]})
                let skull=V(0,dog ? 0.604:0.497,0.416)
                r.camera=Camera(center:study.footing(p)+skull*actual,yaw:0.54,pitch:0.04,radius:0.59*actual)
                try capture(r,study,kind+"-"+role+".png",1280,900)
            }
            photographed.insert(child.species)
        }
        if photographed.count==2 {break}
    }
    Study.require(photographed.count==2,"no suitable family by tick 24000")
}

private func reachSweep() {
    var rng=RNG(seed:84)
    for species in [1,2] {
        var lowest=Float.infinity, wet=Float.infinity, high = -Float.infinity
        var lowestCoat=Float.infinity,furthest:Float=0
        var rim=Float.infinity
        var cases=0
        // Deliberately include extreme inheritance, pavement offsets and the
        // youngest eligible animal at both levels of detail.
        for allele:Float in [0,0.5,1] {
            var genes=Inheritance(&rng)
            genes.genes=Array(repeating:allele,count:16)
            for size:Float in [0.351,0.464,species==1 ? 0.72:0.56] {
                for height:Float in [0.021,0.075,0.130] {
                    for detailed in [true,false] {
                        for t:Float in [0.14,0.96,1.79,3.90] {
                            let m=Mesh()
                            let contact:Float = species==1 ? 0.62 : 0.55
                            let base=V(6.3,floorY(P(6.3,0.04)),0.04)
                            m.pose(base)
                            m.mammal(species==1 ? "dog":"cat",size,0,0,1,t,detailed,height,
                                     lap:1,identity:12,genes:genes)
                            let bowl=base+V(0,height,contact*size+0.095)
                            let d=MuzzleMeasurement(m,bowl,t==0.14)
                            lowest=min(lowest,d.nose)
                            wet=min(wet,d.tongue); high=max(high,d.tongue)
                            furthest=max(furthest,d.reach)
                            lowestCoat=min(lowestCoat,d.lowestCoat)
                            rim=min(rim,d.rim)
                            cases+=1
                        }
                    }
                }
            }
        }
        print("sweep",species,cases,"lowest nose/coat mm",lowest*1000,lowestCoat*1000,
              "rim gap mm",rim*1000,"tongue min/max mm",wet*1000,high*1000,"max radius mm",furthest*1000)
        Study.require(lowest>0 && lowestCoat>0 && rim>0 && wet > -0.007 && high<0 && furthest<0.128)
    }
}
