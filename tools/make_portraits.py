"""Builds the 21 character portraits (levels 1-20 plus the crowned Final Form).

Layers, back to front: the rank's region background (from art/bg_*.png), light
beams, a crest ring with one dot per level and the rank's flat icon, a pedestal,
a laurel wreath (leaf pairs reset on promotion, one more pair every other level),
the 3D-rendered chess piece with a glow, sparkles, and a frame whose metal climbs
from wood to bronze, silver and gold. Queen levels 16-20 each add an upgrade.

Usage:
    python tools/make_portraits.py <SBS 2D Chess Pack>/Isometric/Pieces art art/portraits

Pieces: "2D Chess Pack" by Screaming Brain Studios (CC0). Needs Pillow.
"""
import sys,math,random
from PIL import Image,ImageDraw,ImageFilter,ImageChops,ImageEnhance,ImageFont
W,H=520,380
CELLS={'pawn':(0,3),'knight':(1,1),'bishop':(0,0),'rook':(3,2),'queen':(2,2)}
MAT={'pawn':'Wood 1','knight':'Rust 1','bishop':'Plastic 1','rook':'Marble 1','queen':'Marble 1'}
BG={'pawn':'bg_stone','knight':'bg_wood','bishop':'bg_slate','rook':'bg_slate','queen':'bg_final'}
def rank_of(lv):
    return 'pawn' if lv<4 else 'knight' if lv<8 else 'bishop' if lv<12 else 'rook' if lv<15 else 'queen'
def tier(lv,final=False):
    # frame metal climbs level by level: wood, bronze, silver, gold, royal gold
    if final: return (255,206,40),(255,240,150)
    stops=[(1,(110,72,40)),(5,(176,110,60)),(9,(190,196,208)),(15,(232,186,40)),(20,(255,206,40))]
    for (a,ca),(b,cb) in zip(stops,stops[1:]):
        if a<=lv<=b:
            t=(lv-a)/(b-a); c=tuple(int(ca[i]+(cb[i]-ca[i])*t) for i in range(3))
            return c,tuple(min(255,int(v*1.35)) for v in c)
def sbs(piece):
    im=Image.open(f'{SBS}/White/White - {MAT[piece]}.png').convert('RGB')
    cx,cy=CELLS[piece]; c=im.crop((cx*128,cy*128,cx*128+128,cy*128+128))
    a=c.convert('L').point(lambda v:255 if v>6 else 0).filter(ImageFilter.MinFilter(3))
    c=c.convert('RGBA'); c.putalpha(a); return c.crop(c.getbbox())
def icon(piece):
    im=Image.open(f'{ART}/icons/chess_{piece}.png').convert('RGBA'); return im.crop(im.getbbox())
def blur_glow(size,draw_fn,radius):
    g=Image.new('RGBA',size,(0,0,0,0)); draw_fn(ImageDraw.Draw(g)); return g.filter(ImageFilter.GaussianBlur(radius))
def scene(piece,lv,final,variant):
    if variant=='plain':
        img=Image.new('RGBA',(W,H),(30,26,38,255))
    else:
        bg=Image.open(f"{ART}/{'bg_secret' if final else BG[piece]}.png").convert('RGBA')
        s=W/bg.width*1.6; bg=bg.resize((int(bg.width*s),int(bg.height*s)),Image.LANCZOS)
        x0=(bg.width-W)//2; img=bg.crop((x0,int(bg.height*0.18),x0+W,int(bg.height*0.18)+H))
        img=img.filter(ImageFilter.GaussianBlur(2.2))
        img=ImageEnhance.Brightness(img).enhance(0.55)
    # vignette
    v=Image.new('L',(W,H),0); ImageDraw.Draw(v).ellipse([-80,-60,W+80,H+90],fill=255)
    v=v.filter(ImageFilter.GaussianBlur(60)); dark=Image.new('RGBA',(W,H),(0,0,0,255))
    img=Image.composite(img,dark,v)
    return img
