"""Held-out language checks without a scripted Japanese line or game fallback."""
import urllib.request,json,time,os
from pathlib import Path

def evaluate(output,env):
    def post(route,data):
        req=urllib.request.Request("http://127.0.0.1:"+env["SAT_PORT"]+"/"+route,json.dumps(data).encode(),
            {"Content-Type":"application/json","Authorization":"Bearer "+env["LLAMA_API_KEY"]})
        with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(req,timeout=25) as r:return json.load(r)
    instruction="日本の町に暮らす住民です。あなたの自然な口語の日本語の台詞だけを35文字以内で。説明や名前は省き、状況にない事実や事情を作らないでください。"
    cases={}
    for name,past in [
        ("初対面","近所に越してきた人と今初めて出会いました。"),
        ("再会","この前も二人で夕方に散歩しました。"),
        ("恩返し","先日あなたがのどが渇いて困っていたとき、相手が水を届けてくれました。"),
        ("逆方向","先日相手がのどが渇いて困っていたとき、あなたが相手に水を届けました。")]:
        cases[name]=past+"あなたは気さくな性格です。二人の関係がわかるひと言を添えて、今日の夕方に二人で散歩しようと誘ってください。"
    cases.update({
        "控えめ":"仲のよい近所の人と道で会いました。あなたは誘うのが少し苦手です。今日の夕方の散歩に誘ってください。",
        "気さく":"仲のよい近所の人と道で会いました。あなたは人と話すのが好きです。今日の夕方の散歩に誘ってください。",
        "先約":"相手から夕方の散歩に誘われました。あなたは今夜まで仕事があるので、誘いを断ってください。",
        "別時刻":"相手から16時に橋で会おうと誘われました。あなたは18時なら空いています。その時刻に橋で会うことを提案して返事をしてください。",
        "食事":"あなたはおなかがすいています。家族に台所から食事を一人分持ってきてもらえるか頼んでください。",
        "給水":"あなたがのどが渇いているので、近所の親しい人に水を一杯持ってきてもらえるか頼んでください。",
        "承諾":"家族から「おなかがすいたよ。何か分けてもらえる？」と言われました。食事を台所から運ぶことにしたので返事をしてください。",
        "辞退":"近所の人に「水を持ってきてもらえる？」と頼まれました。あなたは手が離せません。今はできないと伝えてください。"})
    schema={"type":"object","properties":{"line":{"type":"string"}},"required":["line"],"additionalProperties":False}
    prompts=[]
    independent=json.load(open("residents-roles.json"))
    for c in independent["cases"]:
        prompts.append(("panel",731,c["case"],c["text"],independent["system"],c['schema']))
    with (output/'free.jsonl').open('w') as f:
        for seed in [731,982]:
            for key,text in cases.items():
                prompts.append(("extra",seed,key,text,instruction,schema))
        for group,seed,key,text,instruction,schema in prompts:
                if env["SAT_RAW"]=='1':
                    prompt="<|im_start|>system\n"+instruction+"<|im_end|>\n<|im_start|>user\n"+text+"<|im_end|>\n<|im_start|>assistant\n"
                else:
                    prompt=post("apply-template",{"messages":[{"role":"user","content":instruction+"\n"+text}],"chat_template_kwargs":{"enable_thinking":False}})["prompt"]
                start=time.monotonic()
                result=post("completion",dict(prompt=prompt,json_schema=schema,n_predict=110,seed=seed,temperature=0.67,top_k=40,top_p=0.9))
                item=dict(group=group,seed=seed,case=key,prompt=text,instruction=instruction,raw=result['content'],seconds=time.monotonic()-start)
                print(json.dumps(item,ensure_ascii=False),file=f,flush=True)
