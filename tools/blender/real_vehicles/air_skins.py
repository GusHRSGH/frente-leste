"""Repaints the free skins for the Eastern Front and lays them on one sheet: python skins.py -> skin_<name>.png/_nrm/_orm"""
import numpy as np, math
from PIL import Image, ImageDraw, ImageFilter
rng=np.random.default_rng(7)
L=lambda u,i:Image.open(f"img_{u}/Image_{i}.png").convert("RGB")
def noise(n,cells,amp=1.):
    a=np.zeros((n,n))
    for c in cells: a+=np.asarray(Image.fromarray((rng.random((c,c))*255).astype("uint8")).resize((n,n),Image.BICUBIC),float)/255-.5
    return a/len(cells)*amp
def hsv(a):
    mx,mn=a.max(-1),a.min(-1); d=mx-mn+1e-6; r,g,b=a[...,0],a[...,1],a[...,2]
    h=np.where(mx==r,((g-b)/d)%6,np.where(mx==g,(b-r)/d+2,(r-g)/d+4))*60
    return h,d/(mx+1e-6),mx
def soft(m,r=1.2): return np.asarray(Image.fromarray((m*255).astype("uint8")).filter(ImageFilter.GaussianBlur(r)),float)/255
def recol(a,m,c,keep=1.):  # new colour with the old shading
    l=a.mean(-1,keepdims=True); ref=np.median(l[m]) if m.any() else .5; w=soft(m)[...,None]
    return a*(1-w)+w*np.array(c)*np.clip((l/ref)**keep,.35,1.6)
def box(n,b,k=1024/640): m=np.zeros((n,n),bool); x0,y0,x1,y1=[int(v*k) for v in b]; m[y0:y1,x0:x1]=1; return m
def inpaint(a,m):
    im=a.copy(); im[m]=0; w=(~m).astype(float); acc=im*w[...,None]; f=im.copy(); done=~m
    def bb(x,r):
        for ax in (0,1):
            p=np.pad(x,[(r+1,r) if i==ax else (0,0) for i in range(x.ndim)],mode="edge").cumsum(ax); n=x.shape[ax]; x=(np.take(p,np.arange(2*r+1,2*r+1+n),ax)-np.take(p,np.arange(n),ax))/(2*r+1)
        return x
    for r in (2,4,8,16,32,64):
        A_=bb(acc,r); W=bb(w,r); k=(~done)&(W>.04); f[k]=A_[k]/W[k][...,None]; done|=k
    return f+noise(len(a),[256,512],.03)[...,None]*m[...,None]
def star(a,cx,cy,r,ang=90,k=1024/640):
    n=len(a); q=4; im=Image.new("L",(n*2,n*2)); o=Image.new("L",(n*2,n*2)); D=ImageDraw.Draw(im); O=ImageDraw.Draw(o)
    P=lambda R:[(2*k*cx+2*k*R*(1 if i%2==0 else .382)*math.cos(math.radians(ang+36*i)),2*k*cy+2*k*R*(1 if i%2==0 else .382)*math.sin(math.radians(ang+36*i))) for i in range(10)]
    D.polygon(P(r),fill=255); O.polygon(P(r*1.2),fill=255)
    M=np.asarray(im.resize((n,n),Image.LANCZOS),float)[...,None]/255; N=np.asarray(o.resize((n,n),Image.LANCZOS),float)[...,None]/255
    a=a*(1-N)+N*np.array([.78,.77,.72]); return a*(1-M)+M*np.array([.58,.07,.05])
def wear(a,seed,amt=1.):
    n=len(a); v=1+noise(n,[6,14,40],.35*amt)+noise(n,[180,400],.10*amt); a=a*v[...,None]
    g=a.mean(-1,keepdims=True); return np.clip(a*.88+g*.12,0,1)
