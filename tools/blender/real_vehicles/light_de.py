"""German light vehicles. Each function returns a Kit: parts, running gear, and what vehicles.json should change."""
from light import *
GREY=tl.GERMAN_GREY
def quads(p,M,L,t=.022,inside=(0,1,0)):
    """plates given once for the right side, laid on both; a plate whose points cross the middle is given whole"""
    for q in L:
        zc=sum(v[2] for v in q)/len(q)
        for s in(-1,1): plate(p,[(s*x,y,z) for x,y,z in q],t,M.paint,(0,inside[1],zc))
def across(p,M,a,b,t=.022,inside=(0,1,0)):
    """plate over the full width between the right-hand points a and b"""
    plate(p,[(-a[0],a[1],a[2]),a,b,(-b[0],b[1],b[2])],t,M.paint,(0,inside[1],inside[2] if len(inside)>2 else (a[2]+b[2])/2))
def bar(p,o,pr,m,seg=18):
    """a gun barrel along -z from o: pr=[(distance,radius)...]"""
    for (a,r),(b,q) in zip(pr,pr[1:]):
        if b-a>1e-4: lib.tube(p,(o[0],o[1],o[2]-a),(o[0],o[1],o[2]-b),r,m,q,seg=seg)
def bore(p,M,o,d,r): lib.tube(p,(o[0],o[1],o[2]-d+.004),(o[0],o[1],o[2]-d-.003),r,M.black,seg=12)
def mg34(K,name,at,rot=(0,0,0)):
    """an MG 34 with its trunnion at `at`, barrel forward; rot=(pitch,yaw)"""
    with bpy.data.libraries.load(f"{H}/tyres.blend") as (a,b): b.objects=["mg34"]
    o=b.objects[0]; bpy.context.scene.collection.objects.link(o)
    for i,m in enumerate(o.data.materials): o.data.materials[i]=next(q for q in K.m if q.name.split(".")[0]==m.name.split(".")[0])
    o.data.transform(Matrix.Rotation(rot[1],4,"Z")@Matrix.Rotation(rot[0],4,"X")); o.location=V3(at); K.join(name,o)
def nrm(a,b,c,out):
    a,b,c=map(Vector,(a,b,c)); n=(b-a).cross(c-a).normalized(); return tuple(n if n.dot(Vector(out))>0 else -n)
def mid(*q): return tuple(sum(v[i] for v in q)/len(q) for i in range(3))
def at(o,n,d): return tuple(o[i]+n[i]*d for i in range(3))
def spare(p,M,c,r,w):
    s=1 if c[0]>0 else -1; lib.lathe(p,[(r*.55,-w/2),(r*.86,-w/2),(r,-w*.3),(r,w*.3),(r*.86,w/2),(r*.55,w/2)],c,M.rubber,seg=30); lib.lathe(p,[(0,s*.03-.01),(r*.6,s*.03-.01),(r*.6,s*.03+.01),(0,s*.03+.01)],c,M.paint,seg=26)
# ------------------------------------------------------------ kubelwagen, horch, 222
def kubelwagen():
    K=Kit("kubelwagen",GREY); M=K.M; S=Src("3784a98d",180,(.975,1.0,1.025),(0,-.085,-.8335)); w=S.hub(-1.18,.329,.345,.5); w2=S.hub(1.18,.329,.345,.5)
    rub=lambda S:np.where(S.n[S.fc]==640,4,0)
    K.out["FrontWheel"]=S.take(w,"FrontWheel",K,(.655,.329,-1.18),2600,rub,(1.03,)*3); K.out["Wheel"]=S.take(w2,"Wheel",K,(.655,.329,1.18),2600,rub,(1.03,)*3)
    l=(S.X<-.45)&((A(S.Z+1.18)<.36)|(A(S.Z-1.18)<.36))&(np.maximum(A(S.lo[:,2]-.329),A(S.hi[:,2]-.329))<.36)
    K.out["Hull"]=S.take(~w&~w2&~l,"Hull",K,(0,0,0),17000,rub); S.free()
    setmat(K.out["Hull"],lambda x,y,z:6 if y>1.13 and -.72<z<-.42 and abs(x)<.57 and .0<y-1.13<.26 else None)
    p=lib.Part("x"); x,y,z=.22,1.22,-.35
    for s in(-1,1): seat(p,M,(s*.34,.60,-.05),.42)
    lib.loft(p,[(.62,lib.section(0,.68,.54,.56,14,.7)),(1.0,lib.section(0,.68,.54,.56,14,.7))],M.strap); lib.loft(p,[(1.0,lib.section(0,1.0,.62,.56,14,.7)),(1.08,lib.section(0,1.04,.68,.55,14,.7))],M.strap)
    # folded hood behind the rear seat, jerrycan, spade, rifles in the rack
    for i,(yy,zz,r) in enumerate(((1.12,1.12,.05),(1.17,1.2,.055),(1.11,1.24,.05))): lib.tube(p,(-.6,yy,zz),(.6,yy,zz),r,M.canvas,seg=12)
    tl.jerrycan(p,M,(-.42,.72,.42)); lib.tube(p,(x,.55,z),(x,y-.02,z),.024,M.steel,seg=12); [lib.tube(p,(x,.8,z),(x+a,.55,z+b),.014,M.steel) for a,b in((.12,.1),(-.12,.1),(0,-.15))]
    K.add("Hull",p); K.tp=(x,y,z); t=lib.Part("Turret"); lib.tube(t,(x,y-.03,z),(x,y+.14,z),.02,M.steel,seg=12); lib.tube(t,(x-.05,y+.15,z),(x+.05,y+.15,z),.02,M.steel,seg=10); K.add("Turret",t,K.tp); mg34(K,"Gun_mg34_mount",(x,y+.2,z-.05))
    K.g=dict(wheeled=True,wheels_z=[-1.18,1.18],wheel_r=.339,wheel_y=.339,track_x=.655,track_w=.17,show=[]); return K
def horch70():
    K=Kit("horch70",GREY); M=K.M; S=Src("f85f5fe5",0,(.0192,.0202,.0207),(-.0003,-3.05,-16.84)); mt=np.array(S.mats)[S.mi]
    zf,zr=-1.594,1.593; f=S.hub(zf,.39,.42,.5); b=S.hub(zr,.39,.42,.5); l=(S.X<-.5)&(S.Y<.5)&((A(S.Z-zf)<.2)|(A(S.Z-zr)<.2))&(S.dy>.7)
    K.out["Hull"]=S.take(~f&~b&~l,"Hull",K,(0,0,0),15000,lambda S:np.array([dict(wheel=4,glass=6,roof=8,chair1=9).get(n,0) for n in S.mats])[S.mi]); S.free()
    setmat(K.out["Hull"],lambda x,y,z:0 if abs(z+.0)<.3 and abs(x)>.8 and math.hypot(z-.05,y-.62)<.24 else None)
    tyre_from(K,"FrontWheel",.41,.85); tyre_from(K,"Wheel",.41,.85); p=lib.Part("x")
    nz=min(nose(K.out['Hull'],.12,y_) for y_ in(.70,.86,1.0))-.004; lib.box(p,(0,.86,nz),(.50,.52,.03),M.black); [lib.box(p,(-.24+i*.037,.86,nz-.015),(.009,.52,.02),M.paint) for i in range(14)]
    tl.notek(p,M,(-.72,.98,-1.95)); tl.jerrycan(p,M,(.93,.98,.72)); lib.path_tube(p,[(-.95,.62,-2.1),(-.95,1.05,-2.1)],.008,M.steel); lib.path_tube(p,[(.95,.62,-2.1),(.95,1.05,-2.1)],.008,M.steel)
    K.add("Hull",p); K.g=dict(wheeled=True,wheels_z=[zf,zr],wheel_r=.41,wheel_y=.41,track_x=.83,track_w=.22); return K
def sdkfz222():
    K=Kit("sdkfz222",GREY); M=K.M; S=Src("4b3cc103",145.07,(.98,1.0,1.02),(.095,-.135,0))
    f=S.hub(-1.40,.432,.45,.55); b=S.hub(1.40,.432,.45,.55); fz=lambda z:np.maximum(A(-S.hi[:,1]-z),A(-S.lo[:,1]-z)); l=(S.X<-.55)&(S.hi[:,2]<.9)&((fz(-1.4)<.46)|(fz(1.4)<.46))
    top=(S.hi[:,2]>1.66)&(S.Y>1.45)&(A(S.X)<.75); K.out["Hull"]=S.take(~f&~b&~l&~top&(S.dy<1.6),"Hull",K,(0,0,0),21000,lambda S:np.where((S.n[S.fc]==13340),4,0)); S.free()
    tyre_from(K,"FrontWheel",.44); tyre_from(K,"Wheel",.44)
    y=1.50; z=.0; tp=(0,y,z); K.tp=tp; p=lib.Part("x"); q8=lambda rx,rf,rb,c:[(c*rx,z-rf),(rx,z-rf*.55),(rx,z+rb*.5),(c*rx,z+rb),(-c*rx,z+rb),(-rx,z+rb*.5),(-rx,z-rf*.55),(-c*rx,z-rf)]
    lib.hull(p,[(a,h,c) for h in(y-.05,y+.0) for a,c in q8(.70,.80,1.02,.6)],M.paint); lib.lathe_y(p,[(0,.0),(.64,.0),(.64,.022),(0,.022)],(0,y-.01,z),M.steel,seg=40); K.add("Hull",p)
    # ten-sided open turret with wire lids
    T=lib.Part("Turret"); lo=q8(.60,.70,.66,.5); hi=q8(.44,.52,.50,.5); y0,y1=y+.02,y+.50
    for i in range(8):
        j=(i+1)%8; q=[(lo[i][0],y0,lo[i][1]),(lo[j][0],y0,lo[j][1]),(hi[j][0],y1,hi[j][1]),(hi[i][0],y1,hi[i][1])]
        if i==7:  # front plate, slotted for the guns
            for a,b in((0,.30),(.70,1)): L=lambda u,v:tuple(Vector(u).lerp(Vector(v),a)); R=lambda u,v:tuple(Vector(u).lerp(Vector(v),b)); plate(T,[L(q[0],q[1]),R(q[0],q[1]),R(q[3],q[2]),L(q[3],q[2])],.014,M.paint,(0,y,z))
        else: plate(T,q,.014,M.paint,(0,y+.1,z))
    for i in(1,2,5): 
        j=(i+1)%8; a,b,c,d=(lo[i][0],y0,lo[i][1]),(lo[j][0],y0,lo[j][1]),(hi[j][0],y1,hi[j][1]),(hi[i][0],y1,hi[i][1]); n=nrm(a,b,c,(a[0]+b[0],0,a[2]+b[2])); visor(T,M,at(mid(a,b,c,d),n,.0),.2,.09,n)
    for s in(-1,1):
        # wire lids: frame and mesh, hinged on the sides
        F=[(s*.02,y1+.03,z-.50),(s*.26,y1+.03,z-.50),(s*.43,y1+.01,z-.28),(s*.43,y1+.01,z+.25),(s*.24,y1+.03,z+.48),(s*.02,y1+.03,z+.48),(s*.02,y1+.03,z-.50)]; lib.path_tube(T,F,.011,M.steel,seg=6)
        for k in range(12): zz=z-.46+k*.082; w=min(.43,.26+.17*min(1,max(0,(zz-(z-.5))/.22)),.24+.19*min(1,max(0,((z+.48)-zz)/.23))); lib.tube(T,(s*.02,y1+.03,zz),(s*w,y1+.015,zz),.0045,M.steel,seg=4,caps=False)
        for k in range(5): xx=.08+k*.08; e=0 if xx<.27 else (xx-.27)*1.25; lib.tube(T,(s*xx,y1+.027,z-.49+e),(s*xx,y1+.027,z+.46-e*1.1),.0045,M.steel,seg=4,caps=False)
        lib.path_tube(T,[(s*.52,y+.2,z+.05),(s*.6,y+.22,z+.05),(s*.6,y+.22,z+.25),(s*.52,y+.2,z+.25)],.010,M.steel,seg=6)
    K.add("Turret",T,tp,30); gp=(.06,y+.28,z-.50); g=lib.Part("g"); lib.box(g,(gp[0]-.05,gp[1],gp[2]+.02),(.44,.30,.03),M.paint); lib.box(g,(gp[0],gp[1],gp[2]+.3),(.13,.17,.62),M.steel); lib.hull(g,[(gp[0]+a,gp[1]+b,gp[2]+c) for a in(-.045,.045) for b,c in((.08,.05),(.08,.26),(.34,.10),(.34,.27))],M.steel)
    bar(g,gp,[(-.02,.062),(.10,.062),(.12,.046),(.42,.044),(.44,.03),(1.30,.020)],M.steel); bar(g,gp,[(1.30,.022),(1.36,.026),(1.47,.034)],M.steel); bore(g,M,gp,1.47,.024); [lib.tube(g,(gp[0],gp[1],gp[2]-d),(gp[0],gp[1],gp[2]-d-.012),.049,M.steel,seg=18) for d in(.16,.22,.28,.34)]
    K.add("Gun_kwk30",g,gp); mg34(K,"Gun_kwk30",(gp[0]-.20,gp[1]-.01,gp[2]+.22))
    K.g=dict(wheeled=True,wheels_z=[-1.4,1.4],wheel_r=.44,wheel_y=.44,track_x=.79,track_w=.24,cmd=[0,.45,.12]); return K
