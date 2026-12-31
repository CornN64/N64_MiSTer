import sys
K=sys.argv[1]
FL={**{f:{0} for f in(0x10,0x11,0x14,0x15)},**{f:{0,1} for f in range(0x20,0x24)},**{f:{0,1,2} for f in(0x24,0x25,0x26)},0x27:{0,1}}
grp=lambda r:set(range(r&24,(r&24)+8))
def dec(op):
    m=op>>26; rs,rt,rd,sa,f=op>>21&31,op>>16&31,op>>11&31,op>>6&31,op&63
    d=dict(vu=False,br=False,alone=False,rd=set(),wr=set(),fl=set())
    if 1<=m<=7 or(m==0 and f in(8,9)): d['br']=True
    elif m==0 and f==13 or m==16 and rs==4: d['alone']=True
    elif m==0x12 and rs&16: d.update(vu=True,rd={rd,rt},wr={sa},fl=FL.get(f,set()))
    elif m==0x12:
        if rs==0:d['rd']={rd}
        elif rs==4:d['wr']={rd}
        else:d['fl']={min(rd&3,2)}
    elif m==0x32: d['wr']=grp(rt) if rd==11 else {rt}
    elif m==0x3a: d['rd']=grp(rt) if rd==11 else {rt}
    return d
def pair(a,b): return not(a['vu']==b['vu'] or a['br'] or a['alone'] or b['alone'] or a['fl']&b['fl'] or a['wr']&(b['rd']|b['wr']))
def run(tr):
    t=0;extra=0;ready={};before={};prev=None;can=False;ppc=None;pairs=0
    for x in tr:
        if x=='C': extra+=1; continue
        if x=='S': continue
        pc,d=x; j=can and pair(prev,d); pairs+=j
        if not j: before=dict(ready)
        at=max([t if j else t+1]+[(before if j else ready).get(r,0) for r in d['rd']])
        if j:
            for r in prev['wr']: ready[r]=at+4
            can=False
        else: can=not(prev and prev['br']) and not((ppc is None or pc!=(ppc+4&4095)) and pc&4)
        for r in d['wr']: ready[r]=at+4
        t=at;prev=d;ppc=pc
    return t+extra,pairs
def rd(fn,full):
    tr=[];last=[];halt=False
    for l in open(fn):
        if l[0]=='T': yield tr,l.split(),halt; tr=[]; halt=False
        elif not full: pass
        elif l[0]=='I': w=l.split(); last=(last+[int(w[2],16)])[-2:]; halt=any(x>>21==0x204 and x>>11&31==4 for x in last); tr.append((int(w[1]),dec(int(w[2],16))))
        else: tr.append(l[0])
n=sb=cb=hn=0;A=B=P=ST=0
for (tr,o,h),(_,w,_) in zip(rd(f'out0_{K}.txt',1),rd(f'out1_{K}.txt',0),strict=True):
    A+=int(o[1]);B+=int(w[1]);ST+=int(o[2])
    hn+=h; i0=o.index('a')
    if h: o=o[:i0]; w=w[:i0]; o[8]=w[8]='-'   # self halt: original core executes dropped VU instruction
    if o[2:]!=w[2:]:
        sb+=1
        if sb<4: print('STATE shard',K,'prog',n,[(i,a,b) for i,(a,b) in enumerate(zip(o,w)) if a!=b and i>1][:8])
    e,p=run(tr);P+=p
    if e!=int(w[1]) and not h:
        cb+=1
        if cb<4: print('CYCLES shard',K,'prog',n,'expect',e,'got',w[1],'old',o[1])
    n+=1
print(f'shard {K}: programs {n} (self halted {hn}) state mismatches {sb} cycle mismatches {cb} | cycles {A} -> {B} pairs {P} stored bytes {ST}')
