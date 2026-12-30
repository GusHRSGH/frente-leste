"""Soviet and Lend-Lease light vehicles. Each function returns a Kit: parts, running gear, and what vehicles.json should change."""
from light import *
GREEN=tl.SOVIET_4BO
def m2hb(K,name,at):
    """Browning .50 with cradle, spade grips and ammunition box"""
    M=K.M; x,y,z=at; q=lambda dx,dy,d:(x+dx,y+dy,z-d); p=lib.Part(name)
    lib.box(p,q(0,0,-.12),(.075,.115,.56),M.steel); lib.box(p,q(0,.062,-.1),(.082,.02,.42),M.steel); lib.box(p,q(0,-.075,.0),(.09,.05,.4),M.paint)
    lib.tube(p,q(0,0,.16),q(0,0,.42),.036,M.steel,seg=16)
    for i in range(3):
        for k in range(8): a=k*pi/4; lib.tube(p,q(math.cos(a)*.0365,math.sin(a)*.0365,.2+i*.07),q(math.cos(a)*.0375,math.sin(a)*.0375,.2+i*.07+.03),.007,M.black,seg=6)
    lib.tube(p,q(0,0,.42),q(0,0,1.22),.0215,M.steel,.017,seg=14); lib.tube(p,q(0,0,1.2),q(0,0,1.225),.0085,M.black,seg=8)
    for s in(-1,1): lib.tube(p,q(s*.03,.03,-.41),q(s*.075,.03,-.5),.009,M.steel,seg=6); lib.tube(p,q(s*.075,-.05,-.5),q(s*.075,.09,-.5),.015,M.wood,seg=10)
    lib.box(p,q(-.16,-.04,-.02),(.17,.2,.3),M.paint); lib.box(p,q(-.16,.065,-.02),(.18,.014,.31),M.paint); lib.hull(p,[q(-.08,.05,.05),q(-.08,.05,-.09),q(-.03,.03,.05),q(-.03,.03,-.09),q(-.08,.035,.05),q(-.08,.035,-.09)],M.steel)
    lib.box(p,q(0,.085,-.33),(.012,.05,.012),M.steel); lib.box(p,q(0,.055,.4),(.008,.05,.02),M.steel); lib.tube(p,q(.05,-.0,-.02),q(.1,0,-.02),.012,M.steel,seg=8)
    K.add(name,p,at)
def dt_ball(p,M,c,n=(0,0,-1),L=.42):
    N=Vector(n).normalized(); c=Vector(c); lib.tube(p,tuple(c-N*.03),tuple(c+N*.035),.135,M.cast,.115,seg=20); lib.tube(p,tuple(c+N*.03),tuple(c+N*.08),.1,M.cast,.055,seg=20); lib.tube(p,tuple(c+N*.05),tuple(c+N*L*.62),.027,M.steel,seg=12); lib.tube(p,tuple(c+N*L*.6),tuple(c+N*L),.012,M.steel,seg=8)
    X=N.cross(Vector((0,1,0))).normalized(); Y=X.cross(N)
    for i in range(8): a=i*pi/4+.2; o=c+X*math.cos(a)*.122+Y*math.sin(a)*.122+N*.02; lib.tube(p,tuple(o),tuple(o+N*.018),.011,M.steel,seg=6)
# ------------------------------------------------------------ trucks
def cargo(p,M,x,y,z0,z1,seed=3):
    """ammunition boxes and fuel drums under the canvas"""
    import random; r=random.Random(seed); z=z0
    while z<z1-.3:
        L=.62; h=0
        for k in range(r.choice((2,3))): lib.box(p,(x-.34+r.uniform(-.02,.02),y+.12+h,z+L/2),(.52,.22,L*.94),M.wood); lib.box(p,(x-.34,y+.12+h,z+L/2),(.535,.05,.05),M.strap); h+=.235
        if r.random()<.6: lib.tube(p,(x+.4,y,z+.3),(x+.4,y+.86,z+.3),.28,M.paint,seg=22); [lib.tube(p,(x+.4,y+t,z+.3),(x+.4,y+t+.03,z+.3),.29,M.paint,seg=22) for t in(.02,.28,.55,.81)]
        else: lib.box(p,(x+.38,y+.25,z+.3),(.55,.5,.5),M.wood); lib.box(p,(x+.38,y+.51,z+.3),(.57,.03,.52),M.wood)
        z+=L