# ------------------------------------------------------------ Sd.Kfz. 251 and 250
def sk(K,big=True,late=False,roof=True,seats=True):
    """armoured body of the medium (251) or light (250) carrier; returns the points the variants need"""
    M=K.M; p=lib.Part("Hull"); u=.0 if big else 1
    if big: G=dict(n0=(.46,.70,-2.80),n1=(.43,1.20,-2.46),n2=(.55,.93,-2.62),h=(.63,1.42,-1.12),hb=(.84,.95,-1.12),w=(.55,1.72,-.82),b0=(1.02,1.15,-.52),r=(.70,1.76,-.05),r2=(.70,1.76,2.46),b2=(1.02,1.15,2.80),l2=(.70,.70,2.58),fx=1.05,fz=-2.08,fr=.42,y0=.56,iw=.64)
    else: G=dict(n0=(.42,.66,-2.26),n1=(.39,1.12,-1.98),n2=(.50,.88,-2.12),h=(.56,1.34,-.90),hb=(.78,.90,-.90),w=(.50,1.60,-.64),b0=(.95,1.08,-.38),r=(.64,1.63,-.02),r2=(.58,1.63,1.62),b2=(.84,1.08,1.98),l2=(.58,.66,1.86),fx=.97,fz=-1.70,fr=.39,y0=.54,iw=.58)
    n0,n1,n2,h,hb,w,b0,r,r2,b2,l2=[G[k] for k in "n0 n1 n2 h hb w b0 r r2 b2 l2".split()]; fx,fz,fr,y0,iw=[G[k] for k in "fx fz fr y0 iw".split()]
    across(p,M,n0,n1,.03); across(p,M,n1,h,.02); across(p,M,n0,(iw,y0,-1.6 if big else -1.3),.02); across(p,M,(iw,y0,-1.6 if big else -1.3),(iw,y0,l2[2]-.05),.02)
    lb=(iw,y0,hb[2]); L=[[n1,h,hb,n2],[n0,n1,n2],[n0,n2,hb,lb],[h,w,b0,hb],[w,r,(r[0],r[1],r[2]),b0]]; quads(p,M,[L[0],L[1],L[2],L[3]]); quads(p,M,[[w,r,b0]])
    m=((r[0]+r2[0])/2,r[1],(r[2]+r2[2])/2); bm=((b0[0]+b2[0])/2+.03*(not big),b0[1],(b0[2]+b2[2])/2+.0)
    quads(p,M,[[r,m,bm,b0],[m,r2,b2,bm]]); quads(p,M,[[hb,b0,(iw,hb[1]-.06,b0[2]),lb]]) if 0 else None
    # below the belt: sloped sides and boxes on the track guards, or the flush boxes of the late body
    gy=.885 if big else .86; z0=b0[2]; z1=b2[2]
    quads(p,M,[[(iw,y0,hb[2]),(iw,y0,l2[2]),(iw,gy,l2[2]+.03),(iw,gy,hb[2])]])
    if late:
        quads(p,M,[[b0,b2,(fx-.01,gy,z1-.10),(fx-.01,gy,z0+.02)],[b0,(fx-.01,gy,z0+.02),(iw,gy,hb[2]),hb]]); quads(p,M,[[(iw,gy,hb[2]),(fx-.01,gy,z0),(fx-.01,gy,z1-.1),(iw,gy,z1-.1)]],inside=(0,2,0))
        for s in(-1,1):
            for a,b in((z0+.12,z0+.95),(z0+1.02,z0+1.95),(z0+2.02,z1-.18)): c=(a+b)/2; hatch(p,M,(s*(fx-.003),(gy+b0[1])/2,c),b-a,.21,(s,0,0),2,.010)
    else:
        quads(p,M,[[b0,b2,(iw+.06,gy,z1-.16),(iw+.06,gy,z0+.02)],[b0,(iw+.06,gy,z0+.02),hb]])
        for s in(-1,1):
            lib.box(p,(s*(iw+fx)/2,gy,(z0+z1)/2-.12),(fx-iw,.018,z1-z0-.1),M.paint); lib.box(p,(s*fx,gy-.03,(z0+z1)/2-.12),(.014,.06,z1-z0-.1),M.paint); q=[(z0+.45,.62),(z0+1.35,.62),(z0+2.3,.66)] if big else [(z0+.42,.46),(z0+1.15,.46),(z0+1.8,.4)]
            for c,l in q: crate(p,M,(s*(fx-.10),gy+.125,c),(.19,.22,l))
            for i in range(4): zz=z0+.1+(z1-z0-.35)*i/3; lib.hull(p,[(s*x,y,zz+d) for x,y in((iw+.02,gy),(fx-.02,gy),(iw+.02,gy-.10)) for d in(-.012,.012)],M.paint)
    # rear: two-angled plates and the double doors (one door on the light carrier)
    across(p,M,r2,b2,.022,(0,1,0)); across(p,M,b2,(l2[0],l2[1],l2[2]) if not late else (fx-.01,gy,z1-.10),.022,(0,1,0)); across(p,M,(fx-.01,gy,z1-.10),l2,.02,(0,1,0)) if late else None; across(p,M,l2,(iw,y0,l2[2]-.05),.02,(0,1,0))
    nu=nrm((0,r2[1],r2[2]),(1,r2[1],r2[2]),(0,b2[1],b2[2]),(0,0,1)); nl=nrm((0,b2[1],b2[2]),(1,b2[1],b2[2]),(0,l2[1],l2[2]),(0,0,1))
    for s in((-1,1) if big else (0,)):
        c=lambda a,b,f:(s*.255,a[1]+(b[1]-a[1])*f,a[2]+(b[2]-a[2])*f); d=.49 if big else .56; hatch(p,M,c(r2,b2,.5),d,.62 if big else .54,nu,0,.016); hatch(p,M,c(b2,l2,.42),d,.34,nl,0,.016)
        for f in(.2,.8): e=s*.50 if big else .30; o=(e,r2[1]+(b2[1]-r2[1])*f,r2[2]+(b2[2]-r2[2])*f); lib.tube(p,at(o,(0,1,0),.05),at(o,(0,-1,0),.05),.02,M.steel,seg=10); lib.box(p,at(o,(-s if s else -1,0,0),.07),(.14,.05,.03),M.paint)
    # driver's plate, roof and visors
    nw=nrm((0,h[1],h[2]),(1,h[1],h[2]),(0,w[1],w[2]),(0,0,-1)); across(p,M,h,w,.024,(0,1,0)); [visor(p,M,(s*(w[0]*.52),(h[1]+w[1])/2+.02,(h[2]+w[2])/2),.30,.13,nw,.032) for s in(-1,1)]
    ns=nrm(w,r,b0,(1,.5,0))
    for s in(-1,1):
        vc=(s*(w[0]*.3+b0[0]*.32+r[0]*.38),w[1]-.135,b0[2]+.06); visor(p,M,vc,.24,.10,(s*ns[0],ns[1],ns[2]))
        if big: nt=nrm(r,m,bm,(1,.5,0)); vv=(s*(r[0]*.8+b0[0]*.2),r[1]-.125,.45); visor(p,M,vv,.2,.08,(s*nt[0],nt[1],nt[2]),.02)
    if roof:
        across(p,M,w,r,.016,(0,1,0)); lib.box(p,(0,r[1]+.004,r[2]+.02),(r[0]*2+.02,.03,.04),M.paint)
    lib.tube(p,(-w[0],w[1]+.004,w[2]),(w[0],w[1]+.004,w[2]),.014,M.paint,seg=8)
    for s in(-1,1): lib.path_tube(p,[(s*r[0],r[1]+.004,r[2]),(s*r2[0],r2[1]+.004,r2[2])],.014,M.paint,seg=8); [lib.tube(p,(s*(r[0]+.01),r[1]-.03,z),(s*(r[0]+.055),r[1]-.03,z),.010,M.steel,seg=6) for z in np.linspace(r[2]+.2,r2[2]-.15,6)]
    # bonnet: hatches, filler, louvred grille under a hinged flap
    nh=nrm((0,n1[1],n1[2]),(1,n1[1],n1[2]),(0,h[1],h[2]),(0,1,0)); hh=lambda f:(n1[1]+(h[1]-n1[1])*f,n1[2]+(h[2]-n1[2])*f)
    for s in(-1,1): y,z=hh(.62); hatch(p,M,(s*.22,y,z),.40,.74 if big else .62,nh,2,.012)
    y,z=hh(.17); hatch(p,M,(0,y,z),.6 if big else .52,.24,nh,3,.02); y,z=hh(.33); lib.lathe_y(p,[(0,0),(.06,0),(.06,.02),(.045,.035),(0,.035)],(.0,y,z),M.paint,seg=16)
    nn=nrm((0,n0[1],n0[2]),(1,n0[1],n0[2]),(0,n1[1],n1[2]),(0,0,-1)); o=mid((0,*n0[1:]),(0,*n1[1:])); lib.hull(p,[at((x,o[1]-.1+dy,o[2]-.1*(n1[2]-n0[2])/(n1[1]-n0[1])*0+0),nn,d) for x in(-.24,.24) for dy in(0,.0) for d in(.0,.004)],M.paint) if 0 else None
    boltrow(p,(-n0[0]+.05,n0[1]+.05,n0[2]+.035),(n0[0]-.05,n0[1]+.05,n0[2]+.035),7,M.paint,nn); boltrow(p,(-n1[0]+.05,n1[1]-.04,n1[2]-.028),(n1[0]-.05,n1[1]-.04,n1[2]-.028),7,M.paint,nn); hatch(p,M,at(o,nn,0),.44,.22,nn,2,.014)
    for s in(-1,1):
        tl.shackle(p,M,(s*.30,n0[1]+.0,n0[2]-.06)); wy=fr*2+.09
        arch(p,M,s*(n2[0]+.02),s*fx,[(wy-.33,fz-fr-.24),(wy-.13,fz-fr-.17),(wy-.02,fz-fr*.55),(wy+.005,fz),(wy+.005,fz+fr+.05),(gy+.012,hb[2]+.06),(gy+.012,z0+.02)],.018)
        lib.hull(p,[(s*x,y,z) for x,y,z in((n2[0],n2[1],n2[2]+.05),(n2[0]+.03,wy,fz-fr*.5),(n2[0]+.2,wy,fz-fr*.5),(n2[0],n2[1]-.03,n2[2]+.05),(n2[0]+.2,wy-.02,fz-fr*.5))],M.paint)
        lib.tube(p,(s*(fx-.06),wy-.08,fz-fr-.12),(s*(fx-.06),wy+.36,fz-fr-.16),.007,M.steel,seg=6); lib.lathe_y(p,[(0,0),(.022,.01),(.022,.035),(0,.045)],(s*(fx-.06),wy+.35,fz-fr-.16),M.paint,seg=10)
        tl.headlight(p,M,(s*(fx-.20),wy+.18,fz-fr*.62),.075,.13) if s>0 or not big else tl.notek(p,M,(s*(fx-.20),wy+.13,fz-fr*.62)); wx=s*(n2[0]+(hb[0]-n2[0])*.6)
        lib.tube(p,(s*.35,.42,fz),(s*(fx-.2),fr,fz),.04,M.steel,seg=12)
    lib.tube(p,(-.36,fr,fz),(.36,fr,fz),.045,M.steel,seg=12); lib.path_tube(p,[(-.4,.56,fz-.18),(0,.46,fz),(.4,.56,fz-.18)],.025,M.steel); lib.box(p,(0,.6,fz+.1),(.7,.1,1.0),M.paint)
    spade(p,M,(.9*fx,wy+.05,hb[2]-.35),(.9*fx,wy+.05,hb[2]+.25)); lib.tube(p,(-.92*fx,wy+.05,hb[2]-.35),(-.92*fx,wy+.05,hb[2]+.35),.017,M.wood,seg=8); lib.box(p,(-.92*fx,wy+.05,hb[2]-.33),(.03,.16,.10),M.steel)
    tl.shackle(p,M,(0,y0+.06,l2[2]+.05)); [lib.tube(p,(s*.55,gy-.05,l2[2]+.05),(s*.55,gy-.05,l2[2]+.10),.035,M.steel,seg=12) for s in(-1,1)]
    # inside: floor, dash, driver
    lib.box(p,(0,y0+.10,(h[2]+l2[2])/2),(iw*2,.02,l2[2]-h[2]-.1),M.paint); lib.box(p,(0,h[1]-.02,h[2]+.12),(h[0]*1.9,.22,.03),M.paint); [lib.tube(p,(x,h[1]+.0,h[2]+.13),(x,h[1],h[2]+.145),.045,M.black,seg=14) for x in(-.42,-.30,-.18)]
    [seat(p,M,(s*.34,.98 if big else .92,r[2]+.02),.40) for s in(-1,1)]; wheel_col(p,M,(-.34,1.42 if big else 1.33,r[2]-.36),1.25,.18)
    if big and seats: [bench(p,M,s*.56,1.0,.28,2.30,.32) for s in(-1,1)]; [tl.jerrycan(p,M,(s*.18,.86,2.2)) for s in(-1,)]
    K.add("Hull",p,None,28); g=lib.Part("a"); tl.antenna(g,M,(-r[0]-.02 if big else r[0]+.02,r[1]-.02,r[2]+.35),1.5); K.add("Hull",g)
    if big: half_gear(K,.28,.30,.31,.27); K.g=dict(halftrack=True,wheels_z=[-.60,-.20,.20,.60,1.00,1.40],wheel_r=.30,wheel_y=.335,track_x=.845,track_w=.28,link_t=.036,pitch=.14,rollers=[],sprocket=[-1.08,.52,.31],idler=[1.93,.50,.27],front_x=.80,front_y=.42,front_z=fz,front_r=.42,horn="centre")
    else: half_gear(K,.26,.30,.29,.25,(.095,.035)); K.g=dict(halftrack=True,wheels_z=[-.40,.03,.46,.89],wheel_r=.30,wheel_y=.335,track_x=.775,track_w=.26,link_t=.034,pitch=.13,rollers=[],sprocket=[-.86,.51,.29],idler=[1.40,.49,.25],front_x=.75,front_y=.39,front_z=fz,front_r=.39,horn="centre")
    tyre_from(K,"FrontWheel",fr,.62 if big else .62); return G
