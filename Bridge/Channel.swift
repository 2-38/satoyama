import Foundation
import Darwin

typealias Object = [String:Any]
func json(_ value:Any)->String {
    guard let data=try? JSONSerialization.data(withJSONObject:value,options:[.sortedKeys,.withoutEscapingSlashes]) else {return "{}"}
    return String(decoding:data,as:UTF8.self)
}
func object(_ text:String)->Object? {try? JSONSerialization.jsonObject(with:Data(text.utf8)) as? Object}
func failure(_ reason:String)->Object {["ok":false,"error":reason]}

// One bounded newline-delimited message on a per-user Unix socket. No network.
enum Channel {
    #if SATOYAMA_PLAY
    static let saveFolder = "Satoyama Play"
    static let directory = "/private/tmp/satoyama-play-" + String(getuid())
    #else
    static let saveFolder = "Satoyama"
    static let directory = "/private/tmp/satoyama-" + String(getuid())
    #endif
    static func path(_ test:Bool)->String { directory+(test ? "/study.sock":"/world.sock") }
    static func secure()->Bool {
        _=mkdir(directory,0o700)
        var info=stat()
        return lstat(directory,&info)==0 && info.st_uid==getuid() && info.st_mode & 0o170777 == 0o040700
    }
    static func peer(_ fd:Int32)->Bool {
        var u=uid_t(),g=gid_t()
        return getpeereid(fd,&u,&g)==0 && u==getuid()
    }
    static func configure(_ fd:Int32){
        var t=timeval(tv_sec:3,tv_usec:0),yes:Int32=1
        setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&yes,4)
        for opt in [SO_RCVTIMEO,SO_SNDTIMEO] {
            setsockopt(fd,SOL_SOCKET,opt,&t,socklen_t(MemoryLayout.size(ofValue:t)))
        }
    }
    static func open(_ test:Bool,server:Bool)->Int32 {
        guard secure() else {return -1}
        let fd=socket(AF_UNIX,SOCK_STREAM,0)
        guard fd>=0 else {return -1}
        configure(fd)
        let name=path(test)
        var a=sockaddr_un()
        a.sun_family=sa_family_t(AF_UNIX)
        a.sun_len=UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of:&a.sun_path){$0.copyBytes(from:name.utf8)}
        let length=socklen_t(a.sun_len)
        let ok=withUnsafePointer(to:&a){ptr in ptr.withMemoryRebound(to:sockaddr.self,capacity:1){ addr in
            if server {
                return bind(fd,addr,length)==0 && chmod(name,0o600)==0 && listen(fd,6)==0
            }
            return connect(fd,addr,length)==0 && peer(fd)
        }}
        if !ok {close(fd);return -1}
        return fd
    }
    static func send(_ fd:Int32,_ data:Object){
        let bytes=Array((json(data)+"\n").utf8)
        bytes.withUnsafeBytes{raw in
            var offset=0
            while offset<raw.count {
                let n=write(fd,raw.baseAddress!+offset,raw.count-offset)
                if n<=0 {return}
                offset+=n
            }
        }
    }
    static func receive(_ fd:Int32,limit:Int=8192)->Object? {
        var data=Data(),bytes=[UInt8](repeating:0,count:4096)
        let deadline=ProcessInfo.processInfo.systemUptime+4
        while data.count<limit && ProcessInfo.processInfo.systemUptime<deadline {
            let n=read(fd,&bytes,4096)
            if n<=0 {break}
            data.append(contentsOf:bytes.prefix(n))
            if data.count>limit {return nil}
            if data.last==10 {return try? JSONSerialization.jsonObject(with:data) as? Object}
        }
        return nil
    }
}