def zis5():
    K=Kit("zis5",GREEN); s=67.8; S=Src("5bb85c44",180,(s,s,s),(-.0987,-.0044,-.00041)); keep=(A(S.X)<1.6); M=K.M
    zf,zr=-1.905,1.905; f=keep&S.hub(zf,.46,.47,.5); b=keep&S.hub(zr,.46,.47,.45); l=keep&(S.X<-.45)&(S.hi[:,2]<.95)&(np.minimum(A(S.Z-zf),A(S.Z-zr))<.2)&(S.dz<1)
    ty=lambda S:np.where((S.dy[S.fc]>.88)&(S.dy[S.fc]<.95),4,0); bed=(S.lo[:,1]<-.55)&(S.Y>.95)|((S.Z>.6)&(S.Y>1.0))
    K.out["FrontWheel"]=S.take(f,"FrontWheel",K,(.8,.454,zf),1600,ty); K.out["Wheel"]=S.take(b,"Wheel",K,(.8,.454,zr),2400,ty)
    K.out["Hull"]=S.take(keep&~f&~b&~l,"Hull",K,(0,0,0),18000,0); S.free()
    p=lib.Part("x"); cargo(p,M,0,1.17,.95,3.1,5)
    K.add("Hull",p); K.g=dict(wheeled=True,wheels_z=[zf,zr],wheel_r=.454,wheel_y=.454,track_x=.8,track_w=.28); K.tp=(0,2.2,0); return K
def gmc(K,cargo_=True,guard=True):
    """the 2.5-ton 6x6 with the closed cab"""
    M=K.M; S=Src("10c81ead",180,(5.1,4.6,4.75),(-1.3402,1.8838,-.9694)); zf=-2.037; zr=(1.455,2.62)
    wh=(np.isin(S.n,(2682,1908))&(A(S.X)>.3))|((S.n==378)&(A(S.X)>.5)); drop=(S.hi[:,1]>2.65)&(S.Y<1.35)&(S.dx<1.1)&(S.dy<.5)&(S.Z<-2.6)|(S.Z<-2.95)
    if not cargo_: drop|=(S.Z>.6)&(S.Y>.95)|((S.dx>1.9)&(S.Z>.3)&(S.Y>.9))
    can=(S.dx>1.9)&(S.Y>1.9)&(S.Z>.3); sp=(S.n==2682)&(A(S.X)<.3)
    K.out["Hull"]=S.take(~wh&~drop,"Hull",K,(0,0,0),17000,lambda S:np.where(can[S.fc],8,np.where(sp[S.fc],4,0))); S.free()
    tyre_from(K,"FrontWheel",.47,.95,"tyregmc"); tyre_from(K,"Wheel",.47,.95,"tyregmc",.3); [setattr(K.out[n],"location",Vector()) for n in("FrontWheel","Wheel")]
    p=lib.Part("x"); lib.box(p,(0,.74,-2.93),(2.0,.2,.07),M.paint); lib.box(p,(0,.74,-2.89),(.9,.12,.2),M.paint)
    for s in(-1,1):
        lib.path_tube(p,[(s*.36,.84,-2.93),(s*.36,1.44,-2.93),(s*.3,1.5,-2.9),(0,1.52,-2.88)],.018,M.paint); lib.tube(p,(s*.36,1.25,-2.93),(s*.36,1.2,-2.62),.012,M.paint)
        for x in(.12,.24): lib.tube(p,(s*x,.84,-2.92),(s*x,1.505,-2.89),.011,M.paint,seg=6)
        tl.headlight(p,M,(s*.62,1.28,-2.62),.095,.16); lib.tube(p,(s*.62,1.1,-2.6),(s*.62,1.2,-2.6),.02,M.steel); tl.shackle(p,M,(s*.62,.74,-2.98))
    for y in(1.0,1.2,1.38): lib.tube(p,(-.36,y,-2.93),(.36,y,-2.93),.011,M.paint,seg=6)
    if cargo_: cargo(p,M,.0,1.0,.5,3.25,2)
    K.add("Hull",p); K.g=dict(wheeled=True,wheels_z=[zf,*zr],wheel_r=.47,wheel_y=.47,track_x=.86,track_w=.24); K.tp=(0,2.22,0); return K