def mg_shield(K,tp,name="Gun_mg34_mount"):
    """MG 34 on its pivot behind the folded armour shield"""
    M=K.M; x,y,z=tp; t=lib.Part("Turret"); lib.lathe_y(t,[(0,-.02),(.09,-.02),(.09,.02),(.045,.03),(.04,.14),(0,.14)],(x,y,z-.06),M.steel,seg=20); Y=y+.03
    for s in(-1,1):
        plate(t,[(x+s*.055,Y,z-.24),(x+s*.30,Y,z-.20),(x+s*.24,Y+.38,z-.10),(x+s*.055,Y+.38,z-.14)],.012,M.paint,(x,Y,z+1)); plate(t,[(x+s*.30,Y,z-.20),(x+s*.42,Y+.02,z+.10),(x+s*.34,Y+.34,z+.12),(x+s*.24,Y+.38,z-.10)],.012,M.paint,(x,Y,z)); boltrow(t,(x+s*.10,Y+.05,z-.232),(x+s*.27,Y+.05,z-.21),3,M.paint,(0,0,-1),.009)
        lib.tube(t,(x+s*.05,y+.05,z-.06),(x+s*.2,Y+.12,z-.18),.012,M.steel)
    plate(t,[(x-.06,Y,z-.24),(x+.06,Y,z-.24),(x+.06,Y+.11,z-.215),(x-.06,Y+.11,z-.215)],.012,M.paint,(x,Y,z+1)); lib.box(t,(x,y+.13,z-.06),(.07,.05,.12),M.steel)
    K.add("Turret",t,tp); mg34(K,name,(x,y+.21,z-.04))
def rear_mg(K,G):
    p=lib.Part("x"); y,z=G["r2"][1],G["r2"][2]; lib.path_tube(p,[(.10,y-.02,z-.03),(.10,y+.10,z-.05),(-.10,y+.16,z-.30)],.018,K.M.steel); K.add("Hull",p); mg34(K,"Hull",(-.10,y+.21,z-.30),(.55,pi*.93))
def sdkfz251():
    K=Kit("sdkfz251",GREY); G=sk(K); K.tp=(0,1.745,-.35); mg_shield(K,K.tp); rear_mg(K,G); return K
def sdkfz250():
    K=Kit("sdkfz250",GREY); G=sk(K,False); M=K.M; p=lib.Part("x"); bench(p,M,-.46,.92,.42,1.45,.28); bench(p,M,.46,.92,.42,1.45,.28); K.add("Hull",p)
    K.tp=(0,1.625,-.18); mg_shield(K,K.tp); return K
def shell_rack(p,M,x,y,z0,n,r,L,rows=2,m=None):
    s=1 if x>0 else -1
    for j in range(rows):
        for i in range(n): c=(x,y+j*r*2.3,z0+i*r*2.35); lib.tube(p,(x-s*L/2,c[1],c[2]),(x+s*L/2,c[1],c[2]),r,m or M.steel,seg=12); lib.tube(p,(x-s*L/2-s*.004,c[1],c[2]),(x-s*L/2,c[1],c[2]),r*.4,M.black,seg=8)
    lib.box(p,(x,y-r-.02,z0+(n-1)*r*1.17),(L*.9,.02,n*r*2.4),M.paint)
