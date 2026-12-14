// From repository root: xcrun swift Tests/Optics/River.swift
// Probe the code the renderer compiles, independently of the screen-space
// approximation for a disturbed surface. Units are metres.
import Foundation
import Metal

func check() throws -> Bool {
    guard let device=MTLCreateSystemDefaultDevice() else {return false}
    var source=try String(contentsOfFile:"Assets/Scene.msl",encoding:.utf8)
    source+="""

    kernel void probe(device float4 *v [[buffer(0)]],uint i [[thread_position_in_grid]]) {
        float4 point=v[i];
        v[i].w=-apparentPoint(float3(point.x,-point.z,0.),1.777,float3(0.,point.y,0.)).y;
    }
    """
    let lib=try device.makeLibrary(source:source,options:nil)
    guard let fn=lib.makeFunction(name:"probe"),
          let queue=device.makeCommandQueue(),let cmd=queue.makeCommandBuffer(),
          let e=cmd.makeComputeCommandEncoder() else {return false}
    let pipeline=try device.makeComputePipelineState(function:fn)
    var cases=[SIMD4<Float>]()
    for i in 0...24 {
        let eye:Float=0.013*pow(220,Float(i)/24)
        for j in 0...24 {
            let d:Float=0.006*pow(100,Float(j)/24)
            for k in 0...384 {cases.append(SIMD4(Float(k)/128,eye,d,0))}
        }
    }
    let n=cases.count
    guard let input=device.makeBuffer(bytes:cases,length:n*MemoryLayout<SIMD4<Float>>.stride,
                                      options:.storageModeShared) else {return false}
    e.setComputePipelineState(pipeline)
    e.setBuffer(input,offset:0,index:0)
    e.dispatchThreads(MTLSize(width:n,height:1,depth:1),
                      threadsPerThreadgroup:MTLSize(width:pipeline.threadExecutionWidth,height:1,depth:1))
    e.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()
    guard cmd.status == .completed else {return false}
    let measured=input.contents().bindMemory(to:SIMD4<Float>.self,capacity:n)
    var maximum=0.0
    for i in 0..<n {
        let p=SIMD4<Double>(measured[i])
        guard p.w.isFinite,p.w>0,p.w<p.z else {return false}
        // Locate the crossing independently by bisection on the
        // horizontal coordinate, using sin(a)=n*sin(b) directly.
        var left=0.0,right=p.x
        for _ in 0..<48 {
            let x=(left+right)/2
            let sineAir=x/hypot(x,p.y)
            let sineWater=(p.x-x)/hypot(p.x-x,p.z)
            if sineAir > sqrt(1.777)*sineWater {right=x} else {left=x}
        }
        let d=p.x==0 ? p.z/sqrt(1.777):p.y*(p.x-left)/left
        maximum=max(maximum,abs(p.w-d))
    }
    print("Snell",n,"points. Maximum vertical error (mm)",1000*maximum)
    return maximum<0.000002
}
do {
    if try !check() {exit(1)}
} catch {print(error);exit(1)}
