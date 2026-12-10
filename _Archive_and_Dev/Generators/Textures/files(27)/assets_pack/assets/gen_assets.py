#!/usr/bin/env python3
"""Генератор пиксель-арт ассетов (top-down RPG): тропинки (автотайлы), фонтан, деревья/кусты/клумбы, пропсы.
Запуск: python3 gen_assets.py  ->  PNG в ./tiles ./objects, спрайт-листы и assets.json"""
import json, math, os, random
from PIL import Image, ImageDraw

OUT=(0x2e,0x1c,0x12)             # тёмный контур (дерево/земля)
GOUT=(0x1e,0x30,0x1a)            # контур листвы
SOUT=(0x3a,0x3c,0x42)            # контур камня
def mul(c,f): return tuple(max(0,min(255,int(v*f))) for v in c)
def mix(a,b,t): return tuple(int(a[i]*(1-t)+b[i]*t) for i in range(3))
os.makedirs('tiles',exist_ok=True); os.makedirs('objects',exist_ok=True)

# ===================================================== 1. ТРОПИНКИ (автотайлы 32x32, блок 2px)
TS=32; B=2; G=TS//B   # 16x16 блоков
DIRT=[(0xa4,0x8c,0x64),(0xa0,0x88,0x60),(0xa8,0x90,0x68),(0x9c,0x84,0x5c),(0xa0,0x84,0x60)]
DIRT_EDGE=[(0x88,0x70,0x4c),(0x80,0x68,0x48),(0x90,0x78,0x54)]
PEBBLE=[(0xb8,0xb0,0xa0),(0x8c,0x88,0x80),(0xc4,0xbc,0xac),(0x78,0x6c,0x5c)]
COB=[(0xa8,0xa4,0x9a),(0x9c,0x98,0x90),(0xb2,0xae,0xa4),(0x94,0x8e,0x84)]
COB_MORT=(0x6c,0x66,0x5c)
def profile(seed):
    r=random.Random(seed); p=[r.choice([-1,0,0,1]) for _ in range(G)]
    p[G-1]=p[0]; return p
PH_T,PH_B,PV_L,PV_R=profile(11),profile(23),profile(37),profile(41)   # общие для всех вариантов => стыкуются
HW=4.5
def path_mask(m):
    N,E,S,W=m&1,(m>>1)&1,(m>>2)&1,(m>>3)&1
    cc=(G-1)/2
    mask=[[False]*G for _ in range(G)]
    def hwv(arr,i): return HW+arr[i]*0.5
    for by in range(G):
        for bx in range(G):
            dx=bx-cc;dy=by-cc
            ok=False
            if E and dx>=0 and -hwv(PH_T,bx)<=dy<=hwv(PH_B,bx): ok=True
            if W and dx<=0 and -hwv(PH_T,bx)<=dy<=hwv(PH_B,bx): ok=True
            if S and dy>=0 and -hwv(PV_L,by)<=dx<=hwv(PV_R,by): ok=True
            if N and dy<=0 and -hwv(PV_L,by)<=dx<=hwv(PV_R,by): ok=True
            # центр
            if abs(dx)<=HW and abs(dy)<=HW:
                qx='E' if dx>0 else 'W'; qy='S' if dy>0 else 'N'
                sx={'E':E,'W':W}[qx]; sy={'N':N,'S':S}[qy]
                if dx==0 or dy==0: ok=True
                elif not sx and not sy: ok = math.hypot(dx,dy)<=HW+0.2     # скруглённый внешний угол
                else: ok=True
            # внутренние «галтели» в крестах и Т
            if not ok and abs(dx)>HW and abs(dy)>HW:
                sx=E if dx>0 else W; sy=S if dy>0 else N
                if sx and sy and (abs(dx)-HW)+(abs(dy)-HW)<=1.6: ok=True
            if not any((N,E,S,W)) and math.hypot(dx,dy)<=HW+0.4: ok=True
            mask[by][bx]=ok
    return mask
def fill_dirt(rr,variant):
    return rr.choice(DIRT)
