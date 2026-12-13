import AVFoundation

final class Soundscape {
    private let engine=AVAudioEngine()
    private var source:AVAudioSourceNode?
    private let lock=NSLock()
    private var levels=SIMD4<Float>(0.2,0,1,0)
    var muted=false
    private var coast:Float=0
    static func mix(_ world:World,_ p:V)->(F,Float){
        let near=1/(1+abs(p.x-stream(p.z))*0.19)
        let day:Float=world.hour>5 && world.hour<19 ? 1:0
        let boom=world.effects.filter{$0.kind==4}.map{ e -> Float in
            let a=world.tick-e.tick-19
            return a<0 ? 0:exp(-Float(a)*0.16)
        }.max() ?? 0
        return (F(near,world.rain ? 1:0,day,boom),world.setting.coastline ? 1:0)
    }
    func update(_ world:World,_ p:V,_ fade:Float=1){
        let parameters=Self.mix(world,p)
        lock.lock()
        levels=muted ? .zero:parameters.0*fade
        coast=muted ? 0:parameters.1*fade
        lock.unlock()
    }
    func start(){
        let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
        var synth=Ambience(),ocean:Float=0
        var level=SIMD4<Float>.zero
        let node=AVAudioSourceNode(format:format){ [weak self] _,_,frames,list in
            guard let self else { return noErr }
            if self.lock.try(){ level=self.levels;ocean=self.coast;self.lock.unlock() }
            let buffers=UnsafeMutableAudioBufferListPointer(list)
            for j in 0..<Int(frames) {
                let sound=synth.sample(level,ocean)
                for b in buffers { b.mData!.assumingMemoryBound(to:Float.self)[j]=sound }

            }
            return noErr
        }
        source=node
        engine.attach(node)
        do {
            try engine.connectNode(node,to:engine.mainMixerNode,format:format)
            try engine.start()
        } catch { NSLog("Audio unavailable %@",error.localizedDescription) }
    }
}
