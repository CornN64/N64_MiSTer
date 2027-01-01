# shows the first draw command with a different result. usage: first.py dirA dirB seeds...   (run in the build directory)
import sys, collections
def seg(p):
    s = [('start', collections.defaultdict(list))]
    for l in open(p, errors='replace'):
        t = l.split(':')[0]
        if t == 'Command': s.append((l.split()[-1] if 0 else l.split(' D ')[1].split()[0], collections.defaultdict(list)))
        elif ':' in l: s[-1][1][t].append(l.split(' A ', 1)[1].rstrip())
    return s
A, B = sys.argv[1:3]
for k in sys.argv[3:]:
    a, b = seg(f'{A}/s{k}/export.txt'), seg(f'{B}/s{k}/export.txt'); last = {}
    for n, (x, y) in enumerate(zip(a, b)):
        op = x[0][:2]; 
        if x[1] != y[1]:
            print(f'== seed {k} command {n} of {len(a)}: {x[0]}   settings:', {o: v for o, v in last.items() if o in ('EF', 'FC', 'FF', 'FE', 'ED', 'FD')})
            for t in sorted(set(x[1]) | set(y[1])):
                p, q = x[1][t], y[1][t]
                if p != q:
                    d = [i for i, (u, v) in enumerate(zip(p, q)) if u != v]; i = d[0] if d else min(len(p), len(q))
                    print(f'  {t:9} {len(d)} of {len(p)}/{len(q)} at {i}\n     {p[i:i+1]}\n     {q[i:i+1]}')
            break
        last[op] = x[0]
    else: print(f'== seed {k}: {min(len(a), len(b))} commands same')
