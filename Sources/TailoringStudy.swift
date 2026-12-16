import MetalKit
import simd

// The pair and dialogue are deterministic. For inspection only, place the
// speaking resident at the same point on the road, facing the other resident
// just beyond the camera. None of these frames enters a player's archive.
func tailoringStudy(_ renderer:Renderer) throws {
    var village=Archive(seed:13)
    while village.world.tick<2545 {village.forward()}
    let request=Study.value(village.world.invitation(ahead:18),"no invitation in clothing fixture")
    while village.world.tick<2563 {village.forward()}
    let answer=Answer(ask:true,agree:true,request:"夕方、一緒に散歩しない？",
        reply:"うん、いいよ。じゃあ、18時に橋で会おうね。",proposed:3400,confirmed:true)
    Study.require(village.resolve(request,answer))
    for tilt:Float in [0,0.45,1] {
        let mesh=Mesh()
        mesh.teaCup(.zero,tilt,0.8)
        Study.require(mesh.v.allSatisfy{length_squared($0.n).isFinite})
        // The cup has two closed flat bases with opposite normals.
        let axis=normalize(V(0,1,-0.70*tilt))
        func cap(_ height:Float,_ normal:V) -> Bool {
            mesh.v.contains {length_squared($0.p.xyz-axis*height)<1e-10 && dot($0.n.xyz,normal)>0.99}
        }
        Study.require(cap(-0.045,-axis) && cap(-0.039,axis))
    }
    var frames=[World]()
    for _ in 0...72 {
        frames.append(village.world)
        village.forward()
    }
    let locale=P(7,0)
    func sample(_ i:Int,_ mode:Int,_ age:Int=28)->World {
        Study.require(i>=0 && frames.indices.contains(i/3),"missing pose frame")
        var w=frames[i/3]
        let focus=mode%2==0 ? request.receiver:request.helper
        var a=Study.value(w.people.first{$0.identity==focus},"missing speaker")
        var b=Study.value(w.people.first{$0.identity==request.receiver+request.helper-focus},"missing listener")
        Study.require(w.lineage?.members.indices.contains(focus)==true,"unknown resident")
        w.lineage?.members[focus].born=2563-yearTicks*age
        a.p=locale;a.heading=0;a.pace=0;a.gait=0
        b.p=locale+P(0.14,3.2);b.heading=Float.pi
        if mode>=2 {
            w.council=nil
            a.intent="歩く"
            a.gait=Float(i)*0.205;a.pace=1.04
        }
        w.people=[a,b]
        return w
    }
    func camera(_ w:World,_ fraction:Float,_ yaw:Float,_ radius:Float,_ h:Float) {
        renderer.fraction=fraction
        renderer.camera=Camera(center:w.footing(locale)+V(0,h,0.08),yaw:yaw,pitch:0.075,radius:radius)
    }
    var trace="mode age id frame side upper_mm lower_mm shoulder_x shoulder_y shoulder_z elbow_x elbow_y elbow_z wrist_x wrist_y wrist_z\n"
    for (mode,label) in ["invite","reply","walk","stride"].enumerated() {
        for age in [4,12,28,74] where mode>=2 || age>=18 {
            let count=mode>=2 ? 64:216
            var range=[Float.greatestFiniteMagnitude,Float(0),Float.greatestFiniteMagnitude,Float(0)]
            var last=[Float:V](),jump:Float=0
            for i in 0..<count {
                let w=sample(i,mode,age)
                let p=w.people[0],resident=Study.value(w.resident(p))
                let mesh=Mesh()
                let youth=1-smooth(0,16,Float(age)),size=resident.stature(w.familyTime),fraction=Float(i%3)/3
                func adjusted(_ v:V)->V {
                    V(v.x*(1+0.084*youth),v.y-min(v.y,0.9)*youth*0.155,v.z*(1+0.084*youth))*size
                }
                var arms=Set<Float>()
                mesh.handTrace={side,root,middle,end,_,_,_ in
                    Study.require(arms.insert(side).inserted)
                    let a=adjusted(root),b=adjusted(middle),c=adjusted(end)
                    let upper=distance(a,b)*1000,lower=distance(b,c)*1000
                    let row=[upper,lower,a.x,a.y,a.z,b.x,b.y,b.z,c.x,c.y,c.z]
                    Study.require(row.allSatisfy{$0.isFinite})
                    Study.require(abs(upper-size*296)<0.002 && abs(lower-size*268)<0.002)
                    range[0]=min(range[0],upper);range[1]=max(range[1],upper)
                    range[2]=min(range[2],lower);range[3]=max(range[3],lower)
                    if let prev=last[side] {jump=max(jump,distance(prev,c)*1000)}
                    last[side]=c
                    trace+="\(label) \(age) \(resident.id) \(i) \(Int(side)) "+row.map{String($0)}.joined(separator:" ")+"\n"
                }
                let pose=ConversationPose(w,p,fraction)
                mesh.human(p,resident.id,false,w.seconds+(fraction-1)*0.1,i%2==0,resident,w.tick,nil,pose,fraction)
                Study.require(arms==[-1,1])
                func finite(_ v:Vertex) -> Bool { (length_squared(v.p)+length_squared(v.n)+length_squared(v.c)).isFinite }
                Study.require(mesh.v.allSatisfy(finite), "Invalid \(label) mesh, age \(age), frame \(i)")
                if age==28 && (mode==0 && i==30 || mode==1 && (i==0 || i==96) || mode==3 && i==8) {
                    let angle:Float=i==96 ? 0.57:-0.20
                    camera(w,fraction,angle,1.32,1.31)
                    try capture(renderer,w,"\(label)-\(i).png")
                    var modern=w;modern.era=4
                    try capture(renderer,modern,"shirt-\(label)-\(i).png")
                }
            }
            print(label,age,range,"peak wrist step mm",jump)
        }
    }
    try trace.write(to:URL(fileURLWithPath:"pose.txt"),atomically:true,encoding:.utf8)
    fflush(stdout)
    if !CommandLine.arguments.contains("--still") {
        if CommandLine.arguments.contains("--near") {
            // The complete exchange, both turns followed by the reaction.
            // All portrait clips use the original speech and gaze curves.
            try movie(renderer,"reply",216) {i in
                let w=sample(i,i<72 || i>=144 ? 0:1)
                let resident=Study.value(w.resident(w.people[0]))
                let h=resident.stature(w.familyTime)*1.597
                camera(w,Float(i%3)/3,i<72 ? -0.354:i<144 ? 0.378:0.18,0.367,h)
                return w
            }
            return
        }
        try movie(renderer,"gestures",216){i in
            let w=sample(i,i<72 || i>=144 ? 0:1)
            camera(w,Float(i%3)/3,i<72 ? -0.42:i<144 ? 0.52:0.22,1.62,1.24)
            return w
        }
    }
}
