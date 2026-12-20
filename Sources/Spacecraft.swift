import simd

// The ferry and floating quay are original diorama pieces. Y points to
// the nose. Distinct parts share the same engineering scale even when
// the traveller moves several hundred kilometres above the port.
private enum Livery {
    static let white=rgb(0xeceae0), tile=rgb(0xe1e0d9), zinc=rgb(0x8e9698)
    static let black=rgb(0x292e34), rubber=rgb(0x141a21), glass=rgb(0x102e48)
    static let blue=rgb(0x10506a), mint=rgb(0x70c9b8), orange=rgb(0xe56028)
    static let warm=rgb(0xfbba63), bronze=rgb(0xac7541)
}

extension Mesh {
    private func gasket(_ a:V,_ b:V,_ radius:Float,_ width:Float,_ pigment:V,_ finish:Float=1,_ count:Int=48) {
        let z=normalize(b-a),x=normalize(cross(z,abs(z.y)>0.92 ? east:up)),y=cross(z,x)
        let first=start
        for j in 0...count {
            let theta=tau*Float(j)/Float(count)
            let axis=x*cos(theta)+y*sin(theta)
            let outside=axis*radius,inside=axis*(radius-width)
            add(a+outside,axis,pigment,finish)
            add(b+outside,axis,pigment,finish)
            add(b+outside,z,pigment,finish)
            add(b+inside,z,pigment,finish)
            add(b+inside,-axis,pigment,finish)
            add(a+inside,-axis,pigment,finish)
            add(a+inside,-z,pigment,finish)
            add(a+outside,-z,pigment,finish)
            if j<count {
                for k:UInt32 in [0,2,4,6] {
                    let i=first+UInt32(j)*8+k
                    face(i,i+8,i+9,i+1)
                }
            }
        }
    }
    private func nozzle(_ end:V,_ height:Float,_ r:Float) {
        let top=end+up*height
        let ink=Livery.black
        gasket(end,end+up*0.063,r+0.023,0.054,ink,1)
        rod(end+up*0.017,top,r,r*0.31,Livery.zinc,1,56)
        rod(end+up*0.012,end+up*0.022,r*0.954,r*0.963,Livery.rubber,0,56)
        for i in 1...9 {
            let t=Float(i)/10
            let a=end+height*t*up
            let size=r*(1-0.69*t)+0.014
            rod(a,a+up*0.024,size,size,ink,1,40)
        }
    }
    private func flange(_ y:Float,_ r:Float,_ h:Float,_ c:V,_ count:Int=32) {
        rod(up*(y-h*0.5),up*(y+h*0.5),r,r,c,1,112)
        for k in 0..<count {
            let a=dir(tau*Float(k)/Float(count))
            let p=up*y+a*(r-0.015)
            rod(p,p+a*0.033,min(0.028,h*0.29),min(0.026,h*0.26),Livery.zinc,1,6)
        }
    }
    private func liveryMark(_ y:Float,_ r:Float,_ size:Float) {
        // Inlaid river bend and sunrise wrap around the tank.
        for side:Float in [0,Float.pi] {
            for j in 0..<32 {
                func point(_ x:Float,_ h:Float)->V {dir(side+size*x/r)*r+up*(y+h*size)}
                let x=Float(j)/16-1,b=x+1/16
                let a=0.24*sin(x*3.75),h=0.24*sin(b*3.75)
                let aa=(1-x*x)*0.29,hh=(1-b*b)*0.29
                quad(point(x,a),point(b,h),point(b,h+hh),point(x,a+aa),Livery.blue,0,dir(side))
                quad(point(x,a-0.079),point(b,h-0.079),point(b,h-hh*0.63-0.081),point(x,a-aa*0.63-0.081),Livery.mint,0,dir(side))
            }
            let n=dir(side-size*0.28/r)
            let p=n*(r-0.045*size)+up*(y+0.47*size)
            rod(p,p+n*0.055*size,0.235*size,0.235*size,Livery.orange,0,42)
        }
    }
    func liftStage() {
        let shell=Livery.white,ink=Livery.black
        let white=Livery.tile,zinc=Livery.zinc
        // Open collar around the upper engine. The outer diameter matches
        // the service ring above it, including during the initial coast.
        gasket(-up*2.6,.zero,2.37,0.147,ink,1,100)
        rod(-up*24.5,-up*2.59,2.37,2.37,shell,9,112)
        rod(-up*24.72,-up*23.54,2.1,2.42,ink,1,112)
        for y:Float in [-23.56,-21,-15.24,-6.3,-3.1,-0.22] {
            flange(y,2.407,0.092,y < -21.1 ? ink:zinc,48)
        }
        for t in 0..<12 {
            let a=Float(t)*tau/12
            let n=dir(a),x=cross(up,n)
            block(n*2.37-up*1.57,x*0.046,up*1.19,n*0.037,zinc,1)
            for h:Float in [-15.11,-2.76] {
                block(n*2.376+up*h,x*0.22,up*0.055,n*0.019,white,1)
            }
            for h:Float in [-21.24,-3.59] {
                block(n*2.371+up*h,x*0.083,up*0.19,n*0.015,Livery.blue,0)
            }
        }
        for s:Float in [-1,1] {
            let q=east*s*2.368
            rod(q-up*22,q-up*0.18,0.118,0.114,zinc,1,12)
            for j in 1...14 {
                let p=q-up*(Float(j)*1.44)
                rod(p,p+up*0.126,0.135,0.135,ink,1)
            }
        }
        // Slim service fairings with bracketed feet.
        for j in 0..<4 {
            let dirn=dir(Float(j)*tau/4+tau/8),x=cross(up,dirn)
            let lower=dirn*2.38-up*24
            let upper=dirn*2.59-up*17
            rod(lower,upper,0.189,0.091,ink,1,12)
            rod(upper,dirn*2.287-up*16.6,0.092,0.092,ink,1,12)
            block(lower,x*0.285,up*0.13,dirn*0.29,zinc,1)
            let p=dirn*2.51-up*3.86
            block(p,x*0.643,up*0.92,dirn*0.089,ink,1)
            for t in -4...4 {
                block(p+up*(Float(t)*0.18),x*0.62,up*0.014,dirn*0.112,zinc,1)
            }
        }
        rod(-up*20.923,-up*19.39,2.381,2.381,Livery.blue,0,104)
        rod(-up*19.31,-up*19.16,2.381,2.381,Livery.mint,1,104)
        liveryMark(-10.34,2.383,1.36)
        for k in 0..<6 {
            let p=dir(Float(k)*tau/6)*1.415-up*26.35
            nozzle(p,1.86,0.645)
        }
        nozzle(-up*26.35,1.86,0.674)
    }