def sigil(img,piece,lv,col,final):
    # the flat Kenney icon as a glowing crest in a ring behind the 3D piece (combining both styles)
    cx,cy=W//2,H//2-30; r=118
    ring=Image.new('RGBA',(W,H),(0,0,0,0)); d=ImageDraw.Draw(ring)
    d.ellipse([cx-r,cy-r,cx+r,cy+r],outline=col+(200,),width=4)
    d.ellipse([cx-r+12,cy-r+12,cx+r-12,cy+r-12],outline=col+(110,),width=2)
    for k in range(min(lv,20)):  # one dot per level, clockwise from the medallion
        a=-math.pi/2+math.radians(24)+k*math.radians(312/19); x=cx+math.cos(a)*(r-6); y=cy+math.sin(a)*(r-6)
        d.ellipse([x-4,y-4,x+4,y+4],fill=col+(255,))
    mx,my,mr=cx,cy-r,26
    d.ellipse([mx-mr,my-mr,mx+mr,my+mr],fill=(20,16,24,255),outline=col+(255,),width=3)
    ic=icon('queen' if final else piece); s2=34/ic.height; ic=ic.resize((max(1,int(ic.width*s2)),34),Image.LANCZOS)
    tint=Image.new('RGBA',ic.size,col+(255,)); ic=Image.composite(ImageChops.multiply(ic,tint),ic,ic.split()[3])
    ring.alpha_composite(ic,(mx-ic.width//2,my-ic.height//2))
    glow=ring.filter(ImageFilter.GaussianBlur(6))
    img=Image.alpha_composite(img,glow); return Image.alpha_composite(img,ring)
def rays(img,lv,col):
    n=4+lv//2; rl=Image.new('RGBA',(W,H),(0,0,0,0)); d=ImageDraw.Draw(rl); cx,cy=W/2,H-120
    for k in range(n):
        a=-math.pi/2+(k-(n-1)/2)*0.22
        d.polygon([(cx,cy),(cx+math.cos(a-0.05)*500,cy+math.sin(a-0.05)*500),(cx+math.cos(a+0.05)*500,cy+math.sin(a+0.05)*500)],fill=col+(int(10+lv*1.5),))
    return Image.alpha_composite(img,rl.filter(ImageFilter.GaussianBlur(8)))
def banner(img):
    d=ImageDraw.Draw(img); cx=W/2
    d.polygon([(cx-70,18),(cx+70,18),(cx+70,250),(cx,215),(cx-70,250)],fill=(120,20,34,255),outline=(232,186,40,255))
    d.line([(cx-60,30),(cx+60,30)],fill=(232,186,40,255),width=3)
    return img
def halo(img):
    g=Image.new('RGBA',(W,H),(0,0,0,0)); d=ImageDraw.Draw(g); cx,cy=W/2,78
    d.ellipse([cx-70,cy-16,cx+70,cy+16],outline=(255,236,150,255),width=5)
    return Image.alpha_composite(Image.alpha_composite(img,g.filter(ImageFilter.GaussianBlur(7))),g)
def outer_ring(img,col):
    g=Image.new('RGBA',(W,H),(0,0,0,0)); d=ImageDraw.Draw(g); cx,cy,r=W//2,H//2-30,140
    d.arc([cx-r,cy-r,cx+r,cy+r],start=-60,end=240,fill=col+(200,),width=3)
    for k in range(12):
        a=math.radians(-60+k*300/11); d.regular_polygon((cx+math.cos(a)*r,cy+math.sin(a)*r,5),4,fill=col+(255,))
    return Image.alpha_composite(img,g)
def pedestal(img,lv,col):
    d=ImageDraw.Draw(img); top=(70,64,76) if lv<9 else (120,124,134) if lv<15 else (150,118,40)
    d.rectangle([W/2-115,H-62,W/2+115,H],fill=tuple(int(c*0.45) for c in top))
    d.ellipse([W/2-115,H-86,W/2+115,H-40],fill=top,outline=col,width=3)
    if lv>=9: d.ellipse([W/2-100,H-80,W/2+100,H-46],outline=tuple(min(255,int(c*1.2)) for c in col),width=1)
    if lv>=18:  # gold trim and a gem on the pedestal front
        d.line([(W/2-115,H-44),(W/2+115,H-44)],fill=(255,220,90),width=3)
        d.polygon([(W/2,H-54),(W/2+9,H-44),(W/2,H-34),(W/2-9,H-44)],fill=(230,40,70),outline=(255,220,90))
    return img
RANK_START={'pawn':1,'knight':4,'bishop':8,'rook':12,'queen':15}
RANK_INDEX={'pawn':0,'knight':1,'bishop':2,'rook':3,'queen':4}
LEAF={'pawn':(118,170,84),'knight':(64,140,80),'bishop':(150,178,150),'rook':(200,206,214),'queen':(240,196,40)}
def leaf_pairs(lv):
    r=rank_of(lv); k=lv-RANK_START[r]
    return RANK_INDEX[r]+(k+1)//2
def laurel(img,lv,col_unused,final=False):
    r=rank_of(lv); col=(255,214,60) if final else LEAF[r]
    pairs=leaf_pairs(lv)+(1 if final else 0)
    cx,cy,rx,ry=W/2,H-150,160,118
    edge=tuple(int(c*0.55) for c in col)
    def pt(deg,side):
        a=math.radians(deg); return (cx+side*math.cos(a)*rx*-1, cy-math.sin(a)*ry)
    START,STEP=212,13
    if pairs:
        last=START-(pairs-1)*STEP
        for side in (-1,1):
            pts=[pt(START+10-(START+10-last+6)*t/20,side) for t in range(21)]
            ImageDraw.Draw(img).line(pts,fill=edge+(255,),width=3)
    for j in range(pairs):
        deg=START-j*STEP  # one leaf per side per step, climbing from beside the pedestal
        for side in (-1,1):
            x,y=pt(deg,side); nx,ny=pt(deg-4,side)
            grow=math.degrees(math.atan2(ny-y,nx-x))
            a=grow+(-30 if side<0 else 30)*(1 if j%2==0 else -1)  # alternate leaves out and in
            leaf=Image.new('RGBA',(38,16),(0,0,0,0)); ld=ImageDraw.Draw(leaf)
            ld.ellipse([0,0,37,15],fill=col+(255,),outline=edge+(255,),width=2); ld.line([(4,8),(33,8)],fill=edge+(255,),width=1)
            rl=leaf.rotate(-a,expand=True,resample=Image.BICUBIC)
            ox=math.cos(math.radians(a))*16; oy=math.sin(math.radians(a))*16
            img.alpha_composite(rl,(int(x+ox-rl.width/2),int(y+oy-rl.height/2)))
    return img
def rim(piece_img,col,width,pad=30):
    # glow around the piece's outline (on a padded canvas so it isn't clipped to a box)
    a=Image.new('L',(piece_img.width+pad*2,piece_img.height+pad*2),0); a.paste(piece_img.split()[3],(pad,pad))
    big=a.filter(ImageFilter.MaxFilter(width*2+1)).filter(ImageFilter.GaussianBlur(width))
    g=Image.new('RGBA',a.size,col+(255,)); g.putalpha(big); return g
def sparkles(img,lv,col,seed):
    rnd=random.Random(seed); d=ImageDraw.Draw(img)
    for k in range(2+lv//2):
        x=rnd.uniform(40,W-40); y=rnd.uniform(30,H-110); s=rnd.uniform(2,4.5)
        d.polygon([(x,y-s*2),(x+s*0.5,y-s*0.5),(x+s*2,y),(x+s*0.5,y+s*0.5),(x,y+s*2),(x-s*0.5,y+s*0.5),(x-s*2,y),(x-s*0.5,y-s*0.5)],fill=(255,250,220,170))
    return img
def frame(img,lv,col,light,final):
    d=ImageDraw.Draw(img); dark=tuple(int(c*0.45) for c in col)
    d.rectangle([0,0,W-1,H-1],outline=dark,width=16); d.rectangle([5,5,W-6,H-6],outline=col,width=7)
    d.rectangle([14,14,W-15,H-15],outline=light,width=2)
    # corner studs appear at Lv5, gems at Lv9, crowns at Lv15
    for (x,y) in [(8,8),(W-9,8),(8,H-9),(W-9,H-9)]:
        if lv>=5: d.ellipse([x-9,y-9,x+9,y+9],fill=col,outline=dark,width=2)
        if lv>=9: d.ellipse([x-5,y-5,x+5,y+5],fill=(70,140,255) if lv<15 else (230,40,70))
    # level plate at the bottom
    F=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',20)
    txt='FINAL' if final else f'LV {lv}'; tw=d.textlength(txt,font=F)
    d.rounded_rectangle([W/2-tw/2-14,H-30,W/2+tw/2+14,H-4],6,fill=dark,outline=light,width=2)
    if lv>=20 or final: d.rounded_rectangle([W/2-tw/2-19,H-35,W/2+tw/2+19,H+1],8,outline=(255,236,150),width=2)
    d.text((W/2,H-17),txt,font=F,fill=light,anchor='mm')
    return img
HEIGHT={'pawn':170,'knight':205,'bishop':228,'rook':205,'queen':245}
def portrait(lv,variant,final=False):
    piece=rank_of(lv); col,light=tier(lv,final)
    img=scene(piece,lv,final,variant)
    if variant=='combined' and (lv>=16 or final): img=banner(img)
    if variant=='combined' and (lv>=19 or final): img=halo(img)
    if variant in ('heraldic','combined'): img=sigil(img,piece,lv,col,final)
    if variant=='combined' and (lv>=17 or final): img=outer_ring(img,col)
    if variant in ('scene','combined'): img=rays(img,lv,light)
    img=pedestal(img,lv,col)
    if variant=='combined': img=laurel(img,lv,None,final)
    p=sbs(piece)
    if final:
        p=Image.composite(ImageChops.multiply(p,Image.new('RGBA',p.size,(255,205,70,255))),p,p.split()[3])
    s=HEIGHT[piece]/p.height; p=p.resize((int(p.width*s),HEIGHT[piece]),Image.LANCZOS)
    al=p.split()[3]; p=p.convert('RGB').filter(ImageFilter.UnsharpMask(1.5,60,2)).convert('RGBA'); p.putalpha(al.point(lambda v:255 if v>128 else 0))
    px,py=int(W/2-p.width/2),int(H-64-p.height)
    if variant!='plain':
        r=rim(p,light,3+lv//4); rp=Image.new('RGBA',(W,H),(0,0,0,0)); rp.alpha_composite(r,(px-30,py-30))
        rp.putalpha(rp.split()[3].point(lambda v:int(v*min(0.6,0.3+0.02*lv))))
        img=Image.alpha_composite(img,rp)
    img.alpha_composite(p,(px,py))
    if final:
        d=ImageDraw.Draw(img); cx=W/2; y=py-46
        d.polygon([(cx-40,y+36),(cx-46,y+2),(cx-20,y+18),(cx,y-8),(cx+20,y+18),(cx+46,y+2),(cx+40,y+36)],fill=(255,206,40),outline=(122,92,18))
        for x,yy in [(cx-46,y+2),(cx,y-8),(cx+46,y+2)]: d.ellipse([x-6,yy-6,x+6,yy+6],fill=(230,40,70))
    if variant!='plain': img=sparkles(img,lv,light,lv*7)
    return frame(img,lv,col,light,final)

if __name__ == "__main__":
    import os
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    SBS, ART, OUT = sys.argv[1:4]
    os.makedirs(OUT, exist_ok=True)
    for lv in range(1, 21):
        portrait(lv, 'combined').save(os.path.join(OUT, 'portrait_%02d.png' % lv))
    portrait(20, 'combined', True).save(os.path.join(OUT, 'portrait_final.png'))
    print('wrote 21 portraits to', OUT)
