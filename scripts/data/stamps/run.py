import sys, importlib, time
from multiprocessing import Pool
def one(n):
    import parks; from art import save
    t=time.time()
    try:
        a=parks.P[n](); s=save(a,n); return n,s,round(time.time()-t,1)
    except Exception as e:
        import traceback; return n,-1,traceback.format_exc()[-900:]
if __name__=='__main__':
    import parks; from art import preview
    names=sys.argv[2:] or list(parks.P)
    with Pool(4) as p:
        ok={}
        for r in p.imap(one,names): print(*r,flush=True); ok[r[0]]=r[1]
    if sys.argv[1]!='-': preview([n for n in names if ok[n]>0],sys.argv[1],3 if len(names)>2 else len(names),1.0)