def sdkfz251_9():
    K=Kit("sdkfz251_9",YELLOW,2,.9); M=K.M; G=sk(K,True,True,False,False); y=G["w"][1]; p=lib.Part("x")
    # raised front of the gun compartment and the shell racks
    for s in(-1,1): plate(p,[(s*.60,1.70,-.86),(s*.78,1.70,-.10),(s*.70,2.02,-.05),(s*.56,2.02,-.72)],.014,M.paint,(0,1.8,-.3))
    plate(p,[(-.59,1.70,-.85),(-.24,1.70,-.88),(-.24,2.02,-.76),(-.56,2.02,-.72)],.014,M.paint,(0,1.8,0)); plate(p,[(.59,1.70,-.85),(.56,1.70,-.86),(.54,2.02,-.74),(.56,2.02,-.72)],.014,M.paint,(0,1.8,0)); visor(p,M,(-.40,1.87,-.815),.22,.09,(0,.35,-.94))
    for s in(-1,1): shell_rack(p,M,s*.42,.86,.75,9,.046,.38,3); bench(p,M,s*.56,1.30,.75,1.7,.28,False) if s<0 else None
    K.add("Hull",p); mg34(K,"Hull",(-.38,2.10,-.62),(.05,0)); tp=(.18,1.56,-.55); K.tp=tp; x,yy,z=tp; t=lib.Part("Turret"); lib.lathe_y(t,[(0,-.75),(.20,-.75),(.17,-.70),(.11,-.6),(.10,.02),(0,.02)],tp,M.paint,seg=24)
    gy=1.86; plate(t,[(x-.36,1.70,z-.36),(x+.36,1.70,z-.36),(x+.33,2.10,z-.24),(x-.33,2.10,z-.24)],.016,M.paint,(x,1.8,1)); [plate(t,[(x+s*.36,1.70,z-.36),(x+s*.40,1.72,z+.05),(x+s*.36,2.06,z+.08),(x+s*.33,2.10,z-.24)],.012,M.paint,(x,1.8,z)) for s in(-1,1)]; lib.box(t,(x-.22,gy+.02,z+.05),(.10,.14,.3),M.steel); lib.lathe(t,[(.10,-.008),(.108,0),(.10,.008)],(x-.30,gy-.18,z+.12),M.steel,seg=20)
    K.add("Turret",t,tp); gp=(x,gy,-.88); g=lib.Part("g"); lib.loft(g,[(gp[2]+.03,lib.section(x,gy+.15,gy-.14,.20,20,.7)),(gp[2]-.10,lib.section(x,gy+.14,gy-.13,.19,20,.6)),(gp[2]-.18,lib.section(x,gy+.10,gy-.10,.12,20,.3))],M.cast); bar(g,gp,[(.16,.088),(.44,.086),(.46,.066),(1.10,.060),(1.105,.064),(1.18,.064)],M.steel,22); bore(g,M,gp,1.18,.0375)
    lib.box(g,(x,gy,gp[2]+.42),(.20,.22,.30),M.steel); bar(g,(x,gy,gp[2]+.3),[(0,.08),(.3,.08)],M.steel); lib.box(g,(x,gy+.12,gp[2]+.28),(.12,.07,.4),M.paint); [lib.box(g,(x+s*.13,gy-.02,gp[2]+.68),(.012,.20,.5),M.paint) for s in(-1,1)]; lib.path_tube(g,[(x-.13,gy-.12,gp[2]+.93),(x+.13,gy-.12,gp[2]+.93)],.012,M.steel)
    K.add("Gun_kwk37_stummel",g,gp); return K
def sdkfz251_2():
    K=Kit("sdkfz251_2",GREY,3); M=K.M; G=sk(K,True,False,True,False); p=lib.Part("x")
    for s in(-1,1):
        bench(p,M,s*.56,1.0,1.28,2.30,.32)
        for j in range(3): 
            for i in range(5): z=.30+i*.17; lib.box(p,(s*.50,.80+j*.20,z),(.24,.18,.155),M.paint); lib.tube(p,(s*.375,.80+j*.20,z),(s*.365,.80+j*.20,z),.055,M.black,seg=12); lib.lathe(p,[(0,-s*.012),(.035,-s*.012),(.045,0)],(s*.365,.80+j*.20,z),M.paint,seg=12) if i%2 else None
    lib.hull(p,[(x,y,z) for x in(-.33,.33) for y,z in((.67,.25),(.67,.95),(.72,.32),(.72,.88))],M.paint); K.add("Hull",p); x,y,z=0,1.42,.42; tp=(0,1.38,.42); K.tp=tp; mg34(K,"Hull",(0,1.97,-.46)); q=lib.Part("q"); [plate(q,[(s*.05,1.76,-.62),(s*.30,1.76,-.56),(s*.24,2.12,-.46),(s*.05,2.12,-.52)],.012,M.paint,(0,1.8,1)) for s in(-1,1)]; lib.lathe_y(q,[(0,-.02),(.07,-.02),(.04,.03),(.04,.16),(0,.16)],(0,1.76,-.42),M.steel,seg=16); K.add("Hull",q)
    t=lib.Part("Turret"); lib.lathe_y(t,[(0,-.60),(.27,-.60),(.27,-.565),(.20,-.54),(.08,-.50),(0,-.50)],tp,M.steel,seg=28); [lib.box(t,(math.cos(a)*.14,y-.555,z+.04+math.sin(a)*.14),(.05,.04,.05),M.steel) for a in np.linspace(0,2*pi,7)[:6]]; K.add("Turret",t,tp)
    # tube along (0,.90,-.68) from the trunnion, breech in the base plate
    g=lib.Part("g"); d=Vector((0,.90,-.68)).normalized(); o=Vector((x,y,z)); a=o-d*.62; b=Vector((x,y+.90,z-.68)); lib.tube(g,tuple(a),tuple(b),.049,M.steel,.046,seg=22); lib.tube(g,tuple(b-d*.05),tuple(b),.052,M.steel,seg=22); lib.tube(g,tuple(b-d*.001),tuple(b+d*.003),.0405,M.black,seg=18); lib.tube(g,tuple(a-d*.06),tuple(a),.03,M.steel,.055,seg=16)
    c=o+d*.38; lib.tube(g,tuple(c-d*.05),tuple(c+d*.05),.062,M.paint,seg=20); f=c+Vector((0,-.10,-.10)); lib.box(g,tuple(f),(.34,.07,.07),M.paint)
    for s in(-1,1): foot=Vector((s*.34,y-.66,z-.52)); k=f+Vector((s*.05,-.12,0)); lib.tube(g,tuple(k),tuple(foot),.020,M.paint,seg=10); lib.tube(g,tuple(f),tuple(k),.024,M.steel,seg=10); lib.lathe_y(g,[(0,-.02),(.055,-.02),(.055,0),(0,.01)],tuple(foot),M.steel,seg=14); lib.tube(g,tuple(c+Vector((s*.075,-.02,-.02))-d*.16),tuple(c+Vector((s*.075,-.02,-.02))+d*.1),.023,M.steel,seg=12)
    lib.tube(g,tuple(f+Vector((0,-.36,-.05))),tuple(f),.018,M.steel,seg=10); lib.tube(g,tuple(f+Vector((.17,0,0))),tuple(f+Vector((.24,0,0))),.03,M.steel,seg=14); lib.box(g,tuple(f+Vector((-.21,.06,0))),(.06,.13,.06),M.steel); K.add("Gun_grw34_tube",g,(x,y,z)); return K
def sdkfz251_16():
    K=Kit("sdkfz251_16",YELLOW,4,.9); M=K.M; G=sk(K,True,True,True,False); K.tp=(0,1.745,-.35); mg_shield(K,K.tp,"Gun_flamm_mount"); p=lib.Part("x")
    # 700 l of fuel in two tanks, pump and hoses to the projectors
    for s in(-1,1):
        lib.loft(p,[(z,lib.section(s*.44,1.36,.72,.19,18,.75)) for z in(1.05,2.25)],M.paint); [lib.loft(p,[(z,lib.section(s*.44,1.368,.712,.196,18,.75)) for z in(a,a+.05)],M.steel) for a in(1.2,1.62,2.05)]; lib.lathe_y(p,[(0,0),(.05,0),(.05,.05),(0,.06)],(s*.44,1.36,1.35),M.steel,seg=14); [lib.tube(p,(s*.44+dx,.80,.35),(s*.44+dx,1.38,.35),.075,M.paint,seg=16) for dx in(-.09,.09)]
        lib.path_tube(p,[(s*.44,1.36,1.7),(s*.50,1.52,1.62),(s*.66,1.70,1.2),(s*.72,1.80,.92),(s*.74,1.86,.76)],.022,M.rubber); lib.lathe_y(p,[(0,-.10),(.07,-.10),(.07,-.05),(.04,-.03),(.035,.10),(0,.10)],(s*.77,1.80,.62),M.steel,seg=16)
    lib.box(p,(0,.90,2.0),(.4,.42,.36),M.paint); lib.tube(p,(0,1.14,1.85),(0,1.14,2.15),.09,M.steel,seg=16); K.add("Hull",p)
    # side projector: right-hand part, game puts one on each side and swings it with the aim
    f=lib.Part("FlameGun"); o=(0,0,0); bar(f,(0,0,.38),[(0,.022),(.42,.022)],M.steel,12); bar(f,o,[(0,.045),(.42,.042),(.44,.026),(.98,.022)],M.steel,16); bar(f,o,[(.98,.034),(1.10,.036)],M.steel,16); bore(f,M,o,1.10,.014); lib.box(f,(0,.0,.12),(.09,.11,.26),M.paint); lib.tube(f,(0,.055,-.1),(0,.055,-.86),.010,M.steel,seg=8)
    for s in(-1,1): plate(f,[(s*.03,-.12,-.20),(s*.30,-.12,-.12),(s*.27,.24,-.06),(s*.03,.24,-.14)],.010,M.paint,(0,0,1)); lib.tube(f,(s*.03,0,.36),(s*.09,-.02,.44),.012,M.wood,seg=8)
    lib.box(f,(0,-.09,-.17),(.07,.07,.012),M.paint); lib.box(f,(0,.17,-.165),(.07,.14,.012),M.paint); lib.tube(f,(0,-.10,0),(0,-.03,0),.03,M.steel,seg=12); K.add("FlameGun",f,(0,0,0)); K.sock=dict(x=.77,y=1.93,z=.62,tip=1.10); return K
