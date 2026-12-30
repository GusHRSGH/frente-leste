"""Light vehicles: free models of real vehicles where a sound one exists, plates drawn from the real dimensions where not.
Same parts and finish as convert.py. Units: metres. Game axes: x right, y up, front at -z.
    blender -b --factory-startup -P light.py -- kubelwagen draft"""
import sys,os,json,math; H=os.path.dirname(os.path.abspath(__file__)).replace("\\","/"); sys.path.insert(0,H)
from vlib import *; import bmesh
R=os.environ.get("OSTFRONT",os.path.abspath(H+"/../../..")).replace("\\","/")+"/"; sys.path.append(R+"tools/blender"); import tank_lib as tl,lib,tank_finish
from convert import slim,finish_part,measure,TOGAME,tl_links
P=lib.P; V3=lambda q:Vector(P(*q)); A=np.abs; pi=math.pi
YELLOW=(.185,.145,.068); US_OLIVE=(.075,.082,.043)
class Kit:
    def __init__(k,vid,paint,seed=1,camo=0):
        k.vid=vid; k.M=tl.Mats(paint,seed); k.out={}; k.m=[k.M.paint,k.M.cast,k.M.steel,k.M.track,k.M.rubber,k.M.black,k.M.glass,k.M.wood,k.M.canvas,k.M.strap]
        if camo: k.M.paint["camo"]=k.M.cast["camo"]=float(camo)
        k.M.canvas["fold_dark"]=.86  # a taut tilt, not a crumpled sheet
        k.tp=(0,1.5,0); k.g={}; k.defs={}; k.marks={}
    def add(k,name,p,at=None,ang=32.0):
        """p: a lib.Part in absolute game coordinates; it joins (or becomes) part `name`, whose origin is `at`"""
        o=p.finish(ang,origin=at if name not in k.out else gpos(k.out[name])) if (at or name in k.out) else p.finish(ang)
        apply(o); k.join(name,o); return k.out[name]
    def join(k,name,o):
        if name not in k.out: k.out[name]=o; o.name=name; return
        t=k.out[name]; o.data.transform(Matrix.Translation(o.location-t.location)); o.location=t.location
        remat(o,t); bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); t.select_set(True); bpy.context.view_layer.objects.active=t; bpy.ops.object.join()
def gpos(o): return (o.location.x,o.location.z,-o.location.y)
def apply(o):
    for m in list(o.modifiers): o.modifiers.remove(m)
def remat(o,t):
    for m in o.data.materials:
        if m and m.name not in t.data.materials: t.data.materials.append(m)
