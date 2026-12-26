import random, math
W,H=1600,900
def svg(name,defs,body):
    open(name+".html","w").write(f'<!doctype html><style>*{{margin:0}}body{{width:{W}px;height:{H}px;overflow:hidden;background:#000}}</style><svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}"><defs>{defs}<filter id="b4"><feGaussianBlur stdDeviation="4"/></filter><filter id="b12" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="12"/></filter><filter id="b40" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="40"/></filter></defs>{body}</svg>')
def lin(i,stops,x2=0,y2=1): return f'<linearGradient id="{i}" x1="0" y1="0" x2="{x2}" y2="{y2}">'+"".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o,c,a in stops)+'</linearGradient>'
def rad(i,stops): return f'<radialGradient id="{i}">'+"".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o,c,a in stops)+'</radialGradient>'

# People as simple silhouettes, no faces. Feet at (x,y), height about 430.
def man(x,y,s,flip,fill,rim):
    f=-1 if flip else 1
    return f'''<g transform="translate({x},{y}) scale({f*s},{s})" fill="{fill}">
<path d="M-8,-432 C22,-436 38,-416 36,-390 C35,-366 22,-348 4,-346 C-16,-346 -30,-362 -31,-388 C-32,-414 -26,-430 -8,-432Z"/>
<path d="M-14,-356 L16,-356 L20,-330 C52,-322 70,-306 76,-274 L86,-176 C88,-160 72,-150 62,-160 L54,-200 L52,-150 L-54,-150 L-56,-214 L-66,-150 C-70,-138 -90,-142 -88,-158 L-76,-276 C-72,-306 -52,-322 -18,-330Z"/>
<path d="M-52,-160 L52,-160 L48,-8 L62,0 L12,0 L4,-120 L-6,0 L-54,0 L-42,-8Z"/>
<path d="M36,-392 C36,-366 24,-348 6,-346 M20,-330 C52,-322 70,-306 76,-274 L86,-176" fill="none" stroke="{rim}" stroke-width="5" stroke-linecap="round" opacity=".8"/>
<path d="M4,-328 L18,-326 L10,-262Z" fill="#e9dccb" opacity=".85"/></g>'''
def woman(x,y,s,flip,fill,rim,hair):
    f=-1 if flip else 1
    return f'''<g transform="translate({x},{y}) scale({f*s},{s})" fill="{fill}">
<path d="M-4,-418 C30,-420 40,-396 36,-374 C34,-350 22,-336 6,-334 C-14,-334 -26,-350 -28,-374Z" fill="{rim}" opacity=".9"/>
<path d="M2,-424 C34,-424 42,-402 34,-392 C18,-398 2,-394 -4,-380 C-2,-350 -8,-324 -26,-312 C-52,-318 -50,-350 -44,-378 C-40,-408 -24,-424 2,-424Z" fill="{hair}"/>
<path d="M-10,-344 L14,-344 L16,-322 C44,-314 54,-300 56,-276 L50,-222 L78,-196 C86,-186 76,-176 66,-180 L28,-206 L34,-168 C54,-120 58,-84 58,-58 L-52,-58 C-52,-92 -46,-130 -30,-172 L-40,-240 L-50,-276 C-50,-302 -34,-316 -12,-322Z"/>
<path d="M-24,-60 L-2,-60 L-6,-10 L10,0 L-22,0Z M12,-60 L34,-60 L28,-10 L46,0 L12,0Z"/>
<path d="M16,-322 C44,-314 54,-300 56,-276 L50,-222" fill="none" stroke="{rim}" stroke-width="5" stroke-linecap="round" opacity=".7"/></g>'''

