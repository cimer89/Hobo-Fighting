# Wspólne funkcje rysowania szkiców (Pillow)
import math
from PIL import Image, ImageDraw, ImageFont
FB = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
FR = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
ANTON = None
import os
_here = os.path.dirname(__file__)
_anton = os.path.abspath(os.path.join(_here, '../../fonts/Anton-Regular.ttf'))
def font(sz, bold=True, title=False):
    if title and os.path.exists(_anton):
        return ImageFont.truetype(_anton, sz)
    return ImageFont.truetype(FB if bold else FR, sz)
INK = (43, 27, 16)
PAPER = (247, 238, 220)
COL = {'Wiatrak':'#3b6fd4','Długi':'#6b8f3e','Żyleta':'#e0a81c','Byku':'#e07a1a','Ciotka':'#8a4fc7',
       'Pasterz':'#c8a26b','Truchel':'#19b5a5','Przemo':'#d9544f'}
def hexrgb(h):
    h = h.lstrip('#'); return tuple(int(h[i:i+2],16) for i in (0,2,4))
def hex_corners(cx, cy, s, sy=1.0):
    return [(cx + s*math.cos(math.radians(60*i)), cy + s*math.sin(math.radians(60*i))*sy) for i in range(6)]
def hex_center(q, r, s, ox, oy, sy=1.0):
    return ox + 1.5*s*q, oy + math.sqrt(3)*s*(r + q/2)*sy
def board(radius):
    return [(q, r) for q in range(-radius, radius+1) for r in range(max(-radius, -q-radius), min(radius, -q+radius)+1)]
def hdist(q, r):
    return max(abs(q), abs(r), abs(q+r))
def text_c(d, xy, t, f, fill=INK, stroke=0, sfill=(255,255,255)):
    x, y = xy; b = d.textbbox((0,0), t, font=f, stroke_width=stroke)
    d.text((x-(b[2]-b[0])/2, y-(b[3]-b[1])/2-b[1]), t, font=f, fill=fill, stroke_width=stroke, stroke_fill=sfill)
def button(d, box, label, fill, f=None, txt=(255,255,255), r=22, outline=INK, w=4, sub=None):
    d.rounded_rectangle(box, r, fill=fill, outline=outline, width=w)
    f = f or font(30)
    cx, cy = (box[0]+box[2])/2, (box[1]+box[3])/2
    if sub:
        text_c(d, (cx, cy-12), label, f, txt); text_c(d, (cx, cy+20), sub, font(18, False), txt)
    else:
        text_c(d, (cx, cy), label, f, txt)
def dim(d, a, b, label, col=(200,0,120), off=0, vertical=False):
    """linia wymiarowa z opisem (px)"""
    (x1,y1),(x2,y2) = a, b
    d.line([a,b], fill=col, width=2)
    for p in (a,b):
        if vertical: d.line([(p[0]-8,p[1]),(p[0]+8,p[1])], fill=col, width=2)
        else: d.line([(p[0],p[1]-8),(p[0],p[1]+8)], fill=col, width=2)
    f = font(15)
    mx, my = (x1+x2)/2, (y1+y2)/2
    b2 = d.textbbox((0,0), label, font=f)
    w, h = b2[2]-b2[0], b2[3]-b2[1]
    if vertical:
        d.rectangle([mx+4, my-h/2-3, mx+8+w+4, my+h/2+3], fill=(255,255,255))
        d.text((mx+8, my-h/2-b2[1]), label, font=f, fill=col)
    else:
        d.rectangle([mx-w/2-3, my-h-10, mx+w/2+3, my-4], fill=(255,255,255))
        d.text((mx-w/2, my-h-7-b2[1]), label, font=f, fill=col)
def safe_overlay(img, top=80, bottom=48, col=(255,0,80,60)):
    ov = Image.new('RGBA', img.size, (0,0,0,0)); d = ImageDraw.Draw(ov)
    W, H = img.size
    d.rectangle([0,0,W,top], fill=col); d.rectangle([0,H-bottom,W,H], fill=col)
    for y in range(0, top, 12): d.line([(0,y),(W,y+12)], fill=(255,0,80,90))
    img.alpha_composite(ov)
    d2 = ImageDraw.Draw(img)
    d2.text((10, top-22), f'SAFE AREA górna {top}px (notch/pasek stanu)', font=font(14), fill=(170,0,60))
    d2.text((10, H-bottom+14), f'SAFE AREA dolna {bottom}px (pasek gestów)', font=font(14), fill=(170,0,60))
