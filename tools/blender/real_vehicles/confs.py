import math
import numpy as np
A=np.abs
def g(y0,hw,z=(1.2,9),gx=0): return lambda X,Y,Z,dx,dy,dz:(Z<y0)&(A(X-gx)<hw)&(dx/2<hw)&(Y>z[0])&(Y<z[1])
CONF={
"pz2":dict(src="e237b893",fwd="+y",side="de",tur=(1.38,-1.3,.5,1.0),gun=g(-.9,.62,(1.5,1.8)),gunid="kwk30",tp=(0,1.38,-.35),gp=(-.25,1.63,-.93),gx=0),
"pz3":dict(src="154de167",fwd="+x",side="de",tur=(1.72,-1.5,1.35,1.05),gun=g(-1.21,.45,(1.8,2.3)),gunid="kwk38",tp=(0,1.7,-.15),gp=(0,2.0,-1.1),drop=[lambda X,Y,Z,dx,dy,dz:(dx>1.7)&(Z>1.2)&(Y>1.55)&(dz>1.0)&(dy<.4)]),
"pz4_h":dict(src="6bf5b357",fwd="+y",side="de",tur=(1.73,-1.8,1.7,1.3),gun=g(-.9,.45,(1.9,2.7)),gunid="kwk40",tp=(0,1.75,-.1),gp=(0,2.18,-1.0)),
"tiger1":dict(src="5dde7ae0",fwd="+y",side="de",inter=True,norollers=True,tur=(1.86,-1.5,2.3,1.3),gun=g(-1.2,.9,(1.95,2.6)),gunid="kwk36",tp=(0,1.88,0),gp=(0,2.26,-1.25)),
"panther":dict(src="f76129fb",fwd="+y",side="de",inter=True,norollers=True,tur=(1.9,-1.15,1.72,1.3),gun=g(-.86,.8,(2.0,2.65)),gunid="kwk42",tp=(0,1.9,.2),gp=(0,2.32,-.9)),
"stug3":dict(src="b89c60df",fwd="+x",side="de",gun=g(-1.0,.42,(1.15,1.75),.09),gunid="stuk40",addroll=[(.95,.76)],tp=(.09,1.2,-1.0),gp=(.09,1.38,-1.1)),
"t34":dict(src="1b931275",fwd="+y",side="su",cast=True,rubber=True,norollers=True,tur=(1.6,-1.5,.72,1.0),gun=g(-1.3,.4,(1.7,2.35)),gunid="f34",tp=(0,1.58,-.45),gp=(0,2.02,-1.3)),
"t34_85":dict(src="626f280c",fwd="+y",side="su",cast=True,norollers=True,tur=(1.52,-1.9,1.1,1.1),sink=.1,gun=g(-1.6,.42,(1.6,2.35)),gunid="ziss53",tris=dict(Wheel=2600,Hull=18000),tp=(0,1.52,-.4),gp=(0,1.96,-1.65)),
"su85":dict(src="2fb9d8a5",fwd="+y",side="su",norollers=True,gun=g(-1.6,.6,(1.0,2.05),.24),gunid="d5s",tp=(.26,1.5,-1.5),gp=(.26,1.55,-1.75)),
"kv1":dict(src="0b4b1d75",fwd="+y",side="su",cast=True,rubber=False,rrub=True,tur=(1.6,-1.6,1.5,1.05),sink=.17,gun=g(-1.3,.3,(1.7,2.35)),gunid="f32",tp=(0,1.6,-.3),gp=(0,2.13,-1.35)),
"kv2":dict(src="d6546fa3",fwd="+y",side="su",rubber=False,rrub=True,tur=(1.6,-1.6,1.7,1.05),sink=.22,gun=g(-1.45,.36,(2.0,2.75)),gunid="m10t_152",tp=(0,1.56,-.4),gp=(.04,2.45,-1.45)),
"su76":dict(src="0d66c3fa",fwd="+y",side="su",drive="front",gun=g(.1,.18,(1.3,1.9),-.19),gunid="zis3_spg",tp=(-.19,1.5,0),gp=(-.19,1.63,-.2)),
}
def noskirt(X,Y,Z,dx,dy,dz): return (A(X)-dx/2>1.44)&(Y>.4)
def noskirt_t(X,Y,Z,dx,dy,dz): return (Y>1.8)&(((A(X)>1.0)&(dx<.5))|((dx>2.2)&(dz>3)))
def rods(X,Y,Z,dx,dy,dz):
    import numpy as np; d=np.sort(np.stack([dx,dy,dz]),0); return (d[2]>.12)&(d[1]<.09)&(((Y>1.86)&(Y<2.7)&(A(X)>.3))|((Y>.9)&(A(X)>1.15)))|((A(X)-dx/2>1.3)&(Y>.95)&(d[2]<.7)&(d[1]<.2))
def nomg(X,Y,Z,dx,dy,dz): return (Y>2.72)|((Y>1.5)&(dy>.8)&(dx<.4))
def short_gun(G,out,M):
    """KwK 37 L/24"""
    lib=G["lib"]; g=out["Gun_kwk37"]; p=lib.Part("bar"); x,y,z=g.location; at=lambda d:(x,y,z-d)
    lib.tube(p,at(.42),at(.95),.105,M.paint,.095,seg=20); lib.tube(p,at(.95),at(1.62),.064,M.paint,.058,seg=20); lib.tube(p,at(1.58),at(1.62),.066,M.steel,seg=20); lib.tube(p,at(1.6),at(1.625),.0375,M.black,seg=16)
    G["merge"](out,"Gun_kwk37",p.finish(30.0,origin=tuple(g.location)))
