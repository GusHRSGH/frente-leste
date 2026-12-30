"""Turns a free model of a real vehicle into the parts the game needs (Hull, Turret, Gun_x, Hatch, Wheel, Sprocket,
Idler, Roller, LinkA/B) at true scale, and paints it with tank_finish. Units: metres, game axes (y up, front -z)."""
import sys,os,json,math; H=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,H)
from vlib import *; import bmesh
R=os.path.abspath(H+"/../../..").replace("\\","/")+"/"; sys.path.append(R+"tools/blender"); import tank_lib as tl,lib,tank_finish
from axles import axles
from confs import CONF
V=json.load(open(os.environ.get("VEH",R+"data/vehicles.json"),encoding="utf-8"))
def take(ob,mask,name):
    me=ob.data.copy(); o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o)
    bm=bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table(); bmesh.ops.delete(bm,geom=[f for f,k in zip(bm.faces,mask) if not k],context="FACES"); bm.to_mesh(me); bm.free(); return o
def shift(o,p): o.data.transform(Matrix.Translation(-Vector(p))); o.location=p
def slim(o,target,small=0.0):
    bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=.0008)
    bmesh.ops.dissolve_degenerate(bm,edges=bm.edges,dist=.0005)
    bmesh.ops.dissolve_limit(bm,angle_limit=math.radians(2.5),verts=bm.verts,edges=bm.edges,delimit={"MATERIAL"})
    bmesh.ops.triangulate(bm,faces=bm.faces); bm.to_mesh(o.data); n0=len(bm.faces); bm.free(); n=n0
    for k in range(3):
        n=len(o.data.polygons)
        if n<=target*1.05: break
        m=o.modifiers.new("d","DECIMATE"); m.ratio=target/n; m.use_collapse_triangulate=True
        bpy.context.view_layer.objects.active=o; bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.ops.object.modifier_apply(modifier="d")
    print("  ",o.name,n0,"->",len(o.data.polygons),flush=True)
def finish_part(o):
    for p in o.data.polygons: p.use_smooth=True
    if o.data.has_custom_normals: bpy.context.view_layer.objects.active=o; bpy.ops.mesh.customdata_custom_splitnormals_clear()
    for a in ("sharp_edge","sharp_face"):
        if a in o.data.attributes: o.data.attributes.remove(o.data.attributes[a])
    m=o.modifiers.new("e","EDGE_SPLIT"); m.split_angle=math.radians(34)