# ------------------------------------------------------------ Sd.Kfz. 7/1
def quad(K,tp,gp):
    """2 cm Flakvierling 38"""
    M=K.M; x,y,z=tp; t=lib.Part("Turret"); lib.lathe_y(t,[(0,0),(.62,0),(.62,.05),(.56,.07),(.40,.10),(.34,.20),(0,.20)],tp,M.paint,seg=36); gy=gp[1]; Y=y+.12
    for s in(-1,1): lib.hull(t,[(x+s*a,yy,z+c) for a in(.10,.145) for yy,c in((Y,-.32),(Y,.36),(gy+.10,-.10),(gy+.10,.10))],M.paint); lib.tube(t,(x+s*.09,gy,z-.05),(x+s*.17,gy,z-.05),.07,M.steel,seg=20)
    # shields: two outer wings, sloping centre pieces round the slot
    a0,a1=z-.62,z-.42
    for s in(-1,1): plate(t,[(x+s*.40,Y,a0),(x+s*.84,Y,a0+.16),(x+s*.70,gy+.42,a1+.22),(x+s*.40,gy+.52,a1)],.010,M.paint,(x,gy,z+2)); plate(t,[(x+s*.05,Y,a0),(x+s*.40,Y,a0),(x+s*.40,gy-.26,a0+.06),(x+s*.05,gy-.26,a0+.06)],.010,M.paint,(x,gy,z+2)); lib.tube(t,(x+s*.14,Y+.1,z-.2),(x+s*.5,Y+.18,a0+.03),.018,M.steel); lib.tube(t,(x+s*.14,gy-.05,z-.1),(x+s*.5,gy+.1,a0+.15),.014,M.steel); boltrow(t,(x+s*.46,Y+.06,a0+.0),(x+s*.78,Y+.06,a0+.12),4,M.paint,(0,0,-1))
    plate(t,[(x-.40,gy+.30,a1-.06),(x+.40,gy+.30,a1-.06),(x+.40,gy+.52,a1),(x-.40,gy+.52,a1)],.010,M.paint,(x,gy,z+2))
    # gunner: seat, pedals, wheels, sight arm; loaders' seats
    lib.tube(t,(x,Y+.05,z+.3),(x,Y+.10,z+.85),.028,M.steel); seat(t,M,(x,Y+.26,z+.84),.36)
    for s in(-1,1): lib.path_tube(t,[(x+s*(.24+math.cos(a)*0),gy-.22+math.sin(a)*.12,z+.38+math.cos(a)*.12) for a in np.linspace(0,2*pi,17)],.010,M.steel,seg=6); lib.tube(t,(x+s*.13,gy-.22,z+.38),(x+s*.27,gy-.22,z+.38),.014,M.steel); lib.box(t,(x+s*.10,Y+.03,z+.52),(.10,.02,.18),M.steel); lib.lathe_y(t,[(0,0),(.14,0),(.15,.03),(0,.04)],(x+s*.52,Y+.24,z+.42),M.strap,seg=18); lib.tube(t,(x+s*.3,Y,z+.2),(x+s*.52,Y+.24,z+.42),.018,M.steel)
    K.add("Turret",t,tp); g=lib.Part("g"); X,YY,Z=gp; lib.tube(g,(X-.30,YY,Z),(X+.30,YY,Z),.045,M.steel,seg=16)
    for s in(-1,1):
        lib.hull(g,[(X+s*a,YY+b,Z+c) for a in(.165,.18) for b,c in((-.21,.30),(.21,.30),(.21,-.30),(-.21,-.30),(.10,-.52),(-.10,-.52))],M.paint)
        for v in(-1,1):
            o=(X+s*.24,YY+v*.14,Z); lib.box(g,(o[0],o[1],o[2]+.16),(.10,.13,.66),M.steel); lib.box(g,(o[0],o[1]+.07,o[2]+.12),(.075,.02,.5),M.steel); bar(g,o,[(.15,.050),(.30,.050),(.31,.036),(.62,.034),(.63,.024),(1.90,.0165)],M.steel,16); bar(g,o,[(1.90,.018),(1.94,.022),(2.08,.036)],M.steel,16); bore(g,M,o,2.08,.027)
            [lib.tube(g,(o[0],o[1],o[2]-d),(o[0],o[1],o[2]-d-.012),.040,M.steel,seg=14) for d in(.36,.42,.48,.54)]
            lib.hull(g,[(o[0]+s*a,o[1]+b,o[2]+c) for a,b,c in((.05,.035,-.06),(.05,.035,.12),(.05,-.035,-.06),(.05,-.035,.12),(.22,.035,-.02),(.22,.035,.15),(.22,-.035,-.02),(.22,-.035,.15))],M.steel); lib.hull(g,[(o[0]+s*a,o[1]+b,o[2]+c) for a,b,c in((.22,.035,-.02),(.22,.035,.15),(.22,-.035,-.02),(.22,-.035,.15),(.31,.035,.06),(.31,.035,.22),(.31,-.035,.06),(.31,-.035,.22))],M.steel)
            lib.tube(g,(o[0],o[1],o[2]+.49),(o[0],o[1],o[2]+.56),.042,M.steel,seg=12)
    lib.tube(g,(X,YY,Z+.05),(X,YY+.42,Z+.02),.018,M.steel); lib.path_tube(g,[(X+math.cos(a)*.10,YY+.46+math.sin(a)*.10,Z-.02) for a in np.linspace(0,2*pi,17)],.006,M.steel,seg=5); lib.box(g,(X,YY+.42,Z+.08),(.10,.10,.16),M.steel); K.add("Gun_flakvierling",g,gp)
def sdkfz7_1():
    K=Kit("sdkfz7_1",GREY,5); M=K.M; p=lib.Part("Hull"); pa=M.paint
    # frame, bumper, radiator, bonnet
    for s in(-1,1): lib.hull(p,[(s*x,y,z) for x in(.36,.44) for y,z in((.62,-3.1),(.80,-3.1),(.62,3.05),(.80,3.05))],pa)
    lib.box(p,(0,.70,-3.30),(1.9,.20,.07),pa); [tl.shackle(p,M,(s*.42,.70,-3.36)) for s in(-1,1)]; hz=(-3.04,-1.72); rd=[(.38,.70),(.40,1.30),(.30,1.44)]
    lib.hull(p,[(s*x,y,z) for s in(-1,1) for x,y in rd for z in(-3.10,-2.98)],pa); lib.hull(p,[(s*x,y,-3.105) for s in(-1,1) for x,y in((.32,.76),(.34,1.27),(.27,1.37))]+[(s*x,y,-3.10) for s in(-1,1) for x,y in((.32,.76),(.34,1.27),(.27,1.37))],M.black); [lib.box(p,(-.30+i*.05,1.03,-3.112),(.010,.60,.02),pa) for i in range(13)]; lib.lathe_y(p,[(0,0),(.05,0),(.05,.05),(0,.06)],(0,1.44,-3.03),M.steel,seg=14)
    sides(p,[(-2.98,[(.38,.72),(.40,1.28),(.29,1.43)]),(-1.70,[(.56,.72),(.58,1.36),(.42,1.52)])],.02,pa,(0,1,0)); across(p,M,(.29,1.43,-2.98),(.42,1.52,-1.70),.02); lib.tube(p,(0,1.437,-2.98),(0,1.525,-1.70),.014,M.steel)
    for s in(-1,1):
        for i in range(12): f=i/11; x=.405+.15*f*.95+.012; z=-2.85+f*1.0; lib.hull(p,[(s*(x+a),y,z+b) for a,b in((.022,-.018),(-.008,.03),(-.008,-.02)) for y in(.92,1.22)],pa)
        lib.path_tube(p,[(s*.43,1.30,-2.9),(s*.59,1.38,-1.8)],.010,M.steel); F=[(.62,-3.12),(.86,-3.06),(1.00,-2.86),(1.045,-2.58),(1.02,-2.28),(.92,-2.05),(.80,-1.85),(.80,-1.62)]; arch(p,M,s*.50,s*1.14,F,.018)
        lib.hull(p,[(s*x,y,z) for x in(.46,.54) for y,z in((1.0,-2.9),(1.03,-2.3),(.75,-2.9),(.75,-1.9),(.85,-1.9))],pa); tl.headlight(p,M,(s*.66,1.27,-2.96),.10,.17) if s>0 else tl.notek(p,M,(s*.66,1.22,-2.96)); lib.tube(p,(s*1.08,.95,-3.0),(s*1.08,1.42,-3.03),.007,M.steel)
    # open crew cab: scuttle, windscreen, two bench rows, low sides
    plate(p,[(-.58,.80,-1.70),(.58,.80,-1.70),(1.02,.80,-1.45),(-1.02,.80,-1.45)],.02,pa) if 0 else None
    for s in(-1,1): plate(p,[(s*.57,.82,-1.70),(s*1.06,.82,-1.60),(s*1.04,1.42,-1.52),(s*.44,1.52,-1.68)],.02,pa,(0,1,1)); plate(p,[(s*1.06,.82,-1.60),(s*1.06,.82,-.02),(s*1.06,1.26,-.02),(s*1.05,1.20,-1.0),(s*1.04,1.42,-1.52)],.02,pa,(0,1,-1)); hatch(p,M,(s*1.065,1.02,-1.18),.56,.34,(s,0,0),0,.010); hatch(p,M,(s*1.065,1.02,-.42),.52,.34,(s,0,0),0,.010)
    lib.box(p,(0,1.47,-1.60),(2.04,.03,.20),pa); [lib.path_tube(p,[(s*.03,1.50,-1.56),(s*1.0,1.50,-1.56),(s*.97,1.96,-1.40),(s*.03,1.96,-1.40),(s*.03,1.50,-1.56)],.016,pa) for s in(-1,1)]; [lib.hull(p,[(s*x,y,z+d) for x in(.05,.97) for y,z in((1.52,-1.555),(1.94,-1.405)) for d in(0,.006)],M.glass) for s in(-1,1)]
    lib.box(p,(0,.84,-.80),(2.10,.03,1.65),pa); wheel_col(p,M,(-.55,1.48,-1.22),.75,.22)
    for z in(-.78,-.16):
        lib.loft(p,[(z-.22,lib.section(0,1.20,1.08,.98,16,.85)),(z+.18,lib.section(0,1.20,1.08,.98,16,.85))],M.strap); [lib.box(p,(0,1.29+i*.13,z+.24+i*.03),(1.94,.12,.08),M.strap,-.22) for i in range(3)]; lib.box(p,(0,.97,z),(1.9,.22,.38),pa)
    # platform with folding wire sides, ammunition lockers, gun
    lib.box(p,(0,1.33,1.60),(2.24,.06,3.20),pa); [lib.box(p,(0,1.26,z),(2.2,.09,.07),pa) for z in np.linspace(.15,3.05,7)]; [lib.box(p,(s*.40,1.05,1.6),(.09,.5,3.0),pa) for s in(-1,1)]
    def grid(a,b,y0,y1):
        a,b=Vector(a),Vector(b); L=(b-a).length; n=max(2,round(L/.09)); q=lambda f,y:(a.x+(b.x-a.x)*f,y,a.z+(b.z-a.z)*f); lib.path_tube(p,[q(0,y0),q(1,y0),q(1,y1),q(0,y1),q(0,y0)],.013,pa,seg=6)
        for i in range(1,n): lib.tube(p,q(i/n,y0),q(i/n,y1),.0045,M.steel,seg=4,caps=False)
        for j in range(1,4): y=y0+(y1-y0)*j/4; lib.tube(p,q(0,y),q(1,y),.0045,M.steel,seg=4,caps=False)
    for s in(-1,1): grid((s*1.12,0,.06),(s*1.12,0,1.58),1.38,1.72); grid((s*1.12,0,1.62),(s*1.12,0,3.16),1.38,1.72)
    grid((-1.1,0,3.18),(1.1,0,3.18),1.38,1.72); [lib.tube(p,(s*1.12,1.30,z),(s*1.12,1.74,z),.018,M.steel) for s in(-1,1) for z in(.05,1.6,3.17)]
    for s in(-1,1): [crate(p,M,(s*.88,1.47,z),(.34,.22,.46)) for z in(.34,2.86)]; [lib.box(p,(s*.98,1.12,z),(.24,.26,.62),pa) for z in(.45,1.2,1.95,2.7)]; [hatch(p,M,(s*1.102,1.12,z),.56,.20,(s,0,0),2,.008) for z in(.45,1.2,1.95,2.7)]; arch(p,M,s*.66,s*1.12,[(1.0,-.05),(1.005,2.4),(.92,2.72),(.70,2.92)],.016)
    tl.shackle(p,M,(0,.78,3.16)); lib.tube(p,(-.8,.47,-2.58),(.8,.47,-2.58),.05,M.steel,seg=12); lib.lathe(p,[(0,-.14),(.11,-.1),(.15,0),(.11,.1),(0,.14)],(0,.47,-2.58),M.steel,seg=16); tl.jerrycan(p,M,(-.98,1.0,-1.80)); tl.jerrycan(p,M,(.98,1.0,-1.80)); lib.hull(p,[(x,y,z) for x in(-.34,.34) for y in(.55,.9) for z in(-1.7,2.4)],pa)
    K.add("Hull",p,None,28); tyre_from(K,"FrontWheel",.47,.80); half_gear(K,.36,.355,.36,.31,(.135,.05),.055,12,10)
    K.g=dict(halftrack=True,wheels_z=[-.74,-.28,.18,.64,1.10,1.56],wheel_r=.355,wheel_y=.40,track_x=.90,track_w=.36,link_t=.042,pitch=.15,rollers=[],sprocket=[-1.32,.60,.36],idler=[2.16,.56,.31],front_x=.88,front_y=.47,front_z=-2.58,front_r=.47,horn="centre")
    K.tp=(0,1.36,1.60); quad(K,K.tp,(0,2.06,1.55)); return K
