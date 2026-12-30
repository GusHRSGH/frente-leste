"""blender -b --factory-startup -P plane.py -- NAME OUTDIR : free aircraft model -> Body, Prop(2), Glass, Bomb, Rocket nodes on one skin"""
import bpy,sys,os,math
import numpy as np
name,OUT=sys.argv[-2:]; SRC=os.environ.get("REAL_SRC","../")+"mdl/cand/"
W="DefaultWhite"
P={
"ju87_stuka":dict(u="vdq9z1uu",main=[W+"_texture.png"],o=[W+"_guns.png",W+"_interior.png",W+"_metal.png"],prop=lambda a,b:b[0]<-4.88,drop=lambda a,b,c:1.62<abs(c[1])<2.75 and b[2]<-.36,bomb=[(0,-.95,-.98,.18,1.6)],pilot=[(-1.1,.55),(.35,.6)]),
"il2_sturmovik":dict(u="0d69084a",main=[W],o=[W+"_guns.png",W+"_interior.png"],prop=lambda a,b:b[0]<-5.2,drop=lambda a,b,c:(abs(c[1])>1.2 and b[2]<-.52 and c[0]<-1),rockets=[2.75,3.25,3.75,4.25],pilot=[(-1.55,.42),(.1,.42)]),
"la5":dict(u="618cea00",main=[W+"_texture.png"],o=[W,W+"_interior.png"],prop=lambda a,b:b[0]<-3.76,drop=lambda a,b,c:abs(c[1])>.95 and b[2]<-.27 and c[0]<-1.2 and abs(c[1])<2,engine=W,pilot=[(-.6,.35)]),
"i16":dict(u="k2h0Ip5s",main=[W+"_texture.png"],o=[W+"_interior.png"],prop=lambda a,b:b[0]<-2.655,drop=lambda a,b,c:abs(c[1])>.8 and b[2]<-.25 and c[0]<-.8 and abs(c[1])<1.9,pilot=[(.05,.3)]),
"he111":dict(u="a173584f",main=[W],o=[W+"_guns.png",W+"_interior.png"],prop=lambda a,b:b[0]<-7.55 and abs(a[1]+b[1])>2,drop=lambda a,b,c:1.8<abs(c[1])<3.4 and b[2]<-.53 and -5.6<c[0]<-3,pilot=[(-6.0,.55)]),
"bf109f":dict(u="e4891491",main=["BF_109_F2"],o=[],flip=1,scale=.01,prop=lambda a,b:b[0]<-3.36,drop=lambda a,b,c:-2.4<c[0]<-1.4 and b[2]<-.95 and abs(c[1])>.3,pilot=[(-.62,-.62)]),
}[name]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=SRC+P["u"]+"/m.glb")
tiles={m:(0,0,1.0) for m in P["main"]}
if P["o"]:
    for m in P["main"]: tiles[m]=(0,.25,.75)
    for i,m in enumerate(P["o"]): tiles[m]=(.75,1-.25*(i+1),.25)
STEEL=(.80,.45)  # a point inside the flat steel patch (third small tile); grey is the fourth
glass=("transparent","Glass","Transparent","Glass_Mat","transparentExt")
V,F,U,G=[],[],[],[]; nv=0
for o in bpy.data.objects:
    if o.type!="MESH": continue
    dg=bpy.context.evaluated_depsgraph_get(); mt=[m.name if m else "" for m in o.data.materials] or [""]; me=o.evaluated_get(dg).to_mesh(); me.calc_loop_triangles()
    p=np.empty(len(me.vertices)*3); me.vertices.foreach_get("co",p); p=p.reshape(-1,3); M=np.array(o.matrix_world); p=(p@M[:3,:3].T+M[:3,3])*P.get("scale",1)
    if P.get("flip"): p=p*[-1,-1,1]
    t=np.empty(len(me.loop_triangles)*3,int); me.loop_triangles.foreach_get("vertices",t); l=np.empty_like(t); me.loop_triangles.foreach_get("loops",l); mi=np.empty(len(me.loop_triangles),int); me.loop_triangles.foreach_get("material_index",mi)
    uv=np.zeros((len(me.loops),2)); 
    if me.uv_layers: me.uv_layers[0].data.foreach_get("uv",(q:=np.empty(len(me.loops)*2))); uv=q.reshape(-1,2)
    t=t.reshape(-1,3); T=uv[l].reshape(-1,3,2)
    for k,n in enumerate(mt):
        s=mi==k
        if n in glass: g=1
        elif n in tiles: g=0
        else: continue
        x=T[s].copy()
        if g==0:
            x-=np.floor(x.mean(1,keepdims=True)+1e-6); x=np.clip(x,.001,.999); a,b,c=tiles[n]; x=x*c+[a,b]
        eng=2 if n==P.get("engine") else 0
        F.append(t[s]+nv); U.append(x); G.append(np.full(s.sum(),g+eng))
    V.append(p); nv+=len(p)
