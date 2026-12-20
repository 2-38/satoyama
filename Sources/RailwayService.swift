import Foundation
import simd

extension Railway {
    // Visitors come from the concourse. They are outside the village
    // register and never consume household goods or alter a resident.
    struct Traveller {
        enum Role {case driver, rider, board, alight}
        let id:Int
        let role:Role
        let foot:V
        let heading:Float
        let pace:Float
        let gait:Float
        init(_ id:Int,_ role:Role,_ foot:V,_ heading:Float,_ pace:Float=0,_ gait:Float=0) {
            self.id=id;self.role=role;self.foot=foot
            self.heading=heading;self.pace=pace;self.gait=gait
        }
    }

    static func look(_ actor:Traveller,_ run:Run,_ neighbours:[Traveller])->ConversationPose {
        var result=ConversationPose()
        func aim(_ bearing:Float,_ amount:Float) {
            let a=bearing-actor.heading
            let yaw=atan2(sin(a),cos(a))
            result.yaw=max(-0.809,min(0.809,yaw))*amount
            result.gaze.x=result.yaw*0.0027
            result.looking=amount>0
        }
        switch actor.role {
        case .driver:
            // The cab faces forward. Look down the platform briefly after
            // boarding, then attend to the signal before pulling away.
            let until=run.line.dwell-run.dwell
            let check=smooth(0.43,1.58,until)*(1-smooth(2.09,3.36,until))
            aim(0,check)
            result.pitch = -0.071*check
            result.gesture=0.409+0.176*smooth(0.13,run.line.cruise,run.speed)
        case .alight,.board:
            if let next=neighbours.first(where:{ $0.id==(actor.id^1) }) {
                let delta=next.foot-actor.foot
                let near=1-smooth(1.18,2.62,simd_length(delta))
                let adjusting=smooth(0.23,0.84,abs(delta.z))
                let amount=near*adjusting*(actor.role == .board ? 1:0.51)
                aim(atan2(delta.x,delta.z),amount)
            }
            let edge=abs(actor.foot.z-track-run.line.halfWidth)
            let down=(1-smooth(0.12,0.84,edge))*sat(actor.pace)
            result.pitch = -0.153*down
            result.gaze.y = -0.0021*down
            if down>0 {result.looking=true}
        case .rider:
            let delay=0.23*Float(actor.id%4)
            let glance=smooth(0.84,2.11,run.dwell-delay)*(1-smooth(3.097,5.461,run.dwell-delay))
            if !run.pass && actor.foot.z<track {
                let x=run.x-actor.foot.x
                aim(atan2(x,3.41),glance*0.73)
            }
        }
        return result
    }

    // Walk the concourse at a measured pace, slow down for corners and
    // take the last step to a halt. Round the turn over its actual footprint.
    private struct Walk {
        let route:[P]
        let speed:Float
        let length:Float
        let ease:Float=0.34
        var duration:Float {length/speed+ease}
        init(_ route:[P],_ speed:Float) {
            self.route=route
            self.speed=speed
            var total:Float=0
            for k in 1..<route.count {total+=distance(route[k],route[k-1])}
            length=total
        }
        func way(_ t:Float,_ id:Int,_ role:Traveller.Role,_ line:Line,_ wait:Float?=nil)->Traveller {
            let since=max(0,min(t,duration)),left=duration-since
            var path=speed*(since-ease*0.5)
            if since<ease {path=0.5*speed*since*since/ease}
            if left<ease {path=length-0.5*speed*left*left/ease}
            var s=path
            var p=route[0]
            var tangent=normalize(route[1]-p)
            for k in 1..<route.count {
                let delta=route[k]-route[k-1]
                let span=simd_length(delta)
                tangent=delta/span
                if k<route.count-1 {
                    let next=route[k+1]-route[k]
                    let r=min(0.391,min(span,simd_length(next))*0.38)
                    if s>=span-r && s<=span+r {
                        let u=sat((s-span+r)/(2*r))
                        let out=normalize(next)
                        p=route[k]-tangent*(r*(1-u)*(1-u))+out*(r*u*u)
                        tangent+=(out-tangent)*u
                        break
                    }
                }
                if s<=span || k==route.count-1 {
                    p=route[k-1]+tangent*s
                    break
                }
                s-=span
            }
            let speed=self.speed*sat(min(since,left)/ease)*simd_length(tangent)
            var heading=atan2(tangent.x,tangent.y)
            if let wait {
                let turn=smooth(duration-0.16,duration+0.42,t)
                let angle=wait-heading
                heading+=atan2(sin(angle),cos(angle))*turn
            }
            let step=1-smooth(line.halfWidth-0.06,line.halfWidth+0.124,p.y-track)
            let y=top+line.floor-0.019+step*0.019
            return Traveller(id,role,V(p.x,y,p.y),heading,speed,path*5.24)
        }
    }

