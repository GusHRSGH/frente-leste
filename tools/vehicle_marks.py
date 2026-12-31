"""Numbers and the German cross for the vehicles, one sheet: assets/textures/vehicle_marks.png.

    python tools/vehicle_marks.py      then --import

Red is the outline, green the fill; the game gives them their colours and wears them (MARK_SHADER in tank_model.gd).
"""
import math

from PIL import Image, ImageDraw, ImageFilter

# digits as sign-writers brushed them through a stencil: strokes on a 60x100 cell. R: outline, G: fill
K=4; W,H=64,112
def arc(cx,cy,rx,ry,a,b,n=26): return [(cx+rx*math.cos(math.radians(a+(b-a)*i/n)),cy+ry*math.sin(math.radians(a+(b-a)*i/n))) for i in range(n+1)]
L,Rr,T,B=17,47,19,93; M=(T+B)/2; cx=32; rx=15
D={0:[arc(cx,T+15,rx,15,180,360)+arc(cx,B-15,rx,15,0,180)+[(L,T+15)]],
1:[[(20,34),(35,T),(35,B)]],
2:[arc(cx,T+17,rx,17,190,360)+[(Rr,T+24),(L+1,B),(Rr+1,B)]],
3:[arc(cx-1,T+17,rx,17,200,430)+[(28,M-1)],arc(cx-1,B-19,rx+1,19,-80,160)],
4:[[(40,B),(40,T),(14,72),(51,72)]],
5:[[(46,T),(20,T),(18,M-4)]+arc(cx-1,B-21,rx+1,21,-125,150)],
6:[[(43,T+4)]+arc(cx,T+18,rx,18,-75,-180)+[(L,B-19)]+arc(cx,B-19,rx,19,180,-180)],
7:[[(16,T),(48,T),(29,B)]],
8:[arc(cx,T+17,rx-1,17,0,360),arc(cx,B-20,rx+1,20,0,360)],
9:[[(21,B-4)]+arc(cx,B-18,rx,18,105,0)+[(Rr,T+19)]+arc(cx,T+19,rx,19,0,360)]}
def stroke(d,pts,w,c):
    pts=[(x*K,y*K) for x,y in pts]; d.line(pts,fill=c,width=int(w*K),joint='curve')
    for x,y in pts: r=w*K/2; d.ellipse((x-r,y-r,x+r,y+r),fill=c)
R=Image.new('L',(W*12*K,H*K)); G_=Image.new('L',(W*12*K,H*K)); r=ImageDraw.Draw(R); g=ImageDraw.Draw(G_)
for n,ss in D.items():
    for s in ss:
        q=[(x+W*n,y) for x,y in s]; stroke(r,q,17,255); stroke(g,q,9.5,255)
x0=W*10*K; c=(W*2*K)/2; cy=H*K/2; a=54*K
r.rectangle((x0+c-a*.29,cy-a,x0+c+a*.29,cy+a),fill=255); r.rectangle((x0+c-a,cy-a*.29,x0+c+a,cy+a*.29),fill=255)
g.rectangle((x0+c-a*.17,cy-a*.90,x0+c+a*.17,cy+a*.90),fill=255); g.rectangle((x0+c-a*.90,cy-a*.17,x0+c+a*.90,cy+a*.17),fill=255)
out=Image.merge('RGB',(R,G_,Image.new('L',R.size))).filter(ImageFilter.GaussianBlur(1.6)).resize((W*12*2,H*2),Image.LANCZOS); out.save('assets/textures/vehicle_marks.png')