# ---- 1. The gallery ----
random.seed(3)
defs=lin("wall",[(0,"#1c1413",1),(.55,"#4a2f25",1),(1,"#6a4430",1)])+lin("floor",[(0,"#3a2318",1),(1,"#120a08",1)])+lin("cone",[(0,"#ffe2b0",.55),(1,"#ffdca0",0)])+rad("pool",[(0,"#ffdca6",.75),(1,"#ffdca6",0)])+lin("p1",[(0,"#f2b23e",1),(1,"#c2452d",1)],1)+lin("p2",[(0,"#153f63",1),(1,"#2f8f9d",1)],1)+lin("p3",[(0,"#6d2b52",1),(1,"#e2725b",1)],1)
b=f'<rect width="{W}" height="{H}" fill="url(#wall)"/>'
def frame(x,y,w,h,g,art):
    return f'<ellipse cx="{x+w/2}" cy="{y+h/2}" rx="{w*.85}" ry="{h*.8}" fill="url(#pool)" opacity=".55"/><rect x="{x-14}" y="{y-10}" width="{w+28}" height="{h+34}" fill="#000" opacity=".45" filter="url(#b12)"/><rect x="{x-14}" y="{y-14}" width="{w+28}" height="{h+28}" fill="#c99a52"/><rect x="{x-14}" y="{y-14}" width="{w+28}" height="6" fill="#f3d59a"/><rect x="{x-5}" y="{y-5}" width="{w+10}" height="{h+10}" fill="#2a1a12"/><svg x="{x}" y="{y}" width="{w}" height="{h}" viewBox="0 0 {w} {h}"><rect width="{w}" height="{h}" fill="url(#{g})"/>{art}</svg>'
b+=frame(80,190,270,330,"p2",'<circle cx="180" cy="110" r="62" fill="#f6e7c1"/><path d="M0,230 C80,170 150,260 270,190 V330 H0Z" fill="#0d2a45"/><path d="M0,280 C100,230 170,310 270,250 V330 H0Z" fill="#071b2e"/>')
b+=frame(575,110,450,310,"p1",'<circle cx="225" cy="150" r="96" fill="#fff0cf" opacity=".95"/><path d="M0,310 V210 L120,120 L210,220 L300,150 L450,260 V310Z" fill="#5d1b24"/><path d="M0,310 V260 L150,200 L260,280 L450,220 V310Z" fill="#33101b"/><path d="M225,54 V246" stroke="#c2452d" stroke-width="7"/>')
b+=frame(1250,190,270,330,"p3",'<path d="M40,300 C40,120 120,40 230,60 C250,180 180,290 40,300Z" fill="#f7c59f"/><path d="M60,290 C110,190 160,120 226,66" stroke="#6d2b52" stroke-width="7" fill="none"/><circle cx="70" cy="70" r="26" fill="#f2b23e"/>')
b+=f'<path d="M0,672 H{W} V{H} H0Z" fill="url(#floor)"/><rect y="660" width="{W}" height="14" fill="#1c100b"/>'
for i in range(-9,28): b+=f'<path d="M{800+(i-9)*62},674 L{800+(i-9)*190},{H}" stroke="#000" stroke-width="2" opacity=".28"/>'
for cx,w in ((215,230),(800,370),(1385,230)):
    b+=f'<path d="M{cx-16},36 L{cx+16},36 L{cx+w},680 L{cx-w},680Z" fill="url(#cone)" opacity=".5"/><rect x="{cx-20}" y="16" width="40" height="28" rx="6" fill="#0d0807"/>'
b+=f'<rect y="8" width="{W}" height="10" fill="#0d0807"/><ellipse cx="800" cy="800" rx="470" ry="74" fill="url(#pool)" opacity=".6"/>'
b+='<ellipse cx="655" cy="838" rx="120" ry="15" fill="#000" opacity=".6" filter="url(#b4)"/><ellipse cx="945" cy="838" rx="110" ry="15" fill="#000" opacity=".6" filter="url(#b4)"/>'
b+=man(655,838,1.12,False,"#0f1524","#ffd9a0")+woman(945,838,1.1,True,"#8c1f2f","#f0b993","#2a140f")
b+=f'<rect width="{W}" height="{H}" fill="#120806" opacity=".08"/>'
svg("gallery",defs,b)

