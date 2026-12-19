import MetalKit

extension World {
    // A journal jump to a completion tick should put that address first.
    // For live browsing, show ongoing work before the settled houses.
    var housingSites:[Int] {
        guard season != nil else {return []}
        let sites=lots.indices.filter{lots[$0].use.beds>0 || lots[$0].plan.beds>0}
        func priority(_ j:Int)->Int {
            let lot=lots[j]
            if lot.renewal != nil {return Int.max}
            if lot.work>0 {return Int.max-1}
            return lot.homeSince ?? -1
        }
        return sites.sorted{priority($0)>priority($1)}
    }

    func homeCamera(_ j:Int,trees:[P],aspect:Float=16.0/9,panelFraction:Float=0)->Camera {
        let lot=lots[j], p=site(j)
        let use=lot.use == .vacant ? lot.plan:lot.use
        let style=lot.renewal?.target ?? homeStyle(at:j)
        let tall=use == .flat || use == .tower
        let height=tall ? Float(use.floors(at:j))*2.85+1.7:style == .twoStorey ? 6.7:5
        let center=pos(p)+up*(height*0.44)
        let front:Float=p.y>0 ? .pi:0
        let visible=max(0.6,aspect*(1-panelFraction))
        let radius=max(11.7,height*1.71+2.65,9.6/visible+4.4)
        // Aim inside the part of the window left by the journal and the
        // bottom controls. Turning in place keeps the tested sightlines.
        func framed(_ lens:Camera,_ fraction:Float=1,_ inset:Float=0)->Camera {
            let z=normalize(lens.eye-center)
            let x=normalize(cross(up,z)),y=cross(z,x)
            let f=lens.vp(aspect).columns.1.y
            let side=min(0.35,panelFraction*aspect*0.9/f)
            let down:Float=tall ? 0.023:0.039
            let direction=normalize(z+(y*down-x*side)*fraction)
            let focus=lens.radius-inset
            return Camera(center:lens.eye-direction*focus,yaw:atan2(direction.x,direction.z),
                          pitch:asin(direction.y),radius:focus)
        }
        let blocked=ViewpointOcclusion.frontageObstacles(self,except:j,trees:trees)
        let face=pos(p)+dir(front)*2.55
        let targets:[V]=[1.35,height*0.49,height*0.81].flatMap{y in
            [face+up*y,face+V(-2.4,y,0),face+V(2.4,y,0)]
        }
        // The walk-through test checks the core of each crown. Close to the
        // lens a maple's outer shoots can still cover the door. Allow for
        // the reach of a branch and its leaf clusters (Nature.maple).
        let maples=ViewpointOcclusion.canopyVolumes(in:self)
        func leavesNearLens(_ eye:V)->Bool {
            let ray=face+up*1.35-eye
            let squared=max(0.001,length_squared(ray))
            return maples.contains{tree in
                let t=min(0.45,sat(dot(tree.center-eye,ray)/squared))
                return distance(eye+ray*t,tree.center)<tree.rx+1.2
            }
        }
        var best:Camera?
        var bestScore=(Int.max,Int.max)
        for elevation:Float in [0.31,0.43,0.56,0.65,0.72,0.87,1.02] {
            for offset:Float in [0.46,-0.46,0.15,-0.15,0.65,-0.65,0.77,-0.77,0.90,-0.90,1.03,-1.03] {
                let lens=Camera(center:center,yaw:front+offset,pitch:elevation,radius:radius)
                func clear(_ c:Camera)->Bool {
                    ViewpointOcclusion.isClear(c.viewpointPose.tourPose,in:self,extraRoots:trees)
                }
                guard clear(lens) else {continue}
                let occluded=targets.filter{blocked(lens.eye,$0)}.count+(leavesNearLens(lens.eye) ? 1:0)
                // Prefer looking just over a neighbour's roof to looking
                // sideways along the street with the entrance foreshortened.
                let side=abs(offset)>0.85 ? 2:abs(offset)>0.6 ? 1:0
                let score=(occluded,tall ? 0:side+(elevation>0.7 ? 2:0))
                guard score<bestScore else {continue}
                // A pan can put the orbit centre beyond the wall. Focus
                // on the near facade first, then reduce the pan if needed.
                var pose=lens
                adjust: for fraction:Float in [1,0.75,0.5,0.25] {
                    for inset:Float in [0,2.5,4.1] {
                        let trial=framed(lens,fraction,inset)
                        if clear(trial) {pose=trial;break adjust}
                    }
                }
                if score==(0,0) {return pose}
                bestScore=score;best=pose
            }
        }
        return best ?? framed(Camera(center:center,yaw:front,pitch:1.29,radius:radius+4))
    }
}

extension Game {
    var canObserveHomes:Bool {
        creation==nil && watchPanel==nil && pendingMoment==nil && jump==nil
            && !preferences.window.isKeyWindow && !world.housingSites.isEmpty
    }

    func observeNextHome() {
        let sites=world.housingSites
        guard !sites.isEmpty else {return}
        let previous=inspectedLot.flatMap{sites.firstIndex(of:$0)} ?? -1
        observeHome(sites[(previous+1)%sites.count])
    }

    func observeHome(_ j:Int) {
        guard canObserveHomes,world.housingLabel(j) != nil else {return}
        let roots=renderer.homeViewRoots
        let width=max(1,bounds.width)
        let panel=journalPanel.isHidden ? 0:min(0.58,max(0,1-journalPanel.frame.minX/width))
        let target=world.homeCamera(j,trees:roots,aspect:Float(width/max(1,bounds.height)),panelFraction:Float(panel))
        let path=ViewpointOcclusion.evaluateTourTransition(from:activeSurfaceCamera.viewpointPose.tourPose,
                                                          to:target.viewpointPose.tourPose,in:world,extraRoots:roots)
        recordViewpointBeforeJump(to:target)
        detachCameraTracking(keepDetails:true)
        renderer.underground.mode=0
        renderer.preview = .zero
        tool=0
        updateToolCursor()
        genealogy=nil
        until=0
        inspectedLot=j
        transitionCamera(to:target,duration:path == .smoothFlight ? 0.38:0)
        refresh()
    }
}