class Src:
    """a downloaded model brought to game scale: s=(across,up,along), at=(x,y,z) of the source point that becomes the origin"""
    def __init__(k,uid,rot,s,at,keep=None):
        have=set(bpy.data.objects); mt=set(bpy.data.materials); bpy.ops.import_scene.gltf(filepath=f"{D}mdl/cand/{uid}/m.glb"); new=[o for o in bpy.data.objects if o not in have]; ms=[o for o in new if o.type=="MESH"]
        for i,o in enumerate(ms):
            if o.data.users>1: o.data=o.data.copy()
            m=o.matrix_world.copy(); o.parent=None; o.data.transform(m); o.matrix_world=Matrix()
            if m.determinant()<0: o.data.flip_normals()
            q=o.data.attributes.new("src","INT","FACE"); q.data.foreach_set("value",[i]*len(o.data.polygons))
        bpy.ops.object.select_all(action="DESELECT"); [o.select_set(True) for o in ms]; bpy.context.view_layer.objects.active=ms[0]
        if len(ms)>1: bpy.ops.object.join()
        k.ob=ms[0]; [bpy.data.objects.remove(o) for o in list(bpy.data.objects) if o not in have and o!=k.ob]
        T=Matrix.Diagonal((s[0],s[2],s[1],1))@Matrix.Rotation(math.radians(rot),4,"Z")@Matrix.Translation(-Vector(at)); k.T=T; k.ob.data.transform(T)
        me=k.ob.data; k.mats=[m.name.split(".")[0] if m else "" for m in me.materials]; k.fc,k.lo,k.hi,k.n=comps(me)
        lo,hi=k.lo,k.hi; k.X,k.Y,k.Z=(lo[:,0]+hi[:,0])/2,(lo[:,2]+hi[:,2])/2,-(lo[:,1]+hi[:,1])/2; k.dx,k.dy,k.dz=hi[:,0]-lo[:,0],hi[:,2]-lo[:,2],hi[:,1]-lo[:,1]
        k.src=np.empty(len(me.polygons),np.int32); me.attributes["src"].data.foreach_get("value",k.src); k.cs=np.zeros(len(k.n),int); k.cs[k.fc]=k.src
        k.mi=np.empty(len(me.polygons),np.int32); me.polygons.foreach_get("material_index",k.mi); k.used=np.zeros(len(k.n),bool)
        print("  source",uid,"pieces",len(k.n),"box",[(round(float(a.min()),2),round(float(b.max()),2)) for a,b in((lo[:,0],hi[:,0]),(lo[:,2],hi[:,2]),(-hi[:,1],-lo[:,1]))],flush=True)
    def hub(k,z,y,r,x0=.3):
        """pieces that turn about the axle at (y,z), right-hand side"""
        fz=np.maximum(A(-k.hi[:,1]-z),A(-k.lo[:,1]-z)); fy=np.maximum(A(k.lo[:,2]-y),A(k.hi[:,2]-y)); return (k.X>x0)&(np.maximum(fz,fy)<r*1.04)
    def take(k,mask,name,K,at=(0,0,0),tris=None,mat=0,scale=None):
        """pieces to an object; mat: index, or function(piece arrays, material name per face)->index per face"""
        k.used|=mask; fm=mask[k.fc]
        if not fm.any(): print("  !! nothing for",name); return None
        me=k.ob.data.copy(); o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o); bm=bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table(); bmesh.ops.delete(bm,geom=[f for f,q in zip(bm.faces,fm) if not q],context="FACES"); bm.to_mesh(me); bm.free()
        ix=np.full(fm.sum(),mat) if isinstance(mat,int) else np.asarray(mat(k))[fm]
        me.materials.clear(); [me.materials.append(x) for x in K.m]; me.polygons.foreach_set("material_index",ix.astype(np.int32))
        while me.uv_layers: me.uv_layers.remove(me.uv_layers[0])
        for q in list(me.attributes):
            if q.name=="src" or q.domain=="CORNER" and q.data_type.endswith("COLOR"): me.attributes.remove(q)
        me.transform(Matrix.Translation(-V3(at))); o.location=V3(at)
        if scale: me.transform(Matrix.Diagonal((scale[0],scale[2],scale[1],1)))
        if me.has_custom_normals: bpy.context.view_layer.objects.active=o; bpy.ops.mesh.customdata_custom_splitnormals_clear()
        if tris: slim(o,tris)
        return o
    def free(k): bpy.data.objects.remove(k.ob)
def cut(o,f):
    """delete faces by their centre (game, absolute): f(x,y,z)"""
    L=o.location; bm=bmesh.new(); bm.from_mesh(o.data); d=[]
    for q in bm.faces:
        c=q.calc_center_median()+L
        if f(c.x,c.z,-c.y): d.append(q)
    bmesh.ops.delete(bm,geom=d,context="FACES"); bm.to_mesh(o.data); bm.free(); print("   cut",o.name,len(d))
def knife(o,co,no):
    bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=V3(co)-o.location,plane_no=V3(no)); bm.to_mesh(o.data); bm.free()
def verts(o,f):
    """move vertices: f(x,y,z)->(x,y,z), absolute game coordinates"""
    L=o.location
    for v in o.data.vertices: c=v.co+L; v.co=V3(f(c.x,c.z,-c.y))-L
def nose(o,x,y):
    """z of the first surface met from the front at (x,y): where a grille belongs"""
    bpy.context.view_layer.update(); hit,at,_,_=o.ray_cast(V3((x,y,-9))-o.location,Vector((0,-1,0))); print("   nose",hit,at[:]); return -(at.y+o.location.y) if hit else 0
def clone(o,name,shift=(0,0,0)):
    n=o.copy(); n.data=o.data.copy(); n.name=name; bpy.context.scene.collection.objects.link(n); n.location=o.location+V3(shift); return n
def flipx(o):
    o.data.transform(Matrix.Scale(-1,4,(1,0,0))); o.location.x*=-1; o.data.flip_normals(); return o