V=np.concatenate(V); F=np.concatenate(F); U=np.concatenate(U); G=np.concatenate(G)
_,first,inv=np.unique((V*2500).round().astype(np.int64),axis=0,return_index=True,return_inverse=True); V=V[first]; F=inv.ravel()[F]
ok=(F[:,0]!=F[:,1])&(F[:,1]!=F[:,2])&(F[:,0]!=F[:,2]); F,U,G=F[ok],U[ok],G[ok]
r=np.arange(len(V)); E=np.concatenate([F[:,[0,1]],F[:,[1,2]]])
while True:
    q=r.copy(); np.minimum.at(q,E[:,0],r[E[:,1]]); np.minimum.at(q,E[:,1],r[E[:,0]]); q=q[q]
    if (q==r).all(): break
    r=q
C=r[F[:,0]]; lo=np.full((len(V),3),9e9); hi=-lo; np.minimum.at(lo,r,V); np.maximum.at(hi,r,V)
kind=np.zeros(len(F),int); dropped=0
for c in np.unique(C):
    a,b=lo[c],hi[c]
    if P["prop"](a,b) and (name not in("la5","i16") or (b-a)[1:].max()>.75): kind[C==c]=2 if name!="he111" or a[1]>0 else 3
    elif P["drop"](a,b,(a+b)/2): kind[C==c]=9; dropped+=1
kind[(G%2==1)&(kind==0)]=1
print("faces",len(F),"dropped parts",dropped,"prop",(kind==2).sum(),(kind==3).sum(),"glass",(kind==1).sum())
def turn(p): return np.stack([p[...,1],-p[...,0],p[...,2]],-1)  # nose to +y, which glTF writes as -z
mat=bpy.data.materials.new("skin"); gm=bpy.data.materials.new("glass")
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
def mesh(n,p,f,u,o=(0,0,0),m=mat,smooth=True,merge=True):
    w,i=np.unique(f,return_inverse=True); me=bpy.data.meshes.new(n); q=turn(p[w])-np.array(o); me.from_pydata(q.tolist(),[],i.reshape(-1,3).tolist())
    l=me.uv_layers.new(name="UVMap"); l.data.foreach_set("uv",np.asarray(u,float).reshape(-1)); me.materials.append(m); ob=bpy.data.objects.new(n,me); ob.location=o; bpy.context.scene.collection.objects.link(ob)
    me.validate(); me.polygons.foreach_set("use_smooth",np.full(len(me.polygons),smooth)); me.set_sharp_from_angle(angle=math.radians(38)); return ob
def lathe(prof,x0,y,z,n=12):  # prof: (along, radius) pointing to the nose
    pv,pf,pu=[],[],[]
    for a,rr in prof:
        for i in range(n): t=2*math.pi*i/n; pv.append((x0-a,y+rr*math.cos(t),z+rr*math.sin(t)))
    for j in range(len(prof)-1):
        for i in range(n): a,b=j*n+i,j*n+(i+1)%n; pf+=[(a,b,b+n),(a,b+n,a+n)]
    return np.array(pv),np.array(pf)
def patch(f,at): return np.tile(np.array([[0,0],[.01,0],[0,.01]])+at,(len(f),1,1))
eng=(G>=2)&(kind==0); body=(kind==0)&~eng
parts=[mesh("Body",V,F[body],U[body])]
if eng.any():
    e=mesh("Engine",V,F[eng],U[eng]); d=e.modifiers.new("d","DECIMATE"); d.ratio=min(1,3500/eng.sum()); bpy.context.view_layer.objects.active=e; e.select_set(True); bpy.ops.object.modifier_apply(modifier="d"); parts.append(e)
grey=(.80,.10) if P["o"] else (.02,.75); steel=(.80,.35) if P["o"] else (.10,.80)
for x,z in P["pilot"]:  # a head, a flying helmet and shoulders behind the glass
    for pr in ([(-.13,.0),(-.11,.07),(-.04,.115),(.04,.115),(.10,.08),(.13,0)],):
        pv,pf=lathe(pr,x,0,z+.12); parts.append(mesh("pl",pv,pf,patch(pf,steel)))
    pv,pf=lathe([(-.12,0),(-.11,.17),(0,.21),(.10,.15),(.12,0)],x+.05,0,z-.16); pv[:,1]*=1.15; parts.append(mesh("pl",pv,pf,patch(pf,steel)))
