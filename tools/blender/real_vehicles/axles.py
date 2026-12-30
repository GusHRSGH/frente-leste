import os
import numpy as np,json,sys
V=json.load(open(os.path.dirname(os.path.abspath(__file__))+"/../../../data/vehicles.json",encoding="utf-8"))
SRC={"pz2":("e237b893","+y"),"pz3":("154de167","+x"),"pz4_h":("6bf5b357","+y"),"tiger1":("5dde7ae0","+y"),"panther":("f76129fb","+y"),"stug3":("b89c60df","+x"),"t34":("1b931275","+y"),"t34_85":("626f280c","+y"),"t34_85b":("ca24cc25","+x"),"su85":("2fb9d8a5","+y"),"kv1":("f23cf9b8","+x"),"kv1b":("0b4b1d75","+y"),"kv2":("d6546fa3","+y"),"su76":("0d66c3fa","+y"),"isu152":("6038174e","+y"),"bt7":("6581727f","-y"),"t26":("6c7c11d6","+y"),"ba64":("4140c251","+y"),"gaz67":("3af0e1cd","+y"),"opel_blitz":("2db84191","+y")}
def canon(uid,f):
    d=np.load(uid+".npz"); lo,hi,n=d["lo"],d["hi"],d["n"]
    if f=="+x": lo,hi=np.stack([-hi[:,1],lo[:,0],lo[:,2]],1),np.stack([-lo[:,1],hi[:,0],hi[:,2]],1)
    if f=="-y": lo,hi=np.stack([-hi[:,0],-hi[:,1],lo[:,2]],1),np.stack([-lo[:,0],-lo[:,1],hi[:,2]],1)
    return lo,hi,n
def axles(lo,hi,W):
    H=np.quantile(hi[:,2],.99)-lo[:,2].min(); low=((lo[:,2]+hi[:,2])/2<lo[:,2].min()+.3*H)&(hi[:,2]-lo[:,2]<.6*H)
    cx=(lo[low,0].min()+hi[low,0].max())/2; w=hi[low,0].max()-lo[low,0].min(); s=W/w
    off=np.array([cx,0,lo[:,2].min()]); lo=(lo-off)*s; hi=(hi-off)*s
    c=(lo+hi)/2; d=hi-lo; r=np.maximum(d[:,1],d[:,2])/2
    ok=(abs(d[:,1]-d[:,2])<.14*2*r)&(r>.05)&(r<.62)&(abs(c[:,0])>W*.22)&(c[:,2]<1.3)&(d[:,0]<1.0)&(c[:,0]>0)
    cl=[]
    for i in np.argsort(-r*ok):
        if not ok[i]: break
        for k in cl:
            if np.hypot(*(c[i,1:]-k[0]))<.06: k[2]+=1; k[3]=min(k[3],lo[i,0]); k[4]=max(k[4],hi[i,0]); break
        else: cl.append([c[i,1:].copy(),r[i],1,lo[i,0],hi[i,0]])
    return s,off,cl,lo,hi
if __name__=="__main__":
    for k in sys.argv[1:] or SRC:
        u,f=SRC[k]; lo,hi,n=canon(u,f); v=V[k.rstrip("b") if k not in V else k]; g=v["gear"]; W=2*g["track_x"]+g["track_w"]
        s,off,cl,lo,hi=axles(lo,hi,W)
        print("#",k,"scale %.4f"%s,"W",W,"height %.2f"%np.quantile(hi[:,2],.985),"y %.2f..%.2f"%(lo[:,1].min(),hi[:,1].max()),"def L",v["length"],"wr",g["wheel_r"])
        print("   "," ".join("[y%.2f z%.2f r%.2f n%d x%.2f-%.2f]"%(c[0][0],c[0][1],c[1],c[2],c[3],c[4]) for c in sorted(cl,key=lambda c:-c[0][0]) if c[1]>.07))
