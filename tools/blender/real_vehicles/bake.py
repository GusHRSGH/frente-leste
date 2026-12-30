import subprocess,ctypes,sys,time,os,re
from concurrent.futures import ThreadPoolExecutor
B=os.environ.get("BLENDER","blender"); k=ctypes.windll.kernel32; k.SetProcessInformation.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_void_p,ctypes.c_uint]
class S(ctypes.Structure): _fields_=[("a",ctypes.c_ulong),("b",ctypes.c_ulong),("c",ctypes.c_ulong)]
def one(v):
    t=time.time(); f=open(f"b_{v}.txt","w"); p=subprocess.Popen([B,"-b","--factory-startup","-P","convert.py","--",v],stdout=f,stderr=f); s=S(1,1,0); k.SetProcessInformation(int(p._handle),4,ctypes.byref(s),12); p.wait(); f.close()
    e=re.findall(r"^\w*Error.*",open(f"b_{v}.txt",errors="replace").read(),re.M); print(v,p.returncode,round(time.time()-t),"s",e[-1:],os.path.exists(f"out/{v}_col.webp"),flush=True)
with ThreadPoolExecutor(3) as x: list(x.map(one,sys.argv[1:]))
