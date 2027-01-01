# writes a random RDP command list (64 bit words in hex). usage: gen.py seed count outfile [fieldload]
# fieldload = 1: field scissor is on during all loads and off for drawing, 0: same commands with field scissor always off
# environment LOD=1: level of detail with moderate texture slopes, TLUT=1: palette mostly on, mostly with YUV and 32 bit tiles
import random, sys, os
LOD = os.environ.get('LOD') == '1'; TLUT = os.environ.get('TLUT') == '1'
R = random.Random(int(sys.argv[1])); N = int(sys.argv[2]); out = []
r = R.randrange
def w(x): out.append(x & 0xFFFFFFFFFFFFFFFF)
def cmd(c, x): w(((c | 0xC0) << 56) | (x & 0xFFFFFFFFFFFFFF))
def s(v, b): return v & ((1 << b) - 1)
def ch(*a): return R.choice(a)
cyc = 0; siz = 2; sc = 0; cc = 0; fl = sys.argv[4:5]
def combine(new):
    # The combined result of the previous cycle is not used where it does not exist: cycle 0, or the only cycle in 1 cycle mode.
    # It would be the result of an older pixel or of an empty pipeline and depend on the number of pipeline stages
    global cc
    v = R.getrandbits(56) if new else cc
    f = [(17, 3), (31, 4), (51, 5), (55, 4), (11, 3), (14, 3), (46, 3)]
    if cyc != 1: f += [(8, 3), (27, 4), (36, 5), (40, 4), (2, 3), (5, 3), (23, 3)]
    for h, n in f:
        while (v >> (h - n + 1)) & ((1 << n) - 1) in ((0, 7) if n == 5 else (0,)): v ^= (1 + r((1 << n) - 1)) << (h - n + 1)
    if new or v != cc: cc = v; cmd(0x3C, v)
def othermodes():
    global cyc
    cyc = ch(0, 0, 0, 1, 1, 1, 1, 2, 3)
    if siz != 2 and cyc == 2: cyc = 0
    v = R.getrandbits(56) & ~(3 << 52)
    if r(3): v |= 1 << 51                 # perspective
    if LOD and r(4): v |= 1 << 48         # texture LOD
    if r(3): v &= ~(1 << 40)              # no key
    if r(4): v &= ~1                      # no alpha compare
    if r(2): v |= (1 << 42) | (1 << 43)   # no convert
    if TLUT: v = v | 1 << 47 if r(5) else v & ~(1 << 47)
    elif r(3): v &= ~(1 << 47)            # no tlut
    if r(2): v &= ~(3 << 10)              # opaque
    if r(3): v |= 1 << 6                  # image read
    if cyc > 1: v &= ~0x31                # no Z, no alpha compare
    cmd(0x2F, v | cyc << 52)
def image():
    global siz
    siz = ch(2, 2, 2, 3, 3, 1)
    cmd(0x3F, r(4) << 53 | siz << 51 | (ch(320, 256, 64, 160) - 1) << 32 | r(16) * 64)
    cmd(0x3E, 0x50000 + r(16) * 64); othermodes()
def scissor(field=True):
    global sc
    f = r(8) // 6 if field else 0; sc = f; x0 = ch(0, 0, r(80)); y0 = ch(0, 0, r(40)); 
    cmd(0x2D, x0 << 44 | y0 << 32 | f << 25 | r(2) << 24 | min(x0 + ch(r(200), 800 + r(480)), 1280) << 12 | min(y0 + 40 + ch(r(200), 600 + r(200)), 940))
def tile(i):
    f = ch((0, 2), (0, 3), (1, 2), (2, 0), (2, 1), (3, 0), (3, 1), (3, 2), (4, 0), (4, 1), (r(5), r(4)))
    if TLUT and r(3) == 0: f = ch((2, 0), (0, 0), (2, 1), (0, 1), (3, 0), (0, 2))
    elif TLUT and r(3): f = ch((1, 0), (1, 1), (1, 2), (1, 3), (0, 3), (2, 3), (3, 3), (4, 3))
    cmd(0x35, f[0] << 53 | f[1] << 51 | r(40) << 41 | ch(0, r(256), r(512)) << 32 | i << 24 | r(16) << 20 | R.getrandbits(20))
    a = r(300); b = r(300)
    cmd(0x32, a << 44 | b << 32 | i << 24 | (a + r(400)) << 12 | (b + r(400)))
def load():
    if fl: cmd(0x2D, int(fl[0]) << 25 | r(2) << 24 | 1280 << 12 | 940); load2(); scissor(False)
    else: load2()
def load2():
    if sc and not fl: scissor(False)             # loads with field scissor skip lines depending on the memory latency, also in the reference
    ts = ch(0, 1, 2, 2, 3); i = r(8)
    cmd(0x3D, r(5) << 53 | ts << 51 | (ch(16, 32, 64, r(500) + 1) - 1) << 32 | r(0x7000) * 8 + ch(0, 0, r(8)))
    cmd(0x35, r(5) << 53 | max(ts, 1) << 51 | r(32) << 41 | r(512) << 32 | i << 24 | R.getrandbits(24))
    k = r(5)
    if k < 2: cmd(0x33, r(16) << 44 | r(8) << 32 | i << 24 | r(600) << 12 | ch(0, r(2048)))
    elif k < 4: a = r(40); b = r(40); cmd(0x34, a << 44 | b << 32 | i << 24 | (a + r(140)) << 12 | (b + r(60)))
    else: cmd(0x30, 0 << 44 | i << 24 | (r(256) << 2) << 12)
    for j in range(2): tile(r(8))
