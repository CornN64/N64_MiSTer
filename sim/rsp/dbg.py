import sys
def ev(fn): 
    s={'M':[],'R':[],'V':[]}
    # vector lines: operands only, accumulator and flags are sampled at different pipeline moments in the two cores
    for l in open(fn): s[l[0]].append(l.split(' A')[0].strip())
    return s['M'],s['R'][32:],s['V']
def names(op):
    m=op>>26
    if m==0x12: return ('VU%02X vd%d vs%d vt%d e%d'%(op&63,op>>6&31,op>>11&31,op>>16&31,op>>21&15)) if op>>25&1 else '%sC2 rt%d vs%d e%d'%({0:'MF',2:'CF',4:'MT',6:'CT'}[op>>21&15],op>>16&31,op>>11&31,op>>7&15)
    if m in(0x32,0x3a): return '%sWC2 k%d vt%d e%d base%d'%('L' if m==0x32 else 'S',op>>11&31,op>>16&31,op>>7&15,op>>21&31)
    return '%08X op%02X rs%d rt%d rd%d f%02X'%(op,m,op>>21&31,op>>16&31,op>>11&31,op&63)
def wr(op):
    m=op>>26
    if m==0: f=op&63; return 0 if f in(8,13) else op>>11&31
    if m==3 or (m==1 and (op>>16&31)in(16,17)): return 31
    if 8<=m<=15 or 0x20<=m<=0x27: return op>>16&31
    if m==16 and op>>21&31==0: return op>>16&31
    if m==0x12 and (op>>21&31) in(0,2): return op>>16&31
    return 0
for k in map(int,sys.argv[1:]):
    M0,R0,V0=ev(f'dbg0_{k}.txt');M1,R1,V1=ev(f'dbg1_{k}.txt')
    I0=[(int(l.split()[1]),int(l.split()[2],16)) for l in open(f'out0_{k}.txt') if l[0]=='I']
    st=[i for i,(p,o) in enumerate(I0) if o>>26 in(0x28,0x29,0x2b,0x3a)]; rw=[i for i,(p,o) in enumerate(I0) if wr(o)]
    im=next((i for i,(a,b) in enumerate(zip(M0,M1)) if a!=b),None); ir=next((i for i,(a,b) in enumerate(zip(R0,R1)) if a!=b),None)
    print('== shard',k,'counts',len(M0),len(M1),len(st),'|',len(R0),len(R1),len(rw))
    c=[]
    vu=[i for i,(p,o) in enumerate(I0) if o>>25==0x25 and o&63 not in(0x37,0x3f)]
    iv=next((i for i,(a,b) in enumerate(zip(V0,V1)) if a!=b),None); print(' VU ops',len(V0),len(V1),len(vu))
    if iv is not None: c.append((vu[iv],V0[iv],V1[iv]))
    if im is not None: c.append((st[im],M0[im],M1[im]))
    if ir is not None and ir<len(rw): c.append((rw[ir],R0[ir],R1[ir]))
    if c:
        i,a,b=min(c); print(' first diff at trace',i,'\n  old',a,'\n  new',b)
        for j in range(max(0,i-14),i+1): print('   ',I0[j][0],names(I0[j][1]))
