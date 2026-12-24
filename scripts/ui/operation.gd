extends Control
signal leave
signal battle(config)
const Model=preload("res://scripts/core/front_model.gd")
const PAPER=Color("f4ead0")
const GOLD=Color("e6bc72")
const INK=Color("1b2727")
const MUTED=Color("acbbb3")
const MAP=Rect2(0,80,1210,744)
const SIDE=[Color("255471"),Color("962f29")]
const POL=[Color("91acb3"),Color("d59c87")]
const COUNTRY=["GERMANY","SOVIET UNION"]
const SCALE=Vector2(1600,900)
var m=Model.new()
var screen="setup"
var selected=-1
var target=-1
var focus_city=-1
var mode=""
var hover=-1
var scale_xy=Vector2.ONE
var zoom=1.01
var centre=Vector2(579,500)
var buttons=[]
var mouse=Vector2.ZERO
var age=1.0
var anim=[]
var save_available=false
var preview_s=0
var preview_side=0
var old_game
var overwrite=false
var phase=0
var scores=[0,0]
var timer=0.0
var faces=[]
var woods=[]
var route_shapes=[]
var front=PackedVector2Array()
var net=[]
var locked=false
const SLOT="user://ostfront_atlas_v2.cfg"

func _ready():
	mouse_filter=MOUSE_FILTER_STOP
	for family in [["Segoe UI","Arial"],["Georgia","Cambria"],["Consolas","Courier New"]]:
		var f=SystemFont.new()
		f.font_names=PackedStringArray(family)
		faces.append(f)
	_build_atlas()
	var cf=ConfigFile.new()
	if cf.load(SLOT)==OK:
		old_game=cf.get_value("atlas","state",{})
		save_available=m.restore(old_game)
	if get_tree().has_meta("front_return"):
		var data=get_tree().get_meta("front_return")
		get_tree().remove_meta("front_return")
		if m.restore(data.snapshot):
			selected=data.attacker
			target=data.defender
			scores=data.scores
			phase=data.phase
			screen="battle"
			if data.has("outcome"):
				resolve_sector(data.outcome)
			else: m.note="Engagement suspended. No casualties recorded."
	if screen=="setup": m.new_game(0,0)
	refresh()
	resized.connect(queue_redraw)

func _build_atlas():
	var rand=RandomNumberGenerator.new()
	rand.seed=112
	for e in m.roads:
		var a=m.points[e[0]]
		var b=m.points[e[1]]
		var line=PackedVector2Array()
		var offset=rand.randf_range(-12,12)
		for j in 13:
			var t=j/12.0
			line.append(a.lerp(b,t)+(b-a).normalized().orthogonal()*offset*sin(PI*t))
		route_shapes.append(line)
	for i in 68:
		var c=Vector2(rand.randf_range(15,1140),rand.randf_range(0,1150))
		for j in 24:
			woods.append(c+Vector2(rand.randfn(0,20),rand.randfn(0,14)))

func refresh():
	net=m.connected(m.side)
	front=PackedVector2Array()
	for row in 8:
		var col=0
		for x in 8:
			if m.owner[row*8+x]==0: col=x+1
		var left=m.points[row*8+maxi(0,col-1)]
		var right=m.points[row*8+mini(7,col)]
		var q=left.lerp(right,0.5)
		if col==0: q.x=-15
		if col==8: q.x=1185
		if row==0: front.append(Vector2(q.x,-60))
		var a=front[-1]
		for j in 1 if row==0 else 9:
			var t=(j+1)/float(1 if row==0 else 9)
			front.append(a.lerp(q,t)+Vector2(sin(t*PI)*12*cos(row*7+j*1.55),0))
	front.append(Vector2(front[-1].x,1210))
	queue_redraw()

func persist():
	old_game=m.snapshot().duplicate(true)
	if screen=="battle" and phase>0:
		old_game["pending"]=[selected,target,phase,scores.duplicate()]
	save_available=true
	var cf=ConfigFile.new()
	cf.set_value("atlas","state",old_game)
	if cf.save(SLOT)!=OK: m.note="Save failed. Keep the campaign open."
	refresh()