# ---- 2. The café on a rainy day ----
defs=lin("out",[(0,"#1d3557",1),(1,"#5a7fa0",1)])+lin("room",[(0,"#2b1711",1),(1,"#4a2a1b",1)])+rad("glow",[(0,"#ffc56b",.95),(.35,"#ffac45",.4),(1,"#ffac45",0)])+lin("table",[(0,"#b5713f",1),(1,"#6e3d20",1)])+lin("scarf",[(0,"#e2493b",1),(1,"#a82430",1)])
b=f'<rect width="{W}" height="{H}" fill="url(#room)"/><rect x="150" y="60" width="1300" height="560" fill="url(#out)"/>'
random.seed(8)
x=150
while x<1450:
    w=random.randint(90,170); h=random.randint(210,400); b+=f'<rect x="{x}" y="{620-h}" width="{min(w,1450-x)}" height="{h}" fill="#14253f" opacity=".85"/>'
    for wy in range(620-h+26,600,46):
        for wx in range(x+16,min(x+w,1450)-26,36):
            if random.random()<.42: b+=f'<rect x="{wx}" y="{wy}" width="16" height="22" fill="#ffd27d" opacity="{random.uniform(.35,.9):.2f}"/>'
    x+=w+6
for _ in range(16): b+=f'<circle cx="{random.randint(170,1430)}" cy="{random.randint(430,600)}" r="{random.randint(14,34)}" fill="{random.choice(["#ffb84d","#ff6b57","#ffe3a3","#7fd1e8"])}" opacity=".32" filter="url(#b4)"/>'
for _ in range(190):
    rx,ry=random.randint(155,1440),random.randint(65,560); l=random.randint(16,54); b+=f'<path d="M{rx},{ry} l-5,{l}" stroke="#dcefff" stroke-width="2.4" stroke-linecap="round" opacity="{random.uniform(.2,.6):.2f}"/>'
b+='<g fill="#3a2015"><rect x="136" y="46" width="1328" height="20"/><rect x="136" y="612" width="1328" height="26"/><rect x="136" y="46" width="20" height="590"/><rect x="1444" y="46" width="20" height="590"/><rect x="462" y="46" width="14" height="580"/><rect x="1124" y="46" width="14" height="580"/></g>'
for cx,cy in ((800,210),(420,150),(1180,150)):
    r=1 if cx==800 else .72
    b+=f'<circle cx="{cx}" cy="{cy+60*r}" r="{300*r}" fill="url(#glow)"/><rect x="{cx-2}" y="0" width="4" height="{cy-40*r}" fill="#120a07"/><path d="M{cx-84*r},{cy+42*r} C{cx-76*r},{cy-26*r} {cx-34*r},{cy-46*r} {cx},{cy-46*r} C{cx+34*r},{cy-46*r} {cx+76*r},{cy-26*r} {cx+84*r},{cy+42*r}Z" fill="#1c3a36"/><ellipse cx="{cx}" cy="{cy+42*r}" rx="{84*r}" ry="{13*r}" fill="#ffe9b8"/>'
