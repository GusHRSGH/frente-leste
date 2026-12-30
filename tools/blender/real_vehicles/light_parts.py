"""Pieces shared by several light vehicles, cut once from their models into tyres.blend: road wheels and an MG 34."""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from light import *
bpy.ops.wm.read_factory_settings(use_empty=True); K=Kit("parts",tl.GERMAN_GREY); keep=[]
def grab(uid,rot,at,hub,name,tris,rub,x0=.3,s=1.0):
    S=Src(uid,rot,(s,s,s),at); print([(int(S.n[i]),round(float(S.X[i]),2),round(float(S.Y[i]),2),round(float(S.Z[i]),2),round(float(S.dy[i]/2),2)) for i in np.argsort(-S.n)[:8]]); z,y,r=hub(S) if callable(hub) else hub; m=S.hub(z,y,r,x0); print(name,"pieces",[(int(i),int(S.n[i]),round(float(S.X[i]),2),round(float(S.dy[i]/2),2)) for i in np.nonzero(m)[0]][:14],flush=True)
    k=m; xs=S.X[k]; c=float(S.X[k][np.argmax(S.dy[k])])
    big=S.dy>r*1.9; o=S.take(m,name,K,(c,y,z),tris,lambda S_:np.where(rub(S_)[S_.fc],4,0)); S.free(); v=arr(o.data)[0]; print("  ",name,"width",np.ptp(v[:,0]),"radius",v[:,1].max(),"n",len(o.data.polygons)); o.location=(0,0,0); rr=lambda q:max(math.hypot(o.data.vertices[i].co.y,o.data.vertices[i].co.z) for i in q.vertices)
    if name in('tyregaz','tyregmc'):
        for q in o.data.polygons: q.material_index=4 if rr(q)>r*(.66 if name=='tyregaz' else .70) else 0
    keep.append(o); return o
grab("4b3cc103",145.07,(.095,-.135,0),lambda S:(sorted(set(np.round(S.Z[(S.n==13340)&(S.X>.3)&(S.Y<.6)],3)))[0],.432,.432),"tyre260",3600,lambda S:(S.n>13000)|(S.n==1920),.6)
grab("6695044a",90,(0,0,0),lambda S:(float(S.Z[(S.n==456)].min()),float(S.Y[S.n==456].mean()),.44),"tyregaz",900,lambda S:(S.n==456)|(S.n==356),.6,.01994)
grab("10c81ead",180,(-1.3402,1.4548,-.9694),lambda S:(0,.4928,.4928),"tyregmc",2600,lambda S:S.dy>.9,.6,4.4)
grab("b8632849",-90,(-223.79,0,0),lambda S:(0,.4978,.4978),"tyrem3",3600,lambda S:(S.n==2795)|(S.n==2400)|(S.n==1200),.62,.0094)
# MG 34
have=set(bpy.data.objects); S=Src("ad8094e0",-90,(.494,)*3,(1.2,-.17,.08)); print("MG",S.lo.min(0),S.hi.max(0),[(round(float(S.X[i]),2),round(float(S.Y[i]),2),round(float(S.Z[i]),2),int(S.n[i])) for i in np.argsort(-S.n)[:12]])
g=S.take(np.ones(len(S.n),bool),"mg34",K,(0,0,0),2600,2); S.free(); keep.append(g)
for o in keep:
    for m in list(o.modifiers): o.modifiers.remove(m)
bpy.data.libraries.write(H+"/tyres.blend",set(keep))
# a look
for i,o in enumerate(keep): o.location=(i*1.2,0,0)
for m in bpy.data.materials: m.diffuse_color=(*COL.get(m.name.split(".")[0],(.8,.1,.8)),1)
sc=bpy.context.scene; cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera=cam; cam.data.type="ORTHO"; cam.data.ortho_scale=7; d=Vector((.8,-.8,.35)).normalized(); cam.location=Vector((2.4,0,0))+d*20; cam.rotation_euler=d.to_track_quat("Z","Y").to_euler()
sc.render.engine="BLENDER_WORKBENCH"; sc.display.shading.color_type="MATERIAL"; sc.display.shading.show_cavity=True; sc.render.resolution_x=1600; sc.render.resolution_y=420; sc.render.filepath=H+"/lv_parts.png"; bpy.ops.render.render(write_still=True)