# ------------------------------------------------------------ plates
def plate(p,q,t,m,inside=(0,1,0)):
    """armour plate: the polygon q with its thickness t turned towards the point `inside`"""
    a,b,c=[Vector(x) for x in q[:3]]; n=(b-a).cross(c-a); n.normalize(); mid=sum((Vector(x) for x in q),Vector())/len(q)
    if n.dot(Vector(inside)-mid)<0: n=-n
    lib.hull(p,[tuple(x) for x in q]+[tuple(Vector(x)+n*t) for x in q],m)
def sides(p,st,t,m,inside=(0,1.1,0)):
    """st: [(z,[(x,y),...])...] sections of the right side, front to back; both sides are plated"""
    for (z0,a),(z1,b) in zip(st,st[1:]):
        for i in range(len(a)-1):
            q=[(a[i][0],a[i][1],z0),(a[i+1][0],a[i+1][1],z0),(b[i+1][0],b[i+1][1],z1),(b[i][0],b[i][1],z1)]
            for s in(-1,1): plate(p,[(s*x,y,z) for x,y,z in q],t,m,(inside[0]*s,inside[1],(z0+z1)/2))
def both(p,f):
    for s in(-1,1): f(s)
def rail(p,a,b,r,m,seg=8): lib.tube(p,a,b,r,m,seg=seg)
def boltrow(p,a,b,n,m,nrm,r=.011,h=.010):
    a,b,N=Vector(a),Vector(b),Vector(nrm).normalized()
    for i in range(n): c=a.lerp(b,i/max(1,n-1)); lib.tube(p,tuple(c-N*.004),tuple(c+N*h),r,m,r*.7,seg=6)
def visor(p,M,c,w,h,n=(0,0,-1),t=.028):
    """armoured visor flap: block, slit and hinges on a plate with normal n"""
    N=Vector(n).normalized(); U=Vector((0,1,0)); X=U.cross(N); X=X.normalized() if X.length>.05 else Vector((1,0,0)); Y=N.cross(X); c=Vector(c)
    q=lambda x,y,d:tuple(c+X*x+Y*y+N*d); lib.hull(p,[q(x,y,-.01) for x in(-w/2,w/2) for y in(-h/2,h/2)]+[q(x,y,t) for x in(-w/2+.012,w/2-.012) for y in(-h/2+.012,h/2-.012)],M.paint)
    lib.hull(p,[q(x,y,d) for x in(-w*.36,w*.36) for y in(-.008,.008) for d in(t-.004,t+.0025)],M.black); lib.tube(p,q(-w*.42,h/2,t*.5),q(w*.42,h/2,t*.5),.012,M.steel,seg=8)
def hatch(p,M,c,w,h,n,hinges=2,t=.014):
    """access door on a plate with normal n: raised leaf, hinges on top, a handle"""
    N=Vector(n).normalized(); U=Vector((0,1,0)) if abs(N.y)<.9 else Vector((0,0,-1)); X=U.cross(N).normalized(); Y=N.cross(X); c=Vector(c); q=lambda x,y,d:tuple(c+X*x+Y*y+N*d)
    lib.hull(p,[q(x,y,-.01) for x in(-w/2,w/2) for y in(-h/2,h/2)]+[q(x,y,t) for x in(-w/2+.006,w/2-.006) for y in(-h/2+.006,h/2-.006)],M.paint)
    for i in range(hinges): x=(i+.5)/hinges*w-w/2; lib.tube(p,q(x-.05,h/2,t),q(x+.05,h/2,t),.013,M.steel,seg=8); lib.hull(p,[q(x+a,b,d) for a in(-.02,.02) for b in(h/2,h/2-.09) for d in(t-.002,t+.006)],M.paint)
    lib.path_tube(p,[q(-.05,-h*.32,t),q(-.05,-h*.32,t+.035),q(.05,-h*.32,t+.035),q(.05,-h*.32,t)],.008,M.steel,seg=6)
def crate(p,M,c,s,lid=True):
    """steel stowage box with a lid lip, latches and straps"""
    lib.box(p,c,s,M.paint)
    if lid: lib.box(p,(c[0],c[1]+s[1]/2-.02,c[2]),(s[0]+.014,.03,s[2]+.014),M.paint)
    sx=1 if c[0]>0 else -1
    for d in(-.28,.28): lib.box(p,(c[0]+sx*(s[0]/2+.008),c[1]+s[1]/2-.055,c[2]+d*s[2]),(.014,.07,.03),M.steel)
