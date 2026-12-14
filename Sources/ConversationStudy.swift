import AppKit

extension Game {
    /// Exercise the ordinary replay commands against a saved conversation.
    /// Only the dedicated test process and its own game window are used.
    func readerStudy() {
        Study.require(testing)
        stopTalk();useTalk=false
        frozen=true;speed=1
        archive=Study.run { try Store(url:URL(fileURLWithPath:"encounter.plist")).load() }
        previous=world
        let codec=JSONEncoder()
        codec.outputFormatting = .sortedKeys
        let initial=Study.run { try codec.encode(archive) }
        let original=archive.world.tick
        guard let c=Conversation(world,archive.commands),let start=c.start else {Study.fail("recording missing")}
        let pane=conversationPanel
        frozen=false;revealConversation(at:10)
        Study.require(showTalk && autoTalkEnd==25)
        fadeConversation(at:24,hover:true)
        fadeConversation(at:30,hover:false)
        Study.require(showTalk)
        fadeConversation(at:32,hover:false)
        Study.require(!showTalk)
        frozen=true
        let begin=renderer.camera
        func after(_ t:Double,_ fn:@escaping ()->Void) {DispatchQueue.main.asyncAfter(deadline:.now()+t,execute:fn)}
        func check(_ name:String) {
            self.refresh()
            self.layoutSubtreeIfNeeded()
            self.hud.layoutSubtreeIfNeeded()
            Study.require(!pane.isHidden && self.log.isHidden && self.chart.isHidden && self.bounds.contains(pane.frame))
            Study.require(!pane.frame.intersects(self.controls.frame))
            for button in [pane.track,pane.play,Study.value(self.buttons[41],"missing dialogue button")] where !button.isHiddenOrHasHiddenAncestor {
                let p=self.hud.convert(NSPoint(x:button.bounds.midX,y:button.bounds.midY),from:button)
                Study.require(self.hud.hitTest(p)===button,"button \(button.tag) is covered")
            }
            print("reader",name,"tick",self.world.tick,"size",self.bounds.size,pane.frame,"lines",pane.words.filter{!$0.isHidden}.count)
            fflush(stdout)
            self.captureOwnWindow(name)
        }
        if CommandLine.arguments.contains("--conversation-bridge") {
            localAccess(1)
            Study.require(agentMode==1)
            command(26)
            print("reader bridge",archive.id,world.tick)
            fflush(stdout)
            after(30){[self] in
                localAccess(0)
                Study.require((Study.run { try codec.encode(archive) })==initial)
                NSApp.terminate(nil)
            }
            return
        }
        Study.require(canReview(c) && c.lines.count==3)
        for (offset,expected) in [(-1,0),(0,1),(23,1),(24,2),(47,2),(48,3),(72,3)] {
            replay=archive.past(start+offset)
            let state=observe("conversation")
            let visible=(state["conversation"] as? Object)?["lines"] as? [Object] ?? []
            Study.require(visible.count==expected && observe("all")["conversation"]==nil)
            if expected<2 {
                Study.require(!json(state).contains(c.lines[1].text))
            }
        }
        replay=nil
        previous=world
        window?.setContentSize(NSSize(width:900,height:540))
        command(26)
        after(0.75){ check("compact") }
        after(1.6){ [self] in
            self.back()
            Study.require(!showTalk && pane.isHidden)
            self.command(26)
            window?.setContentSize(NSSize(width:1440,height:810))
        }
        after(2.4){ [self] in
            check("before")
            captureOwnWindow("review",movie:true)
        }
        after(3.5){[self] in
            Study.require(!pane.play.isHidden)
            pane.play.performClick(nil)
            Study.require(watchTalk && replay != nil && speed==0 && !frozen)
        }
        after(4.6){check("question")}
        after(7.0){[self] in
            check("answer")
            pane.track.performClick(nil)
            Study.require(!watchTalk)
            pane.track.performClick(nil)
            Study.require(watchTalk)
        }
        after(9.4){check("confirmation")}
        after(11.15){[self] in
            Study.require(archive.world.tick==original && replay != nil && !Study.value(buttons[8],"missing history button").isHidden)
            buttons[8]?.performClick(nil)
            Study.require(replay==nil && conversationReturn==nil && frozen && speed==1 && showTalk)
            Study.require(begin.center==renderer.camera.center && begin.radius==renderer.camera.radius)
            Study.require((Study.run { try codec.encode(archive) })==initial && probeTask==nil && talkTask==nil)
            check("after")
        }
        after(13.5){[self] in
            // A viewer opening the panel explicitly can leave it open.
            Study.require(autoTalkEnd==nil)
            frozen=false
            reviewConversation()
            Study.require(replay != nil)
            command(8)
            Study.require(!frozen && speed==1 && showTalk && archive.world.tick==original)
            frozen=true
            print("reader restored world and controls",original,"no new calls")
            NSApp.terminate(nil)
        }
    }
}