    func orbitalFerry() {
        let ivory=Livery.white,rubber=Livery.rubber,ink=Livery.black,zinc=Livery.zinc
        nozzle(-up*1.32,1.61,0.99)
        rod(.zero,up*0.27,2.35,2.35,ink,1,90)
        // Wrapped service module with thermal blankets and radiators.
        rod(up*0.25,up*5.17,2.148,2.148,Livery.bronze,2,96)
        for h:Float in [0.274,1.4,4.41,5.11] {flange(h,2.211,0.145,zinc)}
        for j in 0..<20 {
            let phi=Float(j)*tau/20
            let z=dir(phi),x=cross(up,z)
            block(z*2.128+up*2.78,x*0.018,up*2.39,z*0.058,zinc,1)
            if j%10==0 {
                let p=z*2.201+up*2.95
                rod(p-z*0.11,p+z*0.14,0.331,0.303,ink,1,30)
                rod(p+z*0.13,p+z*0.221,0.152,0.152,zinc,1,30)
            } else if (2...8).contains(j%10) {
                let base=z*2.151+up*2.88
                block(base,x*0.315,up*1.346,z*0.032,ivory,0)
                for k in -11...11 {
                    block(base+up*Float(k)*0.107+z*0.032,x*0.3,up*0.011,z*0.005,zinc,1)
                }
            }
            if j%5==0 {
                let p=z*2.165+up*0.82
                block(p,x*0.276,up*0.263,z*0.116,ivory,0)
                for side:Float in [-1,1] {
                    let nozzle=p+z*0.082+x*side*0.284
                    rod(nozzle,nozzle+x*side*0.085,0.074,0.114,ink,1,14)
                }
            }
        }
        // Cylindrical common room, forward observation saloon, and the
        // graphite neck with a mechanical capture collar at the bow.
        flange(5.216,2.363,0.235,ink)
        rod(up*5.285,up*10.31,2.333,2.333,ivory,9,112)
        rod(up*10.285,up*12.87,2.335,1.477,ivory,6,112)
        rod(up*12.85,up*13.55,1.484,1.176,rubber,1,96)
        rod(up*13.52,up*13.83,1.155,1.11,zinc,1,96)
        flange(13.79,1.168,0.154,ivory)
        gasket(up*13.85,up*14.045,0.987,0.178,ink,1,72)
        rod(up*13.839,up*13.90,0.87,0.87,rubber,0,72)
        for j in 0..<8 {
            let a=Float(j)*tau/8
            let z=dir(a),x=cross(up,z)
            let p=z*2.314+up*9
            // The window is recessed; retain the hull between openings.
            extrusion(p,z*0.094,x*0.844,up*0.97,0.386,ink,1,9)
            extrusion(p+z*0.079,z*0.023,x*0.739,up*0.844,0.344,zinc,1,9)
            extrusion(p+z*0.113,z*0.018,x*0.701,up*0.807,0.322,Livery.glass,3,9)
            for side:Float in [-1,1] {
                let frame=p+z*0.114+x*(side*0.788)
                for k in -2...2 {
                    let pin=frame+up*(Float(k)*0.228)
                    rod(pin,pin+z*0.013,0.016,0.016,zinc,1,8)
                }
            }
            let t=z*1.05+up*13.891
            rod(t,t+up*0.14,0.058,0.043,Livery.bronze,1,8)
            let jet=z*2.135+up*11.22
            block(jet,x*0.187,up*0.128,z*0.055,ink,1)
            rod(jet+z*0.029,jet+z*0.11,0.065,0.089,zinc,1,18)
        }
        liveryMark(7.03,2.351,0.716)
        for h:Float in [5.5,5.9,10.28] {flange(h,2.349,0.056,zinc)}
        rod(up*5.52,up*5.88,2.351,2.351,Livery.blue,1,100)
        for side:Float in [-1,1] {
            let b=east*2.331*side
            extrusion(b+up*6.915,east*0.106,south*0.646,up*0.925,0.437,ink,1,9)
            extrusion(b+up*6.915+east*side*0.077,east*0.061,south*0.59,up*0.884,0.435,ivory,0,9)
            let p=b+up*7.1+east*side*0.15
            rod(p,p+east*side*0.053,0.27,0.266,zinc,1,34)
            rod(p,p+east*side*0.063,0.212,0.212,Livery.glass,3,34)
        }
    }