func begin(resume=false):
	if resume:
		if not m.restore(old_game.duplicate(true)): return
	else:
		m.new_game(preview_s,preview_side)
	screen="map"
	mode=""
	selected=-1
	focus_city=-1
	overwrite=false
	anim=[]
	centre=Vector2(579,500)
	zoom=1.01
	if resume and old_game.has("pending"):
		var contact=old_game.pending
		selected=contact[0]
		target=contact[1]
		phase=contact[2]
		scores=contact[3]
		screen="battle"
	persist()

func back():
	if locked or timer>0: return
	if screen=="battle" and phase>0:
		m.note="Finish the engagement to return to the front."
	elif screen in ["battle","industry"]:
		screen="map"
		mode=""
	elif screen=="map":
		screen="setup"
		preview_s=m.scenario
		preview_side=m.side
		m.new_game(preview_s,preview_side)
		selected=-1
		anim=[]
	else: leave.emit()
	queue_redraw()

func _process(delta):
	if age<0.56:
		age+=delta
		queue_redraw()
	if timer>0:
		timer-=delta
		if timer<=0:
			m.enemy_turn()
			selected=-1
			focus_city=-1
			commit_moves()

func commit_moves():
	age=0.0
	anim=m.moves.duplicate(true)
	m.moves.clear()
	mode=""
	persist()

func start_contact(j):
	target=j
	scores=[0,0]
	phase=0
	screen="battle"
	mode=""
	queue_redraw()

func sectors():
	return 2 if m.units[selected].men+m.units[target].men>=11000 else 1

func resolve_sector(outcome):
	var w=outcome[0]
	if w in [0,1]: scores[w]+=1
	phase+=1
	var count=sectors()
	if phase>=count:
		var win=-1
		if scores[0]!=scores[1]: win=0 if scores[0]>scores[1] else 1
		m.engage(selected,target,win,outcome[1],outcome[2])
		screen="map"
		phase=0
		commit_moves()
	else:
		for i in [selected,target]:
			var u=m.units[i]
			u.men=maxi(1,u.men-outcome[1][u.team])
			u.tanks=maxi(0,u.tanks-outcome[2][u.team])
		m.note="Sector complete. Losses: %d men, %d tanks. Choose the next engagement."%[outcome[1][m.side],outcome[2][m.side]]
		persist()

func action(id):
	if id=="back": back()
	elif id=="resume": begin(true)
	elif id=="start":
		if save_available and not overwrite: overwrite=true
		else: begin()
	elif id.begins_with("s:"):
		preview_s=int(id.right(1))
		m.new_game(preview_s,preview_side)
		overwrite=false
		refresh()
	elif id.begins_with("f:"):
		preview_side=int(id.right(1))
		m.new_game(preview_s,preview_side)
		overwrite=false
		refresh()
	elif id=="end" and m.result=="":
		timer=0.48
		m.note="Enemy orders in progress..."
	elif id=="industry": screen="industry"
	elif id.begins_with("build:"):
		m.build(focus_city,int(id.get_slice(":",1)))
		persist()
	elif id=="reinforce":
		m.reinforce(selected)
		persist()
	elif id in ["split","merge"]:
		mode="" if mode==id else id
		m.note="Right-click an adjacent friendly city." if mode=="split" else "Right-click an adjacent friendly counter."
	elif id=="auto":
		m.engage(selected,target)
		phase=0
		screen="map"
		commit_moves()
	elif id in ["fight","watch"] and not locked:
		locked=true
		var armour=[0,0]
		for k in [selected,target]:
			var u=m.units[k]
			armour[u.team]=mini(2,u.tanks)
		battle.emit({"mode":"skirmish","map":"by_forest" if phase==1 else "ukr_village","squads":2,"difficulty":1,"side":m.side,"spectator":id=="watch","tanks":armour.max()>0,"armour":armour,"attacker":selected,"defender":target,"snapshot":m.snapshot().duplicate(true),"scores":scores,"phase":phase})
	elif id=="fit":
		centre=Vector2(579,575)
		zoom=0.61
	elif id=="reset":
		centre=Vector2(579,500)
		zoom=1.01
	queue_redraw()

func pos(n):
	return MAP.get_center()+(m.points[n]-centre)*zoom

func hit(p):
	var closest=41
	var picked=-1
	for n in 64:
		var d=pos(n).distance_to(p)
		if d<closest:
			closest=d
			picked=n
	return picked

