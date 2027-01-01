# compares the files written by both simulations
import os, sys, re, collections
bad = 0; tot = collections.Counter(); clk = [0, 0]
def rd(p):
    try: return open(p, errors='replace').read().split('\n')
    except OSError: return None
for k in sys.argv[1:]:
    msg = []
    for i, d in enumerate(('ref', 'new')):
        t = '\n'.join(rd(f'{d}/s{k}/log.txt') or [''])
        m = re.search(r'RESULT seed.*clocks (\d+) .*wrong (\d+)', t)
        if not m or 'TIMEOUT' in t or m.group(2) != '0' or 'Fatal' in t: msg.append(d + ': simulation failed, see log.txt')
        else: clk[i] += int(m.group(1))
        e = re.findall(r'\*\* Error: (.*)', t)
        if e: msg.append(f'{d}: {len(e)} errors, first: {e[0]}')
    for f in ('w_color', 'w_z', 'w_color9', 'w_z9'):
        a, b = (rd(f'{d}/s{k}/{f}{k}.txt') or [] for d in ('ref', 'new')); tot[f] += len(a) - 1
        if a != b: msg.append(f'{f} differs at write ' + str(next((i for i, (x, y) in enumerate(zip(a, b)) if x != y), 'end')) + f' of {len(a)}/{len(b)}')
    # export: compare per type, types are written in different clock cycles
    q = []
    for d in ('ref', 'new'):
        g = collections.defaultdict(list)
        for l in rd(f'{d}/s{k}/export.txt') or []: g[l.split(':')[0]].append(l)
        q.append(g)
    for t in sorted(set(q[0]) | set(q[1])):
        if t == 'Command' and os.environ.get('FIELDLOAD'): continue
        a, b = q[0][t], q[1][t]; tot['export ' + t] += len(a)
        if a != b:
            i = next((i for i, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
            msg.append(f'export {t} differs at {i} of {len(a)}/{len(b)}\n     {a[i:i+1]}\n     {b[i:i+1]}')
    if msg: bad += 1; print(f'seed {k}:'); [print('  ', m) for m in msg[:14]]
print('compared:', dict(tot)); print(f'clocks: reference {clk[0]}, new {clk[1]} ({100 * clk[1] / max(clk[0], 1) - 100:+.2f}%)')
print('FAIL' if bad else 'PASS'); sys.exit(1 if bad else 0)