# ------------------------------------------------------------ Panzerwerfer 42 auf Maultier
def panzerwerfer():
    K=Kit("panzerwerfer",YELLOW,6,.9); M=K.M; p=lib.Part("Hull"); pa=M.paint
    n0,n1=(.46,.66,-2.72),(.42,1.30,-2.58); h=(.66,1.46,-1.42); w=(.68,1.98,-1.00); r=(.70,2.04,-.55); r2=(.70,2.04,2.36); b0=(1.05,1.30,-1.12); b2=(1.05,1.30,2.78); l0=(.98,.98,-1.12); l2=(.98,.92,2.68); f0=(.60,1.05,-2.62); f1=(.80,1.05,-1.42)
    across(p,M,n0,n1,.02); across(p,M,n1,h,.018); across(p,M,h,w,.02); across(p,M,w,r,.018); across(p,M,r,r2,.018); across(p,M,r2,b2,.018); across(p,M,b2,l2,.018); across(p,M,l0,l2,.02,(0,2,0)); across(p,M,n0,(.5,.66,-1.1),.02,(0,2,0))
    quads(p,M,[[n1,h,f1,(.50,1.02,-2.66)],[n0,(.50,1.02,-2.66),f1,(.62,.66,-1.42)],[h,w,b0,f1],[f1,b0,l0,(.62,.66,-1.42)],[w,r,b0],[r,r2,b2,b0],[b0,b2,l2,l0]])
    nw=nrm((0,*h[1:]),(1,*h[1:]),(0,*w[1:]),(0,0,-1)); [visor(p,M,(s*.36,1.75,-1.19),.36,.15,nw,.034) for s in(-1,1)]; nn=nrm((0,*n0[1:]),(1,*n0[1:]),(0,*n1[1:]),(0,0,-1))
    for i in range(6): y=.80+i*.075; z=-2.72+(y-.66)*.14/.64; lib.hull(p,[(x,y+a,z+b) for x in(-.30,.30) for a,b in((0,-.028),(.05,.004),(0,.004))],pa); lib.box(p,(0,y-.010,z-.004),(.58,.012,.02),M.black)
    nh=nrm((0,*n1[1:]),(1,*n1[1:]),(0,*h[1:]),(0,1,0)); [hatch(p,M,(s*.25,1.395,-1.95),.46,.80,nh,2,.012) for s in(-1,1)]; ns=nrm(r,r2,b2,(1,.4,0))
    for s in(-1,1):
        N=(s*ns[0],ns[1],0); mx=lambda y:s*(1.05-(y-1.30)*.35/.74); hatch(p,M,(mx(1.66),1.66,-.52),.62,.56,N,0,.014); visor(p,M,(mx(1.84)+N[0]*.012,1.84,-.52),.26,.10,N); [lib.tube(p,(mx(y)+N[0]*.02,y+.05,-.86),(mx(y)+N[0]*.02,y-.05,-.86),.018,M.steel) for y in(1.48,1.84)]; visor(p,M,(mx(1.80),1.80,1.9),.24,.09,N,.02)
        [hatch(p,M,(s*1.052-s*.00,1.12,z),.74,.24,(s,.0,0),2,.010) for z in(-.55,.35,1.25,2.15)]; boltrow(p,(mx(1.36),1.36,-.1),(mx(1.36),1.36,2.6),14,pa,N,.010)
        fz=-2.10; arch(p,M,s*.52,s*1.08,[(.60,-2.72),(.80,-2.68),(.95,-2.52),(1.02,-2.28),(1.02,-1.95),(.94,-1.68),(.78,-1.48),(.62,-1.36),(.58,-1.25),(.58,-.45)],.018); lib.hull(p,[(s*x,y,z) for x in(.46,.56) for y,z in((1.0,-2.5),(1.0,-1.7),(.70,-2.6),(.70,-1.5))],pa)
        tl.headlight(p,M,(s*.72,1.24,-2.50),.085,.15) if s<0 else tl.notek(p,M,(s*.72,1.2,-2.5)); lib.tube(p,(s*1.03,.9,-2.6),(s*1.03,1.38,-2.63),.007,M.steel); tl.shackle(p,M,(s*.34,.64,-2.80)); tl.jerrycan(p,M,(s*.92,.78,-1.02))
        hatch(p,M,(s*.33,1.67,2.57),.62,.64,nrm((0,*r2[1:]),(1,*r2[1:]),(0,*b2[1:]),(0,0,1)),0,.014); [lib.tube(p,(s*.66,y+.05,2.57+(1.67-y)*.57+.015),(s*.66,y-.05,2.57+(1.67-y)*.57+.045),.02,M.steel) for y in(1.45,1.88)]; hatch(p,M,(s*.38,2.052,-.30),.44,.46,(0,1,0),2,.014)
        # track frame, two rocking bogies on leaf springs
        lib.box(p,(s*.80,.56,1.10),(.06,.09,2.1),pa); lib.box(p,(s*.62,.74,1.10),(.10,.14,2.3),pa)
        for c in(.62,1.58): 
            lib.hull(p,[(s*(.80+a),y,z) for a in(-.03,.03) for y,z in((.60,c-.10),(.60,c+.10),(.26,c-.26),(.20,c-.22),(.20,c+.22),(.26,c+.26))],pa); [lib.box(p,(s*.80,.46+k*.022,c),(.09,.018,.62-k*.10),M.steel) for k in range(4)]; lib.tube(p,(s*.72,.42,c),(s*1.0,.42,c),.045,M.steel,seg=14)
        arch(p,M,s*.62,s*1.09,[(.90,-.40),(.90,2.42),(.80,2.66),(.60,2.78)],.016); [lib.tube(p,(s*.6,y,z),(s*.88,y,z),.045,M.steel,seg=12) for y,z in((.50,-.02),(.47,2.20))]
    lib.box(p,(0,.70,-2.86),(1.7,.16,.06),pa); lib.tube(p,(-.8,.47,-2.10),(.8,.47,-2.10),.045,M.steel,seg=12); tl.shackle(p,M,(0,.80,2.84)); lib.box(p,(0,.80,.9),(1.1,.3,3.3),pa); lib.path_tube(p,[(-.62,.55,.2),(-.62,.5,1.4),(-.95,.5,1.6)],.04,M.steel) if 0 else None
    lib.lathe_y(p,[(0,0),(.48,0),(.48,.03),(.42,.05),(0,.05)],(0,2.03,.75),pa,seg=40); lib.lathe_y(p,[(0,-.01),(.06,-.01),(.035,.03),(.035,.16),(0,.16)],(.0,2.05,-.72),M.steel,seg=14)
    for s in(-1,1): plate(p,[(s*.05,2.07,-.90),(s*.30,2.07,-.84),(s*.24,2.40,-.76),(s*.05,2.40,-.82)],.012,pa,(0,2.1,1))
    K.add("Hull",p,None,28); mg34(K,"Hull",(0,2.26,-.72)); g=lib.Part("a"); tl.antenna(g,M,(-.72,2.0,-.75),1.5); K.add("Hull",g)
    fw=graft(K,"opel_blitz","FrontWheel",(0,0,0)); rr=lambda q:max(math.hypot(fw.data.vertices[i].co.y,fw.data.vertices[i].co.z) for i in q.vertices)
    for q in fw.data.polygons: q.material_index=4 if rr(q)>.30 else 0
    v=arr(fw.data)[0]; fw.data.transform(Matrix.Translation((-(v[:,0].min()+v[:,0].max())/2,0,0))); K.out["FrontWheel"]=fw
    q=lib.Part("Wheel"); [disc_wheel(q,M,s*.085,.20,.06,s,0,.035,26,.02) for s in(-1,1)]; hubcap(q,M,.12,.07); lib.tube(q,(-.1,0,0),(.1,0,0),.04,M.steel); K.add("Wheel",q,None,34); half_gear(K,.28,.2,.27,.25,teeth=11); [bpy.data.objects.remove(K.out.pop(n)) for n in("WheelB",)]
    K.g=dict(halftrack=True,wheels_z=[.40,.84,1.36,1.80],wheel_r=.20,wheel_y=.24,track_x=.90,track_w=.28,link_t=.038,pitch=.13,rollers=[],sprocket=[-.02,.50,.27],idler=[2.20,.47,.25],front_x=.86,front_y=.47,front_z=-2.10,front_r=.47,horn="centre")
    tp=(0,2.08,.75); K.tp=tp; t=lib.Part("Turret"); lib.lathe_y(t,[(0,0),(.42,0),(.42,.05),(.36,.09),(.18,.11),(.16,.18),(0,.18)],tp,pa,seg=36); [lib.hull(t,[(s*a,y,.75+c) for a in(.57,.61) for y,c in((2.17,-.16),(2.17,.22),(2.56,-.07),(2.56,.09))],pa) for s in(-1,1)]; lib.box(t,(0,2.18,.78),(1.22,.05,.40),pa); K.add("Turret",t,tp)
    gp=(0,2.50,.75); g=lib.Part("g"); Y=gp[1]
    for v in(.14,-.14):
        for i in range(-2,3):
            o=(i*.215,Y+v,.75); n=20; ring=[(math.cos(k/n*2*pi),math.sin(k/n*2*pi)) for k in range(n)]; lib.loft(g,[(.75-.84,[(o[0]+c*.0955,o[1]+s*.0955) for c,s in ring]),(.75+.74,[(o[0]+c*.0955,o[1]+s*.0955) for c,s in ring])],pa,False,False)
            for e,f in((-.84,1),(.74,-1)): lib.lathe(g,[(0,0),(0,0)],o,pa) if 0 else None; ann(g,o,.75+e,.080,.0955,pa,f); lib.tube(g,(o[0],o[1],.75+e+f*.03),(o[0],o[1],.75+e+f*.05),.086,M.black,seg=20)
            lib.tube(g,(o[0],o[1],.75-.80),(o[0],o[1],.75-.60),.055,M.steel,.076,seg=18); lib.lathe(g,[(0,0)],o,pa) if 0 else None
    for z in(-.62,-.05,.50): lib.box(g,(0,Y,.75+z),(1.10,.035,.05),pa); [lib.box(g,(0,Y+s*.247,.75+z),(1.10,.025,.05),pa) for s in(-1,1)]; [lib.box(g,(s*.548,Y,.75+z),(.025,.50,.05),pa) for s in(-1,1)]
    lib.tube(g,(-.62,Y,.75),(.62,Y,.75),.045,M.steel,seg=14); K.add("Gun_nebel_rack",g,gp); return K
