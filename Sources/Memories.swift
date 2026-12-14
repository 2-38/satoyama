import MetalKit

extension Game {
    func snapshotHUD() {
        refresh()
        hud.layoutSubtreeIfNeeded()
        guard let image=hud.bitmapImageRepForCachingDisplay(in:hud.bounds) else {return}
        hud.cacheDisplay(in:hud.bounds,to:image)
        if let cg=image.cgImage {
            renderer.reportHUD=try? MTKTextureLoader(device:renderer.device).newTexture(cgImage:cg,options:[.SRGB:false])
        }
    }
}

// Use separate processes for writing the test history and playing it.
// Never access a player's store, preferences or notification permissions.
func memoryStudy(_ renderer:Renderer,_ write:Bool) throws {
    let store=Store(url:URL(fileURLWithPath:"memory-test.plist"))
    if write {
        var a=Archive()
        for tick in 0..<8300 {
            switch tick {
            case 10:a.inject(1,P(6,0))
            case 60:a.inject(2,P(8,0))
            case 120:a.inject(3,lotCenter(0))
            case 6200:a.inject(4,lotCenter(0))
            default:break
            }
            a.forward()
        }
        try store.save(&a)
        print("saved",a.id,a.world.tick,a.generation)
        return
    }
    let old=try Data(contentsOf:store.url)
    _=NSApplication.shared
    let g=Game(renderer,true)
    g.isPaused=true
    g.install(try store.load())
    let encoder=JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let expected=try encoder.encode(g.world)
    g.command(8);g.command(10);g.speed=0
    try movie(renderer,"memories",840){i in
        switch i {
        case 0:g.say("過去の記録　　橋のそばにごはん",10)
        case 144:g.say("水を与えた場所へ",10)
        case 238:g.command(6);g.say("再生を一時停止",10)
        case 285:g.command(6);g.speed=1;g.say("古民家を解体",10)
        case 340:g.speed=4;g.command(9);g.say("集落の発展",10)
        case 490:
            g.scrub.doubleValue=6180;g.seek();g.speed=0
            renderer.camera=Camera(center:V(8,2,-5),yaw:-0.51,pitch:0.51,radius:18)
            g.say("都市に隕石が落下",10)
        case 680:g.speed=2;g.say("住民の復興",10)
        case 787:g.command(8);g.command(9);g.say("現在へ復帰",10)
        default:break
        }
        if g.replay != nil {g.advance(1.0/30)}
        if i%5==0 || i==787 {g.snapshotHUD()}
        renderer.fraction=Float(g.carry)
        return g.world.interpolated(from:g.previous,renderer.fraction)
    }
    let result=try encoder.encode(g.world)
    let bytes=try Data(contentsOf:store.url)
    let replayed=try encoder.encode(g.archive.past(8300).world)
    Study.require(result==expected && bytes==old && replayed==expected)
    print("relaunch replay exact",g.archive.id,g.world.tick,g.archive.generation,bytes.count)
}
