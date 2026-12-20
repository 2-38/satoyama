import Foundation
import simd

// The glazed roof uses the same silicon cells as a rooftop installation.
// This gauge reports relative incident light on the panel, never electrical
// yield. The angle matches RoofPlant.pvModule and the local solar clock.
enum StationPower {
    static let view=Camera.watch(from:V(-31.33,15.21,54.55),to:V(-25.08,9.56,49.36))
    static let meterOrigin=V(-25.324,9.182,50.848)
    static let roofY:Float=9.387
    static func sunlight(_ w:World)->Float {
        incidence(hour:w.hour,daylight:w.daylight,rain:w.rain)
    }
    static func incidence(hour:Float,daylight:Float,rain:Bool)->Float {
        let phase=(hour-6)*tau/24
        let altitude=sin(phase)+(daylight-12)*0.068
        let ray=normalize(V(-cos(phase),max(0.11,altitude),0.48))
        let light=smooth(0,0.43,altitude)*sat(dot(ray,normalize(V(0,1,0.386))))
        return light*(rain ? 0.22:1)
    }

    static func build(_ m:Mesh) {
        let ink=rgb(0x283332),alloy=rgb(0xa9b6ad),paint=rgb(0x285849),orange=rgb(0xffb749)
        m.pose()
        let roof=V(meterOrigin.x,roofY,49.236)
        let y=Railway.top+1.12-0.019
        let st=V(0,0,50.941)
        for j in -2...2 {
            let dx=Float(j)*3.051
            let p=st+east*(roof.x+dx)
            let h=Railway.elevation(P(p.x,p.z))-0.14
            m.box(p+up*((h+roofY)*0.5-0.06),V(0.147,roofY-h-0.12,0.157),paint,7)
            m.box(p+up*(h+0.242),V(0.352,0.54,0.31),alloy,24)
            let brace=p+up*(roofY-0.21)
            m.rod(brace-up*0.856,brace-south*1.368,0.043,0.043,alloy,63,7)
            m.box(brace-south*1.659,V(0.125,0.163,3.481),alloy,7)
            m.box(brace-south*1.659-up*0.086,V(0.166,0.018,3.481),paint,7)
        }
        m.box(roof-up*0.067,V(13.314,0.134,3.167),alloy,63)
        for side:Float in [-1,1] {
            let band=roof+south*(1.585*side)-up*0.06
            m.box(band,V(13.343,0.181,0.062),paint,7)
            m.box(band-up*0.08,V(13.341,0.019,0.066),orange)
            for j in -1...1 {
                m.box(roof+V(4.068*Float(j),-0.155,1.037*side),V(2.55,0.049,0.066),rgb(0xcddabc),110)
            }
        }
        for j in 0..<8 {
            for k:Float in [-1,1] {
                let center=roof+V((Float(j)-3.5)*1.638,0,0.744*k)
                if m.instanced {
                    m.fit(.pvModule,center,east,up,south,V(repeating:1),size:1.35,bounds:1.29)
                } else {
                    let n=normalize(V(0,1,0.386))
                    m.block(center+up*0.438,east*0.796,n*0.026,cross(east,n)*0.485,rgb(0x263a56),192)
                }
            }
        }
        // Back of the platform. Keep the stair approach and tactile strips open.
        for i in 0..<3 {
            let foot=V(-21.48+0.87*Float(i),y,51.56)
            m.box(foot-up*0.112,V(0.871,0.22,1.363),rgb(0x8c8a81),24)
            m.box(foot-up*1.59,V(0.773,2.82,0.817),rgb(0x77766e),24)
            m.extrusion(foot+up*0.91,up*0.914,east*0.409,south*0.313,0.033,alloy,63,2)
            m.box(foot+up*0.918+south*0.315,V(0.73,1.69,0.017),paint,7)
            for k in 0...6 {
                m.box(foot+V(0,0.31+0.057*Float(k),0.332),V(0.54,0.024,0.018),ink)
            }
            m.box(foot+V(0,1.43,0.332),V(0.196,0.046,0.018),orange,110)
            m.rod(foot+up*1.828,foot+up*2.11,0.069,0.069,ink,7)
            m.rod(foot+up*2.11,foot+up*2.11-south*0.63,0.066,0.066,ink,7)
        }
        let meter=meterOrigin
        m.extrusion(meter,east*1.752,up*0.154,south*0.063,0.024,ink,7,3)
        m.railwayLabel("日射",meter+V(-1.37,0,0.067),P(0.546,0.193),1,rgb(0xceedc7),110)
        for s:Float in [-1,1] {
            let sign=V(-26.93,8.556,48.54)
            m.railwayLabel("山あい駅",sign+south*0.051*s,P(1.68,0.258),s,rgb(0xf9ecd5),110)
            m.railwayLabel("YAMAAI",sign+south*0.051*s-up*0.226,P(1.04,0.076),s,alloy)
            if s>0 {m.extrusion(sign-up*0.06,east*1.02,up*0.27,south*0.048,0.037,paint,7,3)}
            let tip=sign+V(s*0.882,0.21,0)
            m.rod(tip,tip+up*0.59,0.019,0.019,ink,7)
        }
    }