def go(vid):
    C=CONF[vid]; v=V[C.get("def",vid)]; g=dict(v["gear"]); W=C.get("W",2*g["track_x"]+g["track_w"])
    ob,names=load(C["src"]); f=C["fwd"]
    rot={"+x":Matrix.Rotation(math.pi/2,4,"Z"),"-y":Matrix.Rotation(math.pi,4,"Z"),"+y":Matrix()}.get(f) or Matrix.Rotation(math.radians(float(f)),4,"Z")
    ob.data.transform(rot)
    if "pre" in C: C["pre"](ob)
    fc,lo,hi,n=comps(ob.data)
    keep=np.ones(len(n),bool)
    if C.get("max"): keep&=(np.ptp(np.stack([lo,hi]),0).max(1)<C["max"])
    lo0,hi0=lo.copy(),hi.copy(); F=C.get("fix"); s,off,cl=(F[0],np.array([F[1],0,F[3]]),[]) if F else axles(lo[keep],hi[keep],W)[:3]
    lo=(lo-off)*s; hi=(hi-off)*s; big=[c for c in cl if c[1]>C.get("rmin",.2) and c[0][1]-c[1]<.16 and not(c[4]-c[3]>.55 and c[1]<.2)]
    if "road" in C: big=[c for c in cl if any(abs(c[0][0]-y)<.1 for y in C["road"]) and c[0][1]-c[1]<.16 and c[1]>.2]
    if F: K=C["gear"]; mk=lambda q:[np.array(q[:2],float),q[2],2,0,0]; big=[mk((z,K["wheel_y"],K["wheel_r"])) for z in K["wheels_z"]]; big.sort(key=lambda c:c[0][0])
    r=np.median([c[1] for c in big]); big=[c for c in big if abs(c[1]-r)<.05]; big.sort(key=lambda c:c[0][0])
    y0=F[2]*s if F else (big[0][0][0]+big[-1][0][0])/2; lo[:,1]-=y0; hi[:,1]-=y0
    for c in cl: c[0][0]-=y0
    if F: cl=[mk(K[k]) for k in ("front","back")]+[mk(q) for q in K["rollers"]]; C=dict(C,front=K["front"],back=K["back"])
    T=Matrix(((-s,0,0,0),(0,0,s,0),(0,s,0,0),(0,0,0,1)))@Matrix.Translation(-Vector((off[0],off[1]+y0/s,off[2])))
    ob.data.transform(T)   # game axes: X=-x, Y=z, Z=y
    c0=(lo+hi)/2; X,Y,Z=-c0[:,0],c0[:,2],c0[:,1]; dx=hi[:,0]-lo[:,0]; dz=hi[:,1]-lo[:,1]; dy=hi[:,2]-lo[:,2]
    wy=np.mean([c[0][1] for c in big]); zs=[float(c[0][0]) for c in big]; print("@",vid,"scale %.4f wheels"%s,np.round(zs,2),"r %.3f y %.3f"%(r,wy))
    wh=C.get("wheeled",False)
    if wh: big=[big[0],big[-1]]; zs=[float(c[0][0]) for c in big]; cl_=cl; cl=cl+[big[0]]
    ends=big if wh else [c for c in cl if (c[0][0]<zs[0]-.25 or c[0][0]>zs[-1]+.25) and c[1]>.17 and c[0][1]>wy+.02 and c[0][1]<wy+.75]
    fr,bk=(big[0],big[1]) if wh else (max([c for c in ends if c[0][0]<0],key=lambda c:c[1]*(c[2]+1)),max([c for c in ends if c[0][0]>0],key=lambda c:c[1]*(c[2]+1)))
    if "front" in C: fr=min(cl,key=lambda c:np.hypot(c[0][0]-C["front"][0],c[0][1]-C["front"][1]))
    if "back" in C: bk=min(cl,key=lambda c:np.hypot(c[0][0]-C["back"][0],c[0][1]-C["back"][1]))
    rl=[] if C.get("norollers") or wh else [c for c in cl if c[0][1]>wy+r*.9 and zs[0]-.3<c[0][0]<zs[-1]+.3 and .06<c[1]<.24 and c[0][1]<max(fr[0][1],bk[0][1])+.45 and c[4]>C.get("rollx",.9)]
    rl=[c for c in rl if not any(d is not c and abs(d[0][0]-c[0][0])<.2 and d[1]>c[1] for d in rl)]
    if rl: rm=max(c[1] for c in rl); rl=[c for c in rl if c[1]>.75*rm and c[0][1]>wy+r*1.2]
    if "rollers" in C: rl=[min(cl,key=lambda c:np.hypot(c[0][0]-z,c[0][1]-C["rollers"][1])) for z in C["rollers"][0]]
    if F: rl=[mk(q) for q in K["rollers"]]
    rl+=[[np.array(q[:2],float),rl[0][1],1,0,0] for q in C.get("addroll",[])]
    print("   front",fr[0].round(2),round(fr[1],2),"back",bk[0].round(2),round(bk[1],2),"rollers",[(c[0].round(2).tolist(),round(c[1],2)) for c in rl])
    lt=float(np.clip(wy-r,.035,.085)); tx=C.get("tx",g["track_x"]); tw=g["track_w"]
    label=np.full(len(n),"Hull",object); label[~keep]="x"
    inner=tx-tw/2-.14
    allc=[("Wheel",c) for c in big]+([] if wh else [("Front",fr),("Back",bk)])+[("Roller",c) for c in rl]
    own=np.full(len(n),-1)
    for i in ([] if F else range(len(n))):
        if label[i]=="x" or abs(X[i])<inner-.05: continue
        for k,(nm,c) in enumerate(allc):
            far=np.hypot(max(abs(lo[i,1]-c[0][0]),abs(hi[i,1]-c[0][0])),max(abs(lo[i,2]-c[0][1]),abs(hi[i,2]-c[0][1])))
            if far<c[1]*1.45 and np.hypot(Z[i]-c[0][0],Y[i]-c[0][1])<c[1]*.9 and max(dz[i],dy[i])<c[1]*2.12 and abs(X[i])>c[3]-.06:
                if own[i]<0 or c[1]<allc[own[i]][1][1]: own[i]=k
    label[own>=0]="gear"
    # the belt: everything in the strip that hugs the outline of the wheels
    from mathutils.geometry import convex_hull_2d
    pts=[(c[0][0]+math.cos(a)*c[1],c[0][1]+math.sin(a)*c[1]) for nm,c in allc for a in np.linspace(0,2*math.pi,40,endpoint=False)]
    hp=np.array([pts[i] for i in convex_hull_2d([Vector(p) for p in pts])])
    me=ob.data; vv,ls,ltot,lv,fi=arr(me); cfi=fc[fi]
    P=vv[lv][:,[2,1]]; a=hp; b=np.roll(hp,-1,0); best=np.full(len(P),1e9); ins=np.ones(len(P),bool)
    for p0,p1 in zip(a,b):
        e=p1-p0; L=np.hypot(*e); 
        if L<1e-6: continue
        w=P-p0; t=np.clip((w@e)/L**2,0,1); best=np.minimum(best,np.hypot(*(w-t[:,None]*e).T)); ins&=(e[0]*w[:,1]-e[1]*w[:,0])>=0
    sd=np.where(ins,-best,best); up=C.get("belt",(.13,.11)); near=((sd>-up[0]-.0)&(sd<up[1])).astype(float)
    fr_near=np.bincount(cfi,near,len(n))/np.maximum(1,np.bincount(cfi,minlength=len(n)))
    strip=(not wh)&(np.abs(X)>inner)&(-hi[:,0]*0+np.abs(X)+dx/2<tx+tw/2+.12)&(np.abs(X)-dx/2>inner-.06)&(dx<tw+.25)
    tr=strip&(fr_near>.8)&(own<0)&keep; label[tr]="x"
    big3=np.maximum(np.maximum(dx,dy),dz); cs=np.bincount(cfi,sd,len(n))/np.maximum(1,np.bincount(cfi,minlength=len(n)))
    loose=strip&(own<0)&(((big3<.24)&(cs>-.3)&(cs<.3))|((big3<.75)&(cs>-.12)&(cs<.34)&(Y<max(fr[0][1],bk[0][1]))&((Z<zs[0]-.1)|(Z>zs[-1]+.1)))); label[loose]="x"
    for q in C.get("drop",[]): label[q(X,Y,Z,dx,dy,dz)]="x"
    label[(np.maximum(np.maximum(dx,dy),dz)<C.get("tiny",.014))&(label!="gear")]="x"
    if "tur" in C:
        rz,z0,z1,hw=C["tur"]; t=(label=="Hull")&(Y>rz)&(lo[:,2]>rz-C.get("sink",.12))&(Z<z1)&(Z>z0-6*(np.abs(X-C.get("gx",0))<.45))&(abs(X)<hw); t&=~((hi[:,2]<rz+C.get("deck",.17))&(np.hypot(X-C["tp"][0],Z-C["tp"][2])>C.get("core",.72))); label[t]="Turret"
    if "gun" in C: label[C["gun"](X,Y,Z,dx,dy,dz)&(label!="x")&(label!="gear")]="Gun"
    if "hatch" in C: label[C["hatch"](X,Y,Z,dx,dy,dz)&(label=="Turret")]="Hatch"
    lf=label[fc]; of=own[fc]; keepmat=[m.name if m else "" for m in me.materials]
    M=tl.Mats((.185,.145,.068) if C.get("camo") else tl.GERMAN_GREY if C["side"]=="de" else tl.SOVIET_4BO,1)
    if C.get("camo"): M.paint["camo"]=M.cast["camo"]=float(C["camo"])
    mats=globals()["MATS"]=[M.paint,M.cast,M.steel,M.track,M.rubber,M.black,M.glass,M.wood]
    def mat(nm):
        q=nm.lower()
        for keys,i in ((("wood",),7),(("glass","optic"),6),(("rubber","tire","tyre","guma"),4),(("track",),3)):
            if any(k in q for k in keys): return i
        return C.get("mats",{}).get(nm.split(".")[0],0)
    mm=[mat(x) for x in keepmat]; mi=np.empty(len(me.polygons),np.int32); me.polygons.foreach_get("material_index",mi); mi=np.array(mm or [0])[np.minimum(mi,max(0,len(mm)-1))]
    for o in list(me.attributes):
        if o.name=="src": me.attributes.remove(o)
    out={}; tgt=dict(Hull=17000,Turret=8000,Gun=2600,Hatch=900,Wheel=1500,WheelB=1500,Sprocket=1700,Idler=1500,Roller=420,FrontWheel=1500); tgt.update(C.get("tris",{}))
    def make(nm,mask,at=(0,0,0)):
        if not mask.any(): print("   !! empty",nm); return None
        o=take(ob,mask,nm); m2=mi[mask]; o.data.materials.clear(); [o.data.materials.append(x) for x in mats]
        while o.data.uv_layers: o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.polygons.foreach_set("material_index",m2.astype(np.int32)); shift(o,at); out[nm]=o; slim(o,tgt[nm.split("_")[0]]); return o
    def disc(nm,c,k,tyre,x):
        side=(X[fc]*C.get("wside",1)>0)
        o=make(nm,(of==k)&side,(C.get("wside",1)*x,c[0][1],c[0][0]))
        if o is None: return
        if C.get("wside",1)<0: o.data.transform(Matrix.Rotation(math.pi,4,"Y"))
        o.location=(0,0,0); R0=c[1]
        for p in (o.data.polygons):
            q=np.array([o.data.vertices[i].co[:] for i in p.vertices]); rr=np.hypot(q[:,1],q[:,2]).min()
            if tyre and rr>R0*(1-C.get("tyre",.15)): p.material_index=4
            elif not tyre and rr>R0*.86: p.material_index=2
    mid=len(big)//2; rub=C.get("rubber",True)
    if F:
        with bpy.data.libraries.load(f"{H}/{K['from']}.blend") as (a_,b_): b_.objects=[q for q in ("Wheel","WheelB","Sprocket","Idler","Roller") if q in a_.objects]
        for o in b_.objects:
            bpy.context.scene.collection.objects.link(o); o.name=o.name.split(".")[0]; o.location=(0,0,0); o.hide_render=False; k=K["scale"]; o.data.transform(Matrix.Scale(k,4)); out[o.name]=o
            for m_ in range(len(o.data.materials)): o.data.materials[m_]=mats[m_]
    elif wh: disc("FrontWheel",big[0],0,True,tx); disc("Wheel",big[1],1,True,tx)
    else: disc("Wheel",big[mid-mid%2],mid-mid%2,rub,tx)
    if C.get("inter"): disc("WheelB",big[mid-mid%2+1],mid-mid%2+1,rub,tx)
    if not wh and not F:
      drive=C.get("drive","front" if C["side"]=="de" else "back")
      disc("Sprocket",fr if drive=="front" else bk,len(big)+(0 if drive=="front" else 1),False,tx); disc("Idler",bk if drive=="front" else fr,len(big)+(1 if drive=="front" else 0),False,tx)
    if rl and not F: disc("Roller",rl[0],len(big)+2,C.get("rrub",True),tx)
    tp=C["tp"]; gp=C["gp"]
    make("Hull",lf=="Hull")
    if (lf=="Turret").any(): make("Turret",lf=="Turret",tp)
    if C.get("gunid"): make("Gun_"+C["gunid"],lf=="Gun",gp)
    if (lf=="Hatch").any(): make("Hatch",lf=="Hatch",C["hp"])
    if C.get("cast"):
        for nm in out:
            if nm=="Turret" or nm.startswith("Gun") or nm=="Hatch": 
                for p in out[nm].data.polygons: p.material_index=1 if p.material_index==0 else p.material_index
    if "mirror" in C:
        mir=take(ob,C["mirror"](X,Y,Z,dx,dy,dz)[fc],"mir"); mir.data.materials.clear(); [mir.data.materials.append(x) for x in mats]; mir.data.polygons.foreach_set("material_index",[0]*len(mir.data.polygons))
        while mir.data.uv_layers: mir.data.uv_layers.remove(mir.data.uv_layers[0])
    bpy.data.objects.remove(ob)
    G=None
    if "mirror" in C: mir["game"]=1; mir.data.transform(Matrix.Scale(-1,4,(1,0,0))); mir.data.flip_normals(); merge(out,"Hull",mir)
    if "post" in C: C["post"](globals(),out,M)
    if G is None: G=out.get("Gun_"+str(C.get("gunid")))
    if "levelrot" in C: out["Gun_"+C["gunid"]].data.transform(Matrix.Rotation(C["levelrot"],4,"X"))
    G=out.get("Gun_"+str(C.get("gunid")))
    if G and (F is None) and ("gun" in C or C.get("level")) and not C.get("nolevel"):
        q=np.array([v_.co[:] for v_ in G.data.vertices]); b0=[(z,(q[k,1].min()+q[k,1].max())/2) for z in np.linspace(q[:,2].min()+.03,q[:,2].min()*.45,12) for k in [np.abs(q[:,2]-z)<.06] if k.sum()>7]
        if len(b0)>2:
            sl=np.polyfit(*np.array(b0).T,1)[0]; print("   barrel slope %.3f"%sl)
            if .01<abs(sl)<.2: G.data.transform(Matrix.Rotation(math.atan(sl),4,"X"))
    er=lambda c:[round(float(c[0][0]),3),round(float(c[0][1]),3),round(float(c[1]),3)]
    g.update(wheels_z=[round(z,3) for z in zs],wheel_r=round(float(r),3),wheel_y=round(float(r)+lt,3),track_x=tx,link_t=round(lt,3),rollers=[er(c) for c in rl])
    if wh: g.update(rollers=[]); [g.pop(k,None) for k in ("sprocket","idler","links")]; g["wheel_y"]=round(float(r),3); lt=0
    if not wh:
      drive=C.get("drive","front" if C["side"]=="de" else "back"); sp,idl=(fr,bk) if drive=="front" else (bk,fr)
      g["sprocket"]=er(sp); g["idler"]=er(idl); g["links"]=tl_links(g)
    # other guns for the variants: same mantlet, another length and calibre
    for gn,(kz,kr,z0) in C.get("guns",{}).items():
        a=out["Gun_"+C["gunid"]]; o=a.copy(); o.data=a.data.copy(); o.name="Gun_"+gn; bpy.context.scene.collection.objects.link(o)
        for q in o.data.vertices:
            if q.co.z<z0: q.co.z=z0+(q.co.z-z0)*kz; f_=1+(kr-1)*min(1,(z0-q.co.z)/.3); ax=C.get("axis",0.0); q.co.x*=f_; q.co.y=ax+(q.co.y-ax)*f_
        out[o.name]=o
    if C.get("regun"):
        for q in out["Gun_"+C["gunid"]].data.vertices:
            z0,kz=C["regun"]
            if q.co.z<z0: q.co.z=z0+(q.co.z-z0)*kz
    if "cmd" in C:
        # a lid over the hatch, hinged behind, on whatever the ray finds there
        from mathutils.bvhtree import BVHTree
        T=out.get("Turret",out["Hull"]); bt=BVHTree.FromPolygons([tuple(v.co+T.location) for v in T.data.vertices],[tuple(p.vertices) for p in T.data.polygons]); c0=C["cmd"]; q=None
        x0,z0=c0[0]+tp[0],c0[2]+tp[2]; hs=[bt.ray_cast(Vector((x0+dx_,9,z0+dz_)),Vector((0,-1,0)))[0] for dx_,dz_ in((0,0),(.12,0),(-.12,0),(0,.12),(0,-.12))]; y0_=max(h_.y for h_ in hs if h_) if any(hs) else c0[1]+tp[1]
        p=lib.Part("Hatch"); R_=C.get("lid",.23); at=(x0,y0_,z0)
        lib.lathe_y(p,[(0,-.01),(R_,-.01),(R_,.018),(R_-.02,.028),(0,.03)],at,M.paint,seg=26); lib.box(p,(x0,y0_+.045,z0-R_*.45),(.13,.02,.025),M.steel); lib.tube(p,(x0-.09,y0_+.01,z0+R_+.01),(x0+.09,y0_+.01,z0+R_+.01),.02,M.steel,seg=10)
        if not C.get("openlid"): merge(out,"Hatch",p.finish(35.0,origin=(x0,y0_+.01,z0+R_+.01)))
        C=dict(C,cmd=[round(c0[0],3),round(y0_-tp[1],3),round(c0[2],3)])
    marks=measure(out,C,g,tp)
    if "skirt" in C: skirts(out,*C["skirt"])
    for o in out.values(): finish_part(o)
    if "draft" not in sys.argv:
        for o in out.values(): o.data.transform(TOGAME.inverted()); o.location=TOGAME.inverted()@o.location
    if not wh: tl.links(M,g,g.get("horn","alt"))
    hu=out["Hull"]; vs=np.array([q.co[:] for q in hu.data.vertices]); 
    rep=dict(gear={k:g[k] for k in("wheeled","wheels_z","wheel_r","wheel_y","track_x","track_w","link_t","rollers","sprocket","idler","links") if k in g},turret=list(tp),hull=[vs.min(0).round(3).tolist(),vs.max(0).round(3).tolist()])
    if C.get("gunid"): gv=np.array([q.co[:] for q in out["Gun_"+C["gunid"]].data.vertices]); rep["muzzle"]=round(float(-(gv[:,2].min()+gp[2]-tp[2])),3)
    if "Turret" in out: tv=np.array([q.co[:] for q in out["Turret"].data.vertices]); rep["tbox"]=[tv.min(0).round(3).tolist(),tv.max(0).round(3).tolist()]
    rep.update(marks); print("   marks",marks)
    json.dump(rep,open(f"{H}/{vid}.json","w")); print("   hull",rep["hull"],"muzzle",rep.get("muzzle")); return out