def arch(p,M,x0,x1,pts,t=.018,m=None):
    """mudguard: a strip of steel following pts [(y,z)...] between x0 and x1, with a turned-down edge"""
    m=m or M.paint
    for (ya,za),(yb,zb) in zip(pts,pts[1:]):
        lib.hull(p,[(x,y+d,z) for x in(x0,x1) for y,z in((ya,za),(yb,zb)) for d in(0,-t)],m)
        xe=x1 if abs(x1)>abs(x0) else x0; s=1 if xe>0 else -1; lib.hull(p,[(xe-s*d,y+e,z) for d in(0,.012) for y,z in((ya,za),(yb,zb)) for e in(0,-.045)],m)
def spade(p,M,a,b,blade=True):
    a,b=Vector(a),Vector(b); lib.tube(p,tuple(a),tuple(b),.016,M.wood,seg=8); d=(b-a).normalized(); s=1 if a.x>0 else -1
    if blade: lib.hull(p,[tuple(b+d*u+Vector((s*w,v,0))) for u,v in((-.02,.07),(-.02,-.07),(.2,.085),(.2,-.085),(.26,0)) for w in(-.006,.006)],M.steel)
def bench(p,M,x,y,z0,z1,w=.36,back=True):
    s=1 if x>0 else -1; n=max(2,round((z1-z0)/.5)); L=(z1-z0)/n
    for i in range(n):
        z=z0+L*(i+.5); lib.loft(p,[(z-L*.47,lib.section(x,y+.05,y-.05,w/2,12,.7)),(z+L*.47,lib.section(x,y+.05,y-.05,w/2,12,.7))],M.strap)
        if back: lib.box(p,(x+s*(w/2+.02),y+.27,z),(.05,.34,L*.9),M.strap)
    for z in np.linspace(z0+.08,z1-.08,n+1): lib.tube(p,(x-s*w*.38,y-.05,z),(x-s*w*.38,y-.36,z),.014,M.steel,seg=6)
    lib.tube(p,(x-s*w*.45,y-.055,z0),(x-s*w*.45,y-.055,z1),.016,M.steel,seg=6)
def seat(p,M,c,w=.44,m=None):
    m=m or M.strap; x,y,z=c; lib.loft(p,[(z-.22,lib.section(x,y+.045,y-.05,w/2,14,.6)),(z+.2,lib.section(x,y+.045,y-.05,w/2,14,.6))],m)
    for i in range(3): yy=y+.12+i*.15; zz=z+.21+i*.045; lib.box(p,(x,yy,zz),(w,.17,.09),m,-.28)
    lib.box(p,(x,y-.14,z),(w*.7,.16,.3),M.steel)
def wheel_col(p,M,c,tilt=.75,r=.2):
    """steering wheel and column; c = hub centre"""
    c=Vector(c); d=Vector((0,-math.cos(tilt),-math.sin(tilt))); u=Vector((1,0,0)); v=d.cross(u); n=20; q=[tuple(c+u*math.cos(a)*r+v*math.sin(a)*r) for a in np.linspace(0,2*pi,n+1)]
    lib.path_tube(p,q,.013,M.black,seg=6); lib.tube(p,tuple(c),tuple(c+d*.62),.022,M.steel,seg=8)
    for a in(.5,pi-.5,pi*1.5): lib.tube(p,tuple(c),tuple(c+u*math.cos(a)*r+v*math.sin(a)*r),.008,M.steel,seg=6)
# ------------------------------------------------------------ running gear
def disc_wheel(p,M,x,r,w,face=1,holes=8,tyre=.055,seg=30,dish=.03):
    """one pressed-steel road wheel at x on the axle, rubber bound; face: side the dish shows"""
    f=face; h=w/2; rb=r-tyre; lib.lathe(p,[(rb-.004,x-h),(r-.008,x-h),(r,x-h*.72),(r,x+h*.72),(r-.008,x+h),(rb-.004,x+h)],(0,0,0),M.rubber,seg=seg)
    lib.lathe(p,[(0,x+f*(dish+.004)),(r*.2,x+f*(dish+.004)),(r*.27,x+f*dish*.2),(rb*.8,x-f*dish*.25),(rb*.9,x+f*h*.75),(rb,x+f*h*.9),(rb,x-f*h*.9),(rb*.9,x-f*h*.8),(rb*.78,x-f*(dish*.25+.014)),(r*.27,x-f*.014),(0,x-f*.014)],(0,0,0),M.paint,seg=seg)
    for i in range(holes):
        a=(i+.5)/holes*2*pi; c=(math.cos(a)*rb*.56,math.sin(a)*rb*.56); lib.lathe(p,[(r*.075,x+f*(-dish*.02-.002)),(r*.09,x+f*(dish*.02+.007)),(r*.105,x+f*(-dish*.02-.002))],(0,*c),M.paint,seg=10); lib.lathe(p,[(0,x+f*(dish*.02+.0025)),(r*.08,x+f*(dish*.02+.0025))],(0,*c),M.black,seg=10)
