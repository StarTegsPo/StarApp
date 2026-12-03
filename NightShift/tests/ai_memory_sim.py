# Python port of SectorMemory / NoiseCombo math (same formulas) - behaviour sanity check
cfg=dict(HalfLife=55,MergeWindow=2.5,CheckPenalty=0.6,PenaltyHalfLife=45,VisualWeight=1.2,KW={'Movement':0.55,'Cart':1.0})
def dec(v,a,b,h): return v if b<=a else v*2**(-(b-a)/h)
E={}
def rec(i,k,s,t):
    e=E.setdefault(i,dict(v=0,at=t,ls=-1e9,lc=-1e9,p=0,pa=t,kinds={}))
    e['v']=dec(e['v'],e['at'],t,cfg['HalfLife']);e['at']=t
    w=cfg['KW'][k];lk=e['kinds'].get(k)
    e['v']+= s*w*(0.35 if lk is not None and t-lk<cfg['MergeWindow'] else 1)
    e['kinds'][k]=t;e['ls']=t;e['v']=min(e['v'],5)
def chk(i,t,f):
    e=E[i];e['lc']=t;cur=dec(e['p'],e['pa'],t,cfg['PenaltyHalfLife']);e['p']=0 if f else min(1,cur+cfg['CheckPenalty']);e['pa']=t
def interest(i,t):
    e=E[i];v=dec(e['v'],e['at'],t,cfg['HalfLife']);p=dec(e['p'],e['pa'],t,cfg['PenaltyHalfLife'])
    if e['ls']>e['lc']:p=0
    return v*(1-p)
for t in [0,0.35,0.7,1.05]: rec(1,'Movement',0.3,t)   # running steps: one episode
print("series of 4 steps ->", round(interest(1,1.1),3), "(single step would be", round(0.3*0.55,3),")")
print("after 55 s ->", round(interest(1,56.1),3), "(halved)")
chk(1,60,False); print("right after fruitless check ->", round(interest(1,60),3))
print("45 s later, no news ->", round(interest(1,105),3))
rec(1,'Cart',0.5,106); print("new cart crash after the check ->", round(interest(1,106),3), "(penalty cancelled)")
# combo
def combo(lst):
    kinds=len(set(lst)); rep=min(len(lst)-1,10); return min(1+0.15*(kinds-1)+0.03*rep,1.6)
print("combo: walk only x6 ->",combo(['Movement']*6), "| run+cart+crash ->", combo(['Movement']*6+['Cart','Interact']), "| cap ->", combo(['Movement']*20+['Cart','Interact','Door','Body']))
