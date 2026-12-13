import subprocess as sp,os,json,time,hashlib,socket,secrets,sys,shutil,threading,urllib.request
from pathlib import Path
root=Path.cwd()
assert root.name=="lab" and root.parent.name==".build"
resident="9c3e4853af40205c11b5d1000dfcf08e96454adfd872e48b934cd67d59ec3097"
candidate=sys.argv[1]
if candidate=='current':
    path=Path.home()/'.ollama/models/blobs'/('sha256-'+resident)
    expected=resident
    assert path.stat().st_size==5028391424
else:
    path=root/(candidate+'.gguf')
    rec=json.load(open('candidates.json'))[candidate]
    expected=rec['sha256']
    assert path.stat().st_size==rec['size']
output=root/sys.argv[2]/candidate
output.mkdir(exist_ok=False,parents=True)
with path.open('rb') as f:
    sha=hashlib.sha256()
    for block in iter(lambda:f.read(8<<20),b''):sha.update(block)
    assert sha.hexdigest()==expected
with socket.socket() as sock:
    sock.bind(('127.0.0.1',0))
    port=str(sock.getsockname()[1])
secret=secrets.token_hex(32)
env={**os.environ,'LLAMA_API_KEY':secret,'SAT_PORT':port,'SAT_RAW':'1' if candidate=='current' else '0'}
app=str(root/'trial/Satoyama.app/Contents/MacOS/Satoyama')
server=str(root/'llama-b13171/llama-server')
template=[]
if candidate=="jp":
    from template import inspect
    with path.open('rb') as f:form=inspect(f)
    # Harmony starts at assistant. A grammar that produces JSON must
    # begin after the final channel, not at the channel selector.
    assert form.count("<|start|>assistant\n{%- endif") == 1
    template=['--chat-template',form.replace("<|start|>assistant\n{%- endif","<|start|>assistant<|channel|>final<|message|>\n{%- endif")]
start=time.monotonic()
with (output/'server.log').open('w') as f:
    proc=sp.Popen([server,'-m',str(path),'--alias','study','--offline','--host','127.0.0.1','--port',port,'--no-webui','--jinja','--reasoning','off','--parallel','1','-c','2048','-b','32','-ub','32','--cache-ram','0','--threads','4','--no-warmup']+template,env=env,cwd=output,stdout=f,stderr=sp.STDOUT)
    try:
        for _ in range(240):
            if proc.poll() is not None:raise RuntimeError('engine')
            try:
                url='http://127.0.0.1:'+port+'/health'
                r=urllib.request.build_opener(urllib.request.ProxyHandler({})).open(urllib.request.Request(url,headers={'Authorization':'Bearer '+secret}),timeout=1)
                if r.status==200:break
            except OSError:time.sleep(.25)
        else:raise RuntimeError('load timeout')
        print('healthy',candidate,round(time.monotonic()-start,2),flush=True)
        shutil.copyfile(root.parent.parent/'Captures/late1/encounter.plist',output/'encounter.plist')
        def sample():
            with (output/'rss.tsv').open('w') as log:
                while proc.poll() is None:
                    rss=sp.run(['ps','-o','rss=','-p',str(proc.pid)],capture_output=True,text=True).stdout.strip()
                    if rss: print('%.3f'%(time.monotonic()-start),rss,file=log,flush=True)
                    time.sleep(.5)
        threading.Thread(target=sample,daemon=True).start()
        cases=[('choices',['--report','choices']),('frames',['--benchmark','--latency'])]
        if "--free" in sys.argv:cases=[("independent",[])]
        for name,args in cases:
            # Do not keep process names or arguments from unrelated work.
            for check in range(120):
                stats=sp.check_output(["ps","-Arcwww","-o","%cpu,comm"],text=True)
                other=[line.split(None,1) for line in stats.splitlines()[1:] if line.strip()]
                if not any(float(cpu)>140 or "ffmpeg" in cmd.lower() and float(cpu)>10 for cpu,cmd in other):break
                time.sleep(5)
            else:raise RuntimeError("Mac busy")
            print("start",name,"max CPU",other[0][0],time.strftime("%H:%M:%S"),flush=True)
            if name=="independent":
                import free
                free.evaluate(output,env)
                continue
            with (output/(name+'.log')).open('w') as out:
                sp.run([app]+args,cwd=output,env=env,stdout=out,stderr=sp.STDOUT,timeout=360,check=True)
            print(name,candidate,round(time.monotonic()-start,2),flush=True)
    finally:
        proc.terminate()
        try:proc.wait(timeout=10)
        except sp.TimeoutExpired:proc.kill();proc.wait()