func shown(i):
	var u=m.units[i]
	return u.team==m.side or m.known(u.n,m.side)

func clamp_cam():
	var half=MAP.size/(2*zoom)
	for k in 2:
		if half[k]>=585: centre[k]=575
		else: centre[k]=clampf(centre[k],half[k]-40,1190-half[k])

func _gui_input(event):
	if locked or timer>0: return
	if not event is InputEventMouse: return
	mouse=event.position/scale_xy
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE and screen=="map":
			centre-=event.relative/scale_xy/zoom
			clamp_cam()
		hover=hit(mouse) if MAP.has_point(mouse) else -1
		queue_redraw()
		return
	if not event.pressed: return
	if event.button_index==MOUSE_BUTTON_LEFT:
		for b in buttons:
			if b[0].has_point(mouse):
				action(b[1])
				return
	if screen!="map" or not MAP.has_point(mouse): return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var offset=mouse-MAP.get_center()
		var old=zoom
		zoom=clampf(zoom*(1.14 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1/1.14),0.61,2.25)
		centre+=offset/old-offset/zoom
		clamp_cam()
		queue_redraw()
		return
	var n=hit(mouse)
	if n<0 or m.result!="": return
	var i=m.at(n)
	if event.button_index==MOUSE_BUTTON_LEFT:
		focus_city=n
		mode=""
		selected=i if i>=0 and m.units[i].team==m.side else -1
		m.note="Right-click a linked city to issue orders." if selected>=0 else m.NAMES[n]+"   /   "+COUNTRY[m.owner[n]]
	elif event.button_index==MOUSE_BUTTON_RIGHT and selected>=0 and m.result=="" and age>=0.56:
		if mode=="split":
			m.note="Need 600 men, an action and an empty friendly neighbour."
			m.split(selected,n)
		elif mode=="merge":
			m.note="Choose an adjacent friendly formation."
			if i>=0 and m.units[i].team==m.side and n in m.adj[m.units[selected].n] and m.units[selected].ap>0:
				m.merge(selected,i)
				selected=i
		elif not m.can(selected,n): m.note="Order blocked. Check roads, actions, fuel and ammunition."
		elif i>=0:
			start_contact(i)
			return
		else: m.move(selected,n)
		focus_city=m.units[selected].n
		commit_moves()
	queue_redraw()

func rect(x,y,w,h,c):
	draw_rect(Rect2(x,y,w,h),c)

