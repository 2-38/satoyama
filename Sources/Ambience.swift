import Foundation
struct Ambience {
    var rng=RNG(), low:Float=0, wind:Float=0, phase:Float=0, seconds:Float=0, slow:Float=0, water:Float=0
    mutating func sample(_ level:F,_ coast:Float,_ synthBirds:Bool=true)->Float {
        let noise=rng.r(-1,1)
        low+=(noise-low)*0.15;water+=(low-water)*0.085;wind+=(low-wind)*0.015;slow+=(wind-slow)*0.009
        let chirp=seconds.truncatingRemainder(dividingBy:7.63)
        let syllable=chirp.truncatingRemainder(dividingBy:0.23)
        phase+=(level.z==1 ? 0.33-0.18*syllable*syllable*25:0.54)
        if phase>tau {phase-=tau}
        let birds:Float=(synthBirds && chirp<0.69) ? sin(phase)*sin(syllable*13.66)*0.011:0
        let creek=water*0.041*level.x*(1+0.22*sin(seconds*1.7))
        let surf=(wind*0.064+water*0.019)*coast*(0.68+0.29*sin(seconds*1.28))
        let sound=surf+creek+noise*level.y*0.014+wind*0.064*min(1,level.x*3)+birds*min(1,level.x*6)+slow*level.w*5
        seconds+=1/48000; if seconds>76.3 { seconds=0 }
        return sound
    }
}
