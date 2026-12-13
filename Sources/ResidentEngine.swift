import Foundation

// The helper only understands a prompt and a small output grammar. There is no
// listener. Never wait on the UI queue for Metal, model loading, or a pipe.
final class ResidentEngine:@unchecked Sendable {
    static let shared=ResidentEngine()
    private let work=DispatchQueue(label:"run.kan.satoyama.residents",qos:.userInitiated)
    private let lock=NSLock()
    private var active:Process?
    private var file:URL?
    private var generation=UUID(),deadline:UUID?
    private var input=Pipe(),output=Pipe()
    private(set) var model:ResidentModel = .gemma

    func stop(){
        lock.lock();defer{lock.unlock()}
        generation=UUID();file=nil
        terminate()
    }
    private func terminate(){
        if let p=active,p.isRunning {p.terminate()}
        active=nil
    }
    func configure(_ choice:ResidentModel,_ verified:URL){
        stop()
        lock.lock();defer{lock.unlock()}
        model=choice;file=verified
    }
    private func line()throws->Data {
        var data=Data()
        while data.count<4096 {
            let part=output.fileHandleForReading.availableData
            guard !part.isEmpty else {break}
            data.append(part)
            if data.last==10 {return data.dropLast()}
        }
        throw WeightIssue.unavailable
    }
    private func send(_ bytes:Data,_ mask:Int,_ token:UUID)throws->NSDictionary {
        let ticket=UUID()
        lock.lock()
        guard generation==token,let url=file else {lock.unlock();throw CancellationError()}
        deadline=ticket
        let load=active?.isRunning != true
        if load {
            input=Pipe();output=Pipe()
            let p=Process()
            p.executableURL=Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/Residents")
            p.arguments=[url.path];p.standardInput=input;p.standardOutput=output;p.standardError=FileHandle.nullDevice
            do {try p.run()} catch {lock.unlock();throw error}
            active=p
            _=fcntl(input.fileHandleForWriting.fileDescriptor,F_SETNOSIGPIPE,1)
        }
        lock.unlock()
        defer{lock.lock();deadline=nil;lock.unlock()}
        DispatchQueue.global().asyncAfter(deadline:.now()+24){[self] in
            lock.lock();defer{lock.unlock()}
            if deadline==ticket && generation==token {terminate()}
        }
        if load {guard try line()==Data("ready".utf8) else {throw WeightIssue.unavailable}}
        try input.fileHandleForWriting.write(contentsOf:Data("\(mask) \(bytes.count)\n".utf8)+bytes)
        guard let response=try JSONSerialization.jsonObject(with:line()) as? NSDictionary else {throw WeightIssue.invalid}
        return response
    }
    func run(_ prompt:String,_ mask:Int,_ handle:TalkHandle,_ completion:@escaping (NSDictionary?)->Void){
        lock.lock();let token=generation;lock.unlock()
        work.async { [self] in
            guard !handle.cancelled else {return}
            let result=try? send(Data(prompt.utf8),mask,token)
            lock.lock()
            let valid=generation==token
            if valid && result==nil {terminate()}
            lock.unlock()
            if valid && !handle.cancelled {completion(result)}
        }
    }
}

extension ResidentEngine {
    // Synchronous command-line studies only. Never fall through to a user's cache.
    func loadStudy()throws {
        let model=ResidentModel.study,folder=ResidentModel.trialFolder
        let file=model.file(folder)
        try WeightTransfer(model,folder).verify(file)
        configure(model,file)
    }
}
