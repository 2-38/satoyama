import simd
import Foundation

// All heights and horizontal distances in metres. The 3 km basin has a
// 1 km basal diameter cone, with a 224 m summit crater.
enum Cone {
    static let vent=P(-690,0)
    static func shore(_ x:Float)->Float {
        let a=smooth(36,590,abs(x))
        return -34+a*(-616+76*sin(x*0.016)+36*sin(x*0.045)+9*sin(x*0.164))
    }
    static func height(_ p:P)->Float {
        let border=max(abs(p.x),abs(p.y))
        if border<=36 {return beach(p)}
        let q=p-vent,r=length(q),a=atan2(q.y,q.x)
        let ridge=sin(11*a+r*0.009)+0.42*sin(19*a-r*0.016)+0.27*sin(52*a+r*0.019)
        let relief=sin(p.x*0.042+p.y*0.011)*cos(p.y*0.058)+0.41*sin(p.x*0.12+p.y*0.083)
        let outer=288-0.742*(r-112)+ridge*11+relief*2.65
        let inner=211+75*smooth(32,112,r)+ridge*3+relief
        let cone=max(0,min(outer,inner))*smooth(0,57,outer)
        let range=smooth(355,1300,border)*(1-smooth(490,590,-p.y))
        let hills=max(0,1+sin(p.x*0.006+p.y*0.002)+0.56*cos(p.y*0.011)+relief*0.14)
        let coastal=p.y-shore(p.x)
        let island=smooth(130,310,-coastal)*max(0,hills-1.66)*61
        let valley=0.56+smooth(43,295,border)*(2.2+relief*0.87+1.21*sin(p.y*0.022))
        let terrain=valley+range*hills*21*(1-smooth(0,95,cone))
        let z=min(terrain,coastal*0.26+relief*0.33)
        let h=max(-5,z)+island+cone
        let edge=beach(simd_clamp(p,P(repeating:-36),P(repeating:36)))
        return edge+(h-edge)*smooth(36,48,border)
    }
    static func point(_ p:P)->V { V(p.x,height(p),p.y) }
    static let paths:[[P]] = {
        var paths=[[P]]()
        for (parent,j,angle,n):(Int,Int,Float,Int) in [(-1,0,0.01,205),(0,37,0.73,82),(0,65,-0.49,77),(1,33,0.25,34),(-1,0,-0.32,92)] {
            var p=parent<0 ? vent+P(cos(angle),sin(angle))*112:paths[parent][j]
            var path=[p],heading=angle
            for step in 0..<n {
                let desired=angle+0.083*sin(Float(step)*0.15)
                var best:Float=1000,turn=heading
                for k in -5...5 {
                    let a=heading+Float(k)*0.16
                    let q=p+P(cos(a),sin(a))*3.2
                    let cost=height(q)+2.82*abs(a-desired)+0.55*abs(a-heading)
                    if cost<best {best=cost;turn=a}
                }
                heading=turn;p+=P(cos(turn),sin(turn))*3.2;path.append(p)
            }
            paths.append(path)
        }
        return paths
    }()
    static let delays:[Float]=[0,37,65,70,0]
    static func hits(_ p:P)->Bool { paths.contains{$0.contains{distance_squared($0,p)<130}} }
}

func beach(_ p:P)->Float {
    if p.y >= -29 { return ground(p) }
    let shore:Float = -33.7+0.71*sin(p.x*0.57)+0.51*sin(p.x*0.21)+0.18*sin(1.7*p.x)
    let estuary=bank(p)-0.42*max(0,-p.y-29)
    let channel=smooth(1.4,2.6,estuary)
    let sand=0.26*(p.y-shore)+0.043*sin(3.4*p.x+p.y)
    let top=min(sand,0.57+0.24*sin(p.x*0.84)*cos(p.y))
    let h=max(-0.59,-0.41+(0.41+top)*channel)
    return h+(ground(p)-h)*smooth(-31,-29,p.y)
}