    func solarWing() {
        let z=Livery.zinc
        rod(.zero,south*8.19,0.106,0.077,z,1,16)
        for k in 0..<5 {
            let origin=south*(1.24+1.544*Float(k))
            for side:Float in [-1,1] {
                let mid=origin+up*side*0.882
                block(mid,east*0.037,up*0.76,south*0.751,z,1)
                for j in -1...1 {
                    for s in -1...1 {
                        let p=mid+up*(Float(j)*0.496)+south*(Float(s)*0.486)
                        block(p,east*0.041,up*0.237,south*0.233,rgb(0x183761),5)
                    }
                }
                block(mid+up*side*0.756,east*0.058,up*0.026,south*0.769,z,1)
            }
            for edge:Float in [-1,1] {
                let p=origin+south*edge*0.748
                rod(p-up*1.67,p+up*1.67,0.035,0.035,Livery.bronze,1)
            }
        }
    }

    func floatingPort() {
        let z=Livery.zinc,ink=Livery.black,white=Livery.white,amber=rgb(0xd4953c)
        let paint=rgb(0xa44830)
        box(-up*0.85,V(61.2,4.5,46.1),ink,7)
        box(up*0.8,V(61.24,1.11,46.14),paint,1)
        for side:Float in [-1,1] {
            box(V(18*side,2,0),V(25.1,1.56,46),z,7)
            box(V(0,2,side*14.4),V(10.91,1.55,17.36),z,7)
            box(V(0,2.808,side*18),V(60.31,0.024,0.115),white,7)
            for k in -14...14 {
                let edge=V(2*Float(k),2.756,22.93*side)
                rod(edge,edge+up*1.066,0.029,0.026,amber,1,5)
                if k%2==0 {box(edge+up*1.065,V(0.11,0.112,0.067),white,4)}
            }
            for h:Float in [3.34,3.81] {
                rod(V(-28.8,h,22.93*side),V(28.8,h,22.93*side),0.032,0.032,amber,1,5)
            }
            for j in -5...5 {
                let p=V(Float(j)*5,1.79,side*23.16)
                rod(p-up*2.1,p+up*0.42,0.398,0.398,ink,1,12)
            }
            for i in -6...6 {
                let p=V(0,2.846,side*6.12)
                block(p+east*Float(i)*0.84,east*0.305+south*0.24,up*0.009,south*0.236,amber,0)
            }
        }
        // The dark well runs beneath the vehicle. Gantry tubes and clamps
        // terminate on the mounting ring, leaving the flight path open.
        for i in 0..<8 {
            let theta=Float(i)*tau/8+tau/16
            let z0=dir(theta)
            let x=cross(up,z0)
            let foot=z0*5.95+up*2.68
            let end=z0*3.7+up*8.317
            for s:Float in [-1,1] {
                rod(foot+x*s*0.95,end+x*s*0.37,0.238,0.196,ink,1,12)
                rod(foot-x*s*0.95,end+x*s*0.37,0.091,0.094,z,1,12)
            }
            box(foot,V(1,0.41,1),ink,1)
            let light=end+up*0.431
            rod(end,light,0.28,0.22,amber,1)
            rod(light,light-z0*1.27,0.092,0.13,ink,1)
            let tip=light-z0*1.27
            block(tip,x*0.26,up*0.16,z0*0.103,z,1)
        }
        gasket(up*7.95,up*8.457,4.51,1.72,ink,1,80)
        gasket(up*8.419,up*8.469,4.56,0.26,amber,1,80)
        // Red oxide lattice tower, lightning mast, diagonal service
        // bridges, fixed umbilical trunks and maintenance stair flights.
        let center=V(-8.86,2.78,-6.39)
        for x:Float in [-1,1] {
            for y:Float in [-1,1] {
                let corner=center+east*x*2.13+south*y*2.13
                for j in 0..<11 {
                    let p=corner+up*4.42*Float(j)
                    let col=(j/2)%2==0 ? paint:white
                    box(p+up*2.21,V(0.341,4.42,0.341),col,1)
                    let b=j%2==0 ? p:p+up*4.42
                    let h=up*(j%2==0 ? 4.42:-4.42)
                    if x<0 {rod(b,b+h+east*4.26,0.122,0.118,col,1)}
                    if y<0 {rod(b,b+h+south*4.26,0.122,0.118,col,1)}
                }
                rod(corner+up*48.1,corner+up*55.7,0.096,0.042,z,1,12)
                oval(corner+up*55.7,V(repeating:0.149),Livery.orange,4)
            }
        }
        box(center-south*1.03+up*24,V(2.21,48,1.85),z,1)
        for k in 0..<11 {
            let p=center+up*4.42*Float(k)
            box(p,V(4.69,0.179,4.69),ink,7)
            for j in 0..<17 {
                let x=(Float(j)-8)*0.216*(k%2==0 ? 1:-1)
                let step=p+V(x,Float(j+1)*0.26,0.601)
                box(step,V(0.235,0.074,1.11),z,1)
            }
            if k%3==0 || k==9 {
                let toward=normalize(-V(center.x,0,center.z)),n=cross(up,toward)
                let a=p+toward*2.56
                let b=p+toward*7.67
                block((a+b)*0.5,n*1.02,up*0.182,toward*2.84,ink,1)
                for s:Float in [-1,1] {
                    for j in 0...6 {
                        let x=a+n*s*0.957+toward*Float(j)*0.89
                        rod(x,x+up*1.16,0.054,0.054,paint,1)
                        if j<6 {rod(x,x+up*1.16+toward*0.89,0.046,0.046,paint,1)}
                    }
                    let r=a+n*s*0.957+up*1.16
                    rod(r,r+toward*5.35,0.076,0.076,white,1)
                }
            }
        }
        for j in 0..<5 {
            let q=center+south*2.37+east*(Float(j)*0.313-0.96)
            rod(q,q+up*43.2,0.115,0.115,j==3 ? amber:z,1,12)
        }
        for j in 0..<4 {
            let p=V(12.7+Float(j)*4.055,2.8,-13.75)
            rod(p,p+up*5.4,1.77,1.77,white,1,32)
            oval(p+up*5.38,V(1.76,1.211,1.76),white,1,24)
            rod(p+up*3.81,p+up*4.17,1.79,1.79,Livery.blue,1,36)
            rod(p+up*6.3,p+up*6.81,0.396,0.356,ink,1,16)
            for k in 0..<3 {
                let b=p+V(-0.33+0.33*Float(k),0.237+0.25*Float(k),1.671)
                rod(b,b+south*8,0.12,0.12,z,1)
                rod(b+south*8,b+south*8-up*1.05,0.128,0.131,z,1)
            }
        }
        for j in 0..<3 {
            let p=V(-23.73,2.81,Float(j)*5.16-4.2)
            box(p+up*1.17,V(6.4,2.43,3.89),j==1 ? Livery.blue:white,7)
            for i in -10...10 {box(p+V(Float(i)*0.289,1.13,1.976),V(0.074,2.37,0.109),z,1)}
        }
    }

