import Foundation
import CryptoKit

enum ResidentModel:Int,CaseIterable,Sendable {
    case gemma,qwen
    static var study:Self {CommandLine.arguments.contains("--qwen") ? .qwen:.gemma}
    static var trialFolder:URL {URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("TrialWeights")}
    var title:String {self == .gemma ? "Gemma 4 E4B":"Qwen3-VL 8B"}
    var source:String {self == .gemma ? "Google · Hugging Face":"Qwen · Ollama Registry"}
    var bytes:Int64 {self == .gemma ? 5154941280:5028391424}
    var digest:String {self == .gemma ? "676c35070db6dbe52f93e9c864ee0fba4eddea94b9c875d9cb10daff453fbaee":"9c3e4853af40205c11b5d1000dfcf08e96454adfd872e48b934cd67d59ec3097"}
    var url:URL {URL(string:self == .gemma ?
        "https://huggingface.co/google/gemma-4-E4B-it-qat-q4_0-gguf/resolve/4b4a2c1d584be7264f87aac328a1bc739ce81b6c/gemma-4-E4B_q4_0-it.gguf":
        "https://registry.ollama.ai/v2/library/qwen3-vl/blobs/sha256:"+digest)!}
    var size:String {String(format:"%.2f GB",Double(bytes)/1e9)}
    func file(_ folder:URL,_ partial:Bool=false)->URL {
        folder.appendingPathComponent(digest+(partial ? ".partial":".gguf"))
    }
    func allowed(_ url:URL)->Bool {
        guard url.scheme=="https",url.user==nil,url.password==nil,(url.port ?? 443)==443,let host=url.host?.lowercased() else {return false}
        return url==self.url || (self == .gemma ? host.hasSuffix(".cdn.hf.co") || host=="cas-bridge.xethub.hf.co":host.hasSuffix(".r2.cloudflarestorage.com"))
    }
}

enum WeightIssue:Error,LocalizedError {
    case full,invalid,network,unavailable,busy
    var errorDescription:String? {
        switch self {
        case .full:return "空き容量が足りません。容量を確保して再試行してください"
        case .invalid:return "サイズまたはSHA-256が一致しません。再取得してください"
        case .network:return "通信できません。接続後に再試行してください"
        case .busy:return "別の里山が取得中です"
        case .unavailable:return "モデルがありません"
        }
    }
}

