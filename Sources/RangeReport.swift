import MetalKit
func rangeReport(_ r:Renderer,_ record:Bool)throws {
    r.region(Region.japan(false),2)
    var w=World(seed:2,setting:Setting(coastline:true,volcano:true))
    for _ in 0..<16 {w.step()}
    let west=Camera(center:V(-10,2.88,0),yaw:1.537,pitch:-0.135,radius:10)
    let beachView=Camera(center:V(-5,3.42,-31.5),yaw:1.56,pitch:-0.123,radius:10)
    for (name,c) in [("streetLevel",west),("harbour",beachView),("extent",mountainView)] {
        r.camera=c;try capture(r,w,name+".png")
    }
    if !record {return}
    for _ in 16..<2980 {w.step()}
    try movie(r,"mountains",660){i in
        if i<180 {r.camera=mountainView}
        else if i<420 {r.camera=Camera(center:V(-560,203,-16),yaw:1.12,pitch:0.412,radius:1010)}
        else {r.camera=beachView}
        if i%3==0 { w.step() }
        return w
    }
    for _ in w.tick..<7600 {w.step()}
    r.camera=mountainView;try capture(r,w,"cityRange.png")
    r.camera=Camera(center:V(-80,17,5),yaw:1.54,pitch:0.18,radius:174)
    try capture(r,w,"cityFoot.png")
}

func networkReport(_ r:Renderer)throws {
    r.region(Region.japan(false),2)
    var w=World(seed:2,setting:Setting(coastline:true,volcano:true,terrain:1))
    let eastBank=Camera(center:V(472,20,365),yaw:0.58,pitch:0.72,radius:1500)
    r.camera=eastBank
    try capture(r,w,"outskirts.png")
    for _ in 0..<7600 {w.step()}
    r.camera=Camera(center:V(8,1.35,0),yaw:1.57,pitch:0.29,radius:7)
    for _ in 0..<850 {
        let f=(w.seconds*3.7+54.6).truncatingRemainder(dividingBy:49)
        let car=5.05+min(f,49-f)
        if abs(car-8)<0.35 && w.people.contains(where:{abs($0.p.x-8)<2 && abs($0.p.y)<1.6}) {break}
        w.step()
    }
    try capture(r,w,"traffic.png")
    r.camera=Camera(center:V(0,1,0),yaw:0.11,pitch:0.92,radius:12)
    try movie(r,"bridge",300){i in
        if i%3==0 {w.step()}
        return w
    }
    w=World(seed:2,setting:Setting(coastline:true,volcano:true,terrain:1))
    try movie(r,"network",510){ i in
        if i<180 {
            for _ in 0..<4 { w.step() }
            let p=w.people[0].p
            r.camera=Camera(center:pos(p)+up*1.3,yaw:1.24,pitch:1.22,radius:5.05)
        } else {
            for _ in 0..<129 {w.step()}
            r.camera=i<390 ? eastBank:mountainView
        }
        return w
    }
    while w.tick%2400 != 0 {w.step()}
    r.camera=eastBank
    try capture(r,w,"connected.png")
    r.camera=mountainView
    try capture(r,w,"settled.png")
}
func arrivals(_ r:Renderer)throws {
    r.region(Region.japan(false),2)
    var w=World(seed:2,setting:Setting(coastline:true,volcano:true,terrain:1))
    let k=1
    let hub=Trail.hubs[k]
    let cam=Camera(center:Cone.point(hub)+up*2,yaw:0.03,pitch:0.63,radius:34)
    r.camera=cam
    var visits=[Int]()
    for _ in 0..<54000 {
        w.step()
        if let d=w.districts?[k],d.visits>visits.count {
            visits.append(w.tick)
            if d.stage==5 {break}
        }
    }
    print("outpost",hub,"ticks",visits)
    guard !visits.isEmpty else {return}
    w=World(seed:2,setting:Setting(coastline:true,volcano:true,terrain:1))
    try movie(r,"arrival",visits.count*120){ i in
        let target=visits[i/120]+(i%120-85)/2
        while w.tick<target {w.step()}
        r.caption="東の里　　到着 "+String(w.districts?[k].visits ?? 0)+" 回　　発展 "+String(w.districts?[k].stage ?? 0)+" / 5"
        return w
    }
    r.caption=""
    for _ in 0..<2400 {
        if w.hour>8 && w.hour<16 && !w.rain {break}
        w.step()
    }
    try capture(r,w,"hamlet.png")
    var best:Float=200
    var screen=w
    for _ in 0..<3000 {
        w.step()
        let car=Car(7,w.seconds)
        guard w.hour>7 && w.hour<16 && !w.rain && car.p.x<12 && car.p.x>8 && car.yaw<0 else {continue}
        let score=w.people.map {distance($0.p,car.p)}.min()!
        if score<best {screen=w;best=score}
    }
    w=screen
    let c=Car(7,w.seconds)
    print("car",c.p,"nearest",best)
    r.camera=Camera(center:V(c.p.x,1.4,0),yaw:-1.94,pitch:0.32,radius:5.74)
    try capture(r,w,"cars.png")
    try movie(r,"lane",210){ i in
        if i%3==0 {w.step()}
        let q=Car(7,w.seconds)
        r.camera=Camera(center:V(q.p.x,1.4,0),yaw:-1.16,pitch:0.26,radius:4.54)
        return w
    }
}