    // Inside the observation bay. The wall really has an opening with
    // multiple inset seals. Leaning changes occlusion of the panorama.
    func observationCupola() {
        let ecru=rgb(0xcbc7b9),birch=rgb(0xdbb689),z=Livery.zinc
        let ink=Livery.black,seal=Livery.rubber
        func rim(_ w:Float,_ h:Float,_ r:Float,_ depth:Float)->[V] {
            var ring=[V]()
            for q in 0..<4 {
                let sx:Float=(q==0 || q==3) ? 1:-1
                let sy:Float=q<2 ? 1:-1
                for i in 0...16 {
                    let a=(Float(q)+Float(i)/16)*tau/4
                    ring.append(V(sx*(w-r)+r*cos(a),sy*(h-r)+r*sin(a),depth))
                }
            }
            return ring
        }
        let profile:[(Float,Float,Float,Float,V,Float)]=[
            (0.730,0.512,0.283,-0.258,ink,1),
            (0.735,0.517,0.283,-0.221,z,1),
            (0.748,0.529,0.283,-0.211,seal,0),
            (0.754,0.539,0.29,-0.181,ink,1),
            (0.781,0.565,0.31,-0.115,z,1),
            (0.785,0.569,0.31,-0.078,seal,0),
            (0.811,0.594,0.321,-0.065,ecru,1),
            (0.841,0.627,0.351,0.005,Livery.white,0),
            (0.852,0.64,0.352,0.013,z,1),
            (0.924,0.712,0.43,0.013,ecru,0),
            (0.935,0.723,0.44,0.001,seal,1),
            (0.962,0.752,0.451,0.001,ink,0),
            (0.979,0.767,0.45,0.02,birch,10),
            (1.047,0.83,0.462,0.036,birch,10),
            (1.077,0.864,0.49,0.011,ecru,0),
            (1.5,1.27,0.54,0.011,ecru,0),
            (1.71,1.44,0.54,0.253,ink,0),
            (1.71,1.44,0.54,3.81,ecru,0)]
        var prev=[V]()
        for (w,h,r,d,c,m) in profile {
            let ring=rim(w,h,r,d)
            if !prev.isEmpty {
                for j in ring.indices {
                    let k=(j+1)%ring.count
                    quad(prev[j],ring[j],ring[k],prev[k],c,m)
                }
            }
            prev=ring
        }
        func stud(_ base:V,_ size:Float) {
            rod(base,base+south*0.004,size,size,ink,1,14)
            rod(base+south*0.002,base+south*0.008,size*0.78,size*0.75,z,1,12)
            rod(base+south*0.008,base+south*0.0082,size*0.379,size*0.375,seal,0,6)
        }
        for side:Float in [-1,1] {
            for j in -4...4 {
                stud(V(Float(j)*0.112,side*0.673,0.013),0.0121)
            }
            for j in -2...2 {
                stud(V(side*0.889,Float(j)*0.129,0.013),0.0121)
            }
            for vertical:Float in [-1,1] {
                for j in 1...5 {
                    let a=Float(j)*tau/24
                    stud(V(side*(0.487+0.397*cos(a)),vertical*(0.28+0.397*sin(a)),0.013),0.0121)
                }
            }
            // Polymer grips, pivot bosses and warm-white handrail lights.
            let gap=side*1.006
            for y:Float in [-0.36,0.36] {
                let p=V(gap,y,0.036)
                rod(p,p+south*0.046,0.074,0.062,ink,1,28)
                rod(p+south*0.046,p+south*0.166,0.036,0.034,z,1,28)
                rod(p+south*0.164,p+south*0.174,0.047,0.044,ink,1,28)
                stud(p+south*0.174,0.016)
            }
            let b=V(gap,0,0.154)
            rod(b-up*0.369,b+up*0.369,0.029,0.029,z,1,32)
            rod(b-up*0.292,b+up*0.292,0.033,0.033,Livery.blue,0,32)
            for j in -21...21 {
                let p=b+up*Float(j)*0.012
                rod(p,p+up*0.002,0.0336,0.0336,ink,0,22)
            }
            for i:Float in [-1,1] {
                let p=b+up*(0.283*i)
                rod(p-up*0.014,p+up*0.014,0.034,0.034,Livery.orange,0,32)
            }
            let edge=east*side*1.313
            extrusion(edge+south*0.053,south*0.066,east*0.201,up*0.912,0.139,rgb(0x545c5f),0,10)
            extrusion(edge+south*0.111,south*0.014,east*0.183,up*0.898,0.135,ink,0,10)
            for j in -6...7 {
                block(edge+south*0.137+up*(Float(j)*0.027+0.43),east*0.119,up*0.006,south*0.004,seal)
            }
            for j in -2...2 {
                let p=edge-up*0.427+east*Float(j)*0.058+south*0.129
                rod(p,p+south*0.023,0.023,0.023,z,1,16)
                let col=j==2 ? Livery.orange:Livery.white
                rod(p+south*0.023,p+south*0.036,0.017,0.017,col,0,16)
            }
            let strips=east*(1.507*side)
            block(strips+south*0.132,east*0.014,up*0.641,south*0.006,rgb(0xffd5a3),4)
            let m=edge+south*0.142-up*0.046
            extrusion(m,south*0.011,east*0.157,up*0.241,0.023,z,1,5)
            extrusion(m+south*0.012,south*0.006,east*0.149,up*0.232,0.018,Livery.rubber,0,5)
            block(m+south*0.02,east*0.139,up*0.217,south*0.002,Livery.blue,8)
            for j in 0..<3 {
                let q=V(0.884*side,0.142+Float(j)*0.065,0.021)
                rod(q,q+south*0.004,0.013,0.013,j==2 ? Livery.warm:Livery.mint,4,12)
            }
        }
        // A recessed sill, hinges and guide lights.
        extrusion(V(0,-0.749,0.137),east*0.57,up*0.053,south*0.181,0.024,ink,1,6)
        extrusion(V(0,-0.706,0.136),east*0.581,up*0.013,south*0.181,0.009,birch,10,5)
        for j in -10...10 {
            let p=V(Float(j)*0.04,-0.669,0.029)
            block(p,east*0.014,up*0.002,south*0.004,Livery.mint,4)
        }
    }
}