CONF["pz4"]=dict(CONF["pz4_h"],W=2.88,gunid="kwk37",drop=[noskirt,noskirt_t,nomg,rods,lambda X,Y,Z,dx,dy,dz:(Z-dz/2<-2.5)&(Y>1.9)],post=short_gun,nolevel=True)
CONF["pz4_h"]["drop"]=[lambda X,Y,Z,dx,dy,dz:(Y>2.95)|((Y>1.5)&(dy>.8)&(dx<.4))]
CONF["ba64"]=dict(src="4140c251",fwd="+y",side="su",wheeled=True,W=1.5,max=400,tur=(1.5,-1.,1.,.6),gunid="dt29_turret",gun=g(-.2,.2,(1.5,2.2)),tp=(0,1.5,.18),gp=(0,1.7,-.1))
CONF["gaz67"]=dict(src="41d1668b",fwd="+y",side="su",wheeled=True,W=1.65,tp=(0,1.24,.12),gp=(0,1.3,0))
CONF["opel_blitz"]=dict(src="2db84191",fwd="+y",side="de",wheeled=True,W=2.05,tp=(0,2.2,0),gp=(0,2.2,0))

import bmesh,bpy,math
from mathutils import Matrix,Vector
def part(G,n="add"): return G["lib"].Part(n)
def add(G,out,name,p,ang=32.0,origin=None):
    """hand made geometry (game coordinates) joined to a part of the converted model"""
    at=tuple(out[name].location) if name in out else origin; G["merge"](out,name,p.finish(ang,origin=at))
def cutfaces(o,f):
    """delete the faces whose centre (game frame, absolute) is inside f"""
    bm=bmesh.new(); bm.from_mesh(o.data); L=o.location; d=[q for q in bm.faces if f(*(q.calc_center_median()+L))]; bmesh.ops.delete(bm,geom=d,context="FACES"); bm.to_mesh(o.data); bm.free(); print("   cut",len(d))
def knife(o,co,no):
    bm=bmesh.new(); bm.from_mesh(o.data); L=o.location; bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=Vector(co)-L,plane_no=no); bm.to_mesh(o.data); bm.free()
def plate(G,p,q,t,m,n=None):
    """armour plate: the polygon q (3+ points, one plane) with thickness t inwards"""
    a,b,c=[Vector(x) for x in q[:3]]; k=(b-a).cross(c-a).normalized()*t; G["lib"].hull(p,[tuple(x) for x in q]+[tuple(Vector(x)+k) for x in q],m)
def dt_gun(G,out,M):
    p=part(G); x,y,z=(0,1.72,-.24); l=G["lib"]; l.lathe(p,[(0,-.1),(.09,-.1),(.1,-.07),(.1,.07),(.09,.1),(0,.1)],(x,y,z),M.paint,seg=20); l.tube(p,(x,y,z),(x,y,z-.42),.028,M.steel,seg=14); l.tube(p,(x,y,z-.4),(x,y,z-.75),.013,M.steel,seg=12); l.tube(p,(x,y,z-.7),(x,y,z-.78),.019,M.steel,.026,seg=12)
    add(G,out,"Gun_dt29_turret",p,origin=(x,y,z))
CONF["ba64"].update(gun=lambda X,Y,Z,dx,dy,dz:(A(X-.07)<.13)&(Z>.12)&(Z<1.3)&(Y>1.64)&(dx<.25),tur=(1.5,.35,1.6,.7),core=.5,tp=(0,1.5,.92),gp=(.07,1.74,.6),nolevel=True)
def tarp(G,out,M):
    l=G["lib"]; p=part(G); H=out["Hull"]; import numpy as np; v=np.array([q.co[:] for q in H.data.vertices]); z1=v[:,2].max()-.1; z0=-.42; hw=1.06; y0=1.5
    def ring(z,s=0): return (z,[(x*(1-s*.02),y) for x,y in ([(-hw,y0),(-hw,2.05),(-hw*.97,2.35),(-hw*.8,2.62),(-hw*.45,2.76),(0,2.8),(hw*.45,2.76),(hw*.8,2.62),(hw*.97,2.35),(hw,2.05),(hw,y0)])])
    n=5; R=[]
    for i in range(n):
        a=z0+(z1-z0)*i/(n-1); R.append((a,ring(a)[1]))
        if i<n-1: b=a+(z1-z0)/(n-1)/2; R.append((b,[(x*.985,y-.035*(y>2.2)) for x,y in ring(b)[1]]))
    l.loft(p,R,M.canvas)
    for z in np.linspace(z0+.25,z1-.25,9): 
        for s in (-1,1): l.box(p,(s*(hw+.012),1.93,z),(.012,.1,.025),M.strap)
    add(G,out,"Hull",p,55.0)