def ann(p,o,z,r0,r1,m,f,n=20):
    """flat ring closing a tube mouth"""
    a=[[p.bm.verts.new(P(o[0]+math.cos(k/n*2*pi)*r,o[1]+math.sin(k/n*2*pi)*r,z)) for k in range(n)] for r in(r0,r1)]
    for k in range(n): q=[a[0][k],a[0][(k+1)%n],a[1][(k+1)%n],a[1][k]]; p.face(q if f<0 else q[::-1],m)
    b=[p.bm.verts.new(P(o[0]+math.cos(k/n*2*pi)*r0,o[1]+math.sin(k/n*2*pi)*r0,z+f*.05)) for k in range(n)]
    for k in range(n): q=[a[0][k],b[k],b[(k+1)%n],a[0][(k+1)%n]]; p.face(q if f>0 else q[::-1],m)
def puma_hull(p,M,c,nr,ng,x0,x1,top):
    """welds, bolts, racks and tools: what makes the eight-wheeler's armour read as plate"""
    pa=M.paint; st=M.steel; sm=lambda u,v,r=.009:[tl.seam(p,M,(s*u[0],u[1],u[2]),(s*v[0],v[1],v[2]),r) for s in(-1,1)]
    for u,v in(("a","n"),("n","g"),("g","d"),("d","r1"),("r1","e"),("e","t"),("t","u"),("g","bn"),("n","bn"),("r1","bm"),("e","be"),("d","bn"),("t","be")): sm(c[u],c[v])
    for k in("n","g","d","r1","e","t"): q=c[k]; tl.seam(p,M,(-q[0],q[1],q[2]),(q[0],q[1],q[2]),.009)
    lerp=lambda u,v,t:tuple(u[i]+(v[i]-u[i])*t for i in range(3))
    boltrow(p,(-.36,1.215,-2.27),(.36,1.215,-2.27),7,st,ng); boltrow(p,(-.36,1.06,-2.80),(.36,1.06,-2.80),7,st,ng)
    # nose: tow eyes, splash strip, the round inspection cover, grab rails up the glacis
    lib.hull(p,[(sx*x,y+h_,z) for sx in(-1,1) for x,y,z in((.50,1.205,-2.20),(.50,1.205,-2.18)) for h_ in(0,.05)],pa)
    for s in(-1,1):
        lib.path_tube(p,[(s*.50,1.20,-2.10),(s*.50,1.28,-2.12),(s*.50,1.44,-1.94),(s*.50,1.42,-1.86)],.011,st,seg=6)
        lib.hull(p,[(s*x,y,z) for x in(.27,.33) for y,z in((.93,-2.92),(.76,-2.76),(.80,-3.02),(.88,-3.04))],M.cast)
        # wings: pressed ribs, a rolled lip, stays to the hull, mud flaps, triangular gussets at the ends
        for z in np.arange(-2.25,2.4,.45): lib.box(p,(s*(x0+x1)/2,top+.004,z),((x1-x0)*.94,.012,.026),pa)
        lib.tube(p,(s*(x1-.004),top-.002,-2.45),(s*(x1-.004),top-.002,2.45),.013,pa,seg=8)
        for z in(-2.75,2.75): lib.hull(p,[(s*(x1-.04),.70,z+.18*(1 if z>0 else -1)),(s*(x1-.52),.70,z+.18*(1 if z>0 else -1)),(s*(x1-.04),.52,z+.20*(1 if z>0 else -1)),(s*(x1-.34),.52,z+.20*(1 if z>0 else -1)),(s*(x1-.04),.70,z+.19*(1 if z>0 else -1)),(s*(x1-.34),.52,z+.21*(1 if z>0 else -1))],M.black)
        for z in(-1.72,-.98,.98,1.72): lib.box(p,(s*(x1+.004),.985,z),(.010,.17,.032),st)
        # locker straps and padlock hasps, fuel filler, convoy plate
        for z in(-1.35,0,1.35):
            for dz in(-.11,.11): lib.box(p,(s*(x1+.012),1.0,z+dz),(.010,.17,.022),st)
        lib.lathe_y(p,[(0,0),(.05,0),(.05,.03),(.035,.045),(0,.045)],(s*.92,top,2.25),st,seg=14)
        # conduit and bolts along the foot of the upper side plate
        lib.path_tube(p,[(s*.83,1.13,-1.8),(s*.86,1.135,-1.2),(s*.875,1.135,.9),(s*.83,1.135,2.3)],.010,pa,seg=6)
        N=(s*.95,.31,0)
        boltrow(p,lerp((s*c["bn"][0],c["bn"][1],c["bn"][2]),(s*c["d"][0],c["d"][1],c["d"][2]),.10),lerp((s*c["bm"][0],c["bm"][1],c["bm"][2]),(s*c["r1"][0],c["r1"][1],c["r1"][2]),.10),24,st,N)
        # engine doors: bolts round them, lifting eyes, mesh over the outlet
        for x in(.05,.59): boltrow(p,(s*x,1.632-.1125*.2,1.15),(s*x,1.632-.1125*1.36,2.31),9,st,nr)
        lib.path_tube(p,[(s*.60,1.62,1.0),(s*.60,1.69,1.02),(s*.60,1.69,1.12),(s*.60,1.61,1.14)],.013,st,seg=7)
        lib.hull(p,[(s*x,1.50-.02*k,2.40+.04*k) for x in(.12,.46) for k in(-1,1)]+[(s*x,1.55-.02*k,2.40+.04*k) for x in(.16,.42) for k in(-1,1)],pa)
        [lib.hull(p,[(s*x,y+d,z+d*.8) for x in(.10,.50) for y,z in((1.30-k*.055,2.70+k*.053),(1.32-k*.055,2.72+k*.053)) for d in(0,.022)],pa) for k in range(5)]      # louvres of the sloping tail
    # right: tow cable on its hooks and a wooden block; left: jack, axe, wire cutters, two fuel cans in a rack
    tl.tow_cable(p,M,(.80,1.36,-1.45),(.80,1.36,-.40),.013); lib.box(p,(.98,top+.10,-1.02),(.24,.18,.26),M.wood); lib.box(p,(.98,top+.10,-1.02),(.25,.19,.03),st)
    tl.jack(p,M,(-.98,top+.07,.55)); spade(p,M,(-1.08,top+.03,-.62),(-1.08,top+.03,.02),False)
    lib.path_tube(p,[(-.85,1.16,-1.68),(-.85,1.30,-1.68),(-1.11,1.30,-1.68),(-1.11,1.16,-1.68)],.010,st,seg=6); lib.path_tube(p,[(-.85,1.30,-1.20),(-1.11,1.30,-1.20),(-1.11,1.30,-1.68),(-.85,1.30,-1.68),(-.85,1.30,-1.20)],.010,st,seg=6)
def puma_turret(T,M,y,z,y1,lo,hi):
    """turret of the 234/2: welds between the plates, bolted roof, hooks, periscopes, the rack behind"""
    pa=M.paint; st=M.steel
    for s in(-1,1):
        for u,v in zip(lo,hi): tl.seam(T,M,(s*u[0],y+.03,z+u[1]),(s*v[0],y1-.005,z+v[1]),.0085)
        for i in(0,2): b,c=hi[i],hi[i+1]; boltrow(T,(s*(b[0]-.035),y1,z+b[1]+.01),(s*(c[0]-.035),y1,z+c[1]),5,st,(0,1,0),.009,.007)
        for h_ in((s*.44,-.40),(s*.40,.66)): lib.path_tube(T,[(h_[0],y1-.02,z+h_[1]-.05),(h_[0]*1.1,y1+.055,z+h_[1]-.03),(h_[0]*1.1,y1+.055,z+h_[1]+.03),(h_[0],y1-.02,z+h_[1]+.05)],.012,st,seg=7)
        # brackets of the smoke tubes, rail along the side
        lib.path_tube(T,[(s*.60,y+.50,z+.42),(s*.70,y+.53,z+.42),(s*.66,y+.53,z+.70),(s*.55,y+.50,z+.72)],.010,st,seg=6)
        # rack behind, either side of the bin
        lib.path_tube(T,[(s*.42,y+.14,z+.95),(s*.46,y+.14,z+1.22),(s*.46,y+.40,z+1.22),(s*.38,y+.40,z+.86)],.011,st,seg=6)
    for h_ in(.14,.40): lib.tube(T,(-.46,y+h_,z+1.22),(.46,y+h_,z+1.22),.011,st,seg=6)
    for k in range(5): lib.tube(T,(-.32+k*.16,y+.14,z+1.20),(-.32+k*.16,y+.40,z+1.22),.007,st,seg=5)
    # frame the gun shield slides in, rain strip over it
    a,b=lo[0],hi[0]; lib.hull(T,[(sx*x,y+h_,z+c) for sx in(-1,1) for x,h_,c in((b[0]+.03,.60,b[1]-.005),(b[0]+.03,.60,b[1]-.05),(b[0]+.03,.625,b[1]+.03),(b[0]+.05,.56,b[1]-.045))],pa)
    lib.lathe_y(T,[(0,0),(.035,0),(.035,.05),(.02,.06),(0,.06)],(.0,y1,z+.52),st,seg=12); lib.tube(T,(-.42,y1,z+.50),(-.42,y1+.16,z+.50),.010,st,seg=6)
