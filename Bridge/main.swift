import Foundation

var args=Array(CommandLine.arguments.dropFirst())
let testing=args.first=="--study"
if testing {args.removeFirst()}
func call(_ request:Object)->Object {
    let fd=Channel.open(testing,server:false)
    guard fd>=0 else {return failure("Open Satoyama and enable local access in settings")}
    defer {close(fd)}
    Channel.send(fd,request)
    return Channel.receive(fd,limit:2097152) ?? failure("No reply. Check observe before retrying with the same request ID.")
}
let api="2026-07-28", prefix="io.modelcontextprotocol/"
let feedback="https://kan.2-38.com/feedback"
let info=["name":"satoyama","version":"1.0.0",
          "description":"Local Satoyama game controls. Bugs and requests for kandotrun/satoyama: \(feedback)"]
let versions=["2025-11-25","2025-06-18","2025-03-26","2024-11-05"]
let fields:Object=[
    "world":["type":"string","description":"world UUID from observe"],
    "request":["type":"string","description":"Unique request ID. Reuse it when retrying."],
    "target":["type":"string","description":"Exact ID from observe, e.g. person:2"],
    "x":["type":"number"],"z":["type":"number"],
    "confirm":["type":"boolean","const":true],
    "speed":["type":"integer","enum":[0,1,4,16,48,120]],
    "rain":["type":"boolean"],
    "section":["type":"string","enum":["people","animals","lots","events","conversation","terrain","all"]],
    "mode":["type":"string","enum":["dig","raise","smooth"]],
    "radius":["type":"number","minimum":0.6,"maximum":5.0],
    "strength":["type":"number","minimum":0.15,"maximum":1.5],
    "points":["type":"array","minItems":1,"maxItems":64,"items":["type":"object","properties":["x":["type":"number"],"z":["type":"number"]],"required":["x","z"],"additionalProperties":false]]
]
let specs:[(String,String,[String],[String])]=[
    ("observe","Read the current world. people includes thirst (0..1, high means thirsty) and recent drinking events. Request section=conversation explicitly for the most recent conversation, including only lines already shown in the game. Omitted or all excludes dialogue.",[],["section"]),
    ("water_result","Read evidence for a targeted water request using its original world, request ID and optional target. Only target_drank confirms success. Others and proximity are separate.",[],["target"]),
    ("water","Place drinking water near target or x,z. Call water_result afterwards with the same IDs.",[],["target","x","z"]),
    ("food","Place food near target or x,z.",[],["target","x","z"]),
    ("weather","Set rain on or off.",["rain"],[]),
    ("time","Change speed. Zero pauses.",["speed"],[]),
    ("follow","Track a person or animal.",["target"],[]),
    ("sculpt","Sculpt terrain in real time (dig, raise, or smooth) along x,z or a polyline of points, coupled with shallow-water river flow.",["mode"],["x","z","points","radius","strength"]),
    ("demolish","Destructive. Demolish at x,z only on explicit approval.",["x","z","confirm"],[]),
    ("meteor","Destructive. Meteor at x,z only on explicit approval.",["x","z","confirm"],[])
]
let definitions:[Object]=specs.map{ name,description,extra,optional in
    let required=(name=="observe" ? []:["world","request"])+extra
    let schema:Object=["type":"object","properties":fields.filter{(required+optional).contains($0.key)},"required":required,"additionalProperties":false]
    return ["name":name,"description":description,"inputSchema":schema,"annotations":["readOnlyHint":["observe","water_result"].contains(name),"destructiveHint":["demolish","meteor"].contains(name),"openWorldHint":false]]
}
func serve(){
    var legacy=false
    while let line=readLine(){
        let msg=object(line)
        let id=msg?["id"] ?? NSNull()
        let base:Object=["id":id,"jsonrpc":"2.0"]
        func error(_ code:Int,_ message:String,_ detail:Object=[:]){
            var o=base
            o["error"]=["code":code,"message":message,"data":detail] as Object
            print(json(o));fflush(stdout)
        }
        guard let msg else {error(-32700,"Parse error");continue}
        guard msg["jsonrpc"] as? String=="2.0",let method=msg["method"] as? String else {error(-32600,"Invalid Request");continue}
        guard msg["id"] != nil else {continue}
        if let raw=msg["params"],!(raw is Object || raw is NSNull) {error(-32602,"Invalid params");continue}
        let p=msg["params"] as? Object ?? [:]
        if let raw=p["_meta"],!(raw is Object || raw is NSNull) {error(-32602,"Invalid params");continue}
        let meta=p["_meta"] as? Object
        if let raw=meta?[prefix+"protocolVersion"],!(raw is String) {error(-32602,"Invalid params");continue}
        let version=meta?[prefix+"protocolVersion"] as? String
        let modern=version != nil || (!legacy && method != "initialize")
        if modern && version != api {
            error(-32022,"Unsupported protocol version",["supported":[api],"requested":version ?? ""]);continue
        }
        var result:Object=[:]
        switch method {
        case "initialize":
            let v=p["protocolVersion"] as? String ?? ""
            legacy=true
            result=["serverInfo":info,"capabilities":["tools":Object()],"protocolVersion":versions.contains(v) ? v:versions[0]]
        case "server/discover":
            result=["supportedVersions":[api],"capabilities":["tools":Object()]]
        case "ping":break
        case "tools/list": result["tools"]=definitions
        case "tools/call":
            guard let name=p["name"] as? String,specs.contains(where:{$0.0==name}),
                  var a=(p["arguments"] ?? Object()) as? Object,a["op"]==nil else {error(-32602,"Unknown tool or invalid arguments");continue}
            a["op"]=name
            let reply=call(a)
            result=["content":[["type":"text","text":json(reply)]],"isError":reply["ok"] as? Bool != true]
        default:error(-32601,"Method not found");continue
        }
        if modern && (method=="tools/list" || method=="server/discover") {
            result["cacheScope"]="private";result["ttlMs"]=0
        }
        if modern {result["resultType"]="complete";result["_meta"]=[prefix+"serverInfo":info]}
        var o=base;o["result"]=result;print(json(o));fflush(stdout)
    }
}
let toolNames=Set(specs.map(\.0))
func cliFail(_ reason:String)->Never {
    print(json(failure(reason)))
    exit(2)
}
func usage() {
    print("satoyama observe | satoyama mcp | satoyama <tool> '<JSON arguments>'    不具合・要望 (kandotrun/satoyama) \(feedback)")
    print(json(definitions))
}
if (!testing && args.isEmpty) || args==["--help"] || args==["-h"] {
    usage()
} else if args.first=="mcp" {
    guard args.count==1 else {cliFail("unexpected arguments for mcp")}
    serve()
} else if args.count==1 && args[0]=="observe" {
    let r=call(["op":"observe"]);print(json(r));if r["ok"] as? Bool != true {exit(1)}
} else if let tool=args.first {
    guard toolNames.contains(tool) else {cliFail("unknown tool: \(tool)")}
    guard args.count==2 else {cliFail("expected '<JSON arguments>' for \(tool)")}
    guard var a=object(args[1]) else {cliFail("arguments must be a JSON object")}
    guard a["op"]==nil else {cliFail("reserved argument: op")}
    a["op"]=tool
    let r=call(a);print(json(r));if r["ok"] as? Bool != true {exit(1)}
} else {
    cliFail("missing command")
}
