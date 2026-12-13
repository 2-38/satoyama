"""Inspect tokenizer metadata only. Never read or dump the tensor payload."""
import struct,sys
from pathlib import Path

def inspect(f):
    def unpack(fmt): return struct.unpack('<'+fmt,f.read(struct.calcsize('<'+fmt)))[0]
    def string():return f.read(unpack('Q')).decode('utf-8',errors='replace')
    def skip(kind,count=1):
        if kind==8:
            for _ in range(count):f.seek(unpack('Q'),1)
        elif kind==9:
            assert count==1
            skip(unpack('I'),unpack('Q'))
        else:f.seek(count*[1,1,2,2,4,4,4,1,0,0,8,8,8][kind],1)
    assert f.read(4)==b'GGUF' and unpack('I')==3
    unpack('Q')
    for _ in range(unpack('Q')):
        name=string()
        kind=unpack('I')
        if name=='tokenizer.chat_template' and kind==8:
            form=string()
            return form
        skip(kind)
if __name__=="__main__":
    for item in sys.argv[1:]:
        with Path(item).open('rb') as f:
            form=inspect(f)
            print(Path(item).name,(len(form),'enable_thinking' in form,form[-300:]) if form else None)
