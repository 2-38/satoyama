import Foundation
import simd

// Optional sound for the headless study films. Reuse the actual time,
// camera and synthesizers. There is no audio device and no microphone.
final class JourneyTrack {
    private var left=Ambience(rng:RNG(seed:81)),right=Ambience(rng:RNG(seed:9173))
    private var ride=JourneyMixer()
    private let pcm:URL
    private let file:FileHandle
    private var block=[P](repeating:.zero,count:1600)
    private var environmental:Float=0,peak:Float=0
    private var level=F.zero,coast:Float=0
    private var frames=0
    init(in folder:URL)throws {
        pcm=folder.appendingPathComponent(".satoyama-"+UUID().uuidString+".f32")
        Study.require(FileManager.default.createFile(atPath:pcm.path,contents:nil))
        file=try FileHandle(forWritingTo:pcm)
    }
    deinit {try? file.close();try? FileManager.default.removeItem(at:pcm)}

    func record(_ g:Game,_ w:World,_ fraction:Float)throws {
        let view=g.excursion
        let cue=JourneySound(w,view,fraction:fraction,paused:g.frozen,rate:g.effectiveRate)
        let at=view?.lens.center ?? g.renderer.camera.center
        let outside=Soundscape.mix(w,at)
        let gain:Float=g.sound.muted ? 0:cue.outside
        for j in block.indices {
            environmental+=(gain-environmental)*0.00061
            level+=(outside.0-level)*0.0015
            coast+=(outside.1-coast)*0.0015
            let l=left.sample(level,coast,false),r=right.sample(level,coast,false)
            let earth=P(l*0.84+r*0.16,r*0.84+l*0.16)*environmental
            let extra=ride.sample(g.sound.muted ? JourneySound():cue)
            let sample=earth+extra
            peak=max(peak,abs(sample.x),abs(sample.y))
            Study.require(sample.x.isFinite && sample.y.isFinite)
            block[j]=sample
        }
        try block.withUnsafeBytes{try file.write(contentsOf:Data($0))}
        frames+=1
    }

    func mux(_ movie:URL)throws {
        try file.close()
        print("SYNTH",frames,frames*1600,"peak",peak)
        Study.require(peak<0.94 && frames>0)
        let ready=movie.deletingLastPathComponent().appendingPathComponent(".satoyama-"+UUID().uuidString+".mp4")
        defer {try? FileManager.default.removeItem(at:ready)}
        let join=Process()
        join.executableURL=URL(fileURLWithPath:"/opt/homebrew/bin/ffmpeg")
        let end=max(0,Double(frames)/30-0.13)
        join.arguments=["-nostdin","-loglevel","error","-i",movie.path,
                        "-f","f32le","-ar","48000","-ac","2","-i",pcm.path,
                        "-map","0:v:0","-map","1:a:0","-c:v","copy","-c:a","aac","-b:a","192k",
                        "-af","afade=t=out:st=\(end):d=0.12","-movflags","+faststart",ready.path]
        try join.run();join.waitUntilExit()
        Study.require(join.terminationStatus==0)
        _=try FileManager.default.replaceItemAt(movie,withItemAt:ready,backupItemName:nil,options:[])
    }
}