bpy.ops.object.select_all(action="DESELECT")
for o in parts: o.select_set(True)
bpy.context.view_layer.objects.active=parts[0]; bpy.ops.object.join(); parts[0].name="Body"
for k,n in((2,"Prop"),(3,"Prop2")):
    s=kind==k
    if not s.any(): continue
    w=V[np.unique(F[s])]; b=w[np.hypot(w[:,1]-w[:,1].mean(),w[:,2]-w[:,2].mean())>.0]
    # the hub: the point the tips are equally far from
    A=np.c_[2*b[:,1:],np.ones(len(b))]; c=np.array([w[:,1].mean(),w[:,2].mean()])
    for _ in range(40):
        rr=np.hypot(b[:,1]-c[0],b[:,2]-c[1]); tip=rr>np.quantile(rr,.965); an=np.arctan2(b[tip,2]-c[1],b[tip,1]-c[0]); 
        q=b[tip,1:]; g=np.linalg.lstsq(np.c_[2*q,np.ones(len(q))],(q**2).sum(1),rcond=None)[0][:2]; c=c*.5+g*.5
    R=np.hypot(w[:,1]-c[0],w[:,2]-c[1]).max(); hub=turn(np.array([w[:,0].mean(),c[0],c[1]])); print("hub",n,hub.round(3).tolist(),"radius",round(R,3)); mesh(n,V,F[s],U[s],hub)
g=kind==1
if g.any(): mesh("Glass",V,F[g],np.zeros((g.sum(),3,2)),m=gm)
for x,y,z,rr,ln in P.get("bomb",[]):
    pv,pf=lathe([(-ln/2,.02),(-ln*.30,rr*.55),(-ln*.12,rr),(ln*.18,rr),(ln*.36,rr*.72),(ln*.46,rr*.3),(ln/2,0)],0,0,0,14); pv=pv; fv=[];ff=[]
    for i in range(4):
        t=math.pi/4+i*math.pi/2; c,s_=math.cos(t),math.sin(t); b=len(fv)
        for a,q in((-ln*.5,.02),(-ln*.5,rr*1.25),(-ln*.30,rr*1.25),(-ln*.22,rr*.5)): fv.append((-a,q*c,q*s_))
        ff+=[(b,b+1,b+2),(b,b+2,b+3),(b+2,b+1,b),(b+3,b+2,b)]
    pf=np.concatenate([pf,np.array(ff)+len(pv)]); pv=np.concatenate([pv,np.array(fv)]); mesh("Bomb",pv,pf,patch(pf,grey),turn(np.array([x,y,z])))
for i,y in enumerate(P.get("rockets",[])):
    for s_ in(-1,1):
        yy=s_*y; at=np.median(np.sort(V[(abs(V[:,1]-yy)<.8)&(V[:,0]<.3)&(V[:,0]>-3.5)][:,2])[:12])
        pv,pf=lathe([(-.43,.03),(-.42,.041),(.22,.041),(.34,.03),(.43,0)],0,0,0,8); mesh(f"Rocket{i*2+(s_>0)}",pv,pf,patch(pf,steel),turn(np.array([-2.35,yy,at-.2])))
tot=0
for o in bpy.data.objects: o.data.calc_loop_triangles(); tot+=len(o.data.loop_triangles)
print("DONE",name,tot,[o.name for o in bpy.data.objects])
bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb",export_format="GLB",export_image_format="NONE",export_materials="PLACEHOLDER",export_yup=True,export_tangents=True,export_animations=False)
# a look at it with its skin
sc=bpy.context.scene; mat.use_nodes=True; nt=mat.node_tree; b=nt.nodes["Principled BSDF"]
for n,cs,inp in(("col","sRGB","Base Color"),("orm","Non-Color",None),("nrm","Non-Color",None)):
    t=nt.nodes.new("ShaderNodeTexImage"); t.image=bpy.data.images.load(os.path.abspath(f"{OUT}/{name}_{n}.webp")); t.image.colorspace_settings.name=cs
    if inp: nt.links.new(t.outputs[0],b.inputs[inp])
    elif n=="orm": s=nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(t.outputs[0],s.inputs[0]); nt.links.new(s.outputs[1],b.inputs["Roughness"])
    else: s=nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(t.outputs[0],s.inputs[1]); nt.links.new(s.outputs[0],b.inputs["Normal"])
gm.use_nodes=True; gb=gm.node_tree.nodes["Principled BSDF"]; gb.inputs["Alpha"].default_value=.3; gb.inputs["Roughness"].default_value=.05; gb.inputs["Base Color"].default_value=(.3,.4,.45,1); gm.surface_render_method="BLENDED"
sc.render.engine="BLENDER_EEVEE_NEXT"; sc.eevee.taa_render_samples=12; sc.render.resolution_x=860; sc.render.resolution_y=520; w=bpy.data.worlds.new("w"); sc.world=w; w.use_nodes=True; w.node_tree.nodes["Background"].inputs[0].default_value=(.55,.6,.66,1)
l=bpy.data.objects.new("s",bpy.data.lights.new("s","SUN")); l.data.energy=3; l.rotation_euler=(.6,.4,.4); sc.collection.objects.link(l); cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera=cam; cam.data.lens=60
from mathutils import Vector
R=np.abs(V).max()*2
for k,(az,el) in enumerate([(145,22),(-35,18),(150,-28)]):
    a,e=math.radians(az),math.radians(el); d=Vector((math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e))); cam.location=d*R*1.45; cam.rotation_euler=(-d).to_track_quat("-Z","Y").to_euler(); sc.render.filepath=f"{OUT}/p_{name}_{k}.png"; bpy.ops.render.render(write_still=True)
