import Foundation
import simd

// Blue dorsal strip, warm underparts and a white cheek reach into the
// moving collar. All pigment lives in the feather's local frame.
private func riparianMask(_ north:Bool,_ p:V)->V {
    let y=p.y,z=p.z
    let cheek=abs(p.x)
    let line=y-0.073-0.092*z
    let cream=rgb(0xfff7df)
    let black=rgb(0x15212a)
    if north {
        let mantle=rgb(0x738499)
        let crown=smooth(-0.112,0.14,line)
        let stripe=1-smooth(0.062,0.167,abs(line-0.046*z))
        let c=avianMix(cream,mantle,crown)
        return avianMix(c,black,stripe*smooth(0.21,0.47,cheek))
    }
    var pigment=avianMix(rgb(0x10445c),rgb(0x20859c),smooth(0.041,0.728,y))
    let chin=1-smooth(-0.49,-0.23,y)
    let collar=smooth(0.39,0.77,-z)*smooth(-0.16,0,0.079-y)
    pigment=avianMix(pigment,cream,max(chin*smooth(-0.06,0.58,z),collar))
    let stripe=smooth(-0.43,-0.38,line)*smooth(-0.142,-0.214,line)
    pigment=avianMix(pigment,rgb(0x1ba8b9),stripe*smooth(-0.06,0.46,z))
    let oval=length(P((y+0.104-z*0.29)/0.227,(z+0.084)/0.507))
    pigment=avianMix(pigment,rgb(0xe98d25),1-smooth(0.79,1.069,oval))
    let brow=length(P((y-0.206)/0.166,(z-0.629)/0.229))
    pigment=avianMix(pigment,rgb(0xf39432),1-smooth(0.59,1.081,brow))
    let mask=length(P((y-0.115)/0.203,(z-0.529)/0.529))
    return avianMix(pigment,black,(1-smooth(0.58,1,mask))*smooth(0.15,0.55,cheek))
}

extension Mesh {
    func streamPlumage(_ north:Bool,_ level:Int,_ bob:Float,_ hf:AvianFrame,
                       _ form:BirdForm,_ beak:Float,_ spread:Bool,_ carrying:Bool) {
        let unit:Float=0.001
        let first=i.count
        let frame=AvianFrame(origin:up*bob,right:east,up:up,forward:south)
        let belly=rgb(north ? 0xf1e5ce:0xee8c24),back=rgb(north ? 0x7c8ba1:0x115c73)
        let chest:Float=north ? 21:25
        let h:Float=spread ? 1:north ? 4:9
        let trunk=FeatherSection(rings:[
            F(-47,7,0,0),F(-40,6,9,8),F(-30,2,14.5,13),F(-16,-1,19,chest*0.84),
            F(0,0,21,chest),F(13,h*0.32,20.5,chest),F(23,h*0.66,17.5,21),
            F(31,3+h,14,16),F(37,6+h,9,11),F(40,8+h,0,0)])
        featherBody(trunk,frame,unit,level,98) { p,y,t in
            let inclined=y+0.011*p.z
            var c=avianMix(belly,back,smooth(0.187,0.47,inclined))
            c=avianMix(c,rgb(0xfff5e3),smooth(31.5,37,p.z))
            let flank=1-smooth(-28,-14,p.z)
            if north {
                c=avianMix(c,rgb(0xb3693f),flank*smooth(0.31,-0.69,y))
            } else {
                let center=smooth(12,5,abs(p.x))*smooth(0.57,0.91,y)
                c=avianMix(c,rgb(0x20aec9),center)
            }
            return c
        }

        let crown=FeatherSection(rings:[
            F(-1.29,0.08,0,0),F(-1.097,0.07,0.443,0.431),F(-0.779,0.071,0.729,0.796),
            F(-0.508,0.047,0.942,0.938),F(-0.14,0.056,0.997,0.99),
            F(0.266,0.014,0.95,0.899),F(0.512,-0.028,0.829,0.789),
            F(0.754,-0.081,0.569,0.547),F(0.919,-0.086,0.334,0.328),F(1.012,-0.105,0,0)])
        let head:Float=north ? 0.0186:0.0216
        featherBody(crown,hf,head,level,99) { p,_,_ in riparianMask(north,p) }
        pelt(first,"down",form.lengthMM*0.00116)
        if !north && level>0 {
            // Turquoise bars in the kingfisher's crown follow its gaze.
            for j in 0..<9 {
                let t=0.257+0.053*Float(j)
                for k in -6...6 {
                    let a=Float(k)*0.19+0.089*Float(j%2)
                    let n=hf.dir(V(sin(a),cos(a),0))
                    let root=hf.point(crown.point(t+0.015,a)*head)-0.00034*n
                    let tip=hf.point(crown.point(t-0.071,a)*head)+0.00052*n
                    let width=avianSafeNorm(cross(n,tip-root))*(0.00113+0.00032*cos(Float(j*13+k)))
                    let edge=rgb(0x48bdd4)
                    quill(root,tip,width,n*0.00059,n,rgb(0x156877),edge,0.89,1,a)
                }
            }
        }
        for s:Float in [-1,1] {
            let p=hf.point(V(s*0.924,0.117,0.286)*head)
            if level>0 {
                birdEye(p,hf.dir(V(s,0.137,0.31)),hf.up,head*(north ? 0.136:0.147),
                        rgb(0x463027),rgb(north ? 0x262735:0x223336))
            } else {
                oval(p,V(repeating:head*0.169),rgb(0x161414),22,7)
            }
        }
        let tip=V(0,-0.002,beak-0.031)
        let root=V(0,-0.002,0.682*head)
        birdBill(hf,root,tip,form.billWidthMM*0.00053,form.billDepthMM*0.00049,
                 rgb(0x171d23),rgb(north ? 0x474343:0x252935),level)
        if carrying {
            let mouth=hf.point(avianMix(root,tip,0.654))
            let fish=AvianFrame(origin:mouth,right:-hf.forward,up:hf.up,forward:hf.right)
            let shape=FeatherSection(rings:[F(-29,3,0,0),F(-23,1,1.1,1.5),F(-11,0,2,5),F(0,-1,3,5.4),
                                            F(11,0,3.2,4),F(18,0,1.9,2.2),F(20,0,0,0)])
            featherBody(shape,fish,unit,min(1,level),7) { _,y,_ in
                avianMix(rgb(0xdce6d8),rgb(0x516f77),smooth(-0.5,0.91,y))
            }
            for s:Float in [-1,1] {
                oval(fish.point(V(0.0026*s,0.0016,0.012)),V(repeating:0.001),rgb(0x171719),22,8)
                let b=fish.point(V(0,0.002,-0.024))
                quill(b,b+fish.forward*(-0.009)+fish.up*(0.005*s),fish.up*0.003,fish.right*0.001,
                      fish.right,rgb(0x789997),rgb(0x90abb2),0.21,1,s)
            }
        }
    }

