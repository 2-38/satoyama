import Foundation

/// Worker never polls the simulation. One accepted frame is checked on the
/// game queue, where UI operations and playback transitions are serialized.
final class AgentSocket {
    private let source:DispatchSourceRead
    private let queue=DispatchQueue(label:"run.kan.satoyama.local")
    private let test:Bool
    init?(_ game:Game,test:Bool) {
        self.test=test
        guard Channel.secure() else {return nil}
        let lockFD=Darwin.open(Channel.path(test)+".lock",O_CREAT|O_NOFOLLOW|O_RDWR|O_CLOEXEC,0o600)
        guard lockFD>=0 else {return nil}
        guard flock(lockFD,LOCK_EX|LOCK_NB)==0 else {close(lockFD);return nil}
        unlink(Channel.path(test))
        let fd=Channel.open(test,server:true)
        guard fd>=0 else {close(lockFD);return nil}
        _=fcntl(fd,F_SETFL,O_NONBLOCK)
        source=DispatchSource.makeReadSource(fileDescriptor:fd,queue:queue)
        source.setCancelHandler {close(fd);unlink(Channel.path(test));close(lockFD)}
        source.setEventHandler {[weak self,weak game] in
            let c=accept(fd,nil,nil)
            guard c>=0 else {return}
            defer {close(c)}
            guard Channel.peer(c) else {return}
            _=fcntl(c,F_SETFL,0)
            Channel.configure(c)
            let start=ProcessInfo.processInfo.systemUptime
            guard let input=Channel.receive(c) else {return}
            let output: Object=DispatchQueue.main.sync {
                guard let game,game.agentSocket === self,game.agentMode>0,
                      ProcessInfo.processInfo.systemUptime-start<2 else {return failure("expired")}
                return game.agentRequest(input)
            }
            Channel.send(c,output)
        }
        source.resume()
    }
    deinit {source.cancel()}
}