def studebaker(): return gmc(Kit("studebaker",GREEN))
TILT=.36
def bm13_katyusha():
    K=gmc(Kit("bm13_katyusha",GREEN),False); M=K.M; s=.9; dy,dz=.24,1.1; S=Src("bb46c77d",0,(s,s,s),(0,-4.0,0)); pv=(0,1.08+dy,.98+dz)
    rk=(S.cs>=4)&(S.cs<=20)&(S.cs!=15); up=((S.cs==22)|(S.cs==23))&(S.n!=1084)
    low=((S.cs==21)|(S.cs==22))&(S.hi[:,2]<1.32)&(S.lo[:,2]<1.16)&(S.n!=1084); up&=~low
    base=S.take(low,"base",K,(0,0,0),3000,0); r=S.take(up,"Gun_m13_rails",K,(0,1.08,.98),12500,lambda S:np.where(S.cs[S.fc]>=0,0,0)); g=S.take(rk,"rk",K,(0,1.08,.98),4200,0); S.free()
    base.location=V3((0,dy,dz)); K.join("Hull",base); K.out["Gun_m13_rails"]=r; K.join("Gun_m13_rails",g); r.data.transform(Matrix.Rotation(TILT,4,"X")); r.location=V3(pv)
    p=lib.Part("x")
    # sub-frame, checker-plate deck, sight stand, crank and jacks; steel shutters over the windscreen
    lib.box(p,(0,.96,1.95),(1.5,.06,2.9),M.paint); [lib.box(p,(s*.5,1.0,1.95),(.1,.1,2.9),M.paint) for s in(-1,1)]
    for s in(-1,1):
        arch(p,M,s*.72,s*1.08,[(.62,.78),(1.0,.98),(1.06,1.15),(1.06,2.95),(1.0,3.1),(.6,3.28)]); lib.tube(p,(s*.62,.95,3.2),(s*.62,.35,3.2),.045,M.steel,seg=14); lib.lathe_y(p,[(0,0),(.12,0),(.12,.03),(0,.04)],(s*.62,.32,3.2),M.steel,seg=18)
        lib.tube(p,(s*.5,1.02,2.08),(s*.5,1.32,2.08),.05,M.paint,seg=14)
        for y in(1.52,1.68): lib.box(p,(s*.36,y,-1.13+(y-1.5)*.45),(.6,.13,.014),M.paint,.4)
    crate(p,M,(.93,.8,.35),(.34,.4,.7)); crate(p,M,(-.93,.8,.35),(.34,.4,.7)); lib.box(p,(0,.86,3.36),(1.8,.16,.07),M.paint)
    K.add("Hull",p); K.tp=pv; K.g["wheels_z"]=K.g["wheels_z"]; K.sock=dict(rows=[(2.18-1.08),(1.83-1.08)],x0=-.87,dx=.2495,z0=-(2.55+.98),z1=1.64); return K
def gaz(K,bed=True):
    S=Src("6695044a",90,(.0192,.01942,.01942),(15.88,0,-1.05)); zf=-1.67; mi=np.zeros(len(S.n),int); mi[S.fc]=S.mi
    wh=((S.n==456)|(S.n==356))|(S.dy<.4)&(S.Y<.7)&(np.minimum(A(S.Z-zf),A(S.Z-1.67))<.13)&(A(S.X)>.58); post=(mi==0)&((S.hi[:,2]>1.72)|(S.dx<.2)&(S.dy>.6)); 
    if not bed: post|=(mi==0)|(S.Z>.1)|(S.Y>1.35)&(S.Z>-1)
    K.out["Hull"]=S.take(~wh&~post,"Hull",K,(0,0,0),16000,0); S.free(); return zf
