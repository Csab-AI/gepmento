import cairocffi as cairo, math, sys
def rr(c,x,y,w,h,r):
    c.new_sub_path(); c.arc(x+w-r,y+r,r,-math.pi/2,0); c.arc(x+w-r,y+h-r,r,0,math.pi/2)
    c.arc(x+r,y+h-r,r,math.pi/2,math.pi); c.arc(x+r,y+r,r,math.pi,1.5*math.pi); c.close_path()
def ikon(path, S=1024, hatter=True):
    s=cairo.ImageSurface(cairo.FORMAT_ARGB32,S,S); c=cairo.Context(s); c.scale(S/1024,S/1024)
    if hatter:
        g=cairo.RadialGradient(512,430,60,512,512,760); g.add_color_stop_rgb(0,0.16,0.47,0.44); g.add_color_stop_rgb(1,0.05,0.16,0.20)
        rr(c,0,0,1024,1024,224); c.set_source(g); c.fill()
    cx,cy=512,512; Ro,Ri=410,262
    # mentőöv árnyéka
    for k in range(18):
        c.arc(cx+10,cy+22,Ro+18-k,0,2*math.pi); c.arc_negative(cx+10,cy+22,Ri-18+k,2*math.pi,0)
        c.set_source_rgba(0,0,0,0.018); c.fill()
    # mentőöv: fehér és zöld szakaszok
    c.new_path(); c.arc(cx,cy,Ro,0,2*math.pi); c.arc_negative(cx,cy,Ri,2*math.pi,0)
    g=cairo.LinearGradient(0,cy-Ro,0,cy+Ro); g.add_color_stop_rgb(0,1,1,1); g.add_color_stop_rgb(1,0.84,0.90,0.89); c.set_source(g); c.fill()
    for i in range(4):
        m=45+i*90; a0=math.radians(m-21); a1=math.radians(m+21)
        c.new_path(); c.arc(cx,cy,Ro,a0,a1); c.arc_negative(cx,cy,Ri,a1,a0); c.close_path()
        g=cairo.LinearGradient(0,cy-Ro,0,cy+Ro); g.add_color_stop_rgb(0,0.58,0.88,0.38); g.add_color_stop_rgb(1,0.30,0.66,0.24)
        c.set_source(g); c.fill()
    # kötél: a fehér szakaszok külső peremén
    c.set_line_width(12); c.set_source_rgb(0.97,0.76,0.36); c.set_line_cap(cairo.LINE_CAP_ROUND)
    for i in range(4):
        m=i*90
        c.new_path(); c.arc(cx,cy,Ro-26,math.radians(m-20),math.radians(m+20)); c.stroke()
        for e in (-20,20):
            a=math.radians(m+e); c.new_path(); c.arc(cx+(Ro-26)*math.cos(a),cy+(Ro-26)*math.sin(a),9,0,2*math.pi); c.fill()
    # fényes perem
    c.set_line_cap(cairo.LINE_CAP_BUTT); c.set_line_width(6); c.set_source_rgba(1,1,1,0.35); c.arc(cx,cy,Ro-4,math.radians(200),math.radians(320)); c.stroke()
    # laptop a közepén
    sw,sh=330,212; sx,sy=cx-sw/2,cy-sh/2-28
    rr(c,sx-14,sy-14,sw+28,sh+28,26); c.set_source_rgb(0.93,0.96,0.95); c.fill()
    g=cairo.LinearGradient(0,sy,0,sy+sh); g.add_color_stop_rgb(0,0.10,0.30,0.34); g.add_color_stop_rgb(1,0.05,0.18,0.22)
    rr(c,sx,sy,sw,sh,12); c.set_source(g); c.fill()
    # talp
    c.move_to(cx-222,sy+sh+22); c.line_to(cx+222,sy+sh+22); c.line_to(cx+200,sy+sh+54); c.line_to(cx-200,sy+sh+54); c.close_path()
    g=cairo.LinearGradient(0,sy+sh+22,0,sy+sh+54); g.add_color_stop_rgb(0,0.93,0.96,0.95); g.add_color_stop_rgb(1,0.70,0.78,0.77); c.set_source(g); c.fill()
    rr(c,cx-40,sy+sh+22,80,10,4); c.set_source_rgb(0.62,0.70,0.69); c.fill()
    # újraindítás-jel a képernyőn (zöld, ragyog)
    ax,ay,ar=cx,sy+sh/2+4,64
    for k,al in [(26,0.06),(18,0.10),(10,0.16)]:
        c.set_line_width(22+k); c.set_source_rgba(0.55,0.90,0.40,al); c.arc(ax,ay,ar,math.radians(-50),math.radians(230)); c.stroke()
    c.set_line_width(22); c.set_line_cap(cairo.LINE_CAP_ROUND); c.set_source_rgb(0.60,0.92,0.42)
    c.arc(ax,ay,ar,math.radians(-50),math.radians(230)); c.stroke()
    t=math.radians(-50); px,py=ax+ar*math.cos(t),ay+ar*math.sin(t)
    tx,ty=math.sin(t),-math.cos(t)   # óramutatóval ellentétes irányú érintő (az ív kezdete felé)
    nx,ny=math.cos(t),math.sin(t)
    c.move_to(px+tx*40,py+ty*40); c.line_to(px+nx*30-tx*4,py+ny*30-ty*4); c.line_to(px-nx*30-tx*4,py-ny*30-ty*4); c.close_path(); c.fill()
    s.write_to_png(path)
if __name__=='__main__': ikon(sys.argv[1])