CONF["opel_blitz"]["post"]=tarp
# --- ISU-152 and IS-2: one sculpted body, running gear of the KV drawing office (same steel wheels, scaled)
ISG=dict(wheels_z=[-1.92,-1.1,-.29,.52,1.41,2.14],wheel_r=.275,wheel_y=.275,front=(-2.93,.73,.29),back=(2.84,.62,.42),rollers=[(-1.56,.8,.17),(.08,.8,.17),(1.78,.8,.17)],scale=.925); ISG["from"]="kv1"
def isu_pre(ob):
    s=.07675; bm=bmesh.new(); bm.from_mesh(ob.data)
    geo=lambda: bm.verts[:]+bm.edges[:]+bm.faces[:]
    for x in (-14-.8/s,-14+.8/s): bmesh.ops.bisect_plane(bm,geom=geo(),plane_co=(x,0,0),plane_no=(1,0,0))
    bmesh.ops.bisect_plane(bm,geom=geo(),plane_co=(0,0,1.03/s),plane_no=(0,0,1))
    d=[]
    for f in bm.faces:
        c=f.calc_center_median(); x=(c.x+14)*s; z=c.z*s
        if x>1.62 or (abs(x)>.79 and z<1.025) or z<.24: d.append(f)
    bmesh.ops.delete(bm,geom=d,context="FACES"); bm.to_mesh(ob.data); bm.free()
def tub(G,p,M):
    """lower hull walls between the tracks (they went with the sculpted running gear)"""
    l=G["lib"]; l.hull(p,[(s*.8,y,z) for s in(-1,1) for y,z in((1.06,-2.7),(.8,-3.0),(.52,-2.75),(.4,-2.35),(.4,2.6),(.7,3.1),(1.06,3.0))],M.paint)
    for s in(-1,1):
        for z in ISG["wheels_z"]: l.hull(p,[(s*x,y,zz) for x in(.8,.97) for y,zz in((.62,z+.32),(.5,z+.42),(.2,z+.06),(.34,z-.06))],M.paint); l.tube(p,(s*.8,.56,z+.36),(s*1.02,.56,z+.36),.1,M.paint,seg=16)
def isu_split(G,out,M):
    H=out["Hull"]; front=lambda y: -(908+(2.18-y)*87.6-600)/150+.03
    v=[f for f in H.data.polygons]; L=H.location
    m=G["np"].array([(lambda c: (abs(c.x-.3)<.55 and c.y>1.1 and c.z<front(c.y)-.03))(f.center+L) for f in v])
    g=G["take"](H,m,"Gun_ml20s_152"); cutm=m; h2=G["take"](H,~m,"Hull2"); bpy.data.objects.remove(H); h2.name="Hull"; out["Hull"]=h2
    for q in g.data.vertices:
        if q.co.z<-6: q.co.z+=3.3
    G["shift"](g,(.3,1.72,-2.3)); out["Gun_ml20s_152"]=g; print("   gun faces",m.sum())
    p=part(G); tub(G,p,M); add(G,out,"Hull",p)
    for k in ("Hull","Gun_ml20s_152"): G["slim"](out[k],17000 if k=="Hull" else 2600)