    func streamFan(_ north:Bool,_ level:Int,_ offset:Float,_ pitch:Float,_ spread:Float) {
        let back=V(0,sin(pitch),-cos(pitch))
        let axis=V(0,cos(pitch),sin(pitch))
        let hue=rgb(north ? 0x364052:0x136786)
        let margin=rgb(north ? 0x999ba6:0x1d9dba)
        let n=level==0 ? 3:6
        for s:Float in [-1,1] {
            for j in 0..<n {
                let u=Float(j+1)/Float(n)
                let a=V(s*0.009*u,0.009+offset,-0.026)
                let reach:Float=j==0 ? 0.0435:0.0435*(1-0.13*u*u)
                let widen=u*s*(north ? 0.016:0.012)*spread
                let b=a+back*reach+V(0.004*u*s+widen,-0.0041*u,0)
                let width:Float=(0.024+0.015*spread)/Float(n)
                quill(a,b,east*width,axis*0.00137,axis,hue,margin,north ? 0.34:0.052,level,u)
            }
        }
    }

    func foldedStreamWing(_ north:Bool,_ level:Int,_ bob:Float,_ s:Float,_ flutter:Float) {
        let normal=east*s
        let layers=level==0 ? 1:4
        let mantle=rgb(north ? 0x66788f:0x095469)
        let primary=rgb(north ? 0x394256:0x0b3750)
        let pale=rgb(north ? 0x969eae:0x1c9cac)
        let top:Float=north ? 0.0156:0.0213
        func position(_ y:Float,_ z:Float,_ l:Float)->V {
            let rear=smooth(-0.009,-0.059,z)
            let surface:Float=1.061-0.38*y*y-0.47*rear
            let side=surface-0.193*smooth(0.008,0.029,z)
            let v=top*(y*(1-0.56*rear)+0.091)+bob
            return V(s*(0.021*(side+rear*flutter)+l),v-0.004*rear,z)
        }
        for layer in 0..<layers {
            let n=level==0 ? 5:layer==0 ? 10:9
            for j in 0..<n {
                let u=Float(j)/Float(n-1)
                let seed=Float(layer*n+j)*2.4152
                let y=0.901-u*1.39+0.061*cos(seed)
                let lvl=Float(layer)/3
                let z:Float=layer==0 ? -0.056+u*0.023:-0.0442+0.049*lvl+u*0.0077
                let a=position(y+0.138,0.031*lvl+0.003-0.0096*u,-0.0057)
                let tip=position(y-0.21,z+0.0016*sin(4.2*seed),0.00144*lvl)
                let rise=avianSafeNorm(normal+up*0.59*y)
                let edge=avianSafeNorm(cross(rise,tip-a))*s
                let width:Float=level==0 ? 0.0085:0.00457
                let color=layer==0 ? primary:avianMix(primary,mantle,0.43+0.561*lvl)
                let band:Float=north ? 0.107:layer<2 ? 0.082:0.463
                quill(a,tip,edge*width,rise*0.00487,rise,color,pale,band,level,seed,0.74)
            }
        }
    }
}
