import random,sys,os
REL=os.environ.get('RELATED')=='1' # operands that are equal, negated or differ by 1, more compare instructions and longer programs
seed=int(sys.argv[1]); N=int(sys.argv[2]); NS=int(sys.argv[3])
def sp(f,rs=0,rt=0,rd=0,sa=0): return rs<<21|rt<<16|rd<<11|sa<<6|f
def I(o,rs,rt,im): return o<<26|rs<<21|rt<<16|(im&0xffff)
def VU(f,vd,vs,vt,e=0): return 0x12<<26|(16|e)<<21|vt<<16|vs<<11|vd<<6|f
def C2(s,rt,rd,e=0): return 0x12<<26|s<<21|rt<<16|rd<<11|e<<7
def LS(o,k,vt,b=0,e=0,off=0): return o<<26|b<<21|vt<<16|k<<11|e<<7|(off&127)
FLG=[0x10,0x11,0x14,0x15,0x20,0x21,0x22,0x23,0x24,0x25,0x26,0x27]
for sh in range(NS):
  random.seed(seed*1000+sh); out=[]
  for n in range(N):
    VR=32 if REL else random.choice([3,5,8,16,32]); GR=random.choice([4,8,16]); vufrac=random.choice([.25,.42,.5]); alt=random.random()<.5; lastvu=False
    v=lambda:random.randrange(VR); g=lambda:random.randrange(1,GR)
    dumpv=n%4==0
    def rnd(br,ln):
        r=random.random()
        if alt and random.random()<.7: vu=not ln
        else: vu=r<vufrac
        if vu: return VU(random.choice(FLG) if random.random()<(.75 if REL else .3) else random.randrange(64),random.choice([28,29,30,31,v()]) if REL else v(),v(),v(),random.randrange(16))
        r=random.random()
        if r<.25: return LS(0x32,random.choice([0,1,2,3,4,5,6,7,8,9,11]),random.choice([29,30,31]) if REL else v(),g(),random.randrange(16),random.randrange(128))
        if r<.45: return LS(0x3a,random.randrange(12),v(),g(),random.randrange(16),random.randrange(128))
        if r<.60: return C2(random.choice([0,2,4,6]),g(),v(),random.randrange(16))
        if r<.68: return I(random.choice([0x20,0x21,0x23,0x24,0x25,0x27]),g(),g(),random.randrange(65536))
        if r<.73: return I(random.choice([0x28,0x29,0x2b]),g(),g(),random.randrange(65536))
        if r<.76: return 16<<26|0<<21|g()<<16|random.choice([4,7,8,11])<<11
        if r<.775: return 16<<26|4<<21|g()<<16|random.choice([0,1,7,8,12])<<11
        if r<.777: return 16<<26|4<<21|g()<<16|4<<11   # SP_STATUS, may halt
        if r<.90: return sp(random.choice([0,2,3,4,6,7,0x20,0x21,0x22,0x23,0x24,0x25,0x26,0x27,0x2a,0x2b]),g(),g(),g(),random.randrange(32))
        if br and r<.96:
            o=random.choice([4,5,6,7,1,1,3,2,'jr'])
            if o==1: return I(1,g(),random.choice([0,1,16,17]),random.randrange(2,9))
            if o in(4,5,6,7): return I(o,g(),g() if o<6 else 0,random.randrange(2,9))
            return ('J',o,random.randrange(2,9))
        return I(random.choice([8,9,10,11,12,13,14,15]),g(),g(),random.randrange(65536))
    start=random.randrange(2); p=[0]*start+[VU(0,0,0,0),C2(6,0,0),C2(6,0,1),C2(6,0,2),VU(0x30,0,0,0)]+[0]*4; p.append(I(9,0,30,1 if REL else random.randrange(1,5))); p+=[0]*random.randrange(2); top=len(p); last=False
    for i in range(random.randrange(150,400) if REL else random.randrange(20,260)):
        x=rnd(not last,lastvu)
        if isinstance(x,tuple):
            _,o,d=x; tgt=None
            if o=='jr': 
                p.append(('A',d+2)); x=random.choice([sp(8,29),sp(9,29,0,31)])  # addiu r29,target ; jr/jalr r29
            else: x=(o<<26)|(len(p)+1+d)
            p.append(x); last=True; lastvu=False; continue
        last=(x>>26) in range(1,8); lastvu=x>>26==0x12 and x>>25&1; p.append(x)
    for i,x in enumerate(p):
        if isinstance(x,tuple): p[i]=I(9,0,29,(i+x[1])*4)
    # a branch must not skip the instruction that sets the target of JR/JALR
    tg=set()
    for i,x in enumerate(p):
        o=x>>26
        if o in(1,4,5,6,7): tg.add(i+1+(x&0xffff))
        elif o in(2,3): tg.add(x&0x3ff)
        elif x>>26==9 and x>>16&31==29: tg.add((x&0xffff)//4)
    for i in tg:
        if i<len(p) and p[i] in(sp(8,29),sp(9,29,0,31)): p[i]=0
    p+=[random.choice([0,VU(0x37,0,0,0)])for _ in range(12)]; p+=[I(8,30,30,-1)]; p.append(I(5,30,0,top-len(p)-1)); p.append(rnd(False,False))
    # dump vector registers into the store stream
    p+=[I(9,0,1,0)]+[LS(0x3a,4,i,1,0,i) for i in range(32)]+[0]*random.randrange(2)+[random.choice([0,VU(0x10,1,2,3)]) ,13]
    p+=[VU(0x10,4,5,6),0]
    if len(p)&1:p.append(0)
    assert len(p)<1024
    bs=lambda x:int.from_bytes(x.to_bytes(4,'big'),'little')
    out.append(f"{len(p)} {start*4}")
    out+=['%08X%08X'%(bs(p[i+1]),bs(p[i])) for i in range(0,len(p),2)]
    out+=['%016X'%(0 if i==0 else random.choice([random.getrandbits(32),random.randrange(4096),random.randrange(8)])) for i in range(32)]
    Q=[random.getrandbits(16) for _ in range(2)]+[0,0x8000,0x7fff] if REL else []
    out+=['%016X'%((random.choice([1,-1])*random.choice(Q)+random.choice([0,0,-1,1]))&0xffff if REL else random.choice([random.getrandbits(16),0,0x8000,0x7fff,0xffff,1])) for i in range(256)]
    out.append('%08X%08X'%(p[-2],p[-1]))
  open(f'prog{sh}.txt','w').write('\n'.join(out)+'\n')
