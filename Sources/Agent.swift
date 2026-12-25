import MetalKit

extension Game {
    func localAccess(_ level:Int) {
        if level==0 {agentSocket=nil}
        else if agentSocket==nil {agentSocket=AgentSocket(self,test:testing)}
        agentMode=agentSocket==nil ? 0:level
        say(level != agentMode ? "接続を開けませんでした":"外部AI　"+agentModes[agentMode])
        buttons[28]?.contentTintColor=agentMode==3 ? .systemRed:.labelColor
        buttons[28]?.setAccessibilityLabel("外部AIの"+agentModes[agentMode]+"を停止")
    }
    func observe(_ section:String)->Object {
        let w=world
        var out:Object=["ok":true,"world":archive.id.uuidString,"tick":w.tick,"day":w.day,"hour":w.hour,"rain":w.rain,"era":w.era,"speed":frozen ? 0:effectiveRate,"water":w.water,"food":w.food,"replay":replay != nil,"permission":visitor ? "試験・観察、世話、追跡、速度":agentModes[agentMode]]
        out["settlement"]=w.settlement
        out["clock"]=w.clockLabel
        if let time=w.season {out["elapsedSeconds"]=Double(time.elapsed)/10;out["clockMode"]="natural"}
        else {out["clockMode"]="classic"}
        if section=="conversation" {
            if let c=Conversation(w,archive.commands) {out["conversation"]=c.publicRecord}
            else {out["conversation"]=NSNull()}
        }
        if section=="people" || section=="all" {
            out["people"]=w.people.compactMap{p -> Object? in
                guard let key=p.actorKey else {return nil}
                return ["id":key,"name":w.resident(p)?.name ?? (p.species==1 ? "犬":"猫"),"x":p.p.x,"z":p.p.y,"intent":p.intent,"thirst":p.thirst,"hunger":p.hunger]
            }
        }
        if section=="animals" || section=="all" {
            out["wildlife"]=w.ecology.animals.map{a -> Object in
                ["id":"wild:"+String(a.id),"species":a.species.name,"x":a.p.x,"z":a.p.y,"energy":a.energy,"state":a.state]
            }
        }
        if section=="lots" || section=="all" {
            out["lots"]=w.lots.enumerated().map{i,b -> Object in
                var entry:Object=["id":i,"x":w.site(i).x,"z":w.site(i).y,"use":String(describing:b.use),"damage":b.damage]
                if w.season?.hydrology != nil && b.use == .farm, let m=b.moisture {
                    entry["moisture"]=m
                    entry["yieldFactor"]=w.farmYieldFactor(m,i)
                }
                if w.season?.housingVersion==1 && (b.use.beds>0 || b.plan.beds>0) {
                    entry["capacity"]=b.use.beds
                    entry["occupants"]=w.people.filter{w.resident($0)?.home==i}.count
                    if b.use == .home || b.plan == .home {
                        entry["homeStyle"]=String(describing:w.homeStyle(at:i))
                    }
                    if let day=b.homeSince {entry["completedDay"]=day+1}
                    if let project=b.renewal {
                        entry["renewal"]=String(describing:project.target)
                        entry["progress"]=project.progress
                    } else if b.work>0 {
                        entry["plan"]=String(describing:b.plan)
                        entry["progress"]=w.constructed(b,i)
                    }
                }
                return entry
            }
        }
        if section=="events" || section=="all" {
            out["events"]=archive.history.filter{$0.tick<=w.tick}.suffix(30).map{["tick":$0.tick,"title":$0.title] as Object}
        }
        if section=="terrain" || section=="all" {
            out["terrain"]=[
                "sculpted":w.hasTerrainSculpt,
                "revision":w.terrainSculpt?.revision ?? 0,
                "activeTiles":w.terrainSculpt?.tiles.count ?? 0,
                "fluidSteps":w.terrainSculpt?.fluid.steps ?? 0
            ] as Object
        }
        out["drinks"]=(w.sips ?? []).suffix(24).map(drinkEntry)
        return out
    }
    private func drinkEntry(_ e:Sip)->Object {
        ["source":e.selected==true ? "selectedGift":"nearbyOnly","request":e.request,"actor":e.actor,"before":e.before,"after":e.after,"tick":e.tick]
    }
    private func waterResult(_ input:Object)->Object {
        guard input["world"] as? String==archive.id.uuidString else {return failure("world")}
        guard let key=input["request"] as? String,
              let event=archive.commands.last(where:{$0.tick<=world.tick && $0.kind==2 && $0.name==key}) else {return failure("unknown water request")}
        guard let target=event.recipient else {return failure("untargeted or legacy placement")}
        if let actor=input["target"],actor as? String != target {return failure("target mismatch")}
        let history=world.sips ?? []
        let records=history.filter{$0.request==key}
        let selected=records.filter{$0.selected==true}
        let subject=selected.first{$0.actor==target}
        let expired=world.tick>event.tick+180
        let partial=history.count>=128 && (history.first?.tick ?? 0)>=event.tick
        let state=subject != nil ? "target_drank":partial ? "history_incomplete":selected.isEmpty ? "no_confirmed_drink":"others_only"
        var result:Object=["ok":true,"world":archive.id.uuidString,"tick":world.tick,"request":key,"target":target,"placedTick":event.tick,"status":state,"expired":expired,"partialHistory":partial,"others":selected.filter{$0.actor != target}.map(drinkEntry),"nearbyOnly":records.filter{$0.selected != true}.map(drinkEntry)]
        if let subject {
            result["targetDrink"]=drinkEntry(subject)
            result["measuredThirstPercent"]=["before":round(subject.before*1000)/10,"after":round(subject.after*1000)/10]
            result["measuredSummary"]=String(format:"%@ が飲みました。渇き %.1f%% → %.1f%%",target,subject.before*100,subject.after*100)
        } else {
            result["measuredSummary"]=partial ? "履歴が一部ありません":selected.isEmpty ? "飲水は未確認です":"別の個体の飲水だけを確認しました"
        }
        return result
    }
    func agentRequest(_ r:Object)->Object {
        guard agentMode>0,creation==nil,let op=r["op"] as? String else {return failure("unavailable")}
        if visitor && !["observe","water","water_result","food","follow","time"].contains(op) {return failure("visitor")}
        if op=="water_result" {return waterResult(r)}
        if op=="observe" {
            let s=r["section"] as? String ?? "all"
            guard ["all","people","lots","animals","events","conversation","terrain"].contains(s) else {return failure("section")}
            return observe(s)
        }
        guard agentMode>=2,agentMode==3 || ["water","food"].contains(op) else {return failure("permission")}
        guard !readonly,replay==nil,renderer.underground.mode==0 else {return failure("inactive")}
        guard r["world"] as? String==archive.id.uuidString else {return failure("world")}
        guard let key=r["request"] as? String,(1...80).contains(key.utf8.count),
              key.utf8.allSatisfy({(48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || [45,95].contains($0)}) else {return failure("request")}
        guard archive.agentRequests?.contains(key) != true else {return failure("duplicate")}
        let target=r["target"] as? String
        let j=world.people.firstIndex{$0.actorKey != nil && $0.actorKey==target}
        let wild=world.ecology.animals.first{"wild:"+String($0.id)==target}
        func number(_ name:String)->Double? {
            guard let n=r[name] as? NSNumber,CFGetTypeID(n) != CFBooleanGetTypeID(),n.doubleValue.isFinite else {return nil}
            return n.doubleValue
        }
        func flag(_ name:String)->Bool? {
            guard let n=r[name] as? NSNumber,CFGetTypeID(n)==CFBooleanGetTypeID() else {return nil}
            return n.boolValue
        }
        var result:Object=["ok":true,"op":op,"world":archive.id.uuidString,"tick":world.tick,"request":key]
        switch op {
        case "time":
            guard let value=number("speed"),value==0 || Game.watchRates.contains(value) else {return failure("speed")}
            frozen=value==0
            if let i=Game.watchRates.firstIndex(of:value){chooseSpeed(i)}
        case "weather":
            guard let rain=flag("rain") else {return failure("rain")}
            if rain != world.rain {command(5)}
        case "follow":
            guard j != nil || wild?.canObserve == true else {return failure("target")}
            recordViewpointBeforeJump()
            releaseFollow()
            watchTalk=false;watchFerry=false;watchBird=false;genealogy=nil;inspectedLot=nil;follow=j;wildlifeID=wild?.id
            renderer.camera.radius=4;renderer.camera.pitch=0.74
            if let j {renderer.camera.yaw=world.people[j].p.x<0 ? 1.57:-1.57}
            if let wild {renderer.camera=renderer.wildlifeLens(wild,world)}
        case "sculpt":
            guard !world.setting.volcano else {return failure("volcano")}
            guard let modeStr=r["mode"] as? String,let mode=SculptMode(cliName:modeStr) else {return failure("mode")}
            let radius:Float
            if r["radius"] != nil {
                guard let v=number("radius") else {return failure("radius")}
                radius=Float(v)
            } else {
                radius=sculptRadius
            }
            let strength:Float
            if r["strength"] != nil {
                guard let v=number("strength") else {return failure("strength")}
                strength=Float(v)
            } else {
                strength=sculptStrength
            }
            guard (SculptOp.minRadius...SculptOp.maxRadius).contains(radius) else {return failure("radius")}
            guard (SculptOp.minStrength...SculptOp.maxStrength).contains(strength) else {return failure("strength")}
            var stroke:[P]=[]
            if r["points"] != nil {
                guard let rawPoints=r["points"] as? [Object],!rawPoints.isEmpty,rawPoints.count<=64 else {
                    return failure("points")
                }
                for item in rawPoints {
                    guard let nx=item["x"] as? NSNumber,CFGetTypeID(nx) != CFBooleanGetTypeID(),nx.doubleValue.isFinite,
                          let nz=item["z"] as? NSNumber,CFGetTypeID(nz) != CFBooleanGetTypeID(),nz.doubleValue.isFinite else {
                        return failure("points")
                    }
                    stroke.append(P(Float(nx.doubleValue),Float(nz.doubleValue)))
                }
            } else if let x=number("x"),let z=number("z") {
                stroke=[P(Float(x),Float(z))]
            } else {
                return failure("coordinates")
            }
            guard stroke.allSatisfy({abs($0.x)<=SculptOp.domainLimit && abs($0.y)<=SculptOp.domainLimit}) else {
                return failure("bounds")
            }
            var ops:[SculptOp]=[]
            if stroke.count==1 {
                ops=SculptOp.segments(mode:mode,from:stroke[0],to:stroke[0],radius:radius,strength:strength)
            } else {
                for k in 0..<(stroke.count-1) {
                    ops.append(contentsOf:SculptOp.segments(mode:mode,from:stroke[k],to:stroke[k+1],radius:radius,strength:strength))
                }
            }
            guard !ops.isEmpty,archive.canRecordActions(ops.count) else {return failure("limit")}
            for seg in ops {
                guard archive.sculptTerrain(seg) else {return failure("sculpt failed")}
            }
            let tip=stroke.last!
            result["mode"]=mode.cliName
            result["segments"]=ops.count
            result["revision"]=world.terrainSculpt?.revision ?? 0
            result["ground"]=world.terrainGround(tip)
            result["waterDepth"]=world.dynamicWaterDepth(tip)
            say("外部AI　地形・"+mode.title)
        case "food","water","demolish","meteor":
            let kind=["food":1,"water":2,"demolish":3,"meteor":4][op]!
            let p:P
            if r["target"] != nil {
                guard kind<3,r["x"]==nil,r["z"]==nil,let q=j.map({world.people[$0].p}) ?? wild?.p else {return failure("target")}
                p=q
            } else {
                guard let x=number("x"),let z=number("z") else {return failure("coordinates")}
                p=P(Float(x),Float(z))
            }
            guard max(abs(p.x),abs(p.y))<(kind==4 ? 30:31) else {return failure("bounds")}
            guard kind<3 || flag("confirm")==true else {return failure("confirm")}
            guard archive.canRecordUserAction() else {return failure("limit")}
            guard let placed=archive.inject(kind,p,request:key,recipient:target) else {return failure("no safe placement")}
            if let target {result["target"]=target}
            result["x"]=placed.x;result["z"]=placed.y
            say("外部AI　"+actions[kind])
            if visitor && kind==2 {captureOwnWindow("visitor-"+key,movie:true)}
            if testing && agentMode==2 && kind==2 && frozen {
                // Isolated study only. The client has no camera or time access.
                follow=j;renderer.camera.radius=5;renderer.camera.pitch=0.78
                renderer.camera.center=pos(p)+up
                renderer.camera.yaw=p.x<0 ? 1.57:-1.57
                captureOwnWindow("care",movie:true)
                DispatchQueue.main.asyncAfter(deadline:.now()+1){[weak self] in self?.frozen=false}
            }
        default:return failure("unknown")
        }
        if archive.agentRequests==nil {archive.agentRequests=[]}
        archive.agentRequests?.append(key)
        refresh()
        return result
    }
}


extension Conversation {
    // Return only the words a player could already read. The simulation
    // chooses both sentences in advance; the second is private until its turn.
    var publicRecord:Object {
        var record:Object=[
            "topic":subject, "day":day,"phase":phase,"status":status,
            "silent":silent,"requester":"person:\(requester)",
            "lines":lines.enumerated().map { index,l -> Object in
                ["actor":"person:\(l.id)","name":l.name,"text":l.text,"origin":l.origin,"speaking":index==active]
            }
        ]
        if !silent {record["responder"]="person:\(responder)"}
        if let start { record["startTick"]=start }
        if !silent && !detail.isEmpty {record["result"]=detail}
        return record
    }
}