def chair(x,f): return f'<g transform="translate({x},0) scale({f},1)"><path d="M-70,470 C-66,452 66,452 70,470 L62,706 L-62,706Z" fill="none" stroke="#1a0d08" stroke-width="17" stroke-linejoin="round"/><path d="M-26,462 L-22,706 M26,462 L22,706" stroke="#1a0d08" stroke-width="11"/><rect x="-86" y="700" width="172" height="24" rx="10" fill="#241209"/><path d="M-72,722 L-86,900 M72,722 L86,900" stroke="#1a0d08" stroke-width="16"/></g>'
b+=chair(500,1)+chair(1100,1)
b+='<path d="M1034,452 C1070,436 1140,438 1168,454 C1180,470 1172,486 1160,490 L1150,640 L1104,646 L1100,498 C1070,502 1040,494 1032,480Z" fill="url(#scarf)"/><g stroke="#ffd9b0" stroke-width="7" opacity=".85"><path d="M1102,540 L1156,534 M1103,566 L1154,560 M1104,612 L1151,606"/></g><g stroke="#a82430" stroke-width="5"><path d="M1108,644 v24 M1120,643 v24 M1132,642 v24 M1144,641 v24"/></g>'
b+='<ellipse cx="800" cy="884" rx="330" ry="30" fill="#000" opacity=".45" filter="url(#b12)"/><rect x="782" y="690" width="36" height="210" fill="#1a0d08"/><ellipse cx="800" cy="702" rx="300" ry="58" fill="#4b2814"/><ellipse cx="800" cy="688" rx="300" ry="58" fill="url(#table)"/><ellipse cx="800" cy="680" rx="210" ry="34" fill="#ffcf87" opacity=".28"/>'
def cup(x,y,c,d,h): 
    return f'<ellipse cx="{x}" cy="{y+54}" rx="80" ry="17" fill="#000" opacity=".3"/><ellipse cx="{x}" cy="{y+48}" rx="78" ry="16" fill="{c}"/><path d="M{x+h*46},{y+4} c{h*44},-8 {h*44},38 {h*-4},36" fill="none" stroke="{c}" stroke-width="11"/><path d="M{x-54},{y-12} C{x-52},{y+34} {x-30},{y+48} {x},{y+48} C{x+30},{y+48} {x+52},{y+34} {x+54},{y-12}Z" fill="{c}"/><path d="M{x+10},{y+47} C{x+36},{y+44} {x+52},{y+30} {x+54},{y-12} L{x+34},{y-12} C{x+34},{y+22} {x+26},{y+38} {x+10},{y+47}Z" fill="#000" opacity=".12"/><ellipse cx="{x}" cy="{y-12}" rx="54" ry="13" fill="{d}"/><g fill="none" stroke="#fff" stroke-width="8" stroke-linecap="round" opacity=".5" filter="url(#b4)"><path d="M{x-16},{y-34} c-20,-30 20,-44 0,-82"/><path d="M{x+16},{y-34} c-20,-30 20,-50 0,-94"/></g>'
b+=cup(668,640,"#f4ead9","#5b3018",-1)+cup(932,640,"#f2c14e","#5b3018",1)
svg("cafe",defs,b)