def gaz_aaa_4m():
    K=Kit("gaz_aaa_4m",GREEN); M=K.M; zf=gaz(K); tyre_from(K,"FrontWheel",.43,.9,"tyregaz"); tyre_from(K,"Wheel",.43,.9,"tyregaz",.25)
    K.g=dict(wheeled=True,wheels_z=[zf,1.2,2.14],wheel_r=.43,wheel_y=.43,track_x=.74,track_w=.2); by=1.0
    p=lib.Part("x"); nz=min(nose(K.out['Hull'],.1,y_) for y_ in(.85,1.0,1.15))-.004; lib.box(p,(0,1.0,nz),(.46,.46,.03),M.black); [lib.box(p,(-.22+i*.055,1.0,nz-.017),(.01,.5,.02),M.steel) for i in range(9)]
    for s in(-1,1): lib.tube(p,(s*.74-.3,.43,1.67),(s*.74-.3,.75,1.67),.05,M.steel) if 0 else None; lib.hull(p,[(s*x,y,z) for x in(.4,.47) for y,z in((.5,1.2),(.42,1.2),(.5,2.14),(.42,2.14),(.7,1.67),(.62,1.67))],M.steel)
    for z in(1.2,2.14): lib.tube(p,(-.7,.43,z),(.7,.43,z),.055,M.steel,seg=14); lib.lathe(p,[(0,-.17),(.12,-.13),(.17,0),(.12,.13),(0,.17)],(0,.43,z),M.steel,seg=18)
    for s in(-1,1): 
        for k in range(3): lib.box(p,(s*.72,by+.16,.45+k*.36),(.28,.24,.32),M.wood); lib.box(p,(s*.72,by+.29,.45+k*.36),(.29,.02,.33),M.wood)
    K.add("Hull",p); tp=(0,by+.06,1.55); K.tp=tp; t=lib.Part("Turret"); x,y,z=tp
    lib.lathe_y(t,[(0,-.05),(.34,-.05),(.34,-.02),(.12,.02),(.085,.1),(.075,.52),(.1,.54),(.1,.6),(0,.6)],tp,M.paint,seg=24)
    for i in range(3): a=i*2*pi/3+pi/2; lib.tube(t,(x+math.cos(a)*.5,y-.03,z+math.sin(a)*.5),(x+math.cos(a)*.07,y+.36,z+math.sin(a)*.07),.024,M.paint,seg=10); lib.lathe_y(t,[(0,-.05),(.075,-.05),(.075,-.02),(0,-.01)],(x+math.cos(a)*.5,y,z+math.sin(a)*.5),M.steel,seg=14)
    for s in(-1,1): lib.tube(t,(x+s*.03,y+.57,z),(x+s*.45,y+.6,z),.03,M.paint,seg=10); lib.hull(t,[(x+s*a,y+b,z+c) for a in(.43,.47) for b,c in((.55,-.06),(.55,.06),(.82,-.04),(.82,.04))],M.paint)
    K.add("Turret",t,tp); gp=(x,y+.78,z); g=lib.Part("Gun"); q=lambda dx,dy_,d:(x+dx,gp[1]+dy_,z-d)
    lib.tube(g,q(-.47,0,0),q(.47,0,0),.028,M.steel,seg=14); lib.box(g,q(0,-.07,.02),(.84,.03,.34),M.paint); lib.box(g,q(0,-.075,.42),(.84,.03,.05),M.paint)
    for gx in(-.33,-.11,.11,.33):
        lib.box(g,q(gx,.01,-.02),(.085,.15,.4),M.steel); lib.box(g,q(gx,.09,-.02),(.09,.02,.4),M.steel); lib.tube(g,q(gx,.02,.17),q(gx,.02,.19),.062,M.steel,seg=18)
        for k in range(16): a=k*pi/8; lib.tube(g,q(gx+math.cos(a)*.047,.02+math.sin(a)*.047,.2),q(gx+math.cos(a)*.047,.02+math.sin(a)*.047,.86),.0085,M.paint,seg=5,caps=False)
        lib.tube(g,q(gx,.02,.19),q(gx,.02,.87),.049,M.paint,seg=18); lib.tube(g,q(gx,.02,.86),q(gx,.02,.9),.057,M.steel,seg=18); lib.tube(g,q(gx,.02,.9),q(gx,.02,.98),.022,M.steel,seg=12); lib.tube(g,q(gx,.02,.98),q(gx,.02,1.08),.03,M.steel,.038,seg=14); lib.tube(g,q(gx,.02,1.075),q(gx,.02,1.083),.02,M.black,seg=10)
        lib.box(g,q(gx+.075,-.14,.0),(.1,.16,.2),M.paint); lib.path_tube(g,[q(gx,-.03,.82),q(gx,-.12,.8),q(gx,-.13,.45)],.011,M.rubber,seg=6)
        for s in(-1,1): lib.tube(g,q(gx+s*.022,.03,-.22),q(gx+s*.035,.03,-.3),.008,M.steel,seg=6); lib.tube(g,q(gx+s*.035,-.03,-.3),q(gx+s*.035,.07,-.3),.013,M.wood,seg=8)
    lib.lathe(g,[(.13,-.006),(.139,0),(.13,.006)],q(0,.3,.35),M.steel,seg=26) if 0 else None
    for r0 in(.05,.11): 
        n=22; lib.path_tube(g,[q(math.cos(a)*r0,.3+math.sin(a)*r0,.5) for a in np.linspace(0,2*pi,n+1)],.005,M.steel,seg=5)
    lib.tube(g,q(0,.1,.45),q(0,.41,.5),.007,M.steel,seg=6); lib.tube(g,q(-.11,.3,.5),q(.11,.3,.5),.004,M.steel,seg=5); lib.tube(g,q(0,.09,-.1),q(0,.27,-.1),.007,M.steel,seg=6)
    for s in(-1,1): lib.path_tube(g,[q(s*.2,-.07,-.1),q(s*.2,-.1,-.45),q(s*.2,.02,-.58),q(s*.2,.1,-.56)],.016,M.steel,seg=8); lib.box(g,q(s*.2,.06,-.585),(.12,.16,.04),M.strap)
    K.add("Gun_maxim_quad",g,gp); K.sock=dict(x=(-.33,-.11,.11,.33),y=.02,z=-1.09); return K
