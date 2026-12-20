import Foundation
import Metal

// Optional stage timestamps for the serial study. Convert durations
// between two CPU/GPU calibration pairs. Passes can overlap on Apple
// silicon. Never add these numbers to infer the displayed frame time.
final class StageClock {
    private let device:MTLDevice
    private let sample:MTLCounterSampleBuffer
    private var marks=[String]()
    private var history=[String:[Double]]()
    private var cpu:Double=0,gpu:Double=0,start:Double=0
    init(_ device:MTLDevice) throws {
        self.device=device
        guard device.supportsCounterSampling(.atStageBoundary),
              let set=device.counterSets?.first(where:{$0.name==MTLCommonCounterSet.timestamp.rawValue})
        else {throw CocoaError(.featureUnsupported)}
        let d=MTLCounterSampleBufferDescriptor()
        d.counterSet=set
        d.sampleCount=40
        d.storageMode = .shared
        sample=try device.makeCounterSampleBuffer(descriptor:d)
    }
    func begin() {
        marks.removeAll(keepingCapacity:true)
        let t=device.sampleTimestamps()
        cpu=Double(t.cpu);gpu=Double(t.gpu)
        start=ProcessInfo.processInfo.systemUptime
    }
    func lap(_ key:String) {
        guard start>0 else {return}
        let now=ProcessInfo.processInfo.systemUptime
        history["cpu."+key,default:[]].append((now-start)*1000)
        start=now
    }
    // A subdivision of cpu.pose. Call only on the rendering thread,
    // never while preparing individual actors on their worker queues.
    private var actorStart:TimeInterval=0
    func actor(_ label:String?=nil) {
        guard start>0 else {return}
        let now=ProcessInfo.processInfo.systemUptime
        if let label {history["pose."+label,default:[]].append((now-actorStart)*1000)}
        actorStart=now
    }
    func mark(_ key:String,_ descriptor:MTLRenderPassDescriptor) {
        guard marks.count*4+4<=sample.sampleCount,let q=descriptor.sampleBufferAttachments[0] else {return}
        let n=marks.count*4
        q.sampleBuffer=sample
        q.startOfVertexSampleIndex=n;q.endOfVertexSampleIndex=n+1
        q.startOfFragmentSampleIndex=n+2;q.endOfFragmentSampleIndex=n+3
        marks.append(key)
    }
    func finish() throws {
        start=0
        let t=device.sampleTimestamps()
        guard Double(t.gpu)>gpu,Double(t.cpu)>cpu,!marks.isEmpty else {return}
        let unit=(Double(t.cpu)-cpu)/(Double(t.gpu)-gpu)/1.0e6
        guard let data=try sample.resolveCounterRange(0..<(marks.count*4)) else {return}
        data.withUnsafeBytes{ ptr in
            let results=ptr.bindMemory(to:MTLCounterResultTimestamp.self)
            guard results.count>=marks.count*4 else {return}
            for (n,key) in marks.enumerated() {
                for (offset,stage) in [(0,"geometry"),(2,"fragments")] {
                    let begin=results[n*4+offset].timestamp,end=results[n*4+offset+1].timestamp
                    if begin==0 || end==UInt64.max || begin>=end {continue}
                    history[key+"."+stage,default:[]].append(Double(end-begin)*unit)
                }
            }
        }
    }
    func report(_ scene:String) {
        for key in history.keys.sorted() {
            guard let samples=history[key]?.sorted(),!samples.isEmpty else {continue}
            print("phase",scene,key,samples.count,String(format:"%.3f",samples[samples.count/2]),
                  String(format:"%.3f",samples[(samples.count-1)*95/100]))
        }
        history.removeAll()
    }
}
