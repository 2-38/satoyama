"""Run only inside an isolated model study directory, never on launch."""
import hashlib,json,pathlib,subprocess,sys

def verify(path,record):
    if not path.exists() or path.stat().st_size!=record["size"]:return False
    sha=hashlib.sha256()
    with path.open('rb') as f:
        for block in iter(lambda:f.read(8<<20),b''):sha.update(block)
    return sha.hexdigest()==record["sha256"]

for key,s in json.load(open("candidates.json")).items():
    if key not in (sys.argv[1:] or ["e4b","g12","q35","jp"]):continue
    final=pathlib.Path(key+'.gguf')
    if verify(final,s):continue
    temp=final.with_suffix('.partial')
    print(key,s["url"],flush=True)
    if not verify(temp,s):
        subprocess.run(["curl","--proto","=https","--proto-redir","=https","-fsSL","--retry","4","--limit-rate","44M" if key=="g26" else "28M","-C","-","-o",str(temp),s["url"]],check=True)
        if not verify(temp,s):raise ValueError(key+' integrity')
    temp.replace(final)
    print(key,"verified",s["size"],s["sha256"],flush=True)