# ------------------------------------------------------------ White M3 half-track and scout car
def m3_src(K,scout=False):
    s=.0095; S=Src("b8632849",-90,(.0094,s,s),(-48.6,0,0)); big=np.max([S.dx,S.dy,S.dz],0); cm=np.zeros(len(S.n),int); cm[S.fc]=S.mi; nm=np.array(S.mats)[cm]
    drop=(nm=="lambert8")|(big<.04)|(nm=="Tyres"); fw=S.hub(-1.664,.503,.52,.6); lw=(S.X<-.6)&(A(S.Z+1.664)<.12)&(A(S.Y-.503)<.35)&(S.dy<1.02); drop|=lw
    gearz=(S.Z>.3)&(S.Y<.98)&(A(S.X)>.35)&(S.dz<2)&(S.hi[:,2]<1.02)&(nm!="chassis"); belt=gearz&np.isin(S.n,(58320,55080,3240,29124,19436,9688))|gearz&(nm=="blinn3")&(S.dx>.3)&~np.isin(S.n,(50476,46716,49180,44124))
    return S,drop,fw,gearz,belt,nm
def m3_halftrack():
    K=Kit("m3_halftrack",US_OLIVE); M=K.M; S,drop,fw,gz,belt,nm=m3_src(K); R_=S.X>.3
    d=lambda i:None; ends=np.isin(S.n,(50476,49180,46716,44124)); rw=gz&(nm=="GreenBM")&(A(S.dy-S.dz)<.03)&(S.dy>.25)&(S.dx>.3)
    sp=S.take(ends&R_&(S.Z<1.6),"Sprocket",K,(.73,.6,.78),1900,0); idl=S.take(ends&R_&(S.Z>1.6),"Idler",K,(.73,.57,2.56),1700,0); one=rw&R_&(A(S.Z-1.45)<.1); w=S.take(one,"Wheel",K,(.73,.21,1.45),1300,4)
    for q in w.data.polygons:
        r=max(math.hypot(w.data.vertices[i].co.y,w.data.vertices[i].co.z) for i in q.vertices); q.material_index=4 if r>.125 else 0
    K.out.update(Sprocket=sp,Idler=idl,Wheel=w)
    o=S.take(~drop&~fw&~belt&~ends&~rw,"Hull",K,(0,0,0),24000,0); K.out["Hull"]=o; S.free(); tyre_from(K,"FrontWheel",.497,1.0,"tyrem3")
    p=lib.Part("x"); m3_inside(p,M); lib.box(p,(0,.05,0),(.01,.01,.01),M.black) if 0 else None
    # M49 ring over the commander's seat, on the cab roof
    tp=(.36,1.86,-.1); K.tp=tp; n=28; ring=[(tp[0]+math.cos(a)*.43,tp[1]+.05,tp[2]+math.sin(a)*.43) for a in np.linspace(0,2*pi,n+1)]; lib.path_tube(p,ring,.022,M.paint,seg=8)
    for a in(.5,1.57,2.64,3.67,4.71,5.76): c=(tp[0]+math.cos(a)*.43,tp[1]+.04,tp[2]+math.sin(a)*.43); lib.tube(p,c,(c[0],tp[1]-.12,c[2]),.016,M.paint)
    K.add("Hull",p); t=lib.Part("Turret"); lib.box(t,(tp[0],tp[1]+.08,tp[2]-.41),(.18,.05,.1),M.steel); lib.tube(t,(tp[0],tp[1]+.08,tp[2]-.41),(tp[0],tp[1]+.2,tp[2]-.41),.028,M.steel,seg=12); lib.hull(t,[(tp[0]+a,tp[1]+b,tp[2]-.41+c) for a in(-.055,.055) for b in(.17,.21) for c in(-.05,.05)],M.steel)
    K.add("Turret",t,tp); m2hb(K,"Gun_m2hb_50",(tp[0],tp[1]+.3,tp[2]-.41))
    K.g=dict(halftrack=True,wheels_z=[1.08,1.45,1.88,2.25],wheel_r=.15,wheel_y=.205,track_x=.73,track_w=.33,link_t=.05,pitch=.12,rollers=[],sprocket=[.78,.6,.25],idler=[2.56,.57,.25],front_x=.8,front_y=.497,front_z=-1.664,front_r=.497,horn="m3"); return K
def m3_inside(p,M,z0=.45,z1=2.75,y=1.0,x=.66):
    for s in(-1,1): bench(p,M,s*x,y+.36,z0,z1,.34)
    for s in(-1,1): seat(p,M,(s*.42,1.12,.05),.42)
    wheel_col(p,M,(-.42,1.5,-.3),.7,.21)