CONF["isu152"]=dict(src="6038174e",fwd="+y",side="su",fix=(.07675,-14,2.48/.07675,0),gear=ISG,pre=isu_pre,post=isu_split,rubber=False,gunid="ml20s_152",tris=dict(Hull=60000),tp=(.3,1.6,-1.6),gp=(.3,1.72,-2.3))
def is2_build(G,out,M):
    l=G["lib"]; H=out["Hull"]; np=G["np"]; kn=lambda z:-1
    # the fighting compartment of the gun carriage goes, engine deck and lower hull stay
    knife(H,(0,1.04,0),(0,1,0)); knife(H,(0,0,.66),(0,0,1)); cutfaces(H,lambda x,y,z:(y>1.045 and z<.66 and not(abs(x)>1.3 and z>.3)))
    p=part(G); c=M.cast; pa=M.paint
    tub(G,p,M)
    # upper hull: cast stepped bow, sides sloped over the tracks, turret race
    D=1.62; zf,zb=-1.75,.58
    l.hull(p,[(s*1.42,1.05,z) for s in(-1,1) for z in(-1.1,zb)]+[(s*1.02,D,z) for s in(-1,1) for z in(-1.0,zb)]+[(s*.72,1.05,-1.95) for s in(-1,1)]+[(s*.62,D,-1.35) for s in(-1,1)],pa)
    l.hull(p,[(s*.8,.55,-3.02) for s in(-1,1)]+[(s*.8,.95,-3.12) for s in(-1,1)]+[(s*.8,1.12,-2.75) for s in(-1,1)]+[(s*.7,1.14,-1.9) for s in(-1,1)]+[(s*.8,.55,-1.9) for s in(-1,1)],c)
    l.hull(p,[(s*.66,1.1,-2.02) for s in(-1,1)]+[(s*.5,1.56,-1.72) for s in(-1,1)]+[(s*.6,1.56,-1.3) for s in(-1,1)]+[(s*.75,1.1,-1.3) for s in(-1,1)],c)
    l.box(p,(0,1.4,-1.84),(.42,.2,.09),pa,.6); l.box(p,(0,1.42,-1.9),(.26,.035,.05),M.black,.6)
    l.lathe_y(p,[(0,-.05),(1.0,-.05),(1.0,.03),(.95,.06),(0,.06)],(0,D,-.42),pa,seg=48)
    for s in(-1,1):
        l.tube(p,(s*.52,1.12,-2.78),(s*.52,1.2,-2.86),.05,M.steel,seg=12); l.path_tube(p,[(s*.55,.98,-3.1),(s*.55,.98,-3.24),(s*.4,.98,-3.24),(s*.4,.98,-3.1)],.03,M.steel)
        for z in(-1.0,-.1): l.tube(p,(s*1.18,1.62,z),(s*1.3,1.42,z),.014,M.steel,seg=8)
        l.box(p,(s*1.3,1.13,-1.5),(.24,.17,.62),pa)
    l.tube(p,(-.62,1.62,-1.15),(-.62,1.72,-1.15),.09,pa,seg=16)
    add(G,out,"Hull",p,30)
    # cast turret: long flat egg, widest a third back, bustle overhanging the engine deck
    ty=1.68; t=part(G,"Turret"); R=[]
    for z,hw,b,h,sq in((-1.52,.46,.12,.62,.55),(-1.42,.66,.08,.68,.5),(-1.15,.88,.03,.74,.42),(-.8,1.0,.0,.78,.36),(-.4,1.05,.0,.8,.34),(.1,1.03,.0,.81,.34),(.55,.95,.05,.8,.36),(.95,.84,.1,.77,.42),(1.2,.72,.16,.72,.5),(1.3,.55,.22,.66,.55)):
        R.append((z,l.section(0,ty+h,ty+b,hw,24,sq)))
    l.loft(t,R,c); x=-.42; z=.32; y=ty+.8
    l.lathe_y(t,[(0,-.2),(.36,-.2),(.36,.1),(.34,.14),(.33,.2),(.28,.22),(0,.22)],(x,y-.03,z),c,seg=32)
    for k in range(6): a=k*math.tau/6; l.box(t,(x+.35*math.sin(a),y+.09,z+.35*math.cos(a)),(.11,.05,.05) if k%3==0 else(.06,.05,.1),M.glass)
    l.lathe_y(t,[(0,0),(.25,0),(.25,.035),(0,.045)],(x,y+.19,z),pa,seg=28); l.box(t,(x,y+.22,z),(.46,.03,.05),M.steel)
    l.lathe_y(t,[(0,-.05),(.27,-.05),(.27,.04),(.24,.06),(0,.06)],(.42,y-.02,.05),pa,seg=28); l.box(t,(.42,y+.05,-.2),(.24,.04,.06),M.steel)
    l.lathe_y(t,[(0,-.05),(.1,-.05),(.1,.1),(.07,.15),(0,.16)],(.42,y-.02,-.55),pa,seg=20); l.box(t,(.42,y+.09,-.66),(.09,.05,.03),M.glass)
    l.lathe_y(t,[(0,-.1),(.2,-.1),(.2,.05),(.13,.12),(0,.13)],(.0,y-.03,.72),pa,seg=24)
    for s in(-1,1):
        l.path_tube(t,[(s*1.02,ty+.35,-.5),(s*1.13,ty+.4,-.45),(s*1.13,ty+.4,.35),(s*1.0,ty+.4,.42)],.016,M.steel); l.path_tube(t,[(s*.74,ty+.5,.98),(s*.86,ty+.5,1.12),(s*.6,ty+.5,1.36),(s*.45,ty+.5,1.28)],.016,M.steel); l.tube(t,(s*.7,ty+.76,-1.0),(s*.78,ty+.8,-1.0),.03,M.steel,seg=10)
    l.lathe_y(t,[(0,-.12),(.13,-.12),(.13,.0),(0,.02)],(-.42,ty+.45,1.32),c,seg=16); l.tube(t,(-.42,ty+.42,1.3),(-.42,ty+.42,1.62),.014,M.steel,seg=10)
    add(G,out,"Turret",t,42,(0,ty,-.42)); g=part(G,"Gun"); gy=ty+.4; q=lambda z:(0,gy,z)
    l.loft(g,[(-1.38,l.section(0,gy+.34,gy-.32,.56,16,.6)),(-1.62,l.section(0,gy+.33,gy-.31,.54,16,.6)),(-1.8,l.section(0,gy+.24,gy-.24,.42,16,.5)),(-1.9,l.section(0,gy+.19,gy-.19,.24,16,.2))],c)
    l.tube(g,q(-1.85),q(-2.35),.17,c,.155,seg=28); l.tube(g,q(-2.3),q(-5.55),.115,pa,.088,seg=28); l.tube(g,q(-3.3),q(-3.36),.122,pa,seg=28)
    for a,b,r0,r1 in((-5.5,-5.62,.1,.15),(-5.62,-5.7,.15,.15),(-5.7,-5.78,.1,.1),(-5.78,-5.86,.15,.15),(-5.86,-5.96,.15,.11)): l.tube(g,q(a),q(b),r0,pa,r1,seg=28)
    l.tube(g,q(-5.955),q(-5.97),.061,M.black,seg=20); l.tube(g,(.33,gy+.05,-1.75),(.33,gy+.05,-1.86),.03,M.black,seg=12)
    add(G,out,"Gun_d25t",g,32,(0,gy,-1.45))
CONF["is2"]=dict(CONF["isu152"],post=is2_build,gunid=None,cast=False,tp=(0,1.68,-.42),gp=(0,2.08,-1.45),tris=dict(Hull=24000))
# --- OT-34: the T-34 with the ATO-41 flame projector in the hull ball mount
def flame(G,out,M):
    l=G["lib"]; p=part(G); a=(.44,1.22,-2.12); l.tube(p,(.44,1.3,-1.8),(.44,1.24,-2.2),.12,M.cast,.1,seg=20); l.tube(p,(.44,1.245,-2.15),(.44,1.2,-2.62),.062,M.paint,.055,seg=18); l.tube(p,(.44,1.2,-2.6),(.44,1.192,-2.7),.075,M.steel,.07,seg=18); l.tube(p,(.44,1.192,-2.69),(.44,1.191,-2.705),.04,M.black,seg=14); add(G,out,"Hull",p)