def pick(ob,keep):
    """the faces for which keep(centre) holds become an object of their own"""
    n=ob.copy(); n.data=ob.data.copy(); bpy.context.scene.collection.objects.link(n)
    for o,want in((n,True),(ob,False)):
        b=bmesh.new(); b.from_mesh(o.data); bmesh.ops.delete(b,geom=[f for f in b.faces if bool(keep(f.calc_center_median()))!=want],context="FACES"); b.to_mesh(o.data); b.free()
    return n
def skirts(out,x,y0,y1,zs):
    """side plates come off one by one: each is a part with its origin at the rail it hangs from"""
    for s,nm in((-1,"L"),(1,"R")):
        for i in range(len(zs)-1):
            o=pick(out["Hull"],lambda c:c.x*s>x and y0<c.y<y1 and zs[i]<=c.z<zs[i+1])
            if not o.data.polygons: bpy.data.objects.remove(o); continue
            v=np.array([q.co[:] for q in o.data.vertices]); org=Vector((float(np.abs(v[:,0]).min())*s,float(v[:,1].max()),float((v[:,2].min()+v[:,2].max())/2)))
            o.data.transform(Matrix.Translation(-org)); o.location=o.location+org; o.name=f"Skirt_{nm}{i}"; out[o.name]=o; print("   skirt",o.name,len(o.data.polygons))