def m3_scout():
    K=Kit("m3_scout",US_OLIVE); M=K.M; S,drop,fw,gz,belt,nm=m3_src(K); rack=(S.dz>2.4)&(S.dx<.2)&(S.dy<.3); axle=(S.Z>.3)&(S.Y<.98)&(A(S.X)>.35)&(S.dz<2)&(S.hi[:,2]<1.02)
    o=S.take(~drop&~fw&~axle&~rack,"Hull",K,(0,0,0),20000,0); K.out["Hull"]=o; S.free()
    cut(o,lambda x,y,z:(y>1.80 and z>-.33 and z<.45) or (y>1.75 and z<-.2 and z>-.75 and abs(x)<1.0 and y>1.79)); verts(o,lambda x,y,z:(x*.97,y*.955 if y>.9 else y*.99,z*.965))
    tyre_from(K,"FrontWheel",.48,1.0,"tyrem3"); tyre_from(K,"Wheel",.48,1.0,"tyrem3"); p=lib.Part("x"); m3_inside(p,M,.5,2.5,.95,.62)
    ty=1.79; lo=[(-.92,ty,-.2),(-.92,ty,2.86),(-.84,ty,2.95),(.84,ty,2.95),(.92,ty,2.86),(.92,ty,-.2)]; lib.path_tube(p,lo,.024,M.paint,seg=8)
    for s in(-1,1):
        for z in(.3,1.1,1.9,2.6): lib.tube(p,(s*.92,ty,z),(s*.9,ty-.2,z),.016,M.paint)
        # steel wheel arch and box where the half-track carries its bogie
        arch(p,M,s*.6,s*1.0,[(.55,1.02),(.86,1.12),(1.04,1.32),(1.08,1.6),(1.04,1.9),(.86,2.1),(.55,2.2)],.03); lib.box(p,(s*.52,.86,1.6),(.05,.4,2.6),M.paint); crate(p,M,(s*.8,.78,.55),(.36,.34,.62))
        for z in(1.3,1.9): lib.hull(p,[(s*x,y,zz) for x in(.44,.5) for y,zz in((.62,z),(.55,z),(.48,1.606))],M.steel)
    lib.tube(p,(-.75,.48,1.606),(.75,.48,1.606),.06,M.steel,seg=14); lib.lathe(p,[(0,-.2),(.13,-.15),(.19,0),(.13,.15),(0,.2)],(0,.48,1.606),M.steel,seg=20)
    K.add("Hull",p); tp=(0,ty,-.2); K.tp=tp; t=lib.Part("Turret"); lib.box(t,(0,ty+.02,-.2),(.16,.09,.1),M.steel); lib.tube(t,(0,ty+.05,-.2),(0,ty+.16,-.2),.027,M.steel,seg=12); lib.path_tube(p,[],.01,M.paint) if 0 else None
    K.add("Turret",t,tp); q=lib.Part("y"); lib.path_tube(q,[(-.92,ty,-.2),(.92,ty,-.2)],.024,M.paint,seg=8); K.add("Hull",q); m2hb(K,"Gun_m2hb_50",(0,ty+.25,-.2))
    K.g=dict(wheeled=True,wheels_z=[-1.606,1.606],wheel_r=.48,wheel_y=.48,track_x=.79,track_w=.24); return K