CONF["ot34"]=dict(CONF["t34"],post=flame)
# --- vehicles on the Panzer IV and Panzer II chassis
def source_part(G,uid,pick,scale,move,rot=0):
    """pieces of another downloaded model, in game coordinates"""
    from vlib import comps,D; keep={o.name for o in bpy.data.objects}; bpy.ops.import_scene.gltf(filepath=D+"mdl/cand/%s/m.glb"%uid); np=G["np"]
    ms=[o for o in bpy.data.objects if o.name not in keep and o.type=="MESH"]; rest=[o for o in bpy.data.objects if o.name not in keep and o.type!="MESH"]
    for o in ms: m=o.matrix_world.copy(); o.data=o.data.copy(); o.parent=None; o.data.transform(m); o.matrix_world=Matrix()
    bpy.ops.object.select_all(action="DESELECT"); [o.select_set(True) for o in ms]; bpy.context.view_layer.objects.active=ms[0]; bpy.ops.object.join(); o=ms[0]
    for q in rest: bpy.data.objects.remove(q)
    if rot: o.data.transform(Matrix.Rotation(rot,4,"Z"))
    fc,lo,hi,n=comps(o.data); k=pick(lo,hi,n); r=G["take"](o,k[fc],"src"); bpy.data.objects.remove(o); s=scale
    r.data.transform(Matrix(((-s,0,0,move[0]),(0,0,s,move[1]),(0,s,0,move[2]),(0,0,0,1)))); r["game"]=1; me=r.data; me.materials.clear(); [me.materials.append(x) for x in G["MATS"]]; me.polygons.foreach_set("material_index",[0]*len(me.polygons))
    while me.uv_layers: me.uv_layers.remove(me.uv_layers[0])
    for a in list(me.attributes):
        if a.name=="src": me.attributes.remove(a)
    return r