func journeySoundStudy() {
    let archive=civicVillage()
    let w=archive.world
    var synth=JourneyMixer()
    var peak:Float=0,edge:Float=0
    var prior=P.zero
    func check(_ cue:JourneySound,_ count:Int)->P {
        var squares=P.zero
        for _ in 0..<count {
            let y=synth.sample(cue)
            Study.require(y.x.isFinite && y.y.isFinite)
            let diff=abs(y-prior)
            edge=max(edge,diff.x,diff.y)
            peak=max(peak,abs(y.x),abs(y.y))
            squares+=y*y
            prior=y
        }
        let mean=squares/Float(count)
        return P(sqrt(mean.x),sqrt(mean.y))
    }
    let silent=JourneySound()
    Study.require(check(silent,1200) == .zero)
    let pool=Camera(center:V(stream(9),-0.095,9),yaw:0.76,pitch:0.03,radius:0.42)
    let wet=JourneySound(stream:w,lens:pool)
    let rapid=JourneySound(stream:w,lens:RiverView.underwater.camera(in:w))
    let top=JourneySound(stream:w,lens:RiverView.rapids.camera(in:w))
    var low=w
    low.atmosphere?.river=0.25
    let dry=JourneySound(stream:low,lens:pool)
    let clear=JourneySound(stream:w,lens:Camera(center:V(stream(9),0.24,9),yaw:0.76,pitch:0.03,radius:0.42))
    Study.require(wet.outside<0.11 && top.outside==1 && !clear.hasSource)
    Study.require(rapid.air>wet.air*2 && rapid.rolling>wet.rolling)
    Study.require(length(dry.placement)<length(wet.placement)*0.6)
    let run=check(wet,48000),over=check(rapid,48000)
    Study.require(run.x>0.002 && length(over)>length(run))
    print("river",run,over,"air",wet.air,rapid.air)
    _=check(silent,19000)
    Study.require(check(silent,800) == .zero)
    let cam=Camera(center:V(6,6,45),yaw:0,pitch:0.04,radius:9)
    for day in [258,272,298,302,313] {
        let line=Railway.Line(Horizons(days:day,era:4))
        let near=Railway.Service(line,1,day==313)
        var left:Float=0,right:Float=0,power:Float=0
        for step in 0..<Int(near.running*30) {
            let r=Railway.Run(near,Float(step)/30)
            let cue=JourneySound(train:r,lens:cam)
            let rms=check(cue,1600)
            if r.x < -22 {left+=rms.x-rms.y}
            if r.x>24 {right+=rms.y-rms.x}
            power+=rms.x+rms.y
        }
        print("sound train",day,left,right,power)
        if line.closed {Study.require(power==0)}
        else {Study.require(left>0 && right>0 && power>1)}
        _=check(silent,19000)
        Study.require(check(silent,800) == .zero)
    }
    let drone=SurveyFlight(w,1)
    let buzz=JourneySound(drone:drone,lens:drone.camera)
    let near=check(buzz,48000)
    let far=check(JourneySound(drone:drone,lens:cam),48000)
    Study.require(length(near)>0.008 && length(far)<length(near)*0.22)
    print("rotor near",near,"distant",far)
    for cabin in [false,true] {
        var total:Float=0
        for frame in 0...2160 {
            let pod=AirShuttle(Float(frame)/30,coast:true,night:0)
            let lens=pod.camera(cabin ? 1:0,aspect:16/9)
            let cue=JourneySound(shuttle:pod,lens:lens,cabin:cabin)
            if pod.doors>0 {Study.require(!cue.hasSource)}
            let rms=check(cue,1600)
            if frame==120 || frame==2160 {Study.require(rms == .zero)}
            total+=rms.x+rms.y
        }
        print("shuttle",cabin,"total",total)
        Study.require(total>3)
    }
    var ext:P = .zero
    for seat in [0,1] {
        var sum:Float=0
        for i in 0...1800 {
            let trip=SpaceVoyage(w,archive.region,seat,seconds:Float(i)/30,aspect:16/9)
            let cue=JourneySound(voyage:trip)
            Study.require(cue.outside==0)
            let rms=check(cue,1600)
            if i>1500 {
                if seat==0 {Study.require(rms == .zero)} else {Study.require(rms.x>0.001)}
            }
            sum+=rms.x+rms.y
            if i==1800 {ext=rms}
        }
        print("space",seat,"orbit",ext,"total",sum)
        Study.require(sum>3)
    }
    Study.require(peak<0.47 && edge<0.21)
    print("JOURNEY_SOUND_OK",peak,edge)
}