# ------------------------------------------------------------ BA-10M, drawn from its dimensions
def ba10():
    K=Kit("ba10",GREEN); M=K.M; pa=M.paint; p=lib.Part("Hull"); t=.03; q=lambda *a,ins=(0,1,0):plate(p,a,t,pa,ins)
    # bonnet: armoured box narrowing forward, louvred front
    hood=[(-2.22,[(.36,.62),(.40,1.05),(.30,1.22)]),(-1.0,[(.47,.62),(.55,1.12),(.44,1.36)])]; sides(p,hood,t,pa,(0,.9,0))
    q((-.30,1.22,-2.22),(.30,1.22,-2.22),(.44,1.36,-1.0),(-.44,1.36,-1.0),ins=(0,.8,-1.6)); q((-.36,.62,-2.22),(.36,.62,-2.22),(.40,1.05,-2.22),(-.40,1.05,-2.22)); q((-.40,1.05,-2.22),(.40,1.05,-2.22),(.30,1.22,-2.22),(-.30,1.22,-2.22))
    for i in range(6): y=.70+i*.07; lib.hull(p,[(x,y+a,-2.22-b) for x in(-.3,.3) for a,b in((0,0),(.05,0),(.0,.04))],pa); lib.box(p,(0,y-.008,-2.232),(.58,.012,.02),M.black)
    for s in(-1,1): hatch(p,M,(s*.21,1.285+.008,-1.6),.36,.95,(0,1,-.115),2,.012); [lib.box(p,(s*(.487),.93,-1.75+i*.1),(.012,.22,.045),M.black) for i in range(5)]; [lib.hull(p,[(s*x,y,-1.75+i*.1+d) for x,d in((.478,.03),(.52,-.012)) for y in(.82,1.04)]+[(s*.478,y,-1.75+i*.1-.02) for y in(.82,1.04)],pa) for i in range(5)]
    # fighting compartment
    sec=[(-1.0,[(.62,.60),(.80,1.18),(.68,1.52)]),(-.86,[(.62,.60),(.83,1.18),(.66,1.72)]),(1.28,[(.62,.60),(.83,1.18),(.66,1.66)]),(2.18,[(.60,.72),(.72,1.12),(.60,1.24)])]; sides(p,sec,t,pa,(0,1.1,0))
    q((-.62,.60,-1.0),(.62,.60,-1.0),(.80,1.18,-1.0),(-.80,1.18,-1.0)); q((-.80,1.18,-1.0),(.80,1.18,-1.0),(.68,1.42,-1.0),(-.68,1.42,-1.0)); q((-.68,1.40,-1.0),(.68,1.40,-1.0),(.66,1.72,-.84),(-.66,1.72,-.84))
    q((-.66,1.72,-.86),(.66,1.72,-.86),(.66,1.66,1.28),(-.66,1.66,1.28),ins=(0,1,0)); q((-.66,1.66,1.28),(.66,1.66,1.28),(.60,1.24,2.18),(-.60,1.24,2.18),ins=(0,1,1)); q((-.60,1.24,2.18),(.60,1.24,2.18),(.72,1.12,2.18),(-.72,1.12,2.18)); q((-.72,1.12,2.18),(.72,1.12,2.18),(.60,.72,2.18),(-.60,.72,2.18)); q((-.62,.6,-2.2),(.62,.6,-2.2),(.62,.6,1.9),(-.62,.6,1.9))
    n=(0,.447,-.894); hatch(p,M,(-.33,1.56,-.925),.40,.26,n,2); visor(p,M,(-.33,1.57,-.945),.26,.1,n); dt_ball(p,M,(.33,1.54,-.93),(0,.1,-1)); hatch(p,M,(-.3,1.725,-.45),.5,.55,(0,1,.03),2)
    for s in(-1,1):
        N=(s*.95,.3,0); hatch(p,M,(s*.757,1.42,-.45),.5,.5,N,0); visor(p,M,(s*.735,1.53,-.45),.2,.09,N); lib.hull(p,[(s*x,y,-.45+d) for x,y in((.70,.72),(.716,.72),(.83,1.15),(.816,1.15)) for d in(-.27,.27)],pa); [lib.tube(p,(s*x,y,-.735),(s*x2,y2,-.735),.015,M.steel) for x,y,x2,y2 in((.70,.8,.73,.9),(.80,1.05,.83,1.15),(.79,1.3,.765,1.4))]
        hatch(p,M,(s*.762,1.40,.92),.34,.26,N,1); hatch(p,M,(s*.3,1.45+.01,1.73),.5,.62,(0,.906,.423),2); lib.box(p,(s*.32,.92,2.2),(.5,.3,.03),pa); lib.tube(p,(s*.09,.8,2.215),(s*.09,1.06,2.215),.012,M.steel)
        for a,b,k in(((.835,1.18,-.8),(.835,1.18,1.25),18),((.73,1.62,.0),(.73,1.62,1.2),10)): boltrow(p,(s*a[0],a[1]-.05,a[2]),(s*b[0],b[1]-.05,b[2]),k,pa,(s,-.3,0),.010)
        boltrow(p,(s*.40,1.02,-2.1),(s*.545,1.09,-1.05),9,pa,(s,0,0),.009)
        # sweeping front wings into the running board, long rear wing
        fz=-1.52; W=[(.50,-2.10),(.70,-2.06),(.86,-1.94),(.96,-1.74),(.98,-1.52),(.95,-1.28),(.84,-1.06),(.66,-.86),(.52,-.68),(.48,-.5),(.48,.05)]; arch(p,M,s*.60,s*1.02,W,.016); arch(p,M,s*.66,s*1.03,[(.55,.14),(.9,.24),(1.02,.42),(1.02,1.88),(.92,2.08),(.58,2.2)],.016)
        lib.hull(p,[(s*x,y,z) for x in(.42,.62) for y,z in((.94,-1.8),(.97,-1.3),(.62,-1.9),(.62,-1.0))],pa)
        # free-spinning spare wheel, kept low to roll over crests
        lib.lathe(p,[(0,-.075),(.22,-.075),(.25,-.1),(.37,-.095),(.405,-.05),(.405,.05),(.37,.095),(.25,.1),(.22,.06),(.09,.05),(.08,.09),(0,.09)] if s>0 else [(0,-.09),(.08,-.09),(.09,-.05),(.22,-.06),(.25,-.1),(.37,-.095),(.405,-.05),(.405,.05),(.37,.095),(.25,.1),(.22,.075),(0,.075)],(s*.86,.62,-.38),M.rubber,seg=30)
        lib.lathe(p,[(0,0),(.23,0),(.23,.02),(0,.02)] if s>0 else [(0,-.02),(.23,-.02),(.23,0),(0,0)],(s*(.86+.065),.62,-.38),pa,seg=26); lib.tube(p,(s*.6,.62,-.38),(s*.98,.62,-.38),.05,M.steel,seg=14)
        tl.headlight(p,M,(s*.62,1.12,-2.0),.095,.17); lib.tube(p,(s*.62,.9,-1.98),(s*.62,1.02,-1.98),.016,M.steel); tl.shackle(p,M,(s*.3,.62,-2.27)); lib.tube(p,(s*.42,.52,-2.2),(s*.42,.46,2.1),.05,M.steel,seg=8)
        crate(p,M,(s*.88,1.12,.6),(.2,.16,.5))
    # tracks for the rear wheels, rolled up on the wings
    for s in(-1,1): [lib.box(p,(s*.86,1.05+.035*(i%2),1.0+i*.085),(.26,.03,.075),M.track) for i in range(11)]
    lib.tube(p,(-.9,.44,-1.52),(.9,.44,-1.52),.045,M.steel,seg=12); [lib.tube(p,(-.85,.44,z),(.85,.44,z),.055,M.steel,seg=12) for z in(.68,1.62)]; lib.path_tube(p,[(.55,.6,-1.2),(.62,.5,-.2),(.62,.5,1.9),(.75,.5,2.25)],.035,M.steel); lib.box(p,(0,.66,-2.3),(.9,.1,.05),pa)
    K.add("Hull",p,None,30); tyre_from(K,"FrontWheel",.43,.9,"tyregaz"); tyre_from(K,"Wheel",.43,.9,"tyregaz",.24)
    tp=(0,1.665,.52); K.tp=tp; T=lib.Part("Turret"); x,y,z=tp
    lib.lathe_y(T,[(0,0),(.66,0),(.66,.035),(.62,.04),(.56,.50),(.53,.525),(0,.535)],tp,pa,seg=48); lib.lathe_y(T,[(.655,.03),(.67,.03),(.67,.0),(.655,0)],tp,M.steel,seg=48)
    plate(T,[(-.30,y+.06,z-.66),(.30,y+.06,z-.66),(.26,y+.44,z-.60),(-.26,y+.44,z-.60)],.12,pa,(0,y+.2,z)); lib.loft(T,[(z+.48,lib.section(0,y+.44,y+.08,.34,20,.55)),(z+.80,lib.section(0,y+.43,y+.12,.30,20,.55)),(z+.84,lib.section(0,y+.40,y+.15,.25,20,.55))],pa)
    for s in(-1,1): visor(T,M,(s*.602,y+.30,z-.12),.2,.08,(s*.98,.1,-.1)); lib.tube(T,(s*.6,y+.2,z-.12),(s*.63,y+.2,z-.12),.03,M.steel,seg=12); lib.path_tube(T,[(s*.56,y+.4,z+.1),(s*.64,y+.42,z+.12),(s*.62,y+.42,z+.36),(s*.52,y+.42,z+.36)],.012,M.steel)
    n=40; lib.path_tube(T,[(x+math.cos(a)*.6,y+.62,z+math.sin(a)*.6) for a in np.linspace(0,2*pi,n+1)],.012,M.steel,seg=6) if 0 else None
    boltrow(T,(-.27,y+.1,z-.655),(-.24,y+.42,z-.61),5,pa,(0,0,-1),.011); boltrow(T,(.27,y+.1,z-.655),(.24,y+.42,z-.61),5,pa,(0,0,-1),.011); lib.lathe_y(T,[(0,0),(.07,0),(.07,.08),(.05,.11),(0,.12)],(.28,y+.53,z-.2),pa,seg=16); lib.lathe_y(T,[(0,0),(.07,0),(.07,.08),(.05,.11),(0,.12)],(-.28,y+.53,z-.2),pa,seg=16)
    K.add("Turret",T,tp,34); h=lib.Part("Hatch"); lib.hull(h,[(sx*w,y+.535+e,z+d) for sx in(-1,1) for w,d in((.2,-.1),(.36,.02),(.36,.3),(.24,.46)) for e in(0,.022)],pa); lib.path_tube(h,[(-.08,y+.555,z+.35),(-.08,y+.59,z+.35),(.08,y+.59,z+.35),(.08,y+.555,z+.35)],.009,M.steel); lib.tube(h,(-.18,y+.555,z-.1),(.18,y+.555,z-.1),.017,M.steel); K.add("Hatch",h,(0,y+.55,z-.1))
    g=graft(K,"t26","Gun_20k",(0,y+.26,z-.62)); g.name="Gun_20k"; K.out["Gun_20k"]=g
    K.g=dict(wheeled=True,wheels_z=[-1.52,.68,1.62],wheel_r=.43,wheel_y=.43,track_x=.82,track_w=.22,cmd=[0,.55,.18],hatch_open=-1.85); K.C=dict(numhull=False); return K
