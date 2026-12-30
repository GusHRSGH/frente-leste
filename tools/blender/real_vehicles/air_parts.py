import bpy,sys,os
import numpy as np
u=sys.argv[sys.argv.index("--")+1]; D=sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=f"../mdl/cand/{u}/m.glb")
os.makedirs(f"{D}/img_{u}",exist_ok=True)
for m in bpy.data.materials:
    im=[n.image for n in m.node_tree.nodes if n.type=="TEX_IMAGE" and n.image] if m.node_tree else []
    b=next((n for n in m.node_tree.nodes if n.type=="BSDF_PRINCIPLED"),None) if m.node_tree else None
    us=sum(len(o.data.polygons) for o in bpy.data.objects if o.type=="MESH" and m.name in o.data.materials)
    print("MAT",m.name,us,[(i.name,tuple(i.size)) for i in im],[round(v,2) for v in b.inputs[0].default_value] if b else "")
    for i in im: i.file_format="PNG"; i.save_render(f"{D}/img_{u}/{i.name}.png")
# loose parts of the outside
for q in bpy.data.objects:
    if q.type=="MESH": q.data.transform(q.matrix_world)
for q in list(bpy.data.objects):
    if q.type=="MESH": q.parent=None; q.matrix_world.identity()
keep=[o for o in bpy.data.objects if o.type=="MESH" and o.dimensions.length>.6]
for o in bpy.data.objects: o.select_set(o in keep)
bpy.context.view_layer.objects.active=keep[0]; bpy.ops.object.join(); o=keep[0]

bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.remove_doubles(threshold=.0004); bpy.ops.object.mode_set(mode="OBJECT")
me=o.data; n=len(me.vertices); p=np.empty(n*3); me.vertices.foreach_get("co",p); p=p.reshape(-1,3); e=np.empty(len(me.edges)*2,int); me.edges.foreach_get("vertices",e); e=e.reshape(-1,2)
r=np.arange(n)
while True:
    q=r.copy(); np.minimum.at(q,e[:,0],r[e[:,1]]); np.minimum.at(q,e[:,1],r[e[:,0]]); q=q[q]
    if (q==r).all(): break
    r=q
for c in np.unique(r):
    k=r==c; a,b=p[k].min(0),p[k].max(0)
    if (b-a).max()>.45: print("PART",k.sum(),a.round(2).tolist(),b.round(2).tolist())