    // The next train's passengers can already be buying a ticket while
    // the previous service is leaving. Continue that same walk beyond the
    // switch of train, including the short interval behind the portals.
    static func travellers(_ run:Run)->[Traveller] {
        let line=run.line
        if line.closed || !line.active {return []}
        var people=[Traveller]()
        let d=run.direction
        let floor=line.floor
        if run.active {
            if line.steam {
                let crew=V(Tank.center-2.621,1.478,0.653)
                people.append(Traveller(12,.driver,run.world(crew),d*1.406))
            } else if !line.express {
                people.append(Traveller(12,.driver,run.world(V(4.041,floor,-0.427)),d*1.571))
            }
            let seats:[P]
            if line.express {
                seats=[P(4.012,-1.039),P(5.372,0.535),P(9.453,1.039),P(-6.929,-1.039),P(-9.649,1.039)]
            } else if line.steam {
                seats=[P(-1.271,0.917),P(1.246,-0.917),P(-9.664,0.917)]
            } else {
                // Centre a rider under the next sash. Their hat needs
                // its own space when the middle seat turns to the river.
                seats=[P(-1.318,-0.811),P(line.sashPitch,0.811),P(1.589,-0.811)]
            }
            for (j,p) in seats.enumerated() {
                let heading:Float=line.express ? d*1.571:p.y*d>0 ? .pi:0
                let foot=run.world(V(p.x,floor,p.y))
                people.append(Traveller(35+j,.rider,foot,heading))
            }
        }
        func service(_ n:Int)->Service {
            Service(line,n%2==0 ? 1:-1,line.express && (n&3)>=2)
        }
        func visit(_ number:Int,_ age:Float,_ present:Bool) {
            guard present || (age > -28 && age<32) else {return}
            for sign:Float in [-1,1] {
                let x=stop+sign*line.entrance
                let incoming=48+(number&7)*4+(sign>0 ? 2:0)
                let leaving=incoming+1
                let wait=P(x-1.193,track+3.61)
                let indoors=P(x,track+0.47)
                let approach=Walk([P(hall.x-2.401,hall.y-0.724),P(-38.22,hall.y-0.724),P(-38.22,wait.y),wait],sign>0 ? 1.347:1.221)
                let board=Walk([wait,P(x,wait.y),indoors],1.318)
                let exit=Walk([indoors,P(x,track+4.531),P(-37.258,track+4.531),P(-37.258,hall.y+0.717),P(hall.x+2.583,hall.y+0.717)],1.213)
                let enter:Float=sign>0 ? 5.116:4.846
                let away:Float=sign>0 ? 1.734:1.538
                if age<enter {
                    let t=age+approach.duration+(sign>0 ? 3.293:2.731)
                    if t>=0 {
                        let actor=approach.way(t,incoming,.board,line,2.714)
                        let move=smooth(enter-0.47,enter,age)
                        let heading=actor.heading+(.pi*0.5-actor.heading)*move
                        people.append(Traveller(incoming,.board,actor.foot,heading,actor.pace,actor.gait))
                    }
                } else if age<=enter+board.duration {
                    people.append(board.way(age-enter,incoming,.board,line,.pi))
                } else if present && run.active {
                    people.append(Traveller(incoming,.board,V(run.x+x-stop,top+floor,indoors.y),.pi))
                }
                if age<away {
                    if present && run.active {
                        people.append(Traveller(leaving,.alight,V(run.x+x-stop,top+floor,indoors.y),0))
                    }
                } else if age<=away+exit.duration {
                    people.append(exit.way(age-away,leaving,.alight,line))
                }
            }
        }
        if !run.pass {visit(run.train,run.dwell,true)}
        var next=run.time-run.service.duration
        var prior=run.time
        for i in 1...2 {
            let future=service(run.train+i),recent=service(run.train-i)
            if !future.nonStop {visit(run.train+i,next-future.inbound.time,false)}
            if !recent.nonStop {visit(run.train-i,prior+recent.duration-recent.inbound.time,false)}
            prior+=recent.duration
            next-=future.duration
        }
        return people
    }
}