// One serial transfer per instance. Offsets survive termination without any
// archived signed URLs. The only published filename is the verified digest.
final class WeightTransfer:NSObject,URLSessionTaskDelegate,@unchecked Sendable {
    let model:ResidentModel,folder:URL
    var studyFreeBytes:Int64?
    var progress:@Sendable (Double,Bool)->Void={_,_ in}
    init(_ model:ResidentModel,_ folder:URL){self.model=model;self.folder=folder}
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void){
        guard let url=request.url,model.allowed(url) else {completionHandler(nil);return}
        var redirected=URLRequest(url:url)
        redirected.setValue(task.originalRequest?.value(forHTTPHeaderField:"Range"),forHTTPHeaderField:"Range")
        redirected.setValue("identity",forHTTPHeaderField:"Accept-Encoding")
        completionHandler(redirected)
    }
    func verify(_ file:URL)throws {
        let input=try FileHandle(forReadingFrom:file);defer {try? input.close()}
        guard try input.seekToEnd()==UInt64(model.bytes) else {throw WeightIssue.invalid}
        try input.seek(toOffset:0)
        var sha=SHA256(),count=0
        while let data=try input.read(upToCount:8<<20),!data.isEmpty {
            try Task.checkCancellation()
            sha.update(data:data);count+=data.count
            if count%(128<<20)==0 {progress(Double(count)/Double(model.bytes),true)}
        }
        let hex=sha.finalize().map{String(format:"%02x",$0)}.joined()
        guard hex==model.digest else {throw WeightIssue.invalid}
    }
    static func checkSpace(_ spare:Int64,_ need:Int64)throws {
        guard spare>=need+(128<<20) else {throw WeightIssue.full}
    }
    func prepare(network:Bool) async throws -> URL {
        let fm=FileManager.default
        try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let final=model.file(folder),part=model.file(folder,true)
        let fd=open(folder.appendingPathComponent("install.lock").path,O_CREAT|O_RDWR|O_NOFOLLOW,0o600)
        guard fd>=0 else {throw WeightIssue.unavailable}
        defer{close(fd)}
        guard flock(fd,LOCK_EX|LOCK_NB)==0 else {throw WeightIssue.busy}
        try Task.checkCancellation()
        if fm.fileExists(atPath:final.path) {
            progress(0,true)
            try verify(final);return final
        }
        guard network else {throw WeightIssue.unavailable}
        if !fm.fileExists(atPath:part.path){fm.createFile(atPath:part.path,contents:nil,attributes:[.posixPermissions:0o600])}
        guard try part.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]).isRegularFile==true else {throw WeightIssue.invalid}
        let out=try FileHandle(forWritingTo:part)
        defer{try? out.close()}
        var offset=Int64(try out.seekToEnd())
        if offset>model.bytes {try out.truncate(atOffset:0);throw WeightIssue.invalid}
        let cfg=URLSessionConfiguration.ephemeral
        cfg.httpCookieStorage=nil;cfg.urlCache=nil;cfg.urlCredentialStorage=nil
        cfg.timeoutIntervalForRequest=25;cfg.timeoutIntervalForResource=180
        let session=URLSession(configuration:cfg,delegate:self,delegateQueue:nil)
        defer{session.invalidateAndCancel()}
        while offset<model.bytes {
            try Task.checkCancellation()
            progress(Double(offset)/Double(model.bytes),false)
            let free=try folder.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity ?? 0
            try Self.checkSpace(studyFreeBytes ?? Int64(free),model.bytes-offset)
            let end=min(offset+(64<<20),model.bytes)-1
            let expected="bytes \(offset)-\(end)/\(model.bytes)"
            var r=URLRequest(url:model.url)
            r.setValue("bytes=\(offset)-\(end)",forHTTPHeaderField:"Range")
            r.setValue("identity",forHTTPHeaderField:"Accept-Encoding")
            let tmp:URL,reply:URLResponse
            do {(tmp,reply)=try await session.download(for:r)}
            catch {try Task.checkCancellation();throw WeightIssue.network}
            defer {try? fm.removeItem(at:tmp)}
            try Task.checkCancellation()
            guard let http=reply as? HTTPURLResponse,http.statusCode==206,
                  http.value(forHTTPHeaderField:"Content-Range")==expected else {throw WeightIssue.network}
            let handle=try FileHandle(forReadingFrom:tmp);defer{try? handle.close()}
            guard Int64(try handle.seekToEnd())==end-offset+1 else {throw WeightIssue.invalid}
            try handle.seek(toOffset:0)
            while let data=try handle.read(upToCount:1<<20),!data.isEmpty {
                try Task.checkCancellation();try out.write(contentsOf:data);offset+=Int64(data.count)
            }
            try out.synchronize()
        }
        try out.close()
        progress(0,true)
        do {try verify(part)} catch WeightIssue.invalid {try? fm.removeItem(at:part);throw WeightIssue.invalid}
        try Task.checkCancellation()
        try fm.moveItem(at:part,to:final)
        return final
    }
}

extension WeightTransfer {
    func remove()throws {
        let fd=open(folder.appendingPathComponent("install.lock").path,O_RDWR|O_NOFOLLOW)
        guard fd>=0 else {throw WeightIssue.unavailable}
        defer {close(fd)}
        guard flock(fd,LOCK_EX|LOCK_NB)==0 else {throw WeightIssue.busy}
        for file in [model.file(folder),model.file(folder,true)] where FileManager.default.fileExists(atPath:file.path) {
            guard try file.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile==true else {throw WeightIssue.invalid}
            try FileManager.default.removeItem(at:file)
        }
    }
}