def hubcap(p,M,x,r,f=1,n=8):
    lib.lathe(p,[(0,x+f*.055),(r*.5,x+f*.055),(r*.62,x+f*.04),(r*.66,x),(r,x),(r,x-f*.02)],(0,0,0),M.cast,seg=20)
    for i in range(n): a=i/n*2*pi; c=(math.cos(a)*r*.83,math.sin(a)*r*.83); lib.tube(p,(x-f*.004,*c),(x+f*.016,*c),r*.09,M.steel,seg=6)
def half_gear(K,tw,r=.29,rs=.31,ri=.27,rows=(.105,.04),w=.045,teeth=10,holes=8):
    """interleaved wheels, toothed drive and idler of the German half-tracks. Wheel: outer pair; WheelB: inner pair"""
    M=K.M; a,b=rows
    p=lib.Part("Wheel"); [disc_wheel(p,M,s*a,r,w,s,holes) for s in(-1,1)]; hubcap(p,M,a+.03,r*.24); lib.tube(p,(-a,0,0),(a,0,0),.05,M.steel,seg=12); K.add("Wheel",p,None,34)
    p=lib.Part("WheelB"); [disc_wheel(p,M,s*b,r,w,s,holes) for s in(-1,1)]; hubcap(p,M,b+.03,r*.24); lib.tube(p,(-a,0,0),(b,0,0),.05,M.steel,seg=12); K.add("WheelB",p,None,34)
    p=lib.Part("Sprocket")
    for s in(-1,1):
        x=s*tw*.27; lib.lathe(p,[(0,x+s*.03),(rs*.3,x+s*.03),(rs*.36,x+s*.012),(rs*.72,x+s*.012),(rs*.78,x+s*.03),(rs*.93,x+s*.03),(rs*.93,x-s*.03),(rs*.7,x-s*.012),(0,x-s*.012)],(0,0,0),M.paint,seg=32)
        for i in range(8): t=(i+.5)/8*2*pi; c=(math.cos(t)*rs*.55,math.sin(t)*rs*.55); lib.lathe(p,[(0,x+s*.0135),(rs*.1,x+s*.0135)],(0,*c),M.black,seg=12); lib.lathe(p,[(rs*.1,x+s*.011),(rs*.115,x+s*.018),(rs*.13,x+s*.011)],(0,*c),M.paint,seg=12)
        for i in range(12): t=i/12*2*pi; c=(math.cos(t)*rs*.84,math.sin(t)*rs*.84); lib.tube(p,(x+s*.025,*c),(x+s*.04,*c),.011,M.steel,seg=6)
    for i in range(teeth): t=(i+.5)/teeth*2*pi; c=(math.cos(t)*rs*.9,math.sin(t)*rs*.9); lib.tube(p,(-tw*.27,*c),(tw*.27,*c),.034,M.steel,seg=10)
    hubcap(p,M,tw*.27+.03,rs*.3); K.add("Sprocket",p,None,34)
    p=lib.Part("Idler"); [disc_wheel(p,M,s*.05,ri,w,s,6,.03) for s in(-1,1)]; hubcap(p,M,.085,ri*.26); lib.tube(p,(-a,0,0),(.05,0,0),.045,M.steel,seg=12); K.add("Idler",p,None,34)