    static func meter(_ m:Mesh,_ w:World,_ eye:V) {
        let o=meterOrigin
        if distance_squared(o,eye)>54*54 {return}
        m.pose()
        let value=sunlight(w)
        for j in 0..<16 {
            let on=value>=(Float(j)+0.5)/16
            let p=o+V(-0.904+0.166*Float(j),0,0.069)
            m.box(p,V(0.124,0.141,0.015),on ? rgb(0xb2d475):rgb(0x44514d),on ? 110:7)
        }
    }
}

extension AirShuttle {
    // Both terminals use the same 7.76 m landing surface. At the station
    // the west side opens onto a lift from the rail concourse. The jetty
    // has piles in the fixed approach channel, outside the ferry route.
    static let radius:Float=3.88
    static let platform:Float=6.251
    static let eyePost=V(-17.46,10.38,54.955)

    static func deck(_ m:Mesh,coast:Bool) {
        let dark=rgb(0x233b3c),alloy=rgb(0x949f9f),white=rgb(0xe8e7d8)
        let frame=rgb(0x356762),amber=rgb(0xe4a53d)
        let glass=rgb(0x153848),warm=rgb(0xe4c594)
        m.pose()
        for p in coast ? [station,harbour]:[station] {
            let wet=p==harbour
            let paint=wet ? rgb(0x3c696e):rgb(0x52645e)
            let n=64
            let rim=radius
            m.rod(p-up*0.352,p,rim,rim,paint,7,n)
            m.rod(p-up*0.284,p-up*0.226,rim+0.027,rim+0.027,white,7,n)
            m.rod(p-up*0.571,p-up*0.365,rim-0.4,rim-0.049,dark,7,n)
            for k in 0..<n {
                let a=tau*Float(k)/Float(n),q=dir(a),s=cross(up,q)
                func stripe(_ r:Float,_ width:Float,_ color:V) {
                    let foot=p+q*r+up*0.003
                    m.block(foot,s*(r*0.0493),up*0.002,q*width,color,7)
                }
                stripe(3.52,0.044,white)
                stripe(2.33,0.052,amber)
                if k%2==0 {stripe(3.746,0.021,amber)}
                if k%4==0 {
                    let b=p+q*3.826
                    m.rod(b-up*0.013,b+up*0.046,0.069,0.058,dark,7,10)
                    m.rod(b+up*0.045,b+up*0.077,0.049,0.047,rgb(0x79efbd),110,10)
                    m.rod(b+up*0.044,b+up*0.056,0.057,0.052,alloy,7,10)
                }
                if k%8==0 {
                    let b=p+q*2.98
                    m.rod(b-up*0.371,b-up*0.543,0.14,0.106,alloy,7)
                    m.rod(b-up*0.538,b-up*0.56,0.098,0.083,warm,110)
                }
            }
            for side:Float in [-1,1] {
                let mark=V(side*0.346,0,0.93)
                let n=normalize(cross(up,mark))
                m.block(p+V(side*0.346,0.003,0),mark,up*0.002,n*0.082,white,7)
                for sign:Float in [-1,1] {
                    let b=p+V(1.743*side,0,1.743*sign)
                    let foundation:Float=wet ? -0.82:Railway.elevation(P(b.x,b.z))-0.21
                    let a=V(b.x,foundation,b.z)
                    m.rod(a,b-up*0.372,0.222,0.217,frame,7,12)
                    m.rod(a,b-up*1.403,0.27,0.262,dark,7,12)
                    m.rod(b-up*0.832,b-up*0.348,0.256,0.427,alloy,63,12)
                    m.rod(b-up*1.61,b-up*0.39+V(0.72*side,0,0.72*sign),0.107,0.09,alloy,7,7)
                    if !wet {
                        m.rod(b-up*2.21,b-up*0.484-east*(side*1.63),0.083,0.091,frame,7,8)
                        m.rod(b-up*2.21,b-up*0.484-south*(sign*1.63),0.083,0.091,frame,7,8)
                    }
                }
            }

            // Service cabinet, ventilation and inset charging lead.
            let head=p+(wet ? south:east * -1)*3.466+(wet ? east:south)*1.23
            let w=wet ? east:south
            let v=wet ? south:-east
            m.block(head+up*0.382,w*0.302,up*0.382,v*0.131,alloy,7)
            m.block(head+up*0.491-v*0.138,w*0.231,up*0.195,v*0.013,dark)
            for j in 0..<4 {
                m.block(head+up*(0.352+Float(j)*0.083)-v*0.153,w*0.137,up*0.008,v*0.006,rgb(0x70cc84),110)
            }
            var previous=head+v*0.051+w*0.291+up*0.635
            for k in 1...20 {
                let t=Float(k)*tau/20
                let point=head+v*(0.051-0.131*t/tau)+w*(0.291+0.143*sin(t))+up*(0.409+0.226*cos(t))
                m.rod(previous,point,0.017,0.017,dark,7,5);previous=point
            }
        }
        // Lift and covered transfer. Bottom doors face the station stair,
        // upper doors face the circular landing area.
        // Keep the passage from the top tread (x = -17.94) to the
        // platform open. The entire lift, including the call rail, is
        // east of -16.78; the eastern landing fence is at -14.73.
        let wall=V(-15.784,platform,54.08)
        let floor=station.y-platform
        m.box(wall+up*(0.5*floor+1.179),V(1.776,floor+2.36,2.048),dark,7)
        for side:Float in [-1,1] {
            let bottom=side<0
            let door=wall+east*side*0.902+up*((bottom ? 0:floor)+1.092)
            m.box(door,V(0.049,2.169,1.679),alloy,7)
            for half:Float in [-1,1] {
                let wing=door+V(0.031*side,-0.008,half*0.389)
                m.box(wing,V(0.023,2.113,0.756),frame,7)
                m.box(wing+V(0.017*side,0.23,0),V(0.021,1.097,0.649),glass,109)
                m.box(wing+V(0.028*side,-0.316,0),V(0.023,0.072,0.749),amber,7)
                m.rod(wing+V(0.066*side,-0.061,0.273*half),wing+V(0.066*side,0.27,0.273*half),0.027,0.027,white,63)
            }
            m.box(door+up*1.142,V(0.097,0.052,1.22),warm,110)
            let sidewall=wall+up*(floor*0.5+1.183)+south*(side*1.038)
            m.box(sidewall,V(1.728,floor+2.26,0.064),frame,7)
            for k in 0...8 {
                let band=sidewall+V(0,0.655*Float(k-4),side*0.036)
                m.box(band,V(1.649,0.548,0.071),k==7 ? amber:glass,k==7 ? 7:109)
                if k==7 {m.railwayLabel("空の便",band+south*(side*0.042),P(1.26,0.283),side,dark)}
            }
        }
        let landing=V(-15.79,station.y,54.08)
        m.box(landing-up*0.113,V(4.376,0.226,2.271),alloy,24)
        m.box(landing+up*2.399-east*0.577,V(3.05,0.178,2.434),white,7)
        m.box(landing+V(0.733,2.391,0),V(0.73,0.211,2.472),frame,7)
        for s:Float in [-1,1] {
            let b=landing+south*s*1.095
            m.box(b+up*0.46,V(4.417,0.935,0.048),frame,7)
            m.box(b+up*0.981,V(4.415,0.068,0.069),amber,7)
            m.box(b+V(0.95,1.166,0),V(0.068,2.343,0.068),alloy,63)
        }
        if coast {
            // A ramp from the dry part of the beach to the pier. Rails,
            // treads and their supports share the actual centreline.
            let shore=V(harbour.x,0.731,-31.69),port=harbour+south*3.55
            let axis=normalize(port-shore),top=normalize(cross(east,axis))
            let mid=(port+shore)*0.5
            m.block(mid-top*0.107,east*1.091,top*0.099,(port-shore)*0.5,frame,7)
            let count=33
            for k in 0...count {
                let p=shore+(port-shore)*(Float(k)/Float(count))
                let planks=rgb(0x997c5d)*(0.93+0.071*cos(Float(k)*31.92))
                m.block(p-top*0.018,east*1.082,top*0.018,axis*0.085,planks,2)
                if k%11==0 {
                    for s:Float in [-1,1] {
                        let q=p+east*0.838*s
                        m.rod(V(q.x,-0.84,q.z),q-up*0.076,0.117,0.114,dark,7,10)
                    }
                }
            }
            for s:Float in [-1,1] {
                let q=shore+east*1.061*s,r=port+east*1.061*s
                for z in 0...4 {
                    let p=q+(r-q)*Float(z)*0.25
                    m.rod(p-up*0.139,p+up*1.018,0.036,0.036,alloy,63,8)
                    if z%2==0 {m.rod(p+up*0.739,p+up*0.845,0.051,0.053,warm,110,9)}
                }
                for h:Float in [0.463,1.023] {
                    m.rod(q+up*h,r+up*h,0.034,0.034,alloy,63,8)
                }
            }
            let plate=shore+V(0,2.469,-0.14)
            for side:Float in [-1,1] {
                let head=plate+east*side*1.045
                m.rod(head-up*3.126,head+up*0.189,0.068,0.063,frame,7)
                m.railwayLabel("浜のりば",plate+south*0.05*side,P(1.64,0.254),side,white,110)
            }
            m.box(plate,V(2.228,0.371,0.081),dark,7)
            m.box(plate+up*0.194,V(2.38,0.068,0.158),amber,7)
            for j in 0..<3 {
                let p=shore+V(0,-0.096-0.093*Float(j),0.136+0.277*Float(j))
                m.box(p,V(2.181,0.189,0.275),alloy,24)
            }
        }
    }
}