def make_tile(m,kind,variant):
    mask=path_mask(m); rr=random.Random(1000*variant+m+(77 if kind=='cobble' else 0))
    im=Image.new('RGBA',(TS,TS),(0,0,0,0)); p=im.load()
    def nb(bx,by):
        return mask[by][bx] if 0<=bx<G and 0<=by<G else True   # за краем тайла — продолжение дороги
    for by in range(G):
        for bx in range(G):
            if not mask[by][bx]: continue
            edge=not (nb(bx+1,by) and nb(bx-1,by) and nb(bx,by+1) and nb(bx,by-1))
            if kind=='dirt':
                col=rr.choice(DIRT)
                if edge: col=rr.choice(DIRT_EDGE) if rr.random()<0.8 else col
            else:
                col=rr.choice(COB)
                if edge: col=mul(col,0.85)
            for yy in range(by*B,by*B+B):
                for xx in range(bx*B,bx*B+B): p[xx,yy]=col+(255,)
    # детали
    if kind=='dirt':
        for _ in range(7+variant*2):
            bx=rr.randrange(2,G-2);by=rr.randrange(2,G-2)
            if mask[by][bx]:
                x,y=bx*B+rr.randrange(2),by*B+rr.randrange(2); c=rr.choice(PEBBLE)
                p[x,y]=c+(255,)
                if rr.random()<0.5 and x+1<TS: p[x+1,y]=mul(c,0.8)+(255,)
        for _ in range(6):   # тёмные вкрапления / колея
            bx=rr.randrange(1,G-1);by=rr.randrange(1,G-1)
            if mask[by][bx]:
                x,y=bx*B,by*B; p[x,y]=(0x84,0x6c,0x4c,255);p[x+1,y]=(0x84,0x6c,0x4c,255)
        # случайные камешки по краю, вне дороги (вдали от границ тайла — стык не нарушается)
        for _ in range(4):
            bx=rr.randrange(3,G-3);by=rr.randrange(3,G-3)
            if not mask[by][bx] and any(mask[by+dy][bx+dx] for dx,dy in((1,0),(-1,0),(0,1),(0,-1))):
                x,y=bx*B,by*B;c=rr.choice(PEBBLE)
                for yy in (0,1):
                    for xx in (0,1): p[x+xx,y+yy]=c+(255,)
                p[x,y+1]=mul(c,0.7)+(255,);p[x+1,y+1]=mul(c,0.7)+(255,)
    else:   # брусчатка: швы вдоль блоков 8x6
        for y in range(TS):
            for x in range(TS):
                if p[x,y][3]==0: continue
                row=y//6; off=(row%2)*4
                if y%6==5 or (x+off)%8==7:
                    p[x,y]=COB_MORT+(255,)
        for y in range(TS):
            for x in range(TS):
                if p[x,y][3] and p[x,y][:3]!=COB_MORT and (y%6==0 or (x+(y//6%2)*4)%8==0):
                    p[x,y]=mul(p[x,y][:3],1.1)+(255,)
        for _ in range(6):
            x=rr.randrange(TS);y=rr.randrange(TS)
            if p[x,y][3] and p[x,y][:3]!=COB_MORT: p[x,y]=rr.choice(PEBBLE)+(255,)
    return im
tiles_meta=[]; tile_sheet=Image.new('RGBA',(16*TS,6*TS),(0,0,0,0))
rowi=0
for kind in ('dirt','cobble'):
    for v in range(3):
        for m in range(16):
            t=make_tile(m,kind,v); x,y=m*TS,rowi*TS
            tile_sheet.alpha_composite(t,(x,y)); t.save(f'tiles/path_{kind}_v{v}_mask{m:02d}.png')
            tiles_meta.append({"name":f"path_{kind}_v{v}_mask{m:02d}","kind":kind,"variant":v,"mask":m,"x":x,"y":y,"w":TS,"h":TS})
        rowi+=1
tile_sheet.save('path_tileset.png')

# ===================================================== общие инструменты рисования
def sprite(w,h): 
    im=Image.new('RGBA',(w,h),(0,0,0,0)); return im,ImageDraw.Draw(im)
def drop_shadow(im,off=(3,3),alpha=80):
    w,h=im.size; sh=Image.new('RGBA',(w+off[0],h+off[1]),(0,0,0,0)); sp=sh.load(); ip=im.load()
    for y in range(h):
        for x in range(w):
            if ip[x,y][3]>128: sp[x+off[0],y+off[1]]=(10,8,4,alpha)
    sh.alpha_composite(im);return sh
def outline(im,col):
    w,h=im.size;p=im.load();pts=[]
    for y in range(h):
        for x in range(w):
            if p[x,y][3]==0:
                for dx,dy in((1,0),(-1,0),(0,1),(0,-1)):
                    xx,yy=x+dx,y+dy
                    if 0<=xx<w and 0<=yy<h and p[xx,yy][3]>0: pts.append((x,y));break
    for x,y in pts: p[x,y]=col+(255,)
def ellipse_fill(d,box,fill,outl=None): d.ellipse(box,fill=fill,outline=outl)
WOOD=[(0x95,0x69,0x42),(0x98,0x6b,0x44),(0x8e,0x62,0x3c),(0xa0,0x74,0x4a)]
WHI=(0xc4,0x95,0x66); WLO=(0x6e,0x4e,0x35); WDK=(0x4f,0x23,0x00)
IRON=(0x5a,0x5e,0x66);IRONH=(0x8a,0x8e,0x96)
ST=[(0x8c,0x84,0x78),(0x98,0x90,0x84),(0xa2,0x9a,0x8e),(0x7c,0x74,0x68)]
STH=(0xc0,0xb8,0xac);STL=(0x5c,0x54,0x48)
def stone_pix(r): return r.choice(ST)

# ===================================================== 2. ФОНТАН 96x96
def fountain():
    S=96;im,d=sprite(S,S);p=im.load();r=random.Random(5)
    c=47.5
    def oct_pts(R,cut):
        return [(c-R+cut,c-R),(c+R-cut,c-R),(c+R,c-R+cut),(c+R,c+R-cut),(c+R-cut,c+R),(c-R+cut,c+R),(c-R,c+R-cut),(c-R,c-R+cut)]
    def inside_oct(x,y,R,cut):
        dx=abs(x-c);dy=abs(y-c)
        return dx<=R and dy<=R and dx+dy<=2*R-cut
    # внешний бортик
    for y in range(S):
        for x in range(S):
            if inside_oct(x,y,46,14):
                col=stone_pix(r)
                lum=(-(x-c)-(y-c))/130.0         # свет сверху-слева
                col=mul(col,1+lum*0.35)
                p[x,y]=col+(255,)
    # швы между блоками бортика (радиальные)
    for k in range(8):
        a=math.pi/8+k*math.pi/4
        for t in range(34,46):
            x=int(c+t*math.cos(a));y=int(c+t*math.sin(a))
            if 0<=x<S and 0<=y<S: p[x,y]=STL+(255,)
    # внутренний борт
    for y in range(S):
        for x in range(S):
            if inside_oct(x,y,35,10):
                p[x,y]=mul(stone_pix(r),0.78)+(255,)
    # вода
    WAT=[(0x4a,0x8c,0xd0),(0x56,0x98,0xdc),(0x3e,0x7c,0xc0),(0x62,0xa4,0xe4)]
    for y in range(S):
        for x in range(S):
            if inside_oct(x,y,31,9):
                d_=math.hypot(x-c,y-c)
                col=WAT[1] if d_>24 else WAT[0]
                if int(d_)%6==0: col=WAT[2]
                if (x//2+y//2)%5==0: col=mix(col,WAT[3],0.5)
                p[x,y]=col+(255,)
    # блики
    for (x,y,w_) in ((24,26,5),(30,22,3),(66,64,4),(58,68,3)):
        d.line([x,y,x+w_,y],fill=(0xd8,0xee,0xff));d.line([x,y+1,x+w_-2,y+1],fill=(0xb0,0xd8,0xf4))
    # центральная чаша: колонна + верхняя чаша
    for y in range(S):
        for x in range(S):
            if inside_oct(x,y,15,5): p[x,y]=mul(stone_pix(r),1.05-((x-c)+(y-c))/90.0*0.35)+(255,)
    for y in range(S):
        for x in range(S):
            if inside_oct(x,y,10,3): p[x,y]=mul((0x4a,0x8c,0xd0),1.0)+(255,)
    d.polygon(oct_pts(15,5),outline=SOUT);d.polygon(oct_pts(10,3),outline=(0x2e,0x5c,0x94))
    # струя / брызги
    for (x,y,col) in ((46,45,(0xff,0xff,0xff)),(47,45,(0xff,0xff,0xff)),(48,46,(0xd8,0xee,0xff)),(45,46,(0xd8,0xee,0xff)),(47,44,(0xd8,0xee,0xff)),(46,47,(0xb0,0xd8,0xf4)),(49,45,(0xd8,0xee,0xff)),(44,44,(0xb0,0xd8,0xf4))): p[x,y]=col+(255,)
    d.polygon(oct_pts(46,14),outline=SOUT);d.polygon(oct_pts(35,10),outline=SOUT);d.polygon(oct_pts(31,9),outline=(0x2e,0x5c,0x94))
    # светлая кромка бортика (сверху-слева)
    d.line([c-46+14,c-46+1,c+46-14,c-46+1],fill=STH);d.line([c-46+1,c-46+14,c-46+1,c+46-14],fill=STH)
    d.line([c-46+14,c-46,c-46,c-46+14],fill=STH)
    # заливка пробелов в углах: контур вокруг фигуры
    return im
FOUNTAIN=fountain()
# ===================================================== 3. ДЕРЕВЬЯ, КУСТЫ, КЛУМБЫ
LEAF=[(0x2a,0x40,0x22),(0x3a,0x58,0x2a),(0x4e,0x72,0x36),(0x68,0x8e,0x42),(0x86,0xaa,0x52)]
LEAF2=[(0x34,0x44,0x20),(0x48,0x5e,0x2a),(0x62,0x7e,0x36),(0x7e,0x9a,0x44),(0x98,0xb4,0x54)]  # чуть жёлтые
def canopy(W,H,r,clumps,R,cx,cy,pal,blk=2):
    """top-down крона: поле высот из «клякс», освещение сверху-слева, квантование блоками"""
    im=Image.new('RGBA',(W,H),(0,0,0,0));p=im.load()
    cl=[]
    for _ in range(clumps):
        a=r.uniform(0,2*math.pi);d_=R*0.62*math.sqrt(r.random())
        cl.append((cx+d_*math.cos(a),cy+d_*math.sin(a),r.uniform(R*0.28,R*0.46)))
    def height(x,y):
        h=0
        for (ax,ay,ar) in cl:
            dd=math.hypot(x-ax,y-ay)
            if dd<ar: h=max(h,math.sqrt(1-(dd/ar)**2)*ar*0.5)
        # общий купол
        dd=math.hypot(x-cx,y-cy)
        if dd<R: h=max(h,math.sqrt(1-(dd/R)**2)*R*0.25)
        return h
    for by in range(0,H,blk):
        for bx in range(0,W,blk):
            x=bx+blk/2;y=by+blk/2
            if math.hypot(x-cx,y-cy)>R*(0.97+0.05*math.sin(math.atan2(y-cy,x-cx)*5+cx)): continue
            hgt=height(x,y)
            hx=height(x+2,y)-height(x-2,y);hy=height(x,y+2)-height(x,y-2)
            lit=-(hx*0.7+hy*0.7)           # свет сверху-слева
            v=0.35+hgt/(R*0.45)*0.35+lit*0.12+(r.random()-0.5)*0.12
            idx=max(0,min(4,int(v*5)))
            col=pal[idx]
            for yy in range(by,by+blk):
                for xx in range(bx,bx+blk):
                    if xx<W and yy<H: p[xx,yy]=col+(255,)
    # световые «листья»
    for _ in range(int(R*1.2)):
        x=int(cx+r.uniform(-R,R)*0.7-R*0.15);y=int(cy+r.uniform(-R,R)*0.7-R*0.15)
        if 0<=x<W-1 and 0<=y<H and p[x,y][3] and sum(p[x,y][:3])>sum(pal[2]): p[x,y]=pal[4]+(255,);p[x+1,y]=pal[4]+(255,)
    outline(im,GOUT);return im
def tree(W,H,seed,pal,trunk=True):
    r=random.Random(seed);S=W;
    im=Image.new('RGBA',(W,H+ (H//6 if trunk else 0)),(0,0,0,0))
    R=W/2-2;cx=W/2;cy=H/2
    if trunk:
        d=ImageDraw.Draw(im);tw=max(6,W//7);ty=H-H//10
        d.rectangle([cx-tw//2-1,ty,cx+tw//2,im.height-1],fill=OUT)
        d.rectangle([cx-tw//2,ty,cx+tw//2-1,im.height-2],fill=(0x6a,0x46,0x2c));d.line([cx-tw//2,ty,cx-tw//2,im.height-2],fill=(0x88,0x5e,0x3a))
    im.alpha_composite(canopy(W,H,r,14 if W>64 else 9,R,cx,cy,pal))
    return drop_shadow(im,(W//8,H//8),70)
def bush(W,seed,pal,berries=False):
    r=random.Random(seed);im=canopy(W,W-4,r,6,W/2-2,W/2,(W-4)/2,pal)
    if berries:
        p=im.load()
        for _ in range(7):
            x=r.randrange(4,W-5);y=r.randrange(4,W-9)
            if p[x,y][3]: 
                p[x,y]=(0xd0,0x40,0x48,255);p[x+1,y]=(0xe0,0x68,0x60,255);p[x,y+1]=(0x90,0x28,0x34,255);p[x+1,y+1]=(0x90,0x28,0x34,255)
    return drop_shadow(im,(2,2),70)
def flowerbed(W,H,seed,cols):
    r=random.Random(seed);im,d=sprite(W,H);p=im.load()
    d.rectangle([0,0,W-1,H-1],fill=OUT)
    for y in range(1,H-1):
        for x in range(1,W-1): p[x,y]=r.choice([(0x6a,0x48,0x2c),(0x5e,0x3e,0x26),(0x74,0x50,0x32)])+(255,)
    d.rectangle([0,0,W-1,H-1],outline=SOUT)
    # каменная окантовка
    for x in range(0,W):
        for y in (0,1,H-2,H-1): p[x,y]=stone_pix(r)+(255,)
    for y in range(0,H):
        for x in (0,1,W-2,W-1): p[x,y]=stone_pix(r)+(255,)
    d.rectangle([0,0,W-1,H-1],outline=SOUT);d.rectangle([2,2,W-3,H-3],outline=STL)
    for _ in range(W*H//40):
        x=r.randrange(4,W-5);y=r.randrange(4,H-6);col=r.choice(cols)
        d.point((x,y+2),fill=(0x3a,0x5c,0x2a));d.point((x,y+1),fill=(0x4e,0x72,0x36))
        d.rectangle([x-1,y-1,x+1,y+1],fill=col);d.point((x,y),fill=mix(col,(255,255,255),0.5))
    return im
trees=[('tree_large',tree(96,96,1,LEAF)),('tree_large_b',tree(96,96,2,LEAF2)),('tree_medium',tree(64,64,3,LEAF)),('tree_medium_b',tree(64,64,4,LEAF2)),
       ('bush_round',bush(32,5,LEAF)),('bush_round_b',bush(28,6,LEAF2)),('bush_berries',bush(32,7,LEAF,True)),
       ('flowerbed_small',flowerbed(32,32,8,[(0xd8,0x48,0x58),(0xf0,0xd0,0x48),(0xe8,0xe8,0xf0)])),
       ('flowerbed_long',flowerbed(64,32,9,[(0x9a,0x58,0xd0),(0xf0,0xd0,0x48),(0xe8,0x88,0xa0)]))]
# ===================================================== 4. ПРОПСЫ
def barrel():
    W,H=24,28;im,d=sprite(W,H);p=im.load()
    d.rectangle([1,8,22,26],fill=OUT);d.ellipse([1,22,22,27],fill=OUT)
    for y in range(9,26):
        for x in range(2,22):
            col=WOOD[(x//3)%4]; col=mul(col,1+(-(x-12))/40.0*0.35); p[x,y]=tuple(int(v) for v in col)+(255,)
    d.ellipse([2,23,21,26],fill=WOOD[2])
    for y in (12,21):
        d.rectangle([1,y,22,y+1],fill=IRON);d.line([1,y,22,y],fill=IRONH)
    d.ellipse([0,2,23,14],fill=OUT);d.ellipse([1,3,22,13],fill=WOOD[3]);d.ellipse([4,5,19,11],fill=WOOD[0])
    for x in range(6,18,3): d.line([x,6,x,10],fill=WLO)
    d.arc([4,5,19,11],200,320,fill=WHI)
    return im
def crate():
    W,H=26,26;im,d=sprite(W,H);p=im.load()
    d.rectangle([0,0,25,25],fill=OUT)
    d.rectangle([1,1,24,10],fill=WOOD[3])      # верх
    for x in range(2,24,5): d.line([x,2,x,9],fill=WLO)
    d.line([1,1,24,1],fill=WHI)
    d.rectangle([1,11,24,24],fill=WOOD[0])      # передняя грань
    for y in range(12,24,4): d.line([2,y,23,y],fill=WLO)
    d.line([1,11,24,11],fill=WDK)
    d.rectangle([1,11,4,24],fill=WOOD[2]);d.rectangle([21,11,24,24],fill=WOOD[2])
    d.line([5,12,20,23],fill=WLO);d.line([20,12,5,23],fill=WLO)
    return im
def pile(fn,positions,W,H):
    im=Image.new('RGBA',(W,H),(0,0,0,0))
    for (x,y) in positions: im.alpha_composite(fn(),(x,y))
    return im
def lamp():
    W,H=20,52;im,d=sprite(W,H);p=im.load()
    g=Image.new('RGBA',(W,H),(0,0,0,0));gd=ImageDraw.Draw(g)
    for r_,a in ((9,28),(6,40)): gd.ellipse([10-r_,12-r_,10+r_,12+r_],fill=(0xff,0xd0,0x60,a))
    im.alpha_composite(g)
    d.rectangle([5,44,14,51],fill=OUT);d.rectangle([6,45,13,50],fill=ST[1]);d.line([6,45,13,45],fill=STH);d.line([6,50,13,50],fill=STL)
    d.rectangle([8,16,11,44],fill=OUT);d.rectangle([9,17,10,43],fill=IRON);d.line([9,17,9,43],fill=IRONH)
    d.rectangle([5,6,14,17],fill=OUT);d.rectangle([6,7,13,16],fill=(0xf4,0xc8,0x50));d.rectangle([8,9,11,14],fill=(0xff,0xf0,0xa0))
    d.line([6,7,6,16],fill=IRON);d.line([13,7,13,16],fill=IRON)
    d.polygon([(4,6),(15,6),(12,2),(7,2)],fill=OUT);d.polygon([(5,5),(14,5),(11,3),(8,3)],fill=IRON)
    d.rectangle([5,17,14,18],fill=OUT)
    return im
def torch():
    W,H=16,44;im,d=sprite(W,H)
    g=Image.new('RGBA',(W,H),(0,0,0,0));gd=ImageDraw.Draw(g);gd.ellipse([1,3,14,16],fill=(0xff,0xa0,0x40,40));im.alpha_composite(g)
    d.rectangle([6,14,9,41],fill=OUT);d.rectangle([7,15,8,40],fill=WOOD[0]);d.line([7,15,7,40],fill=WHI)
    d.rectangle([3,38,12,43],fill=OUT);d.rectangle([4,39,11,42],fill=ST[1])
    d.polygon([(3,12),(12,12),(10,17),(5,17)],fill=OUT);d.polygon([(4,12),(11,12),(9,16),(6,16)],fill=IRON)
    d.polygon([(8,2),(11,7),(10,12),(5,12),(4,7)],fill=(0xe0,0x50,0x20))
    d.polygon([(8,4),(10,8),(9,12),(6,12),(5,8)],fill=(0xff,0x9a,0x30));d.polygon([(8,7),(9,10),(8,12),(7,12),(6,10)],fill=(0xff,0xe8,0x80))
    return im
def bench_h():
    W,H=48,20;im,d=sprite(W,H)
    for x in (4,40): d.rectangle([x,11,x+3,19],fill=OUT);d.rectangle([x+1,12,x+2,18],fill=WOOD[2])
    d.rectangle([0,1,47,13],fill=OUT)
    for i,y in enumerate((2,6,10)):
        d.rectangle([1,y,46,y+3],fill=WOOD[i%3]);d.line([1,y,46,y],fill=WHI);d.line([1,y+3,46,y+3],fill=WLO)
    for x in (12,23,35): d.point((x,3),fill=WLO);d.point((x+5,7),fill=WLO)
    d.rectangle([0,14,47,15],fill=OUT);d.rectangle([1,14,46,14],fill=WOOD[2])
    return im
def bench_v():
    W,H=20,48;im,d=sprite(W,H)
    for y in (4,40): d.rectangle([13,y,18,y+3],fill=OUT);d.rectangle([14,y,17,y+2],fill=WOOD[2])
    d.rectangle([2,0,15,47],fill=OUT)
    for i,x in enumerate((3,7,11)):
        d.rectangle([x,1,x+3,46],fill=WOOD[i%3]);d.line([x,1,x,46],fill=WHI);d.line([x+3,1,x+3,46],fill=WLO)
    d.rectangle([14,2,18,45],fill=OUT);d.rectangle([15,3,17,44],fill=WOOD[2])
    return im
def well():
    W,H=48,60;im,d=sprite(W,H);p=im.load();r=random.Random(3)
    d.ellipse([3,28,44,52],fill=OUT);d.rectangle([3,38,44,48],fill=OUT)
    for y in range(36,50):
        for x in range(4,44): p[x,y]=mul(stone_pix(r),0.95-(x-4)/90.0*0.3)+(255,)
    for y in range(36,50,5): d.line([4,y,43,y],fill=STL)
    for x in range(8,44,9): d.line([x,36,x,41],fill=STL)
    d.ellipse([4,43,43,52],fill=ST[0],outline=SOUT)
    d.ellipse([3,25,44,45],fill=OUT);d.ellipse([4,26,43,44],fill=ST[2])
    d.ellipse([9,29,38,41],fill=OUT);d.ellipse([10,30,37,40],fill=(0x2a,0x50,0x7c));d.arc([12,31,34,39],190,300,fill=(0x6e,0xb0,0xe8))
    for x in (6,38): d.rectangle([x,8,x+3,40],fill=OUT);d.rectangle([x+1,9,x+2,39],fill=WOOD[0]);d.line([x+1,9,x+1,39],fill=WHI)
    d.rectangle([5,12,42,15],fill=OUT);d.rectangle([6,13,41,14],fill=WOOD[3])
    d.polygon([(1,10),(46,10),(40,1),(7,1)],fill=OUT);d.polygon([(3,9),(44,9),(39,2),(8,2)],fill=(0xb8,0x5c,0x3c))
    for y in (4,7): d.line([6,y,41,y],fill=(0x8a,0x3c,0x28))
    d.line([8,2,39,2],fill=(0xd2,0x7a,0x50))
    d.line([24,15,24,26],fill=(0xd8,0xc8,0x98));d.rectangle([21,26,27,31],fill=OUT);d.rectangle([22,27,26,30],fill=WOOD[1])
    return im
def cart():
    W,H=64,44;im,d=sprite(W,H);r=random.Random(9)
    d.line([0,22,14,22],fill=OUT,width=3);d.line([0,22,14,22],fill=WOOD[1],width=1)   # оглобли
    d.rectangle([10,6,62,30],fill=OUT);d.rectangle([11,7,61,22],fill=(0x5e,0x40,0x2a))   # дно изнутри
    for x in range(14,60,6): d.line([x,8,x,21],fill=(0x4a,0x30,0x20))
    for i in range(3): d.ellipse([18+i*13,10,28+i*13,19],fill=(0xc8,0xa8,0x50));d.ellipse([20+i*13,11,27+i*13,17],fill=(0xe0,0xc8,0x70))   # сено
    d.rectangle([11,22,61,31],fill=OUT)
    for i,y in enumerate((23,27)): d.rectangle([12,y,60,y+3],fill=WOOD[i%3]);d.line([12,y,60,y],fill=WHI)
    d.rectangle([8,6,12,30],fill=WOOD[2]);d.rectangle([60,6,63,30],fill=WOOD[2])
    for cx in (22,50):
        d.ellipse([cx-9,24,cx+9,42],fill=OUT);d.ellipse([cx-8,25,cx+8,41],fill=WOOD[0]);d.ellipse([cx-3,30,cx+3,36],fill=OUT);d.ellipse([cx-2,31,cx+2,35],fill=IRON)
        for a in range(0,360,45): d.line([cx,33,cx+8*math.cos(math.radians(a)),33+8*math.sin(math.radians(a))],fill=WLO)
        d.arc([cx-8,25,cx+8,41],190,290,fill=WHI)
    return im
def signpost():
    W,H=32,52;im,d=sprite(W,H)
    d.ellipse([8,46,24,51],fill=ST[0],outline=SOUT)
    d.rectangle([14,4,18,48],fill=OUT);d.rectangle([15,5,17,47],fill=WOOD[0]);d.line([15,5,15,47],fill=WHI)
    d.polygon([(2,10),(22,10),(26,14),(22,18),(2,18)],fill=OUT);d.polygon([(3,11),(21,11),(24,14),(21,17),(3,17)],fill=WOOD[3]);d.line([3,11,21,11],fill=WHI)
    d.polygon([(30,24),(10,24),(6,28),(10,32),(30,32)],fill=OUT);d.polygon([(29,25),(11,25),(8,28),(11,31),(29,31)],fill=WOOD[1]);d.line([11,25,29,25],fill=WHI)
    for (x,y) in ((19,14),(7,14),(13,28),(25,28)): d.point((x,y),fill=IRON)
    for x in range(6,18,3): d.point((x,13),fill=WLO)
    for x in range(14,26,3): d.point((x,27),fill=WLO)
    d.rectangle([13,2,19,5],fill=OUT);d.rectangle([14,3,18,4],fill=WOOD[3])
    return im
def stall(c1,c2,goods):
    W,H=64,52;im,d=sprite(W,H);r=random.Random(21)
    for x in (4,58): d.rectangle([x,12,x+2,46],fill=OUT);d.rectangle([x+1,13,x+1,45],fill=WOOD[2])
    d.rectangle([2,32,61,50],fill=OUT)
    d.rectangle([3,33,60,38],fill=WOOD[3]);d.line([3,33,60,33],fill=WHI)       # столешница
    for i,x in enumerate(range(5,58,6)):
        gc=goods[i%len(goods)];d.rectangle([x,29,x+4,33],fill=OUT);d.rectangle([x+1,30,x+3,32],fill=gc);d.point((x+1,30),fill=mix(gc,(255,255,255),0.5))
    d.rectangle([3,39,60,49],fill=WOOD[0])
    for x in range(8,60,10): d.line([x,39,x,49],fill=WLO)
    d.line([3,39,60,39],fill=WLO);d.rectangle([3,47,60,49],fill=WOOD[2])
    # тент (вид сверху-спереди)
    d.polygon([(0,2),(63,2),(63,22),(0,22)],fill=OUT)
    for i in range(0,64,8):
        col=c1 if (i//8)%2==0 else c2
        d.rectangle([max(i,1),3,min(i+7,62),20],fill=col);d.line([max(i,1),3,min(i+7,62),3],fill=mix(col,(255,255,255),0.3))
    for i in range(0,64,8):
        col=c1 if (i//8)%2==0 else c2
        d.polygon([(i,20),(i+8,20),(i+7,25),(i+4,27),(i+1,25)],fill=OUT);d.polygon([(i+1,20),(i+7,20),(i+6,24),(i+4,25),(i+2,24)],fill=mul(col,0.85))
    return im
RED=(0xb8,0x5c,0x3c);CREAM=(0xe0,0xd2,0xaa);BLUEC=(0x4a,0x6a,0x9c)
props=[('barrel',barrel()),('crate',crate()),('barrels_pile',pile(barrel,[(0,12),(22,12),(11,0)],46,40)),
       ('crates_pile',pile(crate,[(0,14),(24,14),(12,2)],50,40)),
       ('lamp_post',lamp()),('torch_post',torch()),('bench_horizontal',bench_h()),('bench_vertical',bench_v()),
       ('well',well()),('cart',cart()),('signpost',signpost()),
       ('stall_red',stall(RED,CREAM,[(0xd0,0x40,0x48),(0xe0,0xa0,0x40),(0x70,0xa0,0x40)])),
       ('stall_blue',stall(BLUEC,CREAM,[(0xe8,0xd0,0x60),(0xc0,0x7a,0x50),(0x90,0x60,0xb0)]))]
objects=[('fountain',FOUNTAIN)]+trees+props
# каждому объекту — контур по краю для props без контура не добавляем (уже нарисован)
# ===================================================== упаковка спрайт-листа + JSON
PAD=4;SW=640;x=y=PAD;rowh=0;meta=[]
objects_sorted=sorted(objects,key=lambda t:-t[1].height)
pos={}
for nm,im in objects_sorted:
    if x+im.width+PAD>SW: x=PAD;y+=rowh+PAD;rowh=0
    pos[nm]=(x,y);x+=im.width+PAD;rowh=max(rowh,im.height)
SH=y+rowh+PAD
atlas=Image.new('RGBA',(SW,SH),(0,0,0,0))
for nm,im in objects:
    atlas.alpha_composite(im,pos[nm]);im.save(f'objects/{nm}.png')
    meta.append({"name":nm,"x":pos[nm][0],"y":pos[nm][1],"w":im.width,"h":im.height})
atlas.save('objects_atlas.png')
json.dump({"tile_size":TS,
 "tileset":{"image":"path_tileset.png","bitmask":"N=1,E=2,S=4,W=8 (бит = дорога продолжается в эту сторону)","columns":16,"tiles":tiles_meta},
 "atlas":{"image":"objects_atlas.png","width":SW,"height":SH,"sprites":meta}},open('assets.json','w'),indent=1,ensure_ascii=False)
# превью
for nm,sc in (('path_tileset',3),('objects_atlas',3)):
    im=Image.open(nm+'.png');b=im.resize((im.width*sc,im.height*sc),Image.NEAREST)
    bg=Image.new('RGBA',b.size,(255,255,255,255));bg.alpha_composite(b);bg.convert('RGB').save(f'preview_{nm}_{sc}x_white.png')
    g=Image.new('RGBA',b.size,(0x80,0x88,0x50,255));g.alpha_composite(b);g.convert('RGB').save(f'preview_{nm}_{sc}x_grass.png')
print('ok',len(tiles_meta),'tiles',len(meta),'sprites',SW,SH)