def nolinks(G,out,M):
    """the track links the maker laid by hand on the upper run: the game lays its own"""
    h=out["Hull"]; b=bmesh.new(); b.from_mesh(h.data); bmesh.ops.remove_doubles(b,verts=b.verts,dist=.0005); b.verts.ensure_lookup_table(); seen=set(); bad=[]
    for v in b.verts:
        if v in seen: continue
        st=[v]; seen.add(v); c=[]
        while st:
            q=st.pop(); c.append(q)
            for e in q.link_edges:
                w=e.other_vert(q)
                if w not in seen: seen.add(w); st.append(w)
        X=[abs(q.co.x) for q in c]; Y=[q.co.y for q in c]; Z=[q.co.z for q in c]
        if min(X)>.9 and max(X)<1.7 and max(X)-min(X)>.5 and max(Y)-min(Y)<.16 and max(Z)-min(Z)<.3 and max(Y)<1.2: bad+=c
    print("   links dropped",len(bad)); bmesh.ops.delete(b,geom=bad,context="VERTS"); b.to_mesh(h.data); b.free()
def tl_links(g):
    sys.path.append(R+"tools"); import importlib.util; src=open(R+"tools/tank_data.py",encoding="utf-8").read(); a=src.index("def links_for"); b=src.index("def ammo_ap"); ns={"math":math}; exec(src[a:b],ns); return ns["links_for"](g)
