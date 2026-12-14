import Foundation
@main struct Trial {
    static func main() async {
        do {try await check()}
        catch {
            try? FileHandle.standardError.write(contentsOf:Data("model check failed: \(error)\n".utf8))
            exit(1)
        }
    }
    // Unwind through the test directory cleanup even on an unexpected result.
    struct Failure:Error {let line:UInt}
    static func require(_ condition:Bool, line:UInt = #line) throws {
        if !condition {throw Failure(line:line)}
    }
    static func check() async throws {
        let model:ResidentModel=CommandLine.arguments.last=="qwen" ? .qwen:.gemma
        if CommandLine.arguments.contains("negative") {
            let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer{try? FileManager.default.removeItem(at:root)}
            let trial=WeightTransfer(model,root)
            for url in ["http://us.aws.cdn.hf.co/file","https://cdn.hf.co.invalid/path","https://bad@us.aws.cdn.hf.co/"] {
                guard let target=URL(string:url) else {throw Failure(line:#line)}
                try require(!model.allowed(target))
            }
            do {try WeightTransfer.checkSpace(model.bytes,model.bytes);throw Failure(line:#line)} catch WeightIssue.full {}
            do {_=try await trial.prepare(network:false);throw Failure(line:#line)} catch WeightIssue.unavailable {}
            let path=model.file(root)
            try Data([1]).write(to:path)
            do {_=try await trial.prepare(network:false);throw Failure(line:#line)} catch WeightIssue.corrupt {}
            do {_=try await trial.prepare(network:false,repair:true);throw Failure(line:#line)} catch WeightIssue.unavailable {}
            let original=try Data(contentsOf:path)
            try require(original==Data([1]))
            let handle=try FileHandle(forWritingTo:path)
            try handle.truncate(atOffset:UInt64(model.bytes));try handle.close()
            do {_=try await trial.prepare(network:false);throw Failure(line:#line)} catch WeightIssue.corrupt {}
            // A complete but corrupt interrupted transfer is not a local installation.
            // Only that bad part is discarded, leaving the previous model intact.
            let partial=model.file(root,true)
            try FileManager.default.moveItem(at:path,to:partial)
            try original.write(to:path)
            do {_=try await trial.prepare(network:false,repair:true);throw Failure(line:#line)} catch WeightIssue.invalid {}
            let remaining=try Data(contentsOf:path)
            try require(remaining==original && !FileManager.default.fileExists(atPath:partial.path))
            try trial.remove()
            try require(!FileManager.default.fileExists(atPath:path.path))
            print("redirect, capacity, missing offline, size, sparse SHA mismatch, incomplete repair, delete OK")
            return
        }
        let folder=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("TrialWeights")
        let transfer=WeightTransfer(model,folder)
        transfer.progress={n,sha in print(sha ? "verify":"download",n);fflush(stdout)}
        let job=Task{try await transfer.prepare(network:!CommandLine.arguments.contains("offline"))}
        if CommandLine.arguments.contains("cancel"){
            let timeout=Date().addingTimeInterval(100)
            while (try? model.file(folder,true).resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0) ?? 0 == 0 {
                if Date()>timeout {break}
                try await Task.sleep(nanoseconds:200000000)
            }
            job.cancel()
        }
        do {print("verified",try await job.value.lastPathComponent)}
        catch {print(error,error.localizedDescription);exit(2)}
    }
}