# ------------------------------------------------------------ Sd.Kfz. 234/2 Puma
def puma():
    K=Kit("puma",YELLOW,7,.9); M=K.M; p=lib.Part("Hull"); pa=M.paint; W=[-2.0,-.70,.70,2.0]
    a=(.40,.62,-2.62); n=(.52,.98,-2.98); g=(.62,1.24,-2.10); d=(.60,1.62,-1.66); bn=(.84,1.10,-1.90); r1=(.68,1.64,.95); bm=(.86,1.10,.95); e=(.62,1.46,2.55); be=(.80,1.10,2.40); t=(.50,1.02,2.98); u=(.40,.56,2.60); l0=(.50,.48,-1.9); l1=(.50,.48,1.9)
    across(p,M,a,n,.03); across(p,M,n,g,.03); across(p,M,g,d,.03); across(p,M,d,r1,.02); across(p,M,r1,e,.02); across(p,M,e,t,.02); across(p,M,t,u,.02); across(p,M,a,l0,.02,(0,2,0)); across(p,M,l0,l1,.02,(0,2,0)); across(p,M,l1,u,.02,(0,2,0))
    quads(p,M,[[n,g,bn],[a,n,bn,l0],[g,d,bn],[d,r1,bm,bn],[r1,e,be,bm],[bn,bm,(.5,.48,.95),l0],[bm,be,l1,(.5,.48,.95)],[e,t,be],[be,t,u,l1]])
    nd=nrm((0,*g[1:]),(1,*g[1:]),(0,*d[1:]),(0,0,-1)); [visor(p,M,(s*.34,1.45,-1.86),.34,.15,nd,.036) for s in(-1,1)]; ng=nrm((0,*n[1:]),(1,*n[1:]),(0,*g[1:]),(0,1,0)); hatch(p,M,(0,1.11,-2.54),.62,.52,ng,2,.02); ns=nrm(d,r1,bm,(1,.4,0)); hatch(p,M,(-.34,1.64,-1.25),.46,.46,(0,1,0),2,.018)
    tp=(0,1.645,-.42); lib.lathe_y(p,[(.0,0),(.74,0),(.74,.02),(0,.02)],(0,1.628,tp[2]),pa,seg=48); nr=nrm((0,*r1[1:]),(1,*r1[1:]),(0,*e[1:]),(0,1,0))
    for s in(-1,1):
        N=(s*ns[0],ns[1],0); visor(p,M,(s*(.66+.02),1.50,-1.36),.2,.09,N); hatch(p,M,(s*.32,1.555,1.72),.52,1.20,nr,3,.018); [lib.hull(p,[(s*.32+x,1.625-.1125*(z-.95)+b,z+c) for x in(-.18,.18) for b,c in((.0,0),(.035,.03),(0,.06))],pa) for z in np.arange(1.35,2.1,.11)]
        # one-piece wings with lockers, cut for the wheels
        x0,x1=.80,1.165; top=1.09; Y=[(.72,-2.98),(.93,-2.90),(1.05,-2.70),(top,-2.45),(top,2.45),(1.05,2.70),(.93,2.90),(.72,2.98)]; arch(p,M,s*x0,s*x1,Y,.018)
        def skirt(za,zb,yb,R=.56):
            # outer panel between two axles, following the wheel arcs
            for i in range(10):
                z0=za+(zb-za)*i/10; z1=za+(zb-za)*(i+1)/10; f=lambda z:min(top-.10,max([yb]+[.48+math.sqrt(max(0,R*R-(z-c)**2)) for c in W if abs(z-c)<R])); lib.hull(p,[(s*x,y,z) for x in(x1-.014,x1) for y,z in((top-.01,z0),(top-.01,z1),(f(z0),z0),(f(z1),z1))],pa)
        skirt(-2.60,-1.35,.80); skirt(-1.35,0,.80); skirt(0,1.35,.80); skirt(1.35,2.60,.80); [lib.box(p,(s*(x1-.17),.70,c),(.30,.62,.13 if abs(c)>1 else .24),pa) for c in(-1.35,0,1.35)]; [hatch(p,M,(s*x1,1.0,c),.38 if abs(c)>1 else .5,.15,(s,0,0),2,.010) for c in(-1.35,0,1.35)]
        hatch(p,M,(s*(x1),.72,0),.22,.36,(s,0,0),0,.012); lib.path_tube(p,[(s*(x1-.02),.40,-.14),(s*(x1+.01),.38,-.14),(s*(x1+.01),.38,.14),(s*(x1-.02),.40,.14)],.014,M.steel)
        tl.headlight(p,M,(s*.98,1.24,-2.66),.075,.13) if s>0 else tl.notek(p,M,(s*.98,1.20,-2.66)); lib.tube(p,(s*1.10,1.0,-2.86),(s*1.10,1.46,-2.90),.007,M.steel); tl.shackle(p,M,(s*.30,.84,-2.92)); tl.shackle(p,M,(s*.30,.84,2.90))
        lib.tube(p,(s*.98,1.20,1.6),(s*.98,1.20,2.5),.085,pa,seg=18); [lib.tube(p,(s*.98,1.20,1.68+k*.055),(s*.98,1.20,1.70+k*.055),.090,M.steel,seg=18) for k in range(14)]; lib.path_tube(p,[(s*.98,1.20,2.5),(s*.98,1.20,2.62),(s*1.04,1.18,2.76)],.032,M.steel); lib.tube(p,(s*.72,1.30,1.5),(s*.98,1.20,1.62),.035,M.steel)
        for c in W: lib.tube(p,(s*.35,.50,c),(s*.95,.48,c),.045,M.steel,seg=12); [lib.tube(p,(s*.42,.62+k*.1,c+.08),(s*.92,.52+k*.05,c+.03),.024,M.steel) for k in(0,1)]
        [tl.jerrycan(p,M,(s*.98,1.27,z)) for z in((-1.55,-1.33) if s<0 else (.55,))]; crate(p,M,(s*.98,1.20,-.35),(.26,.20,.70)) if s>0 else spade(p,M,(s*.98,1.12,-.6),(s*.98,1.12,.1))
    puma_hull(p,M,dict(a=a,n=n,g=g,d=d,bn=bn,r1=r1,bm=bm,e=e,be=be,t=t,u=u),nr,ng,x0,x1,top)
    lib.path_tube(p,[(-.38,1.13,2.90),(-.38,.9,3.02),(.38,.9,3.02),(.38,1.13,2.90)],.02,M.steel); K.add("Hull",p,None,28); q=lib.Part("a"); tl.antenna(q,M,(.60,1.64,.80),1.7); K.add("Hull",q)
    tyre_from(K,"FrontWheel",.48,.86); tyre_from(K,"Wheel",.48,.86); K.g=dict(wheeled=True,wheels_z=W,wheel_r=.48,wheel_y=.48,track_x=.98,track_w=.28,cmd=[-.24,.82,.24],hatch_open=1.9)
    # turret: faceted oval body, Saukopf mantlet
    K.tp=tp; T=lib.Part("Turret"); y,z=tp[1],tp[2]; lo=[(.33,-.98),(.64,-.60),(.76,.02),(.70,.62),(.42,.98)]; hi=[(.30,-.74),(.50,-.48),(.57,.04),(.53,.54),(.34,.82)]; y1=y+.62
    lib.hull(T,[(s*x,y+.02,z+c) for s in(-1,1) for x,c in lo]+[(s*x,y1,z+c) for s in(-1,1) for x,c in hi],pa); lib.lathe_y(T,[(0,-.0),(.70,-.0),(.70,.03),(0,.03)],tp,M.steel,seg=48)
    for (xa,ca),(xb,cb),(xc,cc),(xd,cd) in [(lo[i],lo[i+1],hi[i],hi[i+1]) for i in range(4)]:
        for s in(-1,1): [lib.tube(T,(s*u[0],u[1],z+u[2]),(s*v[0],v[1],z+v[2]),.007,pa,seg=5) for u,v in(((xb,y+.03,cb),(xd,y1,cd)),((xc,y1,cc),(xd,y1,cd)))]
    N1=nrm((.76,y,.02),(.70,y,.62),(.53,y1,.54),(1,.2,0)); [visor(T,M,(s*.655,y+.40,z+.28),.2,.09,(s*N1[0],N1[1],N1[2])) for s in(-1,1)]
    for s in(-1,1):
        for k in range(3): c=(s*(.70+k*.0),y+.22+k*.115,z-.42+k*.05); d_=Vector((s*.62,.52,-.58)).normalized(); lib.tube(T,c,tuple(Vector(c)+d_*.24),.052,pa,seg=16); lib.tube(T,tuple(Vector(c)+d_*.238),tuple(Vector(c)+d_*.243),.045,M.black,seg=14)
        lib.hull(T,[(s*x,y+h_,z+c) for x in(.60,.70) for h_ in(.16,.48) for c in(-.44,-.30)],pa)
    lib.lathe_y(T,[(0,0),(.21,0),(.21,.03),(.19,.045),(0,.045)],(.24,y1-.005,z+.24),pa,seg=28); hatch(T,M,(.24,y1+.045,z+.24),.26,.26,(0,1,0),1,.012); lib.lathe_y(T,[(0,0),(.22,0),(.22,.05),(0,.05)],(-.24,y1-.02,z+.24),pa,seg=28); lib.lathe_y(T,[(0,0),(.09,0),(.10,.03),(.07,.07),(0,.08)],(0,y1-.005,z-.28),pa,seg=20); [lib.box(T,(x,y1+.03,z+c),(.13,.06,.08),pa) for x,c in((-.24,-.10),(.24,-.10))]; crate(T,M,(0,y+.28,z+1.06),(.62,.28,.22))
    puma_turret(T,M,y,z,y1,lo,hi)
    K.add("Turret",T,tp,24); hz=lib.Part("Hatch"); hc=(-.24,y1+.035,z+.46); lib.lathe_y(hz,[(0,0),(.20,0),(.20,.022),(.17,.04),(0,.045)],(-.24,y1+.035,z+.24),pa,seg=28); lib.path_tube(hz,[(-.30,y1+.075,z+.16),(-.30,y1+.11,z+.16),(-.18,y1+.11,z+.16),(-.18,y1+.075,z+.16)],.010,M.steel); lib.tube(hz,(-.34,y1+.05,hc[2]),(-.14,y1+.05,hc[2]),.018,M.steel); K.add("Hatch",hz,hc)
    gp=(0,y+.33,z-.80); G=lib.Part("g"); sc=lambda w,h_,o=0:lib.section(0,gp[1]+h_+o,gp[1]-h_+o,w,28,.12); lib.loft(G,[(gp[2]+.08,sc(.40,.25)),(gp[2]-.02,sc(.41,.255)),(gp[2]-.12,sc(.37,.235)),(gp[2]-.24,sc(.27,.19)),(gp[2]-.36,sc(.17,.14)),(gp[2]-.46,sc(.115,.112)),(gp[2]-.50,sc(.108,.108))],M.cast)
    bar(G,gp,[(.48,.072),(.72,.070),(.74,.052),(1.55,.046),(2.18,.040)],M.steel,22); bar(G,gp,[(2.18,.056),(2.22,.066),(2.27,.066),(2.275,.044),(2.34,.044),(2.345,.066),(2.40,.066),(2.44,.054)],M.steel,22); bore(G,M,gp,2.44,.027); lib.tube(G,(.22,gp[1]+.02,gp[2]-.20),(.22,gp[1]+.02,gp[2]-.44),.018,M.steel,seg=12); lib.tube(G,(-.22,gp[1]+.05,gp[2]-.24),(-.22,gp[1]+.05,gp[2]-.262),.02,M.black,seg=12)
    K.add("Gun_kwk39_50",G,gp); return K