struct Trail {
    static let lengths:[Float]=[202,221,318,528,738,903,1137,1326]
    static let workers=[0,1,2,3,9,10,11,12]
    static func path(_ j:Int,_ distance:Float)->P {
        let f=smooth(29,138,distance)
        if j==0 { return P(-distance,30+f*(33+23*sin(distance*0.018)+7*sin(distance*0.043))) }
        if j%2==1 { return P(distance,30+f*(31+29*sin(0.016*distance)+7*sin(distance*0.043))) }
        return P(29+f*(41*sin(distance*0.011)+distance*0.075),distance)
    }
    static let hubs=lengths.indices.map{path($0,lengths[$0])}
    static func clearing(_ p:P)->Bool {
        if hubs.contains(where:{distance_squared(p,$0)<148*148}) {return true}
        if p.x < -206 {return false}
        return abs(p.y-path(p.x<0 ? 0:1,abs(p.x)).y)<4 || abs(p.x-path(2,p.y).x)<4
    }
}
struct District:Codable {
    var visits=0, stage=0, repair=0
    var key:Int {repair>0 ? -1:stage}
}
extension World {
    mutating func commute(_ a:inout Person,_ j:Int)->Bool {
        guard setting.volcano,hasTrails,let resident=resident(a),resident.age(familyTime)>=18 else {return false}
        if a.assignment==nil { a.assignment=Trail.lengths.indices.first{route in !people.contains{$0.assignment==route}} }
        guard let route=a.assignment else {return false}
        if districts==nil {districts=Array(repeating:District(),count:Trail.lengths.count)}
        let start=Trail.path(route,29.8)
        if let job=council,!job.complete,(a.identity==job.meeting.helper || a.identity==job.meeting.receiver) {return false}
        if a.trip==nil && a.crossing==nil && tick>180+route*175 && tick%400==181 && !activeHazard && !rain && food>9 && water>9 {
            a.trip=1;a.goal=start;a.intent="荷運び";a.travel=29
        }
        guard let phase=a.trip else {return false}
        if phase==1 {
            if activeHazard {a.trip=nil;a.next=tick}
            else if distance(a.p,start)<1.56 && food>2 && water>2 {
                a.trip=2;food-=2
                if hasWaterworks {spendWater(2,kind:.settlement,floor:0)} else {water-=2}
            }
            return false
        }
        let d=a.travel ?? 29, end=Trail.lengths[route]
        if d>=end && phase==2 {
            districts![route].visits+=1
            districts![route].stage=min(era+1,districts![route].stage+1)
            a.trip=3;a.hunger=0.14;a.thirst=0.08
        }
        if activeHazard && d<195 {a.trip=3}
        let returning=a.trip==3
        a.intent=activeHazard ? "避難":returning ? "帰村":"街道を行く"
        a.goal=Trail.path(route,returning ? 29:end)
        let sign:Float=returning ? -1:1
        let tangent=Cone.point(Trail.path(route,d+sign))-Cone.point(Trail.path(route,d))
        let speed:Float=activeHazard ? 2.16:1.39
        let at=max(29,min(end,d+sign*speed*0.1/max(1,length(tangent))))
        a.travel=at;a.p=Trail.path(route,at)
        a.heading=atan2(tangent.x,tangent.z)
        a.pace=speed;a.gait+=speed*0.55
        if returning && at<=29 {
            a.trip=nil;a.next=tick
            food=min(180,food+Float(districts![route].stage)*2)
        }
        return true
    }
}

struct Car {
    var p:P
    var yaw:Float
    static let leg:Float=18.5
    static func position(_ j:Int,_ travel:Float)->P {
        let side:Float=j%2==0 ? -1:1
        return P(side*(7.4+travel),Float(j/2-3)*10)
    }
    init(_ j:Int,_ time:Float) {
        let side:Float=j%2==0 ? -1:1
        let cycle=Self.leg*2
        let f=(time*3.7+Float(j)*7.8).truncatingRemainder(dividingBy:cycle)
        p=Self.position(j,min(f,cycle-f))
        yaw=side*(f<Self.leg ? 1:-1)*Float.pi*0.5
    }
}
