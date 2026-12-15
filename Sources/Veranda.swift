import Foundation
import simd

// Deck modules are exactly one window wide. Parts that touch the adjacent
// unit end flush. Each construction has a single section at all distances.
extension Mesh {
    func landingBay(_ level:Int) {
        let n=[0,1,2,5][level]
        let chalk=V(repeating:1),seal=V(repeating:0.281)
        let kit=PanelShop(self,level)
        extrusion(V(0,0.064,0.526),east*0.605,up*0.081,south*0.546,0.014,chalk,205,n)
        box(V(0,0.161,0.501),V(1.21,0.032,1.024),chalk*0.81,64)
        box(V(0,0.173,1.032),V(1.21,0.063,0.091),chalk*1.073,205)
        if level==0 {return}
        // Removable slatted boards stop at a drainage slot, behind the
        // coping. Recesses below the slab provide a sharp drip break.
        let pitch:Float=1.21/8
        for i in 0..<8 {
            let p=V((Float(i)-3.5)*pitch,0.188,0.493)
            extrusion(p,south*0.441,east*(pitch*0.485),up*0.011,0.003, chalk*0.837,64,n)
        }
        box(V(0,0.178,0.96),V(1.21,0.004,0.048),seal,63)
        extrusion(V(0,-0.018,1.044),east*0.605,up*0.013,south*0.021,0.005,chalk*1.09,63,n)
        box(V(0,-0.019,1.01),V(1.21,0.008,0.014),seal,63)
        if level>1 {
            for h:Float in [0.184,0.188] {
                box(V(0,h,0.943+(h-0.184)*9),V(1.21,0.016,0.008),chalk*0.744,63)
            }
            for i in 0..<36 {
                let p=V(1.21*((Float(i)+0.5)/36-0.5),0.19,0.961)
                extrusion(p,south*0.021,east*0.004,up*0.003,0.0015,chalk*0.84,63,n-1)
            }
            let p=V(0,-0.011,0.573)
            kit.spun(p,-up,[P(0,0.057),P(0.013,0.057),P(0.022,0.048),P(0.018,0.029),P(0.016,0)],seal,63,n*6)
            rod(p-up*0.0171,p-up*0.019,0.037,0.037,rgb(0xffdf99),6,n*8)
        }
    }

    func outerGuard(_ level:Int,_ glazed:Bool) {
        let n=[0,1,3,5][level],kit=PanelShop(self,level)
        let alloy=rgb(0x98a2a1),black=rgb(0x384245)
        extrusion(up*1.074,east*0.605,up*0.024,south*0.037,0.014,alloy,63,n)
        let x:Float=glazed ? 0.58:0.605
        let y:Float=glazed ? 0.563:0.408
        let r:Float=glazed ? 0.468:0.41
        let col=glazed ? rgb(0x446979):rgb(0xb5a597)
        let z:Float=glazed ? 0.012:0.077
        extrusion(up*y,east*x,up*r,south*z,0.004,col,glazed ? 207:205,n)
        let head=glazed ? black:rgb(0xe0dcd5)
        extrusion(up*(r+y),east*0.605,up*0.022,south*(z+0.019),0.008,head,63,n)
        if glazed {
            extrusion(up*0.085,east*0.605,up*0.047,south*0.044,0.007,black,63,n)
        }
        let h:Float=glazed ? 0.533:0.127
        var uprights:[Float]=[-0.584,0.584]
        if !glazed {uprights=[-0.511,0.511]}
        for s in uprights {
            let p=V(s,1.061-h,0)
            extrusion(p,up*h,east*0.02,south*0.036,0.004,black,63,n)
            if level>0 {
                let foot=p-up*(h-0.023)
                kit.stamp(foot,east,south,V(0.073,0.119,0.041),0.005,alloy,63)
                for x:Float in [-0.022,0.022] {
                    let q=foot+V(x,0.02,-0.041)
                    rod(q,q+up*0.007,0.006,0.006,black,63,6)
                }
            }
            if level>1 && glazed {
                for sign:Float in [-1,1] {
                    let o=p+up*(sign*0.301)
                    let c=sign*0.037
                    kit.stamp(o+south*c,east,up,V(0.071,0.106,0.014),0.003,alloy,63)
                    for h:Float in [-0.029,0.029] {
                        let bolt=o+V(0,h,c)
                        rod(bolt,bolt+south*(0.013*sign),0.0081,0.0081,black,63,6)
                    }
                }
            }
        }
        if level>1 {
            let p=V(0,1.053,-0.021)
            extrusion(p,east*0.604,up*0.004,south*0.009,0.002,black,63,n)
        }
    }

    func shadeColumn(_ level:Int) {
        let n=[0,1,3,6][level]
        let white=V(repeating:1)
        extrusion(V(0,1.39,0.538),up*1.26,east*0.076,south*0.534,0.009,white,205,n)
        for s:Float in [-1,1] {
            let side=V(s*0.078,1.398,0.161)
            extrusion(side,up*1.247,south*0.038,east*0.006,0.002,white*0.514,63,n)
        }
        if level<2 {return}
        for h:Float in [0.331,2.428] {
            let plate=V(0,h,1.068)
            box(plate,V(0.107,0.104,0.014),white*0.311,63)
            for s:Float in [-1,1] {
                let a=plate+V(s*0.037,0,0)
                rod(a,a+south*0.015,0.008,0.008,white*0.621,63,n*3)
            }
        }
    }