def palette():                            # fill the complete palette
    if sc: scissor(False)
    cmd(0x3D, 2 << 51 | 255 << 32 | r(0x7000) * 8); cmd(0x35, 2 << 51 | 256 << 32 | 7 << 24); cmd(0x30, 7 << 24 | (255 << 2) << 12); tile(7)
def slope(): return ch(0, r(1 << 14) - (1 << 13), r(1 << 18) - (1 << 17), r(1 << 21) - (1 << 20), r(1 << 26) - (1 << 25))
def group(start):                         # 4 channels, value/dx/de/dy, interleaved integer and fraction
    v = [[start() for c in range(4)]] + [[slope() for c in range(4)] for k in range(3)]
    hi = lambda q: sum(((q[c] >> 16) & 0xFFFF) << (48 - 16 * c) for c in range(4))
    lo = lambda q: sum((q[c] & 0xFFFF) << (48 - 16 * c) for c in range(4))
    for a, b in ((0, 1), (2, 3)): w(hi(v[a])); w(hi(v[b])); w(lo(v[a])); w(lo(v[b]))
def tri():
    f = 8 | (ch(2, 7, 6, 3) if LOD else ch(r(8), 7, 6, 3)); y = r(700) - 20; a = r(100); b = r(100)
    yh, ym, yl = y, y + a, y + a + b
    x = (r(260) - 20) * 65536 + r(65536); lft = r(2); d = 1 if lft else -1
    sh = r(1 << 18) - (1 << 17); wd = r(60 * 65536)
    sm = s(d * (wd // max(a // 4, 1)), 30); xl = x + sh * (a // 4) + d * wd; sl = s(sh - d * (wd // max(b // 4, 1)), 30)
    cmd(f, lft << 55 | r(8) << 51 | r(8) << 48 | s(yl, 14) << 32 | s(ym, 14) << 16 | s(yh, 14))
    w(s(xl, 32) << 32 | sl); w(s(x, 32) << 32 | s(sh, 30)); w(s(x, 32) << 32 | s(sh + (sm if sm < 1 << 29 else sm - (1 << 30)), 30))
    if f & 4: group(lambda: r(256 << 16))
    if f & 2 and LOD:
        m = ch(1 << 17, 1 << 19, 1 << 21, 1 << 23); sl = lambda m: r(2 * m) - m
        v = [[r(1 << 28), r(1 << 28), (1 << 30) + r(1 << 29), 0]] + [[sl(m), sl(m), sl(1 << 20), 0] for k in range(3)]
        hi = lambda q: sum(((q[c] >> 16) & 0xFFFF) << (48 - 16 * c) for c in range(4))
        lo = lambda q: sum((q[c] & 0xFFFF) << (48 - 16 * c) for c in range(4))
        for a, b in ((0, 1), (2, 3)): w(hi(v[a])); w(hi(v[b])); w(lo(v[a])); w(lo(v[b]))
    elif f & 2: group(lambda: ch(r(1 << 31), r(1 << 26), (1 << 30) + r(1 << 29), R.getrandbits(32)))
    if f & 1:
        w(ch(r(1 << 31), R.getrandbits(32)) << 32 | s(slope(), 32)); w(s(slope(), 32) << 32 | s(slope(), 32))
def rect(t):
    x = r(1000); y = r(700); a = r(160); b = r(60)
    if cyc == 3 or cyc == 2: x &= ~3; a |= 3
    cmd(ch(0x24, 0x24, 0x25) if t else 0x36, (x + a) << 44 | (y + b) << 32 | r(8) << 24 | x << 12 | y)
    if t: w(R.getrandbits(32) << 32 | s(4096 if cyc == 2 else ch(1024, r(4096) - 2048), 16) << 16 | s(ch(1024, r(4096) - 2048), 16))
for i in range(8): tile(i)
image(); scissor(not fl); combine(True); load(); load(); cmd(0x37, R.getrandbits(32))
if TLUT: palette()
for n in range(N):
    for p, g in ((0.25, othermodes), (0.05, image), (0.08, lambda: scissor(not fl)), (0.12, load), (0.12, lambda: tile(r(8))), (0.35, lambda: combine(True)),
                 (0.2, lambda: cmd(ch(0x38, 0x39, 0x3A, 0x3B, 0x2A, 0x2B, 0x2C, 0x2E, 0x37), R.getrandbits(56)))):
        if R.random() < p: g()
    combine(False)
    if cyc == 3: rect(False)
    elif cyc == 2: rect(True)
    elif r(4): tri()
    else: rect(bool(r(3)))
cmd(0x29, 0)
open(sys.argv[3], 'w').write('\n'.join('%016x' % x for x in out) + '\n')