def drop_turret(X,Y,Z,dx,dy,dz): return (Y>1.8)&(Z<1.75)&(Z>-9)|((Z<-2.5)&(Y>1.6))|((Y>1.5)&(dy>.8)&(dx<.4))
def wirbel(G,out,M):
    np=G["np"]; s=1.81; mv=(1.5,1.37,-.22)
    t=source_part(G,"0995d38d",lambda lo,hi,n:(n==4643),s,mv,math.pi/2); cutfaces(t,lambda x,y,z:(abs(x)<.4 and .55<z<1.33 and y>2.02)); G["merge"](out,"Turret",t); G["shift"](t,(0,1.75,-.05)) if False else None
    t.data.transform(Matrix.Translation(-Vector((0,1.75,-.05)))); t.location=(0,1.75,-.05)
    g=source_part(G,"0995d38d",lambda lo,hi,n:(n==776)|(n==789),s,mv,math.pi/2); g.data.transform(Matrix.Translation(-Vector((0,2.49,-.85))))
    import os,sys; sys.path.insert(0,os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","..")); from slim_flak import slim
    for k in g.data.vertices: k.co=Vector(slim(*k.co))  # the source has barrels as thick as an arm
    g.location=(0,2.49,-.85); g["game"]=1; out["Gun_flakvierling"]=g; g.name="Gun_flakvierling"
    for q in g.data.polygons: q.material_index=2
    l=G["lib"]; p=part(G)
    # gunner's seat and the four ammunition trays in place of the sculpted crewman
    l.box(p,(0,2.08,.78),(.4,.06,.36),M.canvas); l.box(p,(0,2.3,.97),(.38,.4,.06),M.canvas); l.tube(p,(0,1.8,.78),(0,2.06,.78),.05,M.steel)
    add(G,out,"Turret",p)
def casemate(X,Y,Z,dx,dy,dz): return ((Y>1.62)&(Z<1.75))|((Z<-2.5)&(Y>1.6))|((Y>1.5)&(dy>.8)&(dx<.4))
CONF["wirbelwind"]=dict(CONF["pz4"],gunid="flakvierling",levelrot=-.147,drop=CONF["pz4"]["drop"]+[drop_turret],post=wirbel,tp=(0,1.75,-.05),gp=(0,2.49,-.85)); CONF["wirbelwind"].pop("tur"); CONF["wirbelwind"].pop("gun")
def brumm(G,out,M):
    l=G["lib"]; p=part(G); pa=M.paint; y0,y1=1.12,2.5
    F=[(-.72,y1,-.95),(.72,y1,-.95),(1.3,y0+.2,-1.95),(1.18,y0,-2.1),(-1.18,y0,-2.1),(-1.3,y0+.2,-1.95)]
    l.hull(p,[(s*x,y,z) for s in(-1,1) for x,y,z in((1.18,y0,-2.12),(1.42,1.3,-1.86),(1.42,1.3,1.02),(1.3,y0,1.02),(1.05,y1-.04,-.98),(1.02,y1,-.94),(.98,y1,.78),(1.02,y1-.04,.84))],pa)
    pl=lambda x,t:(x,1.12+1.38*t,-2.14+1.17*t)
    for s in(-1,1):
        l.tube(p,pl(s*1.1,.05),pl(s*.98,.96),.012,M.cast,seg=6); l.box(p,(s*1.24,1.95,.2),(.03,.12,.2),pa); l.box(p,(s*1.255,1.95,.2),(.02,.03,.12),M.black)
        for z in(-.6,-.1,.4): l.lathe_y(p,[(0,0),(.05,0),(.045,.03),(0,.035)],(s*.8,y1,z),pa,seg=12)
    c=pl(-.62,.42); l.box(p,c,(.44,.24,.12),pa,.87); l.box(p,(c[0],c[1]+.05,c[2]-.07),(.3,.03,.03),M.black,.87)
    l.lathe_y(p,[(0,-.03),(.3,-.03),(.3,.05),(.27,.08),(0,.08)],(-.48,y1,.2),pa,seg=28); l.box(p,(-.48,y1+.09,.2),(.5,.03,.05),M.steel)
    for x,z,w,d in((.42,.1,.62,.5),(.42,-.5,.35,.3)): l.box(p,(x,y1+.015,z),(w,.035,d),pa); l.box(p,(x,y1+.04,z-d/2),(w*.7,.03,.05),M.steel)
    l.lathe_y(p,[(0,0),(.1,0),(.1,.1),(.06,.16),(0,.17)],(0,y1,-.15),pa,seg=18)
    l.box(p,(0,1.85,1.0),(1.1,.7,.05),pa); l.box(p,(0,1.85,1.03),(.7,.5,.04),pa)
    gc=(0,1.86,-1.5); l.lathe(p,[(0,-.01)],gc,pa) if False else None
    add(G,out,"Hull",p,30); g=part(G,"Gun"); d=Vector((0,-.05,-1)).normalized(); at=lambda t:tuple(Vector(gc)+d*t)
    l.loft(g,[(-1.42,l.section(0,2.3,1.42,.46,24,.12)),(-1.6,l.section(0,2.26,1.46,.44,24,.1)),(-1.76,l.section(0,2.16,1.56,.33,24,.05)),(-1.84,l.section(0,2.06,1.66,.22,24,0))],M.cast)
    l.tube(g,at(.28),at(.62),.21,pa,.18,seg=28); l.tube(g,at(.6),at(.95),.165,pa,.155,seg=28); l.tube(g,at(.93),at(1.5),.125,pa,.115,seg=28); l.tube(g,at(1.42),at(1.52),.13,M.steel,seg=28); l.tube(g,at(1.515),at(1.53),.075,M.black,seg=22)
    add(G,out,"Gun_stuh43_150",g,34,gc)
CONF["brummbar"]=dict(CONF["pz4_h"],gunid=None,drop=CONF["pz4_h"]["drop"]+[drop_turret],post=brumm,tp=(0,1.86,-1.5),gp=(0,1.86,-1.5)); [CONF["brummbar"].pop(k) for k in("tur","gun")]
def marder(G,out,M):
    np=G["np"]; l=G["lib"]; pa=M.paint; p=part(G)
    q=lambda *a,t=.02:plate(G,p,a,t,M.paint)
    # fighting compartment: low front plate, folded side shields running back to the engine deck
    for s in(-1,1):
        q((s*.98,1.32,-1.02),(s*1.06,2.02,-.62),(s*1.06,2.02,.62),(s*1.0,1.32,1.25)); q((s*.98,1.32,-1.02),(s*1.06,2.02,-.62),(s*.42,2.02,-.98),(s*.4,1.32,-1.4))
        l.tube(p,(s*1.06,2.02,-.62),(s*1.06,2.02,.62),.014,M.steel,seg=8)
        for z in(-.4,.0,.4): l.tube(p,(s*1.03,1.36,z),(s*1.075,1.98,z*.95),.012,M.steel,seg=6)
        l.box(p,(s*.72,1.48,.95),(.42,.3,.55),pa); [l.box(p,(s*.72,1.64,.95+d),(.4,.02,.03),M.steel) for d in(-.18,0,.18)]
    l.box(p,(0,1.34,.1),(1.95,.05,2.3),pa); l.box(p,(0,1.52,1.28),(1.9,.34,.03),pa); q((-.4,1.32,-1.4),(-.42,1.62,-1.25),(.42,1.62,-1.25),(.4,1.32,-1.4)); l.box(p,(0,1.42,-.75),(.5,.2,.7),pa)
    add(G,out,"Hull",p,30); s=2.85; g=source_part(G,"2c1247a6",lambda lo,hi,n:(np.abs((lo[:,0]+hi[:,0])/2-.8)<.2)&((lo[:,2]+hi[:,2])/2>.29)&(hi[:,1]<.5)&(hi[:,0]-lo[:,0]<.34)&(lo[:,2]>.18),s,(.8*s,.72,-.55),0)
    v=np.array([k.co[:] for k in g.data.vertices]); print("   PAK",v.min(0),v.max(0)); pv=(0,1.82,-.85); g.data.transform(Matrix.Translation(-Vector(pv))); g.location=pv; g.name="Gun_pak40_m"; out[g.name]=g
    m=part(G)
    for k in(-1,1): 
        a=[(k*.12,1.62,-1.32),(k*.12,2.2,-1.12),(k*.46,2.2,-1.0),(k*.46,1.62,-1.2)]; n_=plate(G,m,a,.012,pa); plate(G,m,[(x,y,z+.05) for x,y,z in a],.012,pa)
    l.box(m,(0,2.12,-1.13),(.26,.17,.02),pa); add(G,out,"Gun_pak40_m",m); G["slim"](out["Gun_pak40_m"],3600)
CONF["marder2"]=dict(CONF["pz2"],W=CONF["pz2"].get("W",2.22),gunid=None,drop=[lambda X,Y,Z,dx,dy,dz:(Y>1.36)|((dy>.7)&(dx<.4)&(Y>1.2))],post=marder,tp=(0,1.82,-.85),gp=(0,1.82,-.85)); [CONF["marder2"].pop(k) for k in("tur","gun")]
def zsu(G,out,M):
    l=G["lib"]; H=out["Hull"]; pa=M.paint; y0=1.2; knife(H,(0,y0,0),(0,1,0)); knife(H,(0,0,-.25),(0,0,1)); cutfaces(H,lambda x,y,z:y>y0+.002 and z>-.27); cutfaces(H,lambda x,y,z:y>1.3 and z>-1.0)
    p=part(G); zt=.72; D=1.42
    l.hull(p,[(s*1.22,1.14,z) for s in(-1,1) for z in(-.35,1.86)]+[(s*1.18,D,z) for s in(-1,1) for z in(-.22,1.78)],pa); l.hull(p,[(s*.75,1.18,-.9) for s in(-1,1)]+[(s*.75,D,-.25) for s in(-1,1)]+[(s*.75,1.18,-.2) for s in(-1,1)],pa)
    l.lathe_y(p,[(0,-.02),(.98,-.02),(.98,.05),(0,.05)],(0,D,zt),pa,seg=44)
    for s in(-1,1): 
        for z in(.0,.55,1.1): l.box(p,(s*1.24,1.27,z+.2),(.03,.2,.4),pa)
    add(G,out,"Hull",p,30); t=part(G,"Turret"); ty=D+.05
    pl=[(.42,-1.0),(.98,-.55),(1.06,.35),(.7,.98),(-.7,.98),(-1.06,.35),(-.98,-.55),(-.42,-1.0)]; low=[(x*.92,z*.92) for x,z in pl]; h=.78
    l.lathe_y(t,[(0,0),(1.0,0),(1.0,.04),(0,.05)],(0,ty,zt),pa,seg=40)
    for i in range(7):
        a,b=pl[i],pl[i+1]; c,d=low[i],low[i+1]; plate(G,t,[(b[0],ty+h,zt+b[1]),(a[0],ty+h,zt+a[1]),(c[0],ty,zt+c[1]),(d[0],ty,zt+d[1])],-.025,pa); l.tube(t,(a[0],ty+h,zt+a[1]),(b[0],ty+h,zt+b[1]),.018,pa,seg=8); l.tube(t,(a[0],ty+h,zt+a[1]),(c[0],ty,zt+c[1]),.014,M.cast,seg=6)
    plate(G,t,[(.39,ty+.34,zt-.95),(-.39,ty+.34,zt-.95),(-.39,ty,zt-.92),(.39,ty,zt-.92)],-.025,pa)
    for s in(-1,1): l.box(t,(s*.55,ty+.35,zt+.3),(.34,.05,.34),M.canvas); l.box(t,(s*.55,ty+.55,zt+.5),(.32,.36,.05),M.canvas); l.tube(t,(s*.55,ty,zt+.3),(s*.55,ty+.33,zt+.3),.04,M.steel); l.hull(t,[(s*x,y,z) for x in(.2,.26) for y,z in((ty,zt-.35),(ty,zt+.35),(ty+.62,zt-.1),(ty+.62,zt+.18))],pa)
    for x in(-.7,-.6,.6,.7): l.box(t,(x,ty+.3,zt+.82),(.07,.42,.12),M.steel)
    add(G,out,"Turret",t,32,(0,ty,zt)); g=part(G,"Gun"); gy=ty+.6; gz=zt+.02; q=lambda d,yy=0,x=0:(x,gy+yy,gz-d)
    l.box(g,q(-.1),(.24,.3,.95),pa); l.box(g,q(-.45,-.02),(.2,.24,.3),M.steel); l.box(g,q(.05,.26),(.09,.3,.28),M.steel); l.tube(g,(-.3,gy,gz),(.3,gy,gz),.07,M.steel,seg=16)
    l.tube(g,q(.35),q(.95),.085,pa,.075,seg=22); l.tube(g,q(.93),q(2.15),.038,M.steel,.032,seg=20); l.tube(g,q(2.1),q(2.42),.04,M.steel,.075,seg=22); l.tube(g,q(2.415),q(2.43),.06,M.black,seg=18)
    for k in range(9): l.tube(g,q(.38+k*.065),q(.4+k*.065),.092,M.steel,seg=20)
    for s in(-1,1): l.tube(g,q(-.1,.2,s*.2),q(.35,.2,s*.2),.02,M.steel); l.lathe(g,[(.13,-.008),(.14,0),(.13,.008)],(s*.2,gy+.22,gz-.36),M.steel,seg=22)
    add(G,out,"Gun_aa37_61k",g,32,(0,gy,gz))
CONF["zsu37"]=dict(CONF["su76"],gunid=None,post=zsu,tp=(0,1.47,.72),gp=(0,2.07,.74),drop=[lambda X,Y,Z,dx,dy,dz:(Y>1.3)&(Z>-2.4)&(dz*dy*dx<3)&(Z<2.1)]); CONF["zsu37"].pop("gun")

def hood(X,Y,Z,dx,dy,dz): return (A(X+.22)<.03)&(A(Y-1.05)<.04)&(A(Z+.8)<.06)&(dz>.6)
CONF["gaz67"].update(mirror=hood,drop=[lambda X,Y,Z,dx,dy,dz:(X>.02)&(Y>1.18)&(Z<-.5)&(Z>-1.32)&(dx<.6)])
def dp_mount(G,out,M):
    o=G["graft"]("gaz67","Gun_dp28_mount",G["MATS"]); [setattr(p,"material_index",2) for p in o.data.polygons]; o.name="Gun_dp28_mount"; out["Gun_dp28_mount"]=o; print("   dp",o.location)
    # butt and pistol grip for the gunner's hands
    l=G["lib"]; p=part(G); l.hull(p,[(x*s,y,z) for x,y,z in((.016,1.445,.16),(.016,1.385,.16),(.02,1.43,.50),(.02,1.31,.50)) for s in(-1,1)],M.wood); l.hull(p,[(x*s,y,z) for x,y,z in((.013,1.39,.15),(.013,1.39,.20),(.013,1.28,.19),(.013,1.28,.24)) for s in(-1,1)],M.wood); add(G,out,"Gun_dp28_mount",p)
    # the source model is empty inside: rear floor, seats, steering wheel
    p=part(G); l.box(p,(0,.46,1.03),(1.06,.03,.86),M.paint)
    for x,z,w in((-.33,.40,.42),(.33,.40,.42),(0,1.18,1.04)):
        y=.70 if z<1 else .78; l.box(p,(x,y,z),(w,.09,.40),M.canvas); l.box(p,(x,y+.24,z+.22),(w,.36,.07),M.canvas,-.2); l.box(p,(x,(y+.44)/2-.01,z),(w*.8,y-.50,.30),M.paint)
    c=(-.33,1.04,.03); t=.85; cs,sn=math.cos(t),math.sin(t); q=lambda a,r:(c[0]+math.cos(a)*r,c[1]+math.sin(a)*r*sn,c[2]-math.sin(a)*r*cs)
    l.path_tube(p,[q(i*math.pi/10,.18) for i in range(21)],.013,M.black,seg=6); l.tube(p,c,(c[0],c[1]-cs*.5,c[2]-sn*.5),.02,M.steel,seg=8); [l.tube(p,c,q(a,.18),.008,M.steel,seg=6) for a in(.5,math.pi-.5,math.pi*1.5)]
    add(G,out,"Hull",p)
CONF["gaz67"].update(post=dp_mount,gunid="dp28_mount",gp=(0,1.3,0),cw=.26)
for k,v in dict(pz2=(0,.59,.21),pz3=(.03,.93,.51),pz4=(0,.95,.6),pz4_h=(0,.95,.6),tiger1=(-.55,1.02,.54),panther=(-.31,.98,.55),t34=(-.3,.78,.5),ot34=(-.3,.78,.5),t34_85=(-.26,1.02,.42),kv1=(0,.85,.6),kv2=(.47,1.46,-.15),is2=(-.42,1.0,.74),stug3=(-.54,.62,1.0),brummbar=(-.48,.69,1.7),su85=(.28,.64,.72),isu152=(-.8,.8,.2),marder2=(.4,.2,.9),wirbelwind=(0,.75,.85)).items(): CONF[k]["cmd"]=list(v)
for k in("stug3","su85","su76","isu152"): CONF[k]["numhull"]=True
CONF["brummbar"].pop("skirt",None)  # its plates stay part of the hull

for k,v in dict(pz4_h=.95,panther=.95,wirbelwind=.95,brummbar=.95,tiger1=.8).items(): CONF[k]["camo"]=v
CONF["pz3"].update(regun=(-.55,.62),guns={"kwk36":(.52,.72,-.55)})
CONF["t34"]["guns"]={"l11":(.72,1.08,-.55)}
def screens(G,out,M):
    """KV-1E: 25-30 mm plates on big bolts, held off the hull and turret"""
    l=G["lib"]; p=part(G,"Var_screens"); pa=M.paint
    for s in(-1,1):
        q=[(s*.99,1.68,-1.1),(s*.99,1.68,.95),(s*.87,2.3,.8),(s*.87,2.3,-.95)]; plate(G,p,q if s>0 else q[::-1],-.035,pa)
        for z in(-.9,-.3,.3,.75):
            for y,x in((1.78,.975),(2.18,.9)): l.tube(p,(s*x,y,z),(s*(x+.055),y+.01,z),.035,M.steel,seg=10)
        l.box(p,(s*.9,.86,.1),(.04,.0+.3,4.2),pa)
    q=[(-.62,1.22,-2.72),(.62,1.22,-2.72),(.62,1.52,-2.3),(-.62,1.52,-2.3)]; plate(G,p,q,-.03,pa)
    for x in(-.5,0,.5): l.tube(p,(x,1.27,-2.66),(x,1.3,-2.72),.04,M.steel,seg=10)
    o=p.finish(30.0); G["merge"](out,"Var_screens",o)
CONF["kv1"].update(guns={"l11":(.9,1.1,-.4)},post=screens); CONF["marder2"]["openlid"]=CONF["wirbelwind"]["openlid"]=True

CONF["pz3"]["nolevel"]=True
for k in("t34","ot34","kv1","kv2","su85","t34_85","su76","stug3","tiger1","panther","pz2"): CONF[k]["nolevel"]=True

CONF["pz4_h"]["skirt"]=(1.625,.45,1.8,(-9,-1.72,-.69,.4,1.44,9))
CONF["panther"].update(skirt=(1.6,.8,1.5,(-9,-1.67,-.435,.8,2.04,9)),post=lambda G,out,M:G["nolinks"](G,out,M))

def su85_close(G,out,M):
    """the source has no corner plates beside the gun and an open roof: one whole front plate and a roof under them"""
    p=part(G,"close"); pa=M.paint
    plate(G,p,[(-1.265,1.15,-2.185),(1.265,1.15,-2.185),(.935,1.965,-1.137),(-.935,1.965,-1.137)],-.03,pa)
    plate(G,p,[(-.93,1.955,-1.13),(.93,1.955,-1.13),(.93,1.955,.24),(-.93,1.955,.24)],.02,pa)
    G["merge"](out,"Hull",p.finish(30.0))
CONF["su85"]["post"]=su85_close
