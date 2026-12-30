import bpy,numpy as np,os,json
from mathutils import Matrix,Vector
D=os.environ.get("REAL_SRC",os.path.dirname(os.path.abspath(__file__))+"/src/")
FWD={"+y":0,"-y":np.pi,"+x":np.pi/2,"-x":-np.pi/2}
def load(uid):
    """everything of a glb as one mesh object, world transforms applied, welded"""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f"{D}mdl/cand/{uid}/m.glb")
    ms=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    for i,o in enumerate(ms):
        if o.data.users>1: o.data=o.data.copy()
        m=o.matrix_world.copy(); o.parent=None; o.data.transform(m); o.matrix_world=Matrix()
        if m.determinant()<0: o.data.flip_normals()
        at=o.data.attributes.new("src","INT","FACE"); at.data.foreach_set("value",[i]*len(o.data.polygons))
    names=[o.name for o in ms]
    bpy.ops.object.select_all(action="DESELECT")
    for o in ms: o.select_set(True)
    bpy.context.view_layer.objects.active=ms[0]; bpy.ops.object.join()
    for o in list(bpy.context.scene.objects):
        if o!=ms[0]: bpy.data.objects.remove(o)
    return ms[0],names
def arr(me):
    v=np.empty(len(me.vertices)*3,np.float32); me.vertices.foreach_get("co",v); v=v.reshape(-1,3)
    n=len(me.polygons); ls=np.empty(n,np.int32); me.polygons.foreach_get("loop_start",ls); lt=np.empty(n,np.int32); me.polygons.foreach_get("loop_total",lt)
    lv=np.empty(len(me.loops),np.int32); me.loops.foreach_get("vertex_index",lv); fi=np.repeat(np.arange(n),lt)
    return v,ls,lt,lv,fi
def comps(me,eps=1e-4):
    """connected pieces (split vertices welded by position): label per face, bbox table"""
    v,ls,lt,lv,fi=arr(me); size=np.ptp(v,0).max(); q=np.round(v/(size*eps)).astype(np.int64); _,w=np.unique(q,axis=0,return_inverse=True); w=w.ravel()
    e0=w[lv]; first=w[lv[ls]][fi]; lab=np.arange(w.max()+1)
    while True:
        m=np.minimum(lab[e0],lab[first]); old=lab.copy(); np.minimum.at(lab,e0,m); np.minimum.at(lab,first,m); lab=lab[lab]
        if (old==lab).all(): break
    fl=lab[first[ls]] if len(ls) else np.zeros(0,int); u,fc=np.unique(fl,return_inverse=True); fc=fc.ravel()
    lo=np.full((len(u),3),1e9); hi=-lo; c=fc[fi]
    np.minimum.at(lo,c,v[lv]); np.maximum.at(hi,c,v[lv]); return fc,lo,hi,np.bincount(fc)
