"""Compare the interval queues against a brute force calculation."""
import pathlib, random, re, subprocess, sys, tempfile
binary=str(pathlib.Path(sys.argv[1]).resolve())
rng=random.Random(81)
for trial in range(65):
    n=rng.randint(3,50)
    width=rng.randint(1,10) if trial%5 else 137
    levels=list(zip(*[[rng.choice([0,12,17,20,64,176,180,184,185,188,189,255]) if p%4==0 else
            int([0,42,64,184][p%4]+rng.randint(0,8)) if trial%2 else rng.randint(0,255)
            for p in range(width)] for i in range(n)]))
    times=[0]
    for i in range(n-1):times.append(times[-1]+rng.choice([1,2,3,7])/4)
    with tempfile.TemporaryDirectory() as d:
        p=pathlib.Path(d)
        p.joinpath('times.tsv').write_text(''.join(f'{i}\t{t}\t{width}\t1\n' for i,t in enumerate(times)))
        p.joinpath('frames.y8').write_bytes(bytes(x for row in zip(*levels) for x in row))
        log=subprocess.check_output([binary,d]).decode()
        actual=[float(z) for z in re.findall(r' ([0-9.]+) s start ',log)]
        wanted=[0.,0.,0.,0.]
        allarea=[0]*n
        litarea=[0]*n
        for y in levels:
            for b in range(1,n):
                still=lit=False
                for a in range(b):
                    chunk=y[a:b]
                    dur=times[b]-times[a]
                    low=min(chunk)
                    if low>=180:wanted[3]=max(wanted[3],dur)
                    if low>=160:wanted[2]=max(wanted[2],dur)
                    if max(chunk)-low<=8:
                        wanted[0]=max(wanted[0],dur)
                        if dur>=15:still=True
                        if low>=64:
                            wanted[1]=max(wanted[1],dur)
                            if dur>=15:lit=True
                allarea[b]+=still;litarea[b]+=lit
        assert wanted==actual,(wanted,actual)
        if times[-1]>=15:
            a,b=map(int,re.search(r'15s max ([0-9]+) .* max ([0-9]+)',log).groups())
            assert (a,b)==(max(allarea),max(litarea))
        else: assert '15s max' not in log
        p.joinpath('times.tsv').write_text('0\t0\t1\t1\n')
        assert subprocess.run([binary,d],stderr=subprocess.PIPE).returncode==1
print('signal: 65 exact comparisons, irregular intervals, truncated input OK')