def tyre_from(K,name,r,w=1.0,src="tyre260",dual=0,x=0):
    """a road wheel taken from one of the models and kept in tyres.blend, scaled to radius r; w widens it"""
    with bpy.data.libraries.load(f"{H}/tyres.blend") as (a,b): b.objects=[src]
    o=b.objects[0]; bpy.context.scene.collection.objects.link(o); o.name=name; me=o.data; v=arr(me)[0]; r0=max(-v[:,1].min(),v[:,1].max())
    for i,m in enumerate(me.materials): me.materials[i]=next(q for q in K.m if q.name.split(".")[0]==m.name.split(".")[0])
    me.transform(Matrix.Diagonal((w*r/r0,r/r0,r/r0,1))); me.transform(Matrix.Translation((x,0,0)))
    if dual: q=clone(o,"in"); q.data.transform(Matrix.Rotation(pi,4,"Z")); q.data.transform(Matrix.Translation((-dual,0,0))); K.out[name]=o; K.join(name,q)
    K.out[name]=o; return o
def graft(K,vid,name,at=None,path=None):
    """a part of a model already in the game; material by the old mesh's slots is lost, so give it one"""
    have=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=path or R+f"assets/models/vehicles/{vid}.glb"); new=[o for o in bpy.data.objects if o not in have]; o=next(q for q in new if q.name.split(".")[0]==name and q.type=="MESH")
    w=o.matrix_world.copy(); o.parent=None; o.matrix_world=Matrix(); o.data.transform(w.to_3x3().to_4x4()); o.location=V3(at) if at else w.translation; [bpy.data.objects.remove(q) for q in new if q!=o]
    me=o.data; me.materials.clear(); [me.materials.append(x) for x in K.m]; me.polygons.foreach_set("material_index",[0]*len(me.polygons))
    while me.uv_layers: me.uv_layers.remove(me.uv_layers[0])
    bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=.0004); bm.to_mesh(me); bm.free(); return o
def setmat(o,f):
    """material index by face centre: f(x,y,z)->index or None (part coordinates, game axes)"""
    for q in o.data.polygons: c=q.center; i=f(c.x,c.z,-c.y); q.material_index=q.material_index if i is None else i
# ------------------------------------------------------------ out
COL=dict(Paint=(.5,.55,.42),Cast=(.5,.5,.4),Steel=(.3,.3,.33),Track=(.2,.18,.16),Rubber=(.09,.09,.09),Black=(.02,.02,.02),Glass=(.3,.5,.65),Wood=(.42,.28,.14),Canvas=(.42,.4,.26),Strap=(.25,.15,.08),Jerrycan=(.25,.3,.2))
def shot(K):
    g=K.g; sc=bpy.context.scene; O=K.out
    def put(n,at,flip):
        if n in O: c=O[n].copy(); sc.collection.objects.link(c); c.matrix_world=Matrix.Translation(V3(at))@(Matrix.Rotation(pi,4,"Z") if flip else Matrix())
    for s in(-1,1):
        for i,z in enumerate(g["wheels_z"]): put("FrontWheel" if i==0 and g.get("wheeled") else "WheelB" if i%2 and "WheelB" in O else "Wheel",(s*g["track_x"],g["wheel_y"],z),s<0)
        if "sprocket" in g: put("Sprocket",(s*g["track_x"],g["sprocket"][1],g["sprocket"][0]),s<0); put("Idler",(s*g["track_x"],g["idler"][1],g["idler"][0]),s<0)
        if "front_z" in g: put("FrontWheel",(s*g["front_x"],g["front_y"],g["front_z"]),s<0)
        for q in g.get("rollers",[]): put("Roller",(s*g["track_x"],q[1],q[0]),s<0)
        if "sprocket" in g:
            from mathutils.geometry import convex_hull_2d
            ps=[(z+math.cos(a)*(r+.02),y+math.sin(a)*(r+.02)) for z,y,r in [tuple(g["sprocket"]),tuple(g["idler"])]+[(z,g["wheel_y"],g["wheel_r"]) for z in g["wheels_z"]]+[tuple(q) for q in g.get("rollers",[])] for a in np.linspace(0,2*pi,24)]
            h=[ps[i] for i in convex_hull_2d([Vector(q) for q in ps])]; p=lib.Part("belt"); tw=g["track_w"]
            for (za,ya),(zb,yb) in zip(h,h[1:]+h[:1]): lib.hull(p,[(s*g["track_x"]+d*tw/2,y+e,z) for d in(-1,1) for z,y in((za,ya),(zb,yb)) for e in(0,.02)],K.M.track)
            apply(p.finish(30))
    for n in("Wheel","FrontWheel","WheelB","Sprocket","Idler","Roller","LinkA","LinkB"):
        if n in O: O[n].hide_render=True
        if n in bpy.data.objects: bpy.data.objects[n].hide_render=True
    for m in bpy.data.materials: m.diffuse_color=(*COL.get(m.name.split(".")[0],(.8,.1,.8)),1)
    cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera=cam; cam.data.type="ORTHO"; L=np.ptp([(o.matrix_world@Vector(c)).y for o in K.out.values() if o.name.startswith("Hull") for c in o.bound_box])
    sc.render.engine="BLENDER_WORKBENCH"; s=sc.display.shading; s.light="STUDIO"; s.color_type="MATERIAL"; s.show_cavity=True; s.cavity_type="BOTH"; s.show_shadows=True; sc.render.resolution_x=960; sc.render.resolution_y=640
    w=sc.world or bpy.data.worlds.new("w"); sc.world=w; sc.render.film_transparent=False; s.background_type="VIEWPORT"; s.background_color=(.55,.55,.55)
    for k,d in(("a",(-.8,1,.5)),("b",(1,-1,.75)),("s",(1,0,.02)),("t",(.35,.6,1.2))):
        d=Vector(d).normalized(); cam.data.ortho_scale=L*(1.22 if k!="s" else 1.12); cam.location=Vector((0,-.1,1.05))+d*20; cam.rotation_euler=d.to_track_quat("Z","Y").to_euler(); sc.render.filepath=f"{H}/lv/{K.vid}_{k}.png"; bpy.ops.render.render(write_still=True)