extension Mesh {
    func railwayPassengers(_ run:Railway.Run,_ w:World) {
        let line=run.line
        let modern=line.express
        let people=Railway.travellers(run)
        let time=Float(run.clock.truncatingRemainder(dividingBy:7200))
        platformClock(line,w.hour)
        railwaySignals(run)
        for traveller in people {
            let foot=traveller.foot
            if abs(foot.x)>Railway.mouth+4.171 {continue}
            let center=foot+up*0.813
            var nearby=false
            if let lens=plumageView {
                let d=center-lens.eye
                let depth=dot(d,lens.direction)
                guard lens.sees(d,depth,1.341),depth<42 else {continue}
                nearby=depth<min(2.69,lens.scale*0.00183)
            }
            let sitting=traveller.role == .rider
            let crew=traveller.role == .driver
            pose(foot,traveller.heading)
            var person=Person(species:0,p:.zero,goal:.zero)
            person.gait=traveller.gait
            person.pace=traveller.pace
            // Keep personal identities and portrait focus with the village
            // residents. A traveller only supplies pose, stride and clothing.
            let head=Railway.look(traveller,run,people)
            human(person,traveller.id,modern || crew,time,nearby && !sitting,nil,0,nil,head,
                  seated:sitting,levelGround:true)
        }
        pose()
    }

    private func platformClock(_ line:Railway.Line,_ time:Float) {
        let floor=Railway.top+line.floor-0.019
        let center=V(-26.32,floor+2.021,Railway.track-2.58)
        let black=rgb(0x222623)
        for (span,reach,width,z):(Float,Float,Float,Float) in [(12,0.272,0.031,0.149),(1,0.381,0.018,0.168)] {
            let hand=time*tau/span
            let shaft=V(sin(hand),cos(hand),0)
            let pivot=center+south*z
            block(pivot+shaft*(reach*0.417),cross(shaft,south)*width,shaft*(reach*0.583),south*0.009,black,7)
        }
        rod(center+south*0.176,center+south*0.209,0.041,0.039,rgb(0xae753b),112,11)
    }

    private func railwaySignals(_ run:Railway.Run) {
        let green=rgb(0x47e594),red=rgb(0xf4472d),white=rgb(0xf3ebd5)
        let body=rgb(0x3c4546),dark=rgb(0x252c2e)
        let line=run.line
        for d:Float in [-1,1] {
            let point=V(d>0 ? -3.64:-45.222,Railway.top+3.689,Railway.track-2.38)
            let axis=east*d
            let facing=d==run.direction
            let cleared=(run.x-point.x)*d>line.half
            let granted=run.active && facing && !cleared && (run.pass || run.dwell>line.dwell-0.748)
            let visible = !line.closed
            let open=granted ? green:red
            let upstand=line.express ? body:rgb(0x674a32)
            rod(point-up*5.038,point+up*0.27,0.114,0.076,upstand,7,8)
            rod(point-up*5.038,point-up*2.572,0.192,0.141,body,7,8)
            if line.express {
                let caseCenter=point-axis*0.144
                extrusion(caseCenter,east*0.131,up*0.543,south*0.201,0.18,dark,7,3)
                for sign:Float in [1,-1] {
                    let lamp=caseCenter+up*(sign*0.274)
                    let live=visible && (sign>0)==granted
                    rod(lamp-axis*0.13,lamp-axis*0.182,0.148,0.137,live ? open:body,live ? 110:7,14)
                    box(lamp-axis*0.214+up*0.147,V(0.258,0.031,0.344),dark,7)
                }
            } else {
                let pivot=point-axis*0.119
                let turn=granted ? smooth(line.dwell-0.748,line.dwell-0.374,run.dwell):0
                let wing=V(0,-sin(turn*0.735),-cos(turn*0.735))
                let edge=cross(wing,east)
                block(pivot+wing*0.637,axis*0.052,wing*0.667,edge*0.157,red,7)
                block(pivot+wing*1.046,axis*0.053,wing*0.118,edge*0.157,white,7)
                rod(pivot-axis*0.051,pivot-axis*0.114,0.142,0.136,dark,7,14)
                rod(pivot-axis*0.114,pivot-axis*0.148,0.097,0.096,visible ? open:body,visible ? 110:7,13)
            }
        }
    }
}