# ---- 3. The first week in London ----
defs=lin("sky",[(0,"#26305e",1),(.5,"#b8577a",1),(.8,"#f7a072",1),(1,"#ffd29a",1)])+lin("river",[(0,"#d98075",1),(1,"#232a52",1)])+lin("stone",[(0,"#d9a566",1),(1,"#8b5a3c",1)],1)+rad("sun",[(0,"#fff0c9",1),(.4,"#ffd59a",.6),(1,"#ffd59a",0)])+lin("bus",[(0,"#ea3b36",1),(1,"#b31826",1)])
b=f'<rect width="{W}" height="{H}" fill="url(#sky)"/><circle cx="1050" cy="470" r="330" fill="url(#sun)"/><circle cx="1050" cy="470" r="66" fill="#fff3d6"/>'
for cx,cy,s,o in ((260,170,1.3,.5),(1340,150,1.1,.42),(1000,110,.8,.35),(500,280,.8,.3)): b+=f'<g transform="translate({cx},{cy}) scale({s})" fill="#ffe3d0" opacity="{o}"><ellipse rx="150" ry="24"/><ellipse cx="-40" cy="-18" rx="70" ry="28"/><ellipse cx="40" cy="-24" rx="84" ry="34"/></g>'
b+='<g fill="#6a3c62" opacity=".75">'
random.seed(5); x=0
while x<W: w=random.randint(50,120); h=random.randint(60,170); b+=f'<rect x="{x}" y="{640-h}" width="{w}" height="{h}"/>'; x+=w
b+='<path d="M1240,640 L1290,300 L1340,640Z"/><path d="M180,640 V470 C180,400 300,400 300,470 V640Z"/><rect x="236" y="384" width="8" height="50"/></g>'
b+='<g transform="translate(1440,500)" fill="none" stroke="#4c2b52" stroke-width="7"><circle r="128"/><circle r="112" stroke-width="3"/>'+"".join(f'<path d="M0,0 L{120*math.cos(a*math.pi/8):.0f},{120*math.sin(a*math.pi/8):.0f}" stroke-width="2"/><circle cx="{134*math.cos(a*math.pi/8):.0f}" cy="{134*math.sin(a*math.pi/8):.0f}" r="8" fill="#4c2b52" stroke="none"/>' for a in range(16))+'<path d="M0,0 L-50,150 M0,0 L50,150" stroke-width="9"/></g>'
# palace and tower
b+='<g fill="#7a4a3e"><rect x="150" y="500" width="500" height="150"/>'+"".join(f'<path d="M{150+i*50},500 l12,-34 l12,34Z"/>' for i in range(10))+'</g><g fill="#ffd88f" opacity=".85">'+"".join(f'<rect x="{166+i*32}" y="{530+j*48}" width="12" height="28" rx="6"/>' for i in range(15) for j in range(2))+'</g>'
b+='<g><rect x="655" y="250" width="110" height="400" fill="url(#stone)"/>'+"".join(f'<rect x="{668+i*22}" y="390" width="8" height="250" fill="#6b4130" opacity=".55"/>' for i in range(5))+'<rect x="645" y="372" width="130" height="14" fill="#f0c98a"/><rect x="641" y="224" width="138" height="146" fill="#e2b273"/><rect x="641" y="214" width="138" height="14" fill="#f7dba6"/><circle cx="710" cy="298" r="58" fill="#7b4a2f"/><circle cx="710" cy="298" r="51" fill="#fff6e0"/>'+"".join(f'<path d="M710,254 v9" stroke="#3b2434" stroke-width="4" transform="rotate({a*30} 710 298)"/>' for a in range(12))+'<path d="M710,298 L710,264 M710,298 L734,310" stroke="#3b2434" stroke-width="6" stroke-linecap="round"/><path d="M655,214 L672,150 L748,150 L765,214Z" fill="#48355a"/><rect x="678" y="118" width="64" height="34" fill="#e2b273"/><path d="M674,118 L710,26 L746,118Z" fill="#48355a"/><path d="M710,30 V6" stroke="#f7dba6" stroke-width="5"/></g>'
# bridge, bus, river
b+=f'<rect y="640" width="{W}" height="46" fill="#3a2747"/><rect y="634" width="{W}" height="10" fill="#8d5a68"/><rect y="686" width="{W}" height="214" fill="url(#river)"/>'
for i in range(-1,6): b+=f'<path d="M{i*320-10},686 h330 v70 h-34 C{i*320+270},700 {i*320+40},700 {i*320+24},756 h-34Z" fill="#33223f"/>'
for _ in range(80): b+=f'<rect x="{random.randint(0,1580)}" y="{random.randint(770,890)}" width="{random.randint(30,150)}" height="4" rx="2" fill="#ffd9a8" opacity="{random.uniform(.1,.42):.2f}"/>'
for i in range(9): b+=f'<g transform="translate({60+i*190},0)"><path d="M0,636 V556" stroke="#2a1b36" stroke-width="6"/><circle cy="548" r="26" fill="#ffd98c" opacity=".3"/><circle cy="548" r="10" fill="#fff0c4"/></g>'
b+='<g transform="translate(770,452)"><ellipse cx="180" cy="190" rx="200" ry="10" fill="#000" opacity=".35"/><rect width="360" height="178" rx="22" fill="url(#bus)"/><rect y="84" width="360" height="12" fill="#ffe7c2"/><g fill="#2c3357">'+"".join(f'<rect x="{18+i*56}" y="22" width="46" height="46" rx="7"/>' for i in range(6))+"".join(f'<rect x="{18+i*56}" y="106" width="46" height="40" rx="7"/>' for i in range(5))+'<rect x="298" y="104" width="50" height="62" rx="7"/></g><g fill="#ffd98c" opacity=".85">'+"".join(f'<rect x="{22+i*56}" y="26" width="38" height="38" rx="5"/>' for i in (0,2,3,5))+"".join(f'<rect x="{22+i*56}" y="110" width="38" height="32" rx="5"/>' for i in (1,3))+'</g><circle cx="76" cy="178" r="25" fill="#1a1426"/><circle cx="76" cy="178" r="11" fill="#c9b8c8"/><circle cx="276" cy="178" r="25" fill="#1a1426"/><circle cx="276" cy="178" r="11" fill="#c9b8c8"/><circle cx="352" cy="160" r="8" fill="#fff3c8"/></g>'
svg("london",defs,b)