def done(K,draft,size=2048):
    g=K.g; g.setdefault("rollers",[]); g.setdefault("link_t",.035)
    for n,o in K.out.items(): apply(o); print("   part",n,sum(len(q.vertices)-2 for q in o.data.polygons),[round(x,2) for x in gpos(o)],flush=True)
    if draft: shot(K); return
    G2=Matrix(((1,0,0,0),(0,0,1,0),(0,-1,0,0),(0,0,0,1))); tmp={}
    for n in("Hull","Turret"):
        if n in K.out: o=clone(K.out[n],"m_"+n); o.data.transform(G2); o.location=G2@o.location; tmp[n]=o
    try: mk=measure(tmp,K.C if hasattr(K,"C") else {},g,K.tp)
    except Exception as e: print("   no marks",e); mk={}
    [bpy.data.objects.remove(o) for o in tmp.values()]; mk.update(K.marks); mk={a:b for a,b in mk.items() if b is not None}
    for o in K.out.values(): finish_part(o)
    if not g.get("wheeled"): g["links"]=tl_links(g); tl.links(K.M,g,g.get("horn","centre"))
    v=np.array([(K.out["Hull"].matrix_world@q.co)[:] for q in K.out["Hull"].data.vertices]); lo,hi=v.min(0),v.max(0)
    rep=dict(gear=g,turret=[round(x,3) for x in K.tp],hull=[[round(float(x),3) for x in(lo[0],lo[2],-hi[1])],[round(float(x),3) for x in(hi[0],hi[2],-lo[1])]])
    if K.defs: rep["def"]=K.defs
    if hasattr(K,"sock"): rep["sock"]=K.sock
    gn=next((n for n in K.out if n.startswith("Gun_")),None)
    if gn: o=K.out[gn]; rep["muzzle"]=round(max(float(q.co.y) for q in o.data.vertices)+o.location.y+K.tp[2],3); rep["muzzles"]={}
    rep.update(mk); json.dump(rep,open(f"{H}/{K.vid}.json","w")); print("   marks",mk,"muzzle",rep.get("muzzle"),"hull",rep["hull"])
    os.makedirs(H+"/out",exist_ok=True); tank_finish.finish(f"{H}/out/{K.vid}.glb",size,seed=float(sum(map(ord,K.vid))%40)); lib.export(f"{H}/out/{K.vid}.glb")
if __name__=="__main__":
    a=sys.argv[sys.argv.index("--")+1:]; vid=a[0]; bpy.ops.wm.read_factory_settings(use_empty=True)
    import light_de,light_su; f=getattr(light_de,vid,None) or getattr(light_su,vid); os.makedirs(H+"/lv",exist_ok=True)
    K=f(); done(K,"draft" in a)