def sheet(name,main,others=(),size=2048,normal=None,orm=None,rough=.62,nk=2.2):
    if others or normal is None:
        m=int(size*.75) if others else size
        S_=Image.new("RGB",(size,size),(60,60,60)); S_.paste(Image.fromarray((np.clip(main,0,1)*255).astype("uint8")).resize((m,m),Image.LANCZOS),(0,0))
        for i,o in enumerate(others): S_.paste(o.resize((size//4,size//4),Image.LANCZOS),(m,i*size//4))
        c=np.asarray(S_,float)/255; h=c.mean(-1); H=h-np.asarray(Image.fromarray((h*255).astype("uint8")).filter(ImageFilter.GaussianBlur(5)),float)/255; H=np.clip(H,-.12,.03)
        dx=np.gradient(H,axis=1)*nk*3; dy=np.gradient(H,axis=0)*nk*3; N=np.stack([-dx,dy,np.ones_like(H)],-1); N/=np.linalg.norm(N,axis=-1,keepdims=True); N=N*.5+.5
        O=np.stack([np.ones_like(h),np.clip(rough+noise(size,[30,90],.25)-H*.6,.3,.95),np.zeros_like(h)],-1)
    else:
        S_=Image.fromarray((np.clip(main,0,1)*255).astype("uint8")).resize((size,size),Image.LANCZOS); c=np.asarray(S_,float)/255; N=np.asarray(normal.resize((size,size)),float)/255; O=np.asarray(orm.resize((size,size)),float)/255
        O[...,0]=1; O[...,1]=np.clip(O[...,1]*.75+.22,.35,.95); O[...,2]*=.15
    for s,a,q in(("col",c,86),("nrm",N,88),("orm",O,80)): Image.fromarray((np.clip(a,0,1)*255).astype("uint8")).save(f"out/{name}_{s}.webp",quality=q,method=5)
import os; os.makedirs("out",exist_ok=True)
A=lambda im:np.asarray(im,float)/255
mute=lambda im:Image.fromarray((np.clip(A(im)*.35+A(im).mean(-1,keepdims=True)*np.array([.50,.56,.50]),0,1)*255).astype("uint8"))
grey=Image.new("RGB",(64,64),(58,60,62)); steel=Image.new("RGB",(64,64),(38,39,42))
# Ju 87: two greens instead of the desert, yellow theatre bands
a=A(L("vdq9z1uu",26)); h,s,v=hsv(a); tan=(h>10)&(h<45)&(s>.2)&(s<.62)&(v>.33); white=(s<.09)&(v>.62)
bands=np.zeros_like(tan)
for b in((10,205,75,290),(450,205,520,290),(114,414,150,480),(484,504,522,572)): bands|=box(1024,b)
g=(h>90)&(h<175)&(s>.12)&(v<.45); a=recol(a,g,(.135,.165,.125)); a=recol(a,tan,(.215,.255,.165)); a=recol(a,bands&white,(.66,.50,.10))
sheet("ju87_stuka",wear(a,1),[L("vdq9z1uu",0),mute(L("vdq9z1uu",12)),steel,grey])
# Il-2: Soviet stars where the later chequers were
a=A(L("0d69084a",0)); n=1024
C=[(181,421,212,455),(436,520,468,552),(462,424,476,436),(173,522,187,536),(69,210,101,242),(355,210,386,242),(61,340,81,362),(374,340,395,362),(60,480,97,512),(553,576,588,612),(28,456,50,478),(596,554,622,578)]
C+=[(48,514,108,533),(536,612,592,632),(526,420,542,456),(106,520,124,556)]
m=np.zeros((n,n),bool)
for b in C: m|=box(n,b)
a=inpaint(a,m); h,s,v=hsv(a); red=((h<14)|(h>346))&(s>.65)&(v>.35); a=recol(a,red&box(n,(440,0,560,180)),(.40,.47,.47))
for x,y,r in((196,437,16),(452,536,16),(77,497,15),(570,594,15),(85,225,17),(370,225,17)): a=star(a,x,y,r)
sheet("il2_sturmovik",wear(a,2),[L("0d69084a",8),mute(L("0d69084a",9)),steel,grey])
a=A(L("618cea00",15)); h,s,v=hsv(a); a=recol(a,(h>60)&(h<110)&(s>.3)&(v>.2),(.20,.245,.12)); a=recol(a,(h>195)&(h<235)&(s>.12)&(v>.4),(.42,.52,.60))
sheet("la5",wear(a,3,1.3),[L("618cea00",0),mute(L("618cea00",7)),steel,grey])
a=A(L("k2h0Ip5s",12)); h,s,v=hsv(a); a=recol(a,(h>60)&(h<120)&(s>.2)&(v>.2),(.205,.25,.13))
sheet("i16",wear(a,4),[L("k2h0Ip5s",7),L("k2h0Ip5s",7),steel,grey])
a=A(L("a173584f",0)); sheet("he111",wear(a,5),[L("a173584f",6),mute(L("a173584f",8)),steel,grey])
# Bf 109 F: greys, yellow only under the nose, on the rudder and the band; no post-war flag
a=A(L("e4891491",1)); k=1024/900; B=lambda b:box(1024,b,k)
f=B((662,230,698,256))|B((662,482,698,506)); a=inpaint(a,f)
f=B((310,290,340,326))|B((310,412,338,446)); a=inpaint(a,f)
h,s,v=hsv(a); bl=(h>185)&(h<235)&(s>.16); l=a.mean(-1); t=np.clip((l-.12)/.35,0,1)[...,None]; w=soft(bl,1)[...,None]
new=np.array([.165,.18,.165])*(1-t)+np.array([.40,.425,.41])*t; a=a*(1-w)+new*w
y=(h>30)&(h<52)&(s>.4); top=(B((112,250,276,320))|B((112,430,276,545))|B((585,0,900,212))|B((0,700,52,850))|B((756,730,802,825)))
a=recol(a,y&top,(.24,.26,.245)); a=recol(a,y&~top,(.68,.49,.09))
sheet("bf109f",wear(a,6,.8),(),2048,L("e4891491",3),L("e4891491",2))
im=Image.new("RGB",(1800,1200))
for i,x in enumerate(("ju87_stuka","il2_sturmovik","la5","i16","he111","bf109f")): im.paste(Image.open(f"out/{x}_col.webp").resize((600,600)),(600*(i%3),600*(i//3)))
im.save("skins.jpg",quality=88)
