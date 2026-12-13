import MetalKit
let mountainView=Camera(center:V(-28,1,-24),yaw:0.24,pitch:0.62,radius:192)
func scaleStudy(_ r:Renderer,_ film:Bool)throws {
    r.region(Region.japan(false),81)
    var w=World(seed:81,setting:Setting(coastline:true,volcano:true))
    func measure(_ title:String,_ body:(Mesh)->Void){
        let m=Mesh()
        m.pose(V(7,floorY(P(7,0)),0))
        body(m)
        var low=V(repeating:1e6),high = -low
        for a in m.v { low=simd_min(low,a.p.xyz);high=simd_max(high,a.p.xyz) }
        print(title,high-low,low.y,high.y)
    }
    for j in [0,1] { measure("adult-\(j)"){ $0.human(w.people[j],j,true,0,true) } }
    for (id,f):(String,Float) in [("dog",0.72),("cat",0.56),("fox",0.86),("hare",0.49)] {measure(id){ $0.mammal(id,f,0,0,0,0,true) }}
    for s in Species.allCases {
        var a=w.ecology.animals.first{$0.species==s}!
        a.p=P(7,0);a.pace=1
        var test=w;test.ecology.animals=[a]
        measure(s.name){ $0.fauna(test,.zero,0) }
    }
    measure("mountain"){$0.pose();$0.mountain()}
    measure("home"){$0.plot(0,w.lots[0])}
    for _ in 0..<16 {w.step()}
    let close=Camera(center:V(7,1.37,-0.17),yaw:0.026,pitch:0.167,radius:4.21)
    for (name,c) in [("door",close),("port",Camera(center:V(5,1,-38),yaw:2.67,pitch:0.49,radius:10)),("cone",mountainView),("toe",Camera(center:V(-30,8,-21),yaw:1.33,pitch:0.22,radius:86))] {
        r.camera=c;try capture(r,w,name+".png")
    }
    let first=w
    for _ in 16..<7610 {w.step()}
    r.camera=mountainView;try capture(r,w,"metropolis.png")
    r.camera=Camera(center:V(8,1.4,0),yaw:0.15,pitch:0.52,radius:7)
    try capture(r,w,"street.png")
    if !film {return}
    w=first
    var prev=w
    try movie(r,"scale",330){ i in
        let f=smooth(0,300,Float(i))
        let c=mountainView
        r.camera=Camera(center:c.center*(1-f)+close.center*f,yaw:c.yaw*(1-f)+close.yaw*f,pitch:c.pitch*(1-f)+close.pitch*f,radius:c.radius*pow(close.radius/c.radius,f))
        if i%3==0 {prev=w;w.step()}
        r.fraction=Float(i%3)/3
        return w.interpolated(from:prev,r.fraction)
    }
}