TOGAME=Matrix(((1,0,0,0),(0,0,1,0),(0,-1,0,0),(0,0,0,1)))
def measure(out,C,g,tp):
    """where the cross and the number can be painted: flat patches of the real plates, found by rays from the side"""
    from mathutils.bvhtree import BVHTree
    def tree(o): return BVHTree.FromPolygons([tuple(v.co+o.location) for v in o.data.vertices],[tuple(p.vertices) for p in o.data.polygons])
    def best(o,ys,zs,w,h,maxlean,prefer):
        t=tree(o); b=None
        for y in ys:
            for z in zs:
                P=[]
                for a in(-.5,-.25,0,.25,.5):
                    for c in(-.5,0,.5):
                        q=t.ray_cast(Vector((-6,y+c*h,z+a*w)),Vector((1,0,0)))
                        if q[0] is None: break
                        P.append(q)
                    else: continue
                    break
                if len(P)<15: continue
                N=sum((q[1] for q in P),Vector()).normalized(); N=-N if N.x>0 else N; lean=math.asin(max(-1,min(1,N.y)))
                if abs(lean)>maxlean or abs(N.z)>.2: continue
                M0=P[7][0]; d=[abs((q[0]-M0).dot(N)) for q in P]; sc=max(d)+.3*sorted(d)[7]+prefer(y,z)
                if b is None or sc<b[0]: b=(sc,-M0.x,y,z,lean)
        return b
    r={}; H_=out["Hull"]; top=C.get("top",max(v.co.y for v in H_.data.vertices)); tt=max([g["wheel_y"]+g["wheel_r"]]+[q[1]+q[2] for q in g.get("rollers",[])]+[g[k][1]+g[k][2]*.8 for k in("sprocket","idler") if k in g])
    for cw in ([C["cw"]] if "cw" in C else [.36,.29,.23,.18]):
        b=best(H_,np.arange(.7 if g.get("wheeled") or C.get("skirt") else tt+.12,min(top,2.4)-.1,.04),np.arange(-1.6,1.9,.08),cw,cw*.9,.75,lambda y,z:.004*abs(z-.4)+.02*abs(y-1.2))
        if b: r["cross"]=[round(b[1]+.014,3),round(b[2],3),round(b[3],3),round(cw*.9,2)]; r["cross_lean"]=round(b[4],3); r["cross_dev"]=round(b[0],3)
        if b and b[0]<.022: break
    if "Turret" in out or C.get("numhull"):
        T=out.get("Turret",H_); ys=[v.co.y+T.location.y for v in T.data.vertices]; y0,y1=(min(ys),max(ys)) if "Turret" in out else (tt+.2,top)
        b=best(T,np.arange(y0+.18,y1-.12,.04),np.arange(tp[2]-.9,tp[2]+1.2,.08),.5,.26,.75,lambda y,z:.02*abs(z-tp[2]-.15)+.03*abs(y-(y0+y1)/2))
        if b: r["num"]=[round(b[1]+.006+min(b[0],.03),3),round(b[2]-tp[1],3),round(b[3]-tp[2],3),round(b[4],3),.0036]; r["num_dev"]=round(b[0],3)
    if "cmd" in C: r["cmd"]=C["cmd"]
    return r
