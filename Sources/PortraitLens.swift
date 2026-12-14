import simd

// A close orbit is anchored to the actual deformed head. Neighbours are
// sampled from their final poses, including feet, sleeves, the dog's tail
// and the crown of the hat, all of which fit poorly in standing capsules.
final class PortraitLens {
    private var prior:Camera?
    private var automatic=false
    private var yawRate:Float=0
    var isAutomatic:Bool {automatic}
    private var last:Float=0
    private var subject:String?
    var elapsed:Float?
    var reduced=false

    func begin() { prior=nil;automatic=true;subject=nil }
    func manual() {prior=nil;automatic=false;subject=nil}

    // A portrait boom is shorter than half a metre for the adult dog
    // and cat. Don't put the near plane inside a bystander's trousers.
    func clearance(_ a:Person,_ distance:Float)->Float {
        if !automatic || a.species==0 {return 0}
        let room:Float=a.species==1 ? 0.165:0.117
        return max(0,(distance-room)*smooth(1.12,0.60,distance))
    }
    func view(_ pivot:Camera,_ world:World,_ index:Int,_ mesh:Mesh,_ t:Float)->Camera {
        guard automatic,let focus=mesh.faceCenter else {return pivot.unobstructed(world)}
        let person=world.people[index],id=person.actorKey ?? String(index)
        let dt=max(0,min(0.056,elapsed ?? (t-last)))
        if id != subject || t<last || elapsed==nil && t-last>0.21 {prior=nil;subject=id}
        if prior==nil {yawRate=0}
        last=t
        let close=smooth(1.88,0.74,pivot.radius)
        let facing=person.heading+(person.species==0 ? 0.245:0.34)
        func wrap(_ a:Float)->Float {atan2(sin(a),cos(a))}
        // A side view keeps the face below the brim of a straw hat when
        // the wearer bends over a cup. Do not steer through a bystander.
        let sip:Float=person.atCup==nil ? 0:1
        let aim=pivot.yaw+wrap(facing+0.68*sip-pivot.yaw)*close
        var desired=pivot
        desired.yaw=aim
        desired.pitch-=0.53*close*mesh.faceLean
        let radius=min(pivot.radius*0.21,person.species==0 ? 0.102:person.species==1 ? 0.078:0.064)
        var nearby=[V]()
        let reach=pivot.radius+radius*2
        var predicted=[V]()
        let velocity=dir(person.heading)*person.pace
        for actor in mesh.occluders {
            let other=world.people[actor.index]
            guard distance(other.p,person.p)<reach+1.36 else {continue}
            let drift=0.237*(dir(other.heading)*other.pace-velocity)
            let moving=length_squared(drift)>0.0016
            let limit=reach+(moving ? length(drift):0)
            // Don't give a 30k-vertex face all the samples and the legs
            // only a handful. Each occupied 24 mm cell contributes once.
            var occupied=Set<Int>()
            occupied.reserveCapacity(384)
            for j in actor.span {
                let q=mesh.v[j].p.xyz-focus
                if length_squared(q)>limit*limit {continue}
                let voxel=q*41.667
                let hash=(Int(floor(voxel.x))*512+Int(floor(voxel.y)))*512+Int(floor(voxel.z))
                if !occupied.insert(hash).inserted {continue}
                nearby.append(q)
                if moving {predicted.append(q+drift)}
            }
        }
        func cost(_ c:Camera)->Float {
            let axis=normalize(c.eye-focus),boom=distance(c.eye,focus)
            let horizontal=normalize(cross(up,axis)),vertical=cross(axis,horizontal)
            // A small sensor centred on the eyes. Count blocked cells once
            // regardless of the number of vertices on the obscuring limb.
            let pitch=min(0.074,radius/(3*boom))
            let clip=max(0.052,clearance(person,c.radius)-0.022)
            func partial(_ samples:[V])->Float {
                var mask:UInt64=0
                for v in samples {
                    let along=dot(v,axis)
                    if along<radius*0.53 || along>boom-clip {continue}
                    let step=(boom-along)*pitch
                    let width=step*3.5+0.018
                    let x=dot(v,horizontal)
                    if abs(x)>width {continue}
                    let y=dot(v,vertical)
                    if abs(y)>width {continue}
                    let lo=max(0,Int(floor(3.5+(x-0.018)/step)))
                    let hi=min(6,Int(floor(3.5+(x+0.018)/step)))
                    let bottom=max(0,Int(floor(3.5+(y-0.018)/step)))
                    let top=min(6,Int(floor(3.5+(y+0.018)/step)))
                    if top<bottom || hi<lo {continue}
                    let line=((UInt64(1)<<(hi-lo+1))-1)<<lo
                    for j in bottom...top {mask |= line<<(7*j)}
                }
                let central:UInt64=(7<<16)|(7<<23)|(7<<30)
                return Float(mask.nonzeroBitCount)*0.217+Float((mask&central).nonzeroBitCount)*0.621
            }
            let turn=abs(wrap(c.yaw-aim))
            let elevation=abs(c.pitch-desired.pitch)
            let slew=prior.map{abs(wrap(c.yaw-$0.yaw))+abs(c.pitch-$0.pitch)} ?? 0
            let shorten=1-c.radius/pivot.radius
            let profile=abs(wrap(c.yaw-person.heading))
            let forward=close*(1.18*smooth(0.68,1.27,profile)+7.2*smooth(1.39,1.8,profile))
            let reversing=prior.map{max(0,-yawRate*wrap(c.yaw-$0.yaw))} ?? 0
            let coverage=partial(nearby)+0.42*partial(predicted)
            return coverage+turn*0.77+elevation*1.6+slew*0.39+shorten*4.2+forward+min(0.43,reversing*0.28)
        }
        var best=desired.unobstructed(world)
        var score=cost(best)
        if !nearby.isEmpty && score>0.015 {
            func consider(_ c:Camera) {
                let s=cost(c)
                if s+0.004>=score {return}
                let adjusted=c.unobstructed(world)
                let alt=cost(adjusted)
                if alt+0.004<score {best=adjusted;score=alt}
            }
            if let prior {
                var keep=prior
                keep.center=pivot.center;keep.radius=min(pivot.radius,max(prior.radius,0.7*pivot.radius))
                consider(keep)
            }
            for slope:Float in [0,0.25,0.48,0.67,-0.19,-0.4] {
                for side:Float in [0,-0.39,0.39,-0.75,0.75,-1.12,1.12,-1.58,1.58,-2.12,2.12] {
                    if (abs(side)*0.77+abs(slope)*1.6)*close>score {continue}
                    var c=desired
                    c.yaw+=side*close
                    c.pitch+=slope*close
                    if c.pitch>1.5 || c.pitch < -0.58 || c.eye.y<floorY(P(c.eye.x,c.eye.z))+0.136 {continue}
                    consider(c)
                    if score>0.28 && pivot.radius>0.286 {
                        c.radius=max(person.species==2 ? 0.208:0.243,pivot.radius*(1-0.366*close))
                        consider(c)
                    }
                }
            }
        }
        if let prior {
            let rate:Float=reduced ? 0.56:1.68
            let slew=rate*dt
            let target=max(-rate,min(rate,8*wrap(best.yaw-prior.yaw)))
            yawRate+=(target-yawRate)*(1-exp(-18*dt))
            best.yaw=prior.yaw+yawRate*dt
            best.pitch=prior.pitch+max(-slew*0.6,min(slew*0.6,best.pitch-prior.pitch))
            let h=slew*0.154
            best.radius=min(pivot.radius,prior.radius+h,max(prior.radius-h,best.radius))
        }
        prior=best
        return best
    }
}
