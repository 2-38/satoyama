import AVFoundation

final class Soundscape {
    private let engine=AVAudioEngine()
    private var source:AVAudioSourceNode?
    private let lock=NSLock()
    private var levels=SIMD4<Float>(0.2,0,1,0)
    var muted=false
    func update(_ world:World,_ p:V){
        let near=1/(1+abs(p.x-stream(p.z))*0.19)
        let day:Float=world.hour>5 && world.hour<19 ? 1:0
        let boom=world.effects.filter{$0.kind==4}.map{ e -> Float in
            let a=world.tick-e.tick-19
            return a<0 ? 0:exp(-Float(a)*0.16)
        }.max() ?? 0
        lock.lock()
        levels=muted ? .zero:SIMD4<Float>(near,world.rain ? 1:0,day,boom)
        lock.unlock()
    }
    func start(){
        let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
        var rng=RNG(), low:Float=0, wind:Float=0, phase:Float=0, seconds:Float=0, slow:Float=0
        var level=SIMD4<Float>.zero
        let node=AVAudioSourceNode(format:format){ [weak self] _,_,frames,list in
            guard let self else { return noErr }
            if self.lock.try(){ level=self.levels;self.lock.unlock() }
            let buffers=UnsafeMutableAudioBufferListPointer(list)
            for j in 0..<Int(frames) {
                let noise=rng.r(-1,1)
                low+=(noise-low)*0.15;wind+=(low-wind)*0.015;slow+=(wind-slow)*0.009
                let chirp=seconds.truncatingRemainder(dividingBy:7.63)
                let syllable=chirp.truncatingRemainder(dividingBy:0.23)
                phase+=(level.z==1 ? 0.33-0.18*syllable*syllable*25:0.54)
                if phase>tau { phase-=tau }
                let birds:Float=chirp<0.69 ? sin(phase)*sin(syllable*13.66)*0.011:0
                let creek=low*0.053*level.x*(1+0.22*sin(seconds*1.7))
                let sound=creek+noise*level.y*0.021+wind*0.11*min(1,level.x*3)+birds*min(1,level.x*6)+slow*level.w*5
                for b in buffers { b.mData!.assumingMemoryBound(to:Float.self)[j]=sound }
                seconds+=1/48000; if seconds>76.3 { seconds=0 }
            }
            return noErr
        }
        source=node
        engine.attach(node);engine.connect(node,to:engine.mainMixerNode,format:format)
        do { try engine.start() } catch { NSLog("Audio unavailable %@",error.localizedDescription) }
    }
}
