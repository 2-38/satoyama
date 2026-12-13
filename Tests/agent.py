"""Isolated application only. uv run --no-project --with 'mcp>=1.15,<2' python ..."""
import asyncio, json, sys, subprocess, urllib.request, time
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client
exe=sys.argv[1]
def cli(method,*args):
    p=subprocess.run([exe,"--study",method,*map(json.dumps,args)],capture_output=True,text=True)
    return json.loads(p.stdout)

def modern():
    meta={"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}
    inputs=[("server/discover",{}),("tools/list",{}),("tools/call",{"name":"observe","arguments":{"section":"people"}})]
    data="".join(json.dumps(dict(jsonrpc="2.0",id=i,method=name,params={**fields,"_meta":meta}))+"\n" for i,(name,fields) in enumerate(inputs))
    res=subprocess.check_output([exe,"--study","mcp"],input=data,text=True)
    values=[json.loads(v)["result"] for v in res.splitlines()]
    assert len(values)==3 and all(v["resultType"]=="complete" for v in values)
    print("2026-07-28",values[0],len(values[1]["tools"]))
    return json.loads(values[2]["content"][0]["text"])

def chat(messages,tools):
    data=dict(model="qwen3-vl:8b",stream=False,think=False,messages=messages,tools=tools,options=dict(num_ctx=8192,num_predict=1600,temperature=0,num_batch=32))
    url="http://127.0.0.1:11434/api/chat"
    with urllib.request.urlopen(urllib.request.Request(url,data=json.dumps(data).encode(),headers={"Content-Type":"application/json"}),timeout=80) as r:
        answer=json.load(r)
    answer["message"].pop("thinking",None)
    print("model",round(answer["total_duration"]/1e9,3),answer["message"])
    return answer["message"]

def structured(messages,tools):
    # Only expose targets after observation. The model may finish at any time.
    views=[json.loads(m["content"]) for m in messages if m.get("tool_name")=="observe"]
    placed=any(m.get("tool_name")=="water" for m in messages)
    branches=[]
    for entry in tools:
        if placed and views[-1]["drinks"]:break
        f=entry["function"]
        fields=dict(f["parameters"]["properties"])
        if "section" in fields:fields["section"]={"type":"string","enum":["people"]}
        if f["name"]=="water":
            if not views or placed:continue
            fields.pop("x");fields.pop("z")
            fields["world"]={"type":"string","enum":[views[-1]["world"]]}
            fields["target"]={"type":"string","enum":[p["id"] for p in views[-1]["people"] if p["id"].startswith("person:")]}
        fields={"name":{"type":"string","enum":[f["name"]]},**fields}
        branches.append(dict(type="object",properties=fields,required=list(fields),additionalProperties=False))
    branches.append(dict(type="object",properties=dict(name=dict(type="string",enum=["finish"]),answer=dict(type="string")),required=["name","answer"],additionalProperties=False))
    prompt="<|im_start|>system\nYou are a game agent. Choose ONE action as JSON or finish with an accurate Japanese report. First observe people. Then compare thirst among person IDs and select a highest-thirst resident for water. You MUST use observe after water. Then finish immediately. Only drinks.source selectedGift means drinks.actor really drank the gift. nearbyOnly is unconfirmed. Never invent a world or person id. Use exact values. Only water once. Tools: "+json.dumps(tools)+"<|im_end|>\n"
    for line in messages[1:]:
        role="assistant" if line["role"]=="assistant" else "user"
        prompt+="<|im_start|>"+role+"\n"+(json.dumps(line["tool_calls"],ensure_ascii=False) if line.get("tool_calls") else line["content"])+"<|im_end|>\n"
    prompt+="<|im_start|>assistant\n"
    request=dict(model="qwen3-vl:8b",stream=False,raw=True,prompt=prompt,format=dict(anyOf=branches),options=dict(num_ctx=8192,num_predict=350,temperature=0,num_batch=32))
    with urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:11434/api/generate",data=json.dumps(request).encode(),headers={"Content-Type":"application/json"}),timeout=45) as r:
        response=json.load(r)
    action=json.loads(response["response"])
    print("structured",round(response["total_duration"]/1e9,3),action)
    name=action.pop("name")
    if name=="finish":return dict(role="assistant",content=action["answer"])
    return dict(role="assistant",content="",tool_calls=[dict(function=dict(name=name,arguments=action))])

async def care(session,listing):
    tools=[dict(type="function",function=dict(name=t.name,description=t.description,parameters=t.inputSchema)) for t in listing.tools if t.name in ("observe","water")]
    messages=[dict(role="system",content="Use tools immediately one at a time. Think briefly. For observation use section people. Use exact IDs. No invented data."),dict(role="user",content="喉の渇きthirst最大の住民personを探し、target指定で近くに水を一度置き、その住民が飲めたかdrinksで見届けて。")]
    first=chosen=key=None
    seen=False
    for _ in range(7):
        answer=(chat if "--native-tools" in sys.argv else structured)(messages,tools)
        messages.append(answer)
        if not answer.get("tool_calls"):break
        for call in answer["tool_calls"]:
            f=call["function"]
            name,args=f["name"],f["arguments"]
            assert name in ["observe","water"]
            if name=="water":
                assert first and not chosen and "target" in args
                chosen=args["target"];key=args["request"]
            if name=="observe" and chosen:await asyncio.sleep(4)
            out=json.loads((await session.call_tool(name,args)).content[0].text)
            print(name,args,out)
            if name=="observe":
                if first is None:first=out
                if chosen and any(d["source"]=="selectedGift" and d["actor"]==chosen and d["request"]==key and d["after"]<d["before"] for d in out["drinks"]):seen=True
            messages.append(dict(role="tool",tool_name=name,content=json.dumps(out,ensure_ascii=False)))
    assert first and chosen
    humans={p["id"]:p["thirst"] for p in first["people"] if p["id"].startswith("person:")}
    assert humans[chosen]==max(humans.values())
    print("selected",chosen,"observed drinking",seen)
    assert seen

async def run():
    params=StdioServerParameters(command=exe,args=["--study","mcp"])
    async with stdio_client(params) as io:
        async with ClientSession(*io) as s:
            version=(await s.initialize()).protocolVersion
            listing=await s.list_tools()
            print("SDK",version,len(listing.tools))
            if "--care" in sys.argv:return await care(s,listing)
            w=modern()
            assert w["world"]==cli("observe")["world"]
            q=dict(world=w["world"],request="a",x=7,z=0)
            for op,extra,why in [("food",{"world":"bad"},"world"),("water",{"x":40},"bounds"),("meteor",{},"confirm"),("demolish",{"confirm":1},"confirm"),("food",{"x":True},"coordinates")]:
                assert cli(op,{**q,**extra})["error"]==why
            a=cli("food",q)
            assert a["ok"] and cli("food",q)["error"]=="duplicate"
            async def tool(name,**kwargs):
                args=dict(world=w["world"],request=name,**kwargs)
                out=json.loads((await s.call_tool(name,args)).content[0].text)
                print(name,out);assert out["ok"]
            assert cli("water",q)["error"]=="duplicate"
            assert cli("water",{**q,"request":"other","target":"person:999999"})["error"]=="target"
            await tool("water",target=w["people"][0]["id"])
            await tool("follow",target=w["people"][0]["id"])
            await tool("weather",rain=True)
            after=cli("observe")
            assert after["water"]==w["water"]+17 and after["food"]==w["food"]+14 and after["rain"]
            await tool("demolish",x=8,z=3,confirm=True)
            await tool("meteor",x=-5,z=8,confirm=True)
            await tool("time",speed=4)
            time.sleep(2)
            assert cli("observe")["tick"]>20
            print("all tools OK")
asyncio.run(run())