    func crownBand(_ level:Int) {
        let white=V(repeating:1),n=[0,1,3,6][level]
        extrusion(south*0.526,east*0.605,south*0.547,up*0.091,0.009,white,205,n)
        if level>0 {
            box(V(0,-0.093,0.972),V(1.21,0.009,0.026),white*0.34,63)
            extrusion(V(0,0.084,1.046),east*0.605,up*0.022,south*0.038,0.004,white*0.814,63,n)
        }
        if level>1 {
            for k in 0..<9 {
                let x=1.21*((Float(k)+0.5)/9-0.5)
                extrusion(V(x,-0.096,0.492),south*0.459,up*0.009,east*0.065,0.005,white*0.792,64,n)
            }
        }
    }

    func cedarScreen(_ level:Int) {
        let n=[0,1,2,4][level]
        let wood=rgb(0xb77c4a),metal=rgb(0x38332f)
        let lean=V(0.966,0,-0.2588)
        let normal=V(0.2588,0,0.966)
        for h:Float in [0.253,2.604] {
            let a=V(0,h,0.209)
            extrusion(a,east*0.605,up*0.022,south*0.025,0.004,metal,63,n)
            for s:Float in [-1,1] {
                let x=a+east*(s*0.586)
                extrusion(x-south*0.105,south*0.135,east*0.014,up*0.017,0.003,metal,63,n)
            }
        }
        for k in 0..<11 {
            let w=(Float(k)-5)*0.11
            let p=V(w,1.425,0.274)
            let timber=wood*(0.927+0.103*sin(31.12*Float(k)))
            extrusion(p,up*1.397,lean*0.021,normal*0.047,0.005,timber,208,n)
            if level>=2 {
                for h:Float in [0.253,2.604] {
                    let t=V(w,h,0.219)
                    box(t,V(0.026,0.085,0.035),metal,63)
                    let a=V(w,h,0.304)
                    rod(a,a+normal*0.021,0.006,0.006,metal,63,level*4)
                }
                let s=V(w,2.819,0.274)
                block(s,lean*0.022,up*0.003,normal*0.048,metal,63)
            }
        }
    }

    func shadeFin(_ level:Int) {
        let n=[0,1,3,6][level]
        let dark=rgb(0x4e5150),head=rgb(0xa99879)
        for h:Float in [0.188,1.488,2.638] {
            extrusion(V(0,h,0.108),south*0.136,east*0.017,up*0.046,0.006,dark,63,n)
        }
        let p=V(0,1.425,0.286)
        extrusion(p,up*1.421,east*0.029,south*0.118,0.014,head,63,n)
        if level==0 {return}
        extrusion(p+south*0.115,up*1.416,east*0.031,south*0.009,0.006,dark,63,n)
        for s:Float in [-1,1] {
            let t=p+east*(s*0.028)
            for z:Float in [-0.078,0.081] {
                extrusion(t+south*z,up*1.416,east*0.004,south*0.008,0.002,dark,63,n)
            }
            if level>=2 {
                for h:Float in [0.188,1.488,2.638] {
                    let b=V(s*0.024,h,0.213)
                    rod(b,b+east*(0.012*s),0.008,0.008,dark,63,n*3)
                }
            }
        }
    }

    func lightShelf(_ level:Int) {
        let n=[0,1,2,4][level],cool=rgb(0x9fa9a9),metal=rgb(0x59605f)
        let flat=V(0,-0.073,0.997),lift=V(0,0.997,0.073)
        for s:Float in [-1,1] {
            let o=V(0.469*s,-0.025,0.173)
            extrusion(o,flat*0.189,up*0.022,east*0.021,0.004,metal,63,n)
            if level>1 {
                extrusion(o+V(0,0.002,-0.174),up*0.058,east*0.042,south*0.016,0.003,metal,63,n)
                for h:Float in [-0.033,0.033] {
                    let b=o+V(0,h,-0.161)
                    rod(b,b+south*0.017,0.007,0.007,cool,63,n*3)
                }
            }
        }
        for i in 0..<5 {
            let o=flat*(0.097+0.061*Float(i))+up*0.013
            extrusion(o,east*0.605,flat*0.027,lift*0.01,0.008,cool,63,n)
        }
        extrusion(V(0,-0.023,0.387),east*0.605,up*0.027,south*0.016,0.009,metal,63,n)
    }

    func stonePier(_ level:Int) {
        let n=[0,1,2,6][level],white=V(repeating:1)
        let seal=white*0.291
        extrusion(V(0,1.425,0.122),up*1.421,east*0.081,south*0.176,0.007,white,206,n)
        if level>0 {
            let foot=V(0,0.038,0.125)
            extrusion(foot,east*0.083,up*0.035,south*0.179,0.004,seal,63,n)
            for s:Float in [-1,1] {
                let side=V(0.081*s,1.418,0.245)
                extrusion(side,up*1.348,east*0.008,south*0.019,0.005,seal,63,n)
            }
        }
    }
}
