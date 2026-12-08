# Usage: nasm with [map symbols ga.map] (see README), then: python3 tests/run_tests.py ga.bin ga.map outdir
import os; exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'emu.py')).read())
OUT=sys.argv[3]
def ww(name,v): mu.mem_write(CS*16+sym[name], v.to_bytes(2,'little'))
mu.mem_write(0x3000*16+0xAE,(1).to_bytes(2,'little'))   # V_WIN = 1
def callbp(name):
    mu.reg_write(UC_X86_REG_BP,0x55); call(name)
DR=[0,-1,0,1]; DC=[1,0,-1,0]
def wi(name,i): return int.from_bytes(mu.mem_read(CS*16+sym[name]+2*i,2),'little')
def state():
    R,C=b('rows'),b('cols'); n=b('narrows')
    arrows=[]
    for a in range(n):
        st,ln=wi('astart',a),b('alen',a)
        arrows.append([divmod(wi('pool',st+j),C) for j in range(ln)])
    owner=[b('owner',i) for i in range(R*C)]
    return R,C,arrows,owner
def free(R,C,cells,owner):
    r1,c1=cells[-1]; d=((b('cinfo',r1*C+c1)>>3)&7)-1
    dr,dc=DR[d],DC[d]; r,c=r1+dr,c1+dc
    k=0
    while 0<=r<R and 0<=c<C:
        if owner[r*C+c]: return False,k
        r+=dr;c+=dc;k+=1
    return True,k
import random
for lv in list(range(1,41))+[50,60,75,90,102,120,200,500,999]:
    ww('level',lv); ww('maxlevel',999); call('start_level')
    R,C,arrows,owner=state()
    used=sum(len(a) for a in arrows)
    for i,a in enumerate(arrows):
        assert len(a)>=1
        if len(a)>=2:
            (p0,p1),(q0,q1)=a[-2],a[-1]; d=((b('cinfo',q0*C+q1)>>3)&7)-1
            assert (DR[d],DC[d])==(q0-p0,q1-p1)
        for (r,c) in a: assert owner[r*C+c]==i+1
        for x,y in zip(a,a[1:]): assert abs(x[0]-y[0])+abs(x[1]-y[1])==1
    assert w('total')==used and b('alive')==len(arrows)
    # play through emulator in a greedy order
    order=[]
    gone=set()
    while len(gone)<len(arrows):
        _,_,_,owner=state()
        cand=[i for i in range(len(arrows)) if i not in gone and free(R,C,arrows[i],owner)[0]]
        assert cand, ('stuck',lv)
        i=random.choice(cand); r,c=random.choice(arrows[i])
        h=b('hearts')
        mu.reg_write(UC_X86_REG_BP,0x55)
        mu.reg_write(UC_X86_REG_AX,0)
        setb('aid',i); callbp('fire')
        assert b('hearts')==h
        gone.add(i)
    assert b('won')==1 and b('alive')==0 and w('removed')==w('total'), lv
    if lv<=40 or lv in (50,60,75,90,102,120,200,500,999):
        print('level %3d: %2dx%2d pitch %d, %2d arrows, %3d/%3d cells filled, won ok'%(lv,C,R,w('pitch'),len(arrows),used,R*C))
# bump test
ww('level',12); call('start_level'); R,C,arrows,owner=state()
for i,a in enumerate(arrows):
    ok,k=free(R,C,a,owner)
    if not ok: break
before=owner[:]
setb('aid',i); callbp('fire')
_,_,_,after=state()
assert after==before and b('hearts')==2 and b('won')==0, 'bump'
print('bump: arrow',i,'blocked after',k,'free cells -> hearts',b('hearts'),'board unchanged')
setb('aid',i); callbp('fire'); setb('aid',i); callbp('fire')
assert b('hearts')==0 and b('lost')==1; print('three bumps -> lost')
# hint: the green arrow must be free, and firing it takes the colour off
for lv in (5,30,102,500):
    ww('level',lv); call('start_level'); R,C,arrows,owner=state()
    callbp('show_hint'); h=b('hint')
    assert h and free(R,C,arrows[h-1],owner)[0], ('hint',lv)
    setb('aid',h-1); callbp('fire'); assert b('hint')==0 and b('hearts')==3
print('hint ok')
# renders
for lv,name in ((1,'l1'),(12,'l12'),(30,'l30'),(60,'l60'),(102,'l102')):
    ww('level',lv); call('start_level')
    if lv==12:
        setb('curvis',1)
    if lv==102:
        callbp('show_hint')
    calls.clear(); callbp('paint'); render(OUT+'/'+name+'.png')
# won screen
ww('level',3); call('start_level'); R,C,arrows,owner=state(); gone=set()
while len(gone)<len(arrows):
    _,_,_,owner=state()
    i=[j for j in range(len(arrows)) if j not in gone and free(R,C,arrows[j],owner)[0]][0]
    setb('aid',i); callbp('fire'); gone.add(i)
calls.clear(); callbp('paint'); render(OUT+'/won.png')
# half-way + lost
ww('level',12); call('start_level'); R,C,arrows,owner=state()
for j in range(len(arrows)//2):
    _,_,_,owner=state()
    i=[x for x in range(len(arrows)) if free(R,C,arrows[x],owner)[0] and b('owner', arrows[x][0][0]*C+arrows[x][0][1])][0]
    setb('aid',i); callbp('fire')
setb('hearts',1)
_,_,_,owner=state()
i=[x for x in range(len(arrows)) if owner[arrows[x][0][0]*C+arrows[x][0][1]] and not free(R,C,arrows[x],owner)[0]][0]
setb('aid',i); callbp('fire')
calls.clear(); callbp('paint'); render(OUT+'/lost.png')
print('renders ok')
# difficulty statistics: arrows free at the start, greedy rounds, bends
print('level  size  arrows fill  free@start rounds avg.len bends/arrow')
for lv in (1,10,20,29,30,40,60,75,90,102,120,200,500,999):
    ww('level',lv); call('start_level'); R,C,arrows,owner=state()
    gone=set(); rounds=0; free0=None
    while len(gone)<len(arrows):
        cand=[i for i in range(len(arrows)) if i not in gone and free(R,C,arrows[i],owner)[0]]
        if free0 is None: free0=len(cand)
        for i in cand:
            gone.add(i)
            for (r,c) in arrows[i]: owner[r*C+c]=0
        rounds+=1
    bends=sum(sum(1 for a,b2,c2 in zip(a1,a1[1:],a1[2:]) if (b2[0]-a[0],b2[1]-a[1])!=(c2[0]-b2[0],c2[1]-b2[1])) for a1 in arrows)
    used=sum(len(a) for a in arrows)
    print('%5d %2dx%2d %5d %4d%% %6d %8d %7.1f %7.1f'%(lv,C,R,len(arrows),100*used//(R*C),free0,rounds,used/len(arrows),bends/len(arrows)))
