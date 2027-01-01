# writes a table of random opcodes, weighted towards exceptions, traps, TLB and COP0
import random,sys
random.seed(int(sys.argv[1])); R=random
def r(): return R.choice([0,1,2,3,4,5,6,7,8,8,9,9])
def rr(f,sa=0): return r()<<21|r()<<16|r()<<11|sa<<6|f
def i(o,rs,rt,im): return o<<26|rs<<21|rt<<16|(im&0xffff)
def imm(): return R.choice([R.getrandbits(16),R.randrange(64),R.randrange(64)*4,R.randrange(64)*8,0,0xffff,0x7fff,0x8000])
def op():
    x=R.random()
    if R.random()<.03: return R.choice([r()<<21|8,r()<<21|31<<11|9]) # JR/JALR, often misaligned
    if x<.12: return rr(R.choice([0x20,0x20,0x22,0x22,0x2c,0x2e,0x21,0x23,0x2d,0x2f,0x24,0x25,0x26,0x27,0x2a,0x2b]))
    if x<.23: return rr(R.choice([0,2,3,4,6,7,0x14,0x16,0x17,0x38,0x3a,0x3b,0x3c,0x3e,0x3f]),R.randrange(32))
    if x<.33: return i(R.choice([8,8,0x18,0x18,9,0x19,10,11,12,13,14]),r(),r(),imm())
    if x<.40: return i(15,0,r(),R.choice([0x8000,0x8000,0x8000,0xa000,0xa000,0xc000,0xe000,0x0000,0x0040,0x7fff,0xffff,0x9000]))
    if x<.41: return rr(R.choice([0x30,0x31,0x32,0x33,0x34,0x36]))
    if x<.42: return i(1,r(),R.choice([8,9,10,11,12,14]),imm())
    if x<.69: return i(R.choice([0x20,0x21,0x23,0x24,0x25,0x27,0x37,0x1a,0x1b,0x22,0x26,0x30,0x34,0x28,0x29,0x2b,0x3f,0x2c,0x2d,0x2a,0x2e,0x38,0x3c,0x31,0x35,0x39,0x3d]),r(),r(),imm())
    if x<.71: return R.choice([i(4,0,0,R.randrange(-8,16)),i(1,0,1,R.randrange(-8,16)),i(5,r(),0,R.randrange(-8,16))])
    if x<.74: return i(R.choice([4,5,6,7,0x14,0x15,0x16,0x17]),r(),r(),R.randrange(-8,16))
    if x<.76: return i(1,r(),R.choice([0,1,2,3,16,17,18,19]),R.randrange(-8,16))
    if x<.78: return R.choice([2,3])<<26|R.randrange(4096)
    if x<.80: return R.choice([r()<<21|8,r()<<21|31<<11|9])
    if x<.86: return 16<<26|R.choice([0,1])<<21|r()<<16|R.choice([8,10,13,13,13,14,12,4,20,2,3,0,1,9,17,28])<<11
    if x<.90: return 16<<26|R.choice([4,5])<<21|r()<<16|R.choice([0,2,2,3,3,4,5,6,10,10,10,13,14,9,11,20,16,28,30]+[12]*(R.random()<.3))<<11
    if x<.94: return 16<<26|1<<25|R.choice([1,2,2,2,6,8,8,0x18,0x18])
    if x<.97: return 17<<26|R.choice([0,1,2,4,5,6,16,17,20,21,8])<<21|r()<<16|r()<<11|r()<<6|R.choice([0,1,2,3,4,5,6,7,0x20,0x21,0x24,0x25,0x32,0x3c])
    if x<.98: return rr(R.choice([0x18,0x19,0x1a,0x1b,0x1c,0x1d,0x1e,0x1f,0x10,0x12,0x11,0x13]))
    if x<.985: return i(0x2f,r(),R.choice([0,1,4,5,8,9,13,16,17,21,25]),imm())
    if x<.99: return R.choice([12,13])
    if x<.995: return R.getrandbits(32)
    return 18<<26|R.getrandbits(26)
def notime(x): # without anything that depends on time or that starts an interrupt: COUNT, COMPARE, CAUSE, RANDOM, TLBWR
    if x>>26==16 and (x>>25&1 and x&63==6 or not x>>25&1 and (x>>11&31 in (1,9,11,13))): return 0
    return x
ops=[op() for _ in range(65536)]
if len(sys.argv)>3: ops=[notime(x) for x in ops]
open(sys.argv[2],'w').write('\n'.join('%08X'%x for x in ops)+'\n')
