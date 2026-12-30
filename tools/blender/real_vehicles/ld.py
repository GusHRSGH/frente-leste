import subprocess,sys,re,time,os
from concurrent.futures import ThreadPoolExecutor
B=os.environ.get("BLENDER","blender"); os.chdir(os.path.dirname(os.path.abspath(__file__)))
A=sys.argv[1:]; dr="final" not in A; V=[a for a in A if a!="final"]
def one(v):
    t=time.time(); p=subprocess.run([B,"-b","--factory-startup","-P","light.py","--",v]+(["draft"] if dr else []),capture_output=True,text=True,errors="replace"); o=p.stdout+p.stderr; open(f"lv/{v}.txt","w",errors="replace").write(o)
    L=[l for l in o.splitlines() if re.match(r"^(  |\{|\[|mats|\w*Error|KeyError)",l) and "Object_" not in l]
    return v,round(time.time()-t),L
os.makedirs("lv",exist_ok=True)
with ThreadPoolExecutor(4 if dr else 3) as x:
    for v,t,L in x.map(one,V): print("##",v,t,"s"); print("\n".join(l[:230] for l in L[-22:]),flush=True)
if dr:
    from PIL import Image
    im=Image.new("RGB",(480*4,320*len(V)))
    for r,v in enumerate(V):
        for i,k in enumerate("abst"):
            f=f"lv/{v}_{k}.png"
            if os.path.exists(f): im.paste(Image.open(f).convert("RGB").resize((480,320)),(i*480,r*320))
    im.save("lv/sheet.jpg",quality=88)
