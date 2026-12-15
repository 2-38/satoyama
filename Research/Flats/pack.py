#!/usr/bin/env python3
"""Store the shared lighting fields as a fixed-size raw deflate stream."""
from pathlib import Path
import sys
import zlib

def main():
    out = Path(sys.argv[1])
    fields = ["suite", "lobby", "workroom", "sitting"]
    n = 184 * 80 * 156 * 4
    compressor = zlib.compressobj(7, zlib.DEFLATED, -15)
    buf = bytearray()
    for name in fields:
        data = Path(name + ".rgba").read_bytes()
        if len(data) != n:
            raise ValueError(f"{name} needs {n} bytes")
        buf.extend(compressor.compress(data))
    buf.extend(compressor.flush())
    if len(zlib.decompress(buf, -15)) != len(fields) * n:
        raise ValueError("Lighting field does not round trip")
    out.write_bytes(buf)
    print(f"{out}  {len(buf):,} bytes")

if __name__ == "__main__":
    main()
