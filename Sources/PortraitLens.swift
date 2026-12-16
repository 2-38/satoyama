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

    func begin() {prior=nil;automatic=true;subject=nil;portrait=true;lastSpace=nil}
    func manual() {prior=nil;automatic=false;subject=nil}

    // A portrait boom is shorter than half a metre for the adult dog
    // and cat. Don't put the near plane inside a bystander's trousers.
    func clearance(_ a:Person,_ distance:Float)->Float {
        if !automatic || a.species==0 {return 0}
        let room:Float=a.species==1 ? 0.165:0.117
        return max(0,(distance-room)*smooth(1.12,0.60,distance))
    }
    // Frame the portrait at the eye plane. The photographer stays
    // at the orbit distance, but the virtual centre of projection moves
    // back, as it would with a longer lens. Keep the near clipping
    // plane fixed in the world, including while turning in a crowd.
    static func plane(_ d:Float)->Float { d-min(0.06,d*0.15) }
    private var portrait=false
    func end() {manual();portrait=false;lastSpace=nil}

    func magnification(_ d:Float,_ actor:Person)->Float {
        guard portrait,actor.species==0,d>0.125,d<1.84 else {return 1}
        let extra=min(2.64,0.653*(1.84-d)/Self.plane(d))
        return 1+extra*smooth(0.125,0.36,d)*smooth(1.84,1.47,d)
    }

    // Keep a steady composition in open space. The virtual lens
    // starts about 1.4 m away for an adult portrait. Ease back toward
    // the requested wide angle before a passer-by reaches the field.
    private var lastSpace:Float?
    private var lastTime:Float=0
    private var priorRoom:Float=1,closing:Float=0
    private var sitter:String?

    func available(_ view:Camera,_ w:World,_ j:Int,_ mesh:Mesh,_ t:Float)->Float {
        let a=w.people[j],full=magnification(view.radius,a)
        guard full>1 else {lastSpace=nil;return 1}
        let id=a.actorKey ?? String(j)
        let d=view.radius
        let ray=dir(view.yaw)*cos(view.pitch)+up*sin(view.pitch)
        let camera=view.center+(d-0.096)*ray
        let across=normalize(cross(up,ray)),high=cross(ray,across)
        var nearest:Float=1
        for cover in mesh.occluders {
            guard distance(a.p,w.people[cover.index].p)<d+2.25 else {continue}
            for k in cover.span {
                let q=mesh.v[k].p.xyz-camera
                if length_squared(q)>nearest {continue}
                let h=dot(q,high),z=dot(q,ray)
                nearest=min(nearest,length_squared(q)+h*h*1.19+z*z*0.62)
            }
            if nearest<=0.013 {break}
        }
        let room=sqrt(nearest)
        let dt=elapsed ?? t-lastTime
        var space=smooth(0.234,0.696,room)
        if let v=lastSpace,id==sitter,t>=lastTime,dt>=0,dt<0.21 {
            // Measure relative motion in the lens frame. This also
            // anticipates a turn toward someone who is standing still.
            let approach=max(-2.95,min(2.95,(priorRoom-room)/max(0.001,dt)))
            closing+=(approach-closing)*(1-exp(-19.6*dt))
            let ahead=room-max(0,min(0.31,0.26*closing))
            let desired=smooth(0.234,0.696,ahead)
            let speed:Float=v>desired ? 6.63:reduced ? 1.49:2.05
            let change=max(-dt*1.36*(1+1.15*v),(desired-v)*(1-exp(-speed*dt)))
            space=min(smooth(0.116,0.372,room),v+change)
        } else {closing=0}
        sitter=id;lastSpace=space;lastTime=t;priorRoom=room
        return 1+(full-1)*space
    }

    func view(_ pivot:Camera,_ world:World,_ index:Int,_ mesh:Mesh,_ t:Float)->Camera {
        guard automatic,let focus=mesh.faceCenter else {return pivot.unobstructed(world)}
        let person=world.people[index],id=person.actorKey ?? String(index)
        let dt=max(0,min(0.056,elapsed ?? (t-last)))
        if id != subject || t<last || elapsed==nil && t-last>0.21 {prior=nil;subject=id}
        if prior==nil {yawRate=0}
        last=t
        let close=smooth(1.88,0.74,pivot.radius)
        // Use the posed mesh's hat decision. Looking over a passing
        // shoulder must not replace the face with the top of the hat.
        let hasBrim=mesh.faceBrim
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
                var distanceSq:Float=1
                let start=axis*(boom-0.092)
                for v in samples {
                    let along=dot(v,axis)
                    if person.species==0 {
                        distanceSq=min(distanceSq,length_squared(v-start))
                    }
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
                let edge=person.species==0 ? 1.88*smooth(0.532,0.165,sqrt(distanceSq)):0
                return edge+Float(mask.nonzeroBitCount)*0.217+Float((mask&central).nonzeroBitCount)*0.621
            }
            let turn=abs(wrap(c.yaw-aim))
            let elevation=abs(c.pitch-desired.pitch)
            let clearanceCost:Float=hasBrim ? 1.43:person.species==0 && c.pitch>desired.pitch ? 1.07:1.6
            let turnCost:Float=hasBrim ? 0.86:person.species==0 ? 1.23:0.77
            let slew=prior.map{abs(wrap(c.yaw-$0.yaw))+abs(c.pitch-$0.pitch)} ?? 0
            let shorten=1-c.radius/pivot.radius
            let profile=abs(wrap(c.yaw-person.heading))
            let forward=close*(1.18*smooth(0.68,1.27,profile)+7.2*smooth(1.39,1.8,profile))
            let reversing=prior.map{max(0,-yawRate*wrap(c.yaw-$0.yaw))} ?? 0
            let coverage=partial(nearby)+0.42*partial(predicted)
            return coverage+turn*turnCost+elevation*clearanceCost+slew*0.39+shorten*4.2+forward+min(0.43,reversing*0.28)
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
            for angle:Float in [0,0.25,0.48,0.67,-0.19,-0.4] {
                let slope:Float=hasBrim && angle>0 ? angle*0.2:angle
                for side:Float in [0,-0.39,0.39,-0.75,0.75,-1.12,1.12,-1.58,1.58,-2.12,2.12] {
                    if (abs(side)*0.77+abs(slope)*(hasBrim ? 1.43:person.species==0 ? 1.07:1.6))*close>score {continue}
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
            let lift=slew*(person.species==0 ? 0.85:0.6)
            let target=max(-rate,min(rate,8*wrap(best.yaw-prior.yaw)))
            yawRate+=(target-yawRate)*(1-exp(-18*dt))
            best.yaw=prior.yaw+yawRate*dt
            best.pitch=prior.pitch+max(-lift,min(lift,best.pitch-prior.pitch))
            let h=slew*0.154
            best.radius=min(pivot.radius,prior.radius+h,max(prior.radius-h,best.radius))
        }
        prior=best
        return best
    }
}
