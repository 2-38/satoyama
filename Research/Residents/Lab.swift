import Foundation

// Included only in the isolated lab copy. Only a single loopback ephemeral port.
enum Lab {
    static let env=ProcessInfo.processInfo.environment
    static func request(_ session:URLSession,_ handle:TalkHandle,_ text:String,_ schema:[String:Any],_ decision:Bool,_ done:@escaping (NSDictionary?)->Void){
        let port=UInt16(env["SAT_PORT"]!)!
        let start=Date()
        func post(_ route:String,_ body:[String:Any],_ block:@escaping ([String:Any])->Void) {
            var r=URLRequest(url:URL(string:"http://127.0.0.1:\(port)/\(route)")!)
            r.httpMethod="POST"
            r.setValue("Bearer "+env["LLAMA_API_KEY"]!,forHTTPHeaderField:"Authorization")
            r.setValue("application/json",forHTTPHeaderField:"Content-Type")
            r.httpBody=try! JSONSerialization.data(withJSONObject:body)
            let task=session.dataTask(with:r){data,response,error in
                guard let data,let obj=try? JSONSerialization.jsonObject(with:data) as? [String:Any],
                      obj["error"]==nil else {
                    print("transport error",route,error?.localizedDescription ?? "-");done(nil);return
                }
                block(obj)
            }
            handle.run(task)
        }
        func generate(_ prompt:String){
            let body:[String:Any]=["prompt":prompt,"json_schema":schema,
                "n_predict":110,"seed":Int(env["SAT_SEED"] ?? "731")!,"stream":false,
                "temperature":decision ? 0.25:0.67,"top_k":40,"top_p":0.9]
            post("completion",body){obj in
                let raw=obj["content"] as? String ?? ""
                let finish=obj["stop_type"] as? String ?? "unknown"
                let trace:[String:Any]=["prompt":text,"schema":schema,"raw":raw,"seconds":Date().timeIntervalSince(start),"finish":finish,"usage":obj["timings"] ?? [:],"templateEnd":String(prompt.suffix(48))]
                print("trace",String(data:try! JSONSerialization.data(withJSONObject:trace,options:.sortedKeys),encoding:.utf8)!)
                fflush(stdout)
                guard finish != "limit",obj["truncated"] as? Bool != true,
                      let line=try? JSONSerialization.jsonObject(with:Data(raw.utf8)) as? NSDictionary else {done(nil);return}
                done(line)
            }
        }
        if env["SAT_RAW"]=="1" {
            generate("<|im_start|>system\n"+LocalTalk.rules+"<|im_end|>\n<|im_start|>user\n"+text+"<|im_end|>\n<|im_start|>assistant\n")
        } else {
            // Render each model's own tokenizer template first, constrain from
            // the very first generated token, including for Gemma channels.
            let messages=[["role":"user","content":LocalTalk.rules+"\n"+text]]
            post("apply-template",["messages":messages,"chat_template_kwargs":["enable_thinking":false]]){result in
                guard let rendered=result["prompt"] as? String else {done(nil);return}
                generate(rendered)
            }
        }
    }
}
