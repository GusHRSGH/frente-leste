import bpy,sys,math
from mathutils import Vector
u=sys.argv[sys.argv.index("--")+1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=f"../mdl/cand/{u}/m.glb")
ms=[o for o in bpy.data.objects if o.type=="MESH"]
lo=Vector((9e9,)*3); hi=-lo; T=0
for o in ms:
    o.data.calc_loop_triangles(); n=len(o.data.loop_triangles); T+=n
    p=[o.matrix_world@Vector(c) for c in o.bound_box]
    a=Vector([min(q[i] for q in p) for i in range(3)]); b=Vector([max(q[i] for q in p) for i in range(3)])
    lo=Vector(map(min,lo,a)); hi=Vector(map(max,hi,b))
    print("OBJ",o.name[:40],n,[round(v,2) for v in a],[round(v,2) for v in b],[m.name[:24] for m in o.data.materials if m])
print("TOTAL",u,len(ms),T,[round(v,2) for v in lo],[round(v,2) for v in hi])
for i in bpy.data.images: print("IMG",i.name[:50],tuple(i.size))
sc=bpy.context.scene; sc.render.engine="BLENDER_EEVEE_NEXT"; sc.render.resolution_x=640; sc.render.resolution_y=420; sc.eevee.taa_render_samples=8
w=bpy.data.worlds.new("w"); sc.world=w; w.use_nodes=True; w.node_tree.nodes["Background"].inputs[0].default_value=(.7,.75,.8,1)
l=bpy.data.objects.new("s",bpy.data.lights.new("s","SUN")); l.data.energy=2.5; l.rotation_euler=(.7,.3,.4); sc.collection.objects.link(l)
cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera=cam
c=(lo+hi)/2; R=(hi-lo).length
for k,(az,el) in enumerate([(-40,25),(140,25),(-60,-30)]):
    a,e=math.radians(az),math.radians(el); d=Vector((math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e)))
    cam.location=c+d*R*1.25; cam.rotation_euler=(-d).to_track_quat("-Z","Y").to_euler(); cam.data.clip_end=R*9; cam.data.clip_start=R*.01
    sc.render.filepath=f"//l_{u}_{k}.png" if False else f"{sys.argv[-1]}/l_{u}_{k}.png"; bpy.ops.render.render(write_still=True)