func txt(x,y,s,sz=16,col=PAPER,f=0,center=false):
	if center: x-=faces[f].get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x/2
	draw_string(faces[f],Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func btn(x,y,w,h,id,s,on=false):
	var r=Rect2(x,y,w,h)
	buttons.append([r,id])
	var hot=r.has_point(mouse)
	draw_rect(r,GOLD if on else (Color("445755") if hot else Color("283838")))
	draw_rect(r,PAPER if hot else Color("77827a"),false,1)
	txt(x+w/2,y+h/2+6,s,17,INK if on else PAPER,0,true)

func flag(p,t):
	if t==0:
		for j in 3:
			rect(p.x,p.y+j*4,21,4,[Color("151919"),PAPER,Color("b53930")][j])
	else:
		rect(p.x,p.y,21,12,Color("c93429"))
		draw_circle(p+Vector2(5,4),2,GOLD)

func draw_atlas():
	var offset=MAP.get_center()-centre*zoom
	draw_set_transform(offset*scale_xy,0,scale_xy*zoom)
	rect(-800,-500,3000,2500,POL[1])
	var west=front.duplicate()
	west.append(Vector2(-800,1210))
	west.append(Vector2(-800,-60))
	draw_colored_polygon(west,POL[0])
	for x in 20:
		draw_line(Vector2(-150+x*80,-80),Vector2(-150+x*80,1220),Color("43352021"))
	for y in 17:
		draw_line(Vector2(-500,y*80),Vector2(1710,y*80),Color("43352021"))
	for t in woods:
		draw_circle(t,3.4,Color("26392b18"))
	for j in 16:
		var a=Vector2((j*287)%1160,(j*263)%1080)
		for radius in 4:
			var line=PackedVector2Array()
			for k in 49:
				var theta=TAU*k/48
				line.append(a+Vector2(cos(theta),sin(theta)*0.62)*(42+radius*11+9*cos(3*theta+j)+6*sin(4*theta)))
			draw_polyline(line,Color("423d2825"),1,true)
	var sea=Color("567c88")
	var coast=PackedVector2Array([Vector2(-800,-100),Vector2(1250,-100),Vector2(798,8),Vector2(685,30),Vector2(493,46),Vector2(405,15),Vector2(361,109),Vector2(322,97),Vector2(264,66),Vector2(191,125),Vector2(144,190),Vector2(83,251),Vector2(30,268),Vector2(-55,328),Vector2(-800,383)])
	draw_colored_polygon(coast,sea)
	draw_polyline(coast,PAPER,3,true)
	var south=PackedVector2Array([Vector2(390,1290),Vector2(443,1146),Vector2(568,1100),Vector2(656,1061),Vector2(716,1090),Vector2(782,1066),Vector2(880,1124),Vector2(855,1177),Vector2(941,1190),Vector2(999,1170),Vector2(1053,1220),Vector2(1250,1300)])
	draw_colored_polygon(south,sea)
	draw_polyline(south,PAPER,3,true)
	txt(70,95,"B A L T I C   S E A",18,PAPER,1)
	txt(590,1150,"B L A C K   S E A",18,PAPER,1)
	for river in [[29,28,36,45,53,62,61],[24,32,40],[11,2],[35,36]]:
		var water=PackedVector2Array()
		for n in river:
			water.append(m.points[n]+Vector2(9,11))
		draw_polyline(water,Color("416d80"),7,true)
		draw_polyline(water,Color("94bdc6"),4,true)
	for j in route_shapes.size():
		var path=route_shapes[j]
		var e=m.roads[j]
		var rail=1 in m.sites[e[0]] or 1 in m.sites[e[1]]
		draw_polyline(path,Color("514e43ab"),4 if rail else 3,true)
		draw_polyline(path,Color("f3dfbc"),2 if rail else 1.5,true)
		if rail:
			for k in range(1,12,2):
				var v=(path[k+1]-path[k]).orthogonal().normalized()*3
				draw_line(path[k]-v,path[k]+v,INK,1,true)
	draw_polyline(front,Color("f9edc6"),8,true)
	draw_polyline(front,Color("822b26"),4,true)
	draw_set_transform(Vector2.ZERO,0,scale_xy)
	if selected>=0 and screen=="map":
		var start=m.units[selected].n
		for n in m.adj[start]:
			if m.can(selected,n):
				draw_line(pos(start),pos(n),Color("4c351d"),7,true)
				draw_line(pos(start),pos(n),Color("ffe68d"),4,true)
	for n in 64:
		var p=pos(n)
		var u=m.at(n)
		if not MAP.grow(64).has_point(p): continue
		if n==hover or n==focus_city: draw_circle(p,36,Color("ffe6a6"),false,3,true)
		draw_circle(p,8 if n in m.objectives else 5,INK)
		draw_circle(p,5 if n in m.objectives else 3,GOLD if n in m.objectives else PAPER)
		var sz=14 if zoom<0.8 else 16
		var w=faces[0].get_string_size(m.NAMES[n],HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x+12
		var y=p.y+19 if u>=0 and shown(u) else p.y+8
		rect(p.x-w/2,y,w,sz+5,INK if n in m.objectives else Color("f5eed5e6"))
		txt(p.x,y+sz,m.NAMES[n],sz,GOLD if n in m.objectives else INK,0,true)
	for i in m.units.size():
		var u=m.units[i]
		if u.men<=0 or not shown(i): continue
		var p=pos(u.n)
		if age<0.56:
			for route in anim:
				if route[0]!=i: continue
				var a=route[1]
				var b=route[2]
				var rid=m.roads.find([mini(a,b),maxi(a,b)])
				var t=smoothstep(0.0,0.56,age)
				p=pos(a).lerp(pos(b),t)
				if rid>=0:
					var path=route_shapes[rid]
					var k=12.0*(t if a<b else 1.0-t)
					var j=mini(11,int(k))
					p=offset+path[j].lerp(path[j+1],k-j)*zoom
				break
		if not MAP.grow(50).has_point(p): continue
		rect(p.x-37,p.y-17,80,39,Color("181f2088"))
		rect(p.x-40,p.y-20,80,38,GOLD if selected==i else PAPER)
		rect(p.x-38,p.y-18,76,34,SIDE[u.team])
		flag(p+Vector2(-33,-13),u.team)
		txt(p.x-6,p.y-2,"%02d"%u.id,14,PAPER,2)
		var a=p+Vector2(22,-7)
		if u.arm:
			draw_arc(a,8,0,TAU,24,PAPER,2,true)
			draw_line(a,a+Vector2(11,-5),PAPER,2)
		else:
			draw_rect(Rect2(a-Vector2(9,6),Vector2(18,12)),PAPER,false,1)
			for k in [-1,1]: draw_line(a-Vector2(9,k*6),a+Vector2(9,k*6),PAPER,1,true)
		txt(p.x-32,p.y+12,str(u.men),13,PAPER,2)
		if u.team==m.side:
			for j in u.ap: draw_circle(p+Vector2(19+10*j,8),3.3,GOLD)

func _draw():
	scale_xy=size/SCALE
	buttons.clear()
	draw_set_transform(Vector2.ZERO,0,scale_xy)
	rect(0,0,1600,900,INK)
	draw_atlas()
	rect(0,0,1600,80,INK)
	rect(0,824,1600,76,INK)
	rect(1210,0,390,900,INK)
	rect(1210,80,2,744,GOLD)
	txt(28,32,"O S T F R O N T     /     GRAND CAMPAIGN",15,GOLD,2)
	txt(28,65,"Operation "+m.TITLES[m.scenario],28,PAPER,1)
	var d=m.stamp()
	txt(485,32,"TURN %03d    /    %s"%[m.turn+1,"NIGHT" if m.turn%2 else "DAY"],16,GOLD,2)
	txt(485,61,"%02d %s %d   %02d:00"%[d.day,["JAN","FEB","MAR","APR","MAY","JUN","JUL","AUG","SEP","OCT","NOV","DEC"][d.month-1],d.year,d.hour],19,PAPER,2)
	if screen=="map":
		btn(880,21,139,38,"fit","Full front")
		btn(1030,21,148,38,"reset","Centre")
	flag(Vector2(1242,36),m.side)
	txt(1278,50,COUNTRY[m.side],18,PAPER,2)
	if phase==0 or screen!="battle": btn(1471,22,98,38,"back","Back")
	if screen=="setup":
		setup_panel()
		return
	txt(26,854,m.note,18,GOLD)
	txt(26,882,"LEFT   Select      RIGHT   Order      WHEEL   Zoom      MIDDLE DRAG   Pan      ESC   Back",15,MUTED,2)
	if screen=="battle": battle_panel()
	elif screen=="industry": industry_panel()
	else: unit_panel()

func setup_panel():
	txt(1242,133,"Choose a scenario",28,PAPER,1)
	for k in 2:
		btn(1242,163+70*k,326,56,"s:"+str(k),["Barbarossa    /    22 Jun 1941","Bagration    /    23 Jun 1944"][k],preview_s==k)
	txt(1242,349,"COMMAND",16,GOLD,2)
	btn(1242,372,326,47,"f:0","Germany",preview_side==0)
	btn(1242,428,326,47,"f:1","Soviet Union",preview_side==1)
	txt(1242,526,"OBJECTIVES    /    60 DAYS",16,GOLD,2)
	txt(1242,563,"Take all three cities." if preview_side==preview_s else "Prevent the loss of all three cities.",18)
	for k in 3:
		txt(1242,602+29*k,"◆    "+m.NAMES[m.objectives[k]],18,PAPER)
	btn(1242,719,326,56,"start","Replace saved campaign?" if overwrite else "Start campaign",true)
	if save_available: btn(1242,788,326,50,"resume","Continue saved campaign")
	txt(32,857,"EASTERN FRONT     /     Operational atlas",20,PAPER,1)
	txt(32,884,"Historical starting dates   •   Schematic positions   •   12-hour turns   •   One automatic save",16,MUTED)

func unit_panel():
	if m.result!="":
		txt(1242,159,m.result,32,GOLD,1)
		txt(1242,200,"Operation concluded.",20)
		btn(1242,720,326,56,"back","Scenarios",true)
		return
	txt(1242,116,"CAPTURE ALL" if m.side==m.scenario else "HOLD AT LEAST ONE",16,GOLD,2)
	for j in 3:
		var n=m.objectives[j]
		txt(1242+j*110,147,m.NAMES[n],17,PAPER if m.owner[n]==m.side else Color("ff9c82"))
	txt(1242,178,"%d turns left   /   12 hours each"%[120-m.turn],15,MUTED)
	rect(1242,200,326,1,Color("5b6965"))
	if selected>=0 and m.units[selected].men>0:
		var u=m.units[selected]
		txt(1242,243,m.title(selected),27,PAPER,1)
		txt(1242,274,"Army %d    /    Col. %s"%[u.army,u.cmd],17,MUTED)
		txt(1242,307,m.NAMES[u.n]+"    /    "+str(u.ap)+" AP",19,GOLD)
		txt(1242,342,"%d personnel     %d tanks"%[u.men,u.tanks],18)
		for j in 4:
			var value=u[["fuel","ammo","food","morale"][j]]
			var y=377+j*32
			txt(1242,y,["Fuel","Ammunition","Food","Morale"][j],16)
			rect(1365,y-10,141,7,Color("455655"))
			rect(1365,y-10,1.41*value,7,GOLD if value>30 else Color("ec806b"))
			txt(1517,y,str(value)+"%",15,PAPER,2)
		txt(1242,517,"Supply connected" if u.n in net else "Isolated   /   supplies falling",17,GOLD)
		btn(1242,539,155,41,"split","Detach",mode=="split")
		btn(1410,539,158,41,"merge","Combine",mode=="merge")
		btn(1242,590,326,40,"reinforce","Reinforce    /    3 · 1 · 1 · 3 · 2")
	else:
		txt(1242,251,"Field orders",26,PAPER,1)
		for j in 8:
			txt(1242,295+j*36,["Select a counter under your flag.","Gold dots show actions left.","Right-click a linked city to move.","Attack an enemy to fight or watch.","Enemies appear on adjacent roads.","Use middle drag to reach the flanks.","Select a friendly city to build.","Supply runs from your home edge."][j],17,PAPER)
		if focus_city>=0: txt(1242,602,m.NAMES[focus_city],23,GOLD,1)
	stores(665)
	if focus_city>=0 and m.owner[focus_city]==m.side: btn(1242,740,326,45,"industry","Build in "+m.NAMES[focus_city])
	btn(1242,819,326,54,"end","End turn    /    12 hours" if timer<=0 else "Enemy phase",true)

func stores(y):
	for j in 5:
		txt(1242+65*j,y,["Steel","Oil","Food","Men","Ind."][j],15,MUTED,2)
		txt(1242+65*j,y+29,str(m.stock[m.side][j]),20,PAPER,2)

func industry_panel():
	txt(1242,132,m.NAMES[focus_city],28,PAPER,1)
	stores(176)
	for j in 10:
		var y=240+j*50
		if j in m.sites[focus_city]: txt(1252,y+27,m.PROJECTS[j]+"    /    Built",17,GOLD)
		else: btn(1242,y,326,43,"build:"+str(j),m.PROJECTS[j]+"    "+str(m.COST[j]))
	txt(1242,775,"Costs follow the resource order above.",16,MUTED)
	btn(1242,820,326,52,"back","Return to map",true)

func battle_panel():
	var n=m.units[target].n
	txt(1242,135,"CONTACT    /    "+m.NAMES[n].to_upper(),18,GOLD,2)
	txt(1242,181,"Sector %d of %d"%[phase+1,sectors()],28,PAPER,1)
	for j in 2:
		var k=[selected,target][j]
		var u=m.units[k]
		var y=246+j*134
		flag(Vector2(1242,y-12),u.team)
		txt(1275,y,m.title(k),20)
		txt(1242,y+33,"%d personnel   /   %d tanks"%[u.men,u.tanks],17,MUTED)
		txt(1242,y+63,"Combat power   "+str(m.strength(k,n)),17,GOLD)
	txt(1242,533,"Tactical battles use small detachments.",16)
	txt(1242,561,"Auto resolves all remaining fighting.",16)
	btn(1242,611,326,54,"fight","Command in 3D",true)
	btn(1242,681,326,54,"watch","Watch in 3D")
	btn(1242,751,326,54,"auto","Auto-resolve")
