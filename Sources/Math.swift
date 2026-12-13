import Foundation
import simd

typealias V = SIMD3<Float>
typealias P = SIMD2<Float>
typealias F = SIMD4<Float>
typealias M = simd_float4x4
let up = V(0,1,0), east = V(1,0,0), south = V(0,0,1), tau = Float.pi*2
func sat(_ a:Float)->Float { max(0,min(1,a)) }
func smooth(_ a:Float,_ b:Float,_ x:Float)->Float { let t = sat((x-a)/(b-a)); return t*t*(3-2*t) }
func dir(_ a:Float)->V { V(sin(a),0,cos(a)) }
func rgb(_ i:Int)->V { V(Float(i>>16),Float(i>>8&255),Float(i&255))/255 }
struct RNG:Codable {
    var seed:UInt64 = 81
    mutating func r(_ a:Float = 0,_ b:Float = 1)->Float {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return a+(b-a)*Float(seed>>40)/16777216
    }
}