def merge(out,name,o,mat=None):
    """join object o (game coordinates) into part `name`"""
    if not o.get("game"): o.data.transform(TOGAME); o.location=TOGAME@o.location; o["game"]=1
    if name not in out: out[name]=o; o.name=name; return
    t=out[name]; o.data.transform(Matrix.Translation(o.location-t.location)); o.location=t.location
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); t.select_set(True); bpy.context.view_layer.objects.active=t; bpy.ops.object.join()
def graft(vid,name,mats,at=None):
    """a part of the hand made model already in the game, as game coordinates"""
    have=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=H+"/oldglb/%s.glb"%vid); new=[o for o in bpy.data.objects if o not in have]; r=None
    for o in new:
        if o.name.split(".")[0]==name and o.type=="MESH": r=o
    r.data.transform(r.matrix_world.to_3x3().to_4x4()); p=r.matrix_world.translation.copy(); r.matrix_world=Matrix(); C2=Matrix(((1,0,0,0),(0,0,1,0),(0,-1,0,0),(0,0,0,1))); r.data.transform(C2); p=C2@p
    r.data.materials.clear(); [r.data.materials.append(m) for m in mats]
    while r.data.uv_layers: r.data.uv_layers.remove(r.data.uv_layers[0])
    r.location=Vector(at) if at else p; r["game"]=1
    for o in new:
        if o!=r: bpy.data.objects.remove(o)
    return r
if __name__=="__main__":
    a=sys.argv[sys.argv.index("--")+1:]; vid=a[0]; draft="draft" in a
    go(vid)
    if draft:
        bpy.ops.wm.save_as_mainfile(filepath=f"{H}/{vid}.blend")
        import preview_parts; preview_parts.shot(vid)
    else:
        os.makedirs(H+"/out",exist_ok=True); tank_finish.finish(f"{H}/out/{vid}.glb",2048,seed=float(sum(map(ord,vid))%40)); lib.export(f"{H}/out/{vid}.glb")
