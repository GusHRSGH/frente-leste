extends Control
signal leave

const SAVE = "user://ostfront_river_v1.json"
const P = [Vector2(105,171),Vector2(311,146),Vector2(535,197),Vector2(738,138),Vector2(943,178),Vector2(142,374),Vector2(342,349),Vector2(544,391),Vector2(765,340),Vector2(952,398),Vector2(91,570),Vector2(285,606),Vector2(502,557),Vector2(721,594),Vector2(921,558)]
const NAMES = ["Pines","Hill 42","North Ford","Mill","Grove","West HQ","Orchard","Stone Bridge","Station","East HQ","Marsh","Chapel","South Ferry","Ridge","Quarry"]
const LINKS = [[0,1],[1,2],[2,3],[3,4],[5,6],[6,7],[7,8],[8,9],[10,11],[11,12],[12,13],[13,14],[0,5],[1,6],[3,8],[4,9],[5,10],[6,11],[8,13],[9,14],[1,5],[3,9],[6,12],[8,12],[2,6],[2,8]]
const INK = Color("202c2c")
const PAPER = Color("e8dfc4")
const GOLD = Color("edc77b")
const BLUE = Color("24546a")
const RED = Color("993e30")
const BOARD = Rect2(0,82,1050,632)
const END = Rect2(1080,724,330,58)
const BACK = Rect2(1304,22,106,38)
const RESET = Rect2(1080,646,330,43)
var forces = []
var turn := 1
var selected := -1
var hover := -1
var result := ""
var notice := "Select a blue counter, then a linked position."
var confirm_reset := false
var zoom := 1.0
var pan := Vector2.ZERO
var ratio := Vector2.ONE
var trees := PackedVector2Array()
var routes := []
var orders := []
var motion := {}
var elapsed := 1.0
var font = UiKit.sans()
var mono = UiKit.mono()

func _ready():
	mouse_filter = MOUSE_FILTER_STOP
	clip_contents = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 104
	for i in 28:
		var centre := Vector2(rng.randf_range(0,1050),rng.randf_range(80,720))
		for j in 65:
			var t := centre + Vector2(rng.randfn(0,39),rng.randfn(0,23))
			if BOARD.has_point(t): trees.append(t)
	for edge in LINKS:
		var a: Vector2 = P[edge[0]]
		var b: Vector2 = P[edge[1]]
		var line := PackedVector2Array()
		var bend := rng.randf_range(-26,26)
		for j in 17:
			var u := j / 16.0
			line.append(a.lerp(b,u)+(b-a).normalized().orthogonal()*sin(PI*u)*bend)
		routes.append(line)
	fresh()
	if FileAccess.file_exists(SAVE):
		var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if valid(data):
			forces = data.units
			turn = int(data.turn)
			result = data.result
			notice = "Orders restored. Select a blue counter."
	resized.connect(queue_redraw)

func valid(data) -> bool:
	if not data is Dictionary or not data.get("units") is Array or data.units.size()!=8 or not data.get("result") is String: return false
	if typeof(data.get("turn")) not in [TYPE_INT,TYPE_FLOAT] or data.turn<1 or data.turn>10: return false
	var used = []
	for u in data.units:
		if not u is Array or u.size()!=3: return false
		for j in 3:
			if typeof(u[j]) not in [TYPE_FLOAT,TYPE_INT] or u[j]!=int(u[j]) or u[j]<0 or u[j]>[14,10,2][j]: return false
			u[j]=int(u[j])
		if u[1]>0:
			if used.has(u[0]): return false
			used.append(u[0])
	return true

func fresh():
	# Position, strength, action points. First four counters belong to the player.
	forces = [[1,10,1],[5,10,2],[6,10,1],[11,10,1],[3,9,1],[9,10,2],[8,9,1],[13,9,1]]
	turn=1
	selected=-1
	result=""
	notice="Select a blue counter, then a linked position."
	orders.clear()
	motion.clear()
	pan=Vector2.ZERO
	zoom=1.0

func save_game():
	var file=FileAccess.open(SAVE,FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"turn":turn,"units":forces,"result":result}))
	else: notice="Could not save this turn."

func at_node(n):
	for i in forces.size():
		if forces[i][0]==n and forces[i][1]>0: return i
	return -1

func neighbours(n):
	var out=[]
	for e in LINKS:
		if e[0]==n: out.append(e[1])
		elif e[1]==n: out.append(e[0])
	return out

func armour(i): return i==1 or i==5

func power(i,n,defending):
	var score=forces[i][1]+(3 if armour(i) else 0)
	for j in neighbours(n):
		var ally=at_node(j)
		if ally>=0 and ally!=i and (ally<4)==(i<4): score+=2
	if defending and n in [2,7,12,5,9]: score+=2
	return score

func legal(i,n):
	if i<0 or forces[i][1]<=0 or forces[i][2]<1 or not result.is_empty(): return false
	var other=at_node(n)
	return n in neighbours(forces[i][0]) and (other<0 or (other<4)!=(i<4))

func _process(delta):
	if elapsed<0.34:
		elapsed+=delta
		if elapsed>=0.34: motion.clear()
		queue_redraw()

func animate_from(i,start):
	if not motion.has(i): motion[i]=start
	elapsed=0.0

func order(i,n):
	if not legal(i,n): return
	var unit=forces[i]
	var other=at_node(n)
	var start=unit[0]
	unit[2]-=1
	var message="Advanced to "+NAMES[n]
	if other>=0:
		var attack=power(i,n,false)
		var defence=power(other,n,true)
		unit[2]=0
		unit[1]=maxi(0,unit[1]-clampi(roundi(defence*0.38),1,9))
		forces[other][1]=maxi(0,forces[other][1]-clampi(roundi(attack*0.54),1,10))
		message="Clash at "+NAMES[n]
		if forces[other][1]>0 and unit[1]>0 and attack>defence:
			var retreat=-1
			for j in neighbours(n):
				if at_node(j)<0 and (retreat<0 or P[j].distance_to(P[9 if other>=4 else 5])<P[retreat].distance_to(P[9 if other>=4 else 5])): retreat=j
			if retreat>=0:
				animate_from(other,n)
				forces[other][0]=retreat
	if at_node(n)<0 and unit[1]>0:
		animate_from(i,start)
		unit[0]=n
		orders.append([start,n,i<4])
	if other>=0:
		message+="    /    Strength remaining: %d vs %d"%[unit[1],forces[other][1]]
	notice=message
	check_end()

func check_end():
	var west=0
	var east=0
	for i in 8:
		if i<4: west+=forces[i][1]
		else: east+=forces[i][1]
	if west==0 and east==0: result="STALEMATE"
	elif west==0 or at_node(5)>=4: result="DEFEAT"
	elif east==0 or at_node(9) in [0,1,2,3]: result="VICTORY"

func end_turn():
	if result!="": return
	selected=-1
	orders.clear()
	var reports=[]
	for i in [4,6,7,5]:
		var u=forces[i]
		if u[1]==0: continue
		while u[2]>0 and result=="":
			var best=-1
			var score=-INF
			for n in neighbours(u[0]):
				if not legal(i,n): continue
				var priority=-P[n].distance_to(P[5])
				if at_node(n)>=0: priority+=110
				if n==5: priority+=1000
				if i==5 and turn<3 and at_node(n)<0: continue
				if priority>score:
					best=n
					score=priority
			if best<0: break
			if at_node(best)>=0: reports.append(NAMES[best])
			order(i,best)
	if result=="" and turn==10: result="TIME EXPIRED"
	if result=="":
		turn+=1
		for i in 8: forces[i][2]=2 if armour(i) else 1
	notice="Enemy advanced." if reports.is_empty() else "Combat: "+", ".join(reports)
	save_game()

func pos(n):
	return (P[n]-BOARD.get_center())*zoom+BOARD.get_center()+pan

func hit(p):
	if BOARD.has_point(p):
		for n in P.size():
			if p.distance_to(pos(n))<39: return n
	return -1

func _gui_input(event):
	if not event is InputEventMouse: return
	var p=event.position/ratio
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			pan+=event.relative/ratio
			clamp_pan()
		var h=hit(p)
		if hover!=h or event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			hover=h
			queue_redraw()
		return
	if not event.pressed: return
	if elapsed<0.34 and event.button_index==MOUSE_BUTTON_LEFT and not BACK.has_point(p): return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and BOARD.has_point(p):
		var old=zoom
		zoom=clampf(zoom+(0.2 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -0.2),1,2.4)
		pan=(p-BOARD.get_center())-(p-BOARD.get_center()-pan)*zoom/old
		clamp_pan()
		hover=hit(p)
	elif event.button_index==MOUSE_BUTTON_LEFT:
		if BACK.has_point(p):
			leave.emit()
			return
		if RESET.has_point(p):
			if confirm_reset:
				fresh()
				save_game()
			confirm_reset=not confirm_reset
		else:
			confirm_reset=false
			if END.has_point(p): end_turn()
			elif BOARD.has_point(p) and result=="":
				var n=hit(p)
				var i=at_node(n)
				if i in [0,1,2,3]:
					selected=i
					notice="Choose a glowing route." if forces[i][2]>0 else "Orders spent. Select another unit."
				elif legal(selected,n):
					order(selected,n)
					if forces[selected][1]==0 or forces[selected][2]==0: selected=-1
					save_game()
				else:
					selected=-1
					notice="Select a blue counter to issue orders."
	queue_redraw()

func clamp_pan():
	var limit=BOARD.size*(zoom-1)*0.5
	pan=pan.clamp(-limit,limit)

func label_at(p,s,sz,col,center=false):
	var face=font if sz>=18 else mono
	if center: p.x-=face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x/2
	draw_string(face,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func box(x,y,w,h,c):
	draw_rect(Rect2(x,y,w,h),c)

func _draw():
	ratio=size/Vector2(1440,810)
	draw_set_transform(Vector2.ZERO,0,ratio)
	draw_rect(BOARD,Color("d7cdad"))
	var origin=BOARD.get_center()*(1-zoom)+pan
	draw_set_transform(origin*ratio,0,ratio*zoom)
	for i in 15:
		for r in 6:
			var pts=PackedVector2Array()
			var centre=Vector2((i*337)%1050,(i*191)%640+90)
			for j in 81:
				var a=j*TAU/80.0
				pts.append(centre+Vector2(cos(a),0.57*sin(a))*(35+13*r+9*sin(3*a+i)+5*cos(5*a)))
			draw_polyline(pts,Color("917d5244"),1,true)
	for t in trees:
		draw_circle(t,5,Color("52674838"))
		draw_line(t+Vector2(-2,2),t+Vector2(0,-3),Color("43563966"),1)
		draw_line(t+Vector2(0,-3),t+Vector2(2,2),Color("43563966"),1)
	for x in 15: draw_line(Vector2(75*x,80),Vector2(75*x,720),Color("33392d25"))
	for y in 10: draw_line(Vector2(0,75*y+82),Vector2(1050,75*y+82),Color("33392d25"))
	var river=PackedVector2Array([Vector2(462,60),Vector2(481,112),P[2],Vector2(490,260),Vector2(504,320),P[7],Vector2(562,461),P[12],Vector2(478,620),Vector2(552,745)])
	draw_polyline(river,Color("456e76"),23,true)
	draw_polyline(river,Color("84abb2"),19,true)
	for r in routes:
		draw_polyline(r,Color("786750"),5,true)
		draw_polyline(r,Color("f1e1bf"),3,true)
	for i in P.size():
		for j in 9:
			var t=P[i]+Vector2(sin(j*35+i)*43,cos(j*5)*22)
			draw_rect(Rect2(t,Vector2(5+j%4,4)),Color("836756"))
	draw_set_transform(Vector2.ZERO,0,ratio)
	for o in orders:
		draw_dashed_line(pos(o[0]),pos(o[1]),BLUE if o[2] else RED,4,10)
	for n in P.size():
		var p=pos(n)
		if not BOARD.grow(55).has_point(p): continue
		var i=at_node(n)
		if legal(selected,n):
			draw_line(pos(forces[selected][0]),p,Color("ffdc72"),5,true)
			draw_circle(p,38,Color("fff3b0"),false,5,true)
		if n==hover or (selected>=0 and selected==i):
			draw_arc(p,43,0,TAU,48,INK,2,true)
		var caption=NAMES[n].to_upper()
		var w=mono.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+14
		box(p.x-w/2,p.y+28,w,22,INK if n in [5,9] else Color("eee4c9ef"))
		label_at(p+Vector2(0,44),caption,15,PAPER if n in [5,9] else INK,true)
		if i<0:
			draw_circle(p,10,INK)
			draw_circle(p,6,GOLD if n in [2,7,12] else PAPER)
			continue
		var c=BLUE if i<4 else RED
		if motion.has(i): p=pos(motion[i]).lerp(p,smoothstep(0,0.34,elapsed))
		box(p.x-33,p.y-19,70,46,Color("11151466"))
		box(p.x-35,p.y-23,70,46,PAPER)
		box(p.x-33,p.y-21,66,42,c)
		var q=p+Vector2(-11,0)
		if armour(i):
			var ring=PackedVector2Array()
			for j in 33: ring.append(q+Vector2(14*cos(j*PI/16),9*sin(j*PI/16)))
			draw_polyline(ring,PAPER,2,true)
		else:
			draw_rect(Rect2(q-Vector2(13,9),Vector2(26,18)),PAPER,false,2)
			for k in [-1,1]: draw_line(q-Vector2(13,k*9),q+Vector2(13,k*9),PAPER,1.5,true)
		label_at(p+Vector2(19,6),str(forces[i][1]),17,PAPER,true)
		if i<4:
			for k in forces[i][2]: draw_circle(p+Vector2(-23+k*12,-21),4,GOLD)
	box(0,0,1440,82,INK)
	box(1050,0,390,810,INK)
	box(0,714,1050,96,Color("172121"))
	label_at(Vector2(32,35),"OSTFRONT    /    GRAND CAMPAIGN",16,GOLD)
	label_at(Vector2(32,66),"Operation River Line",25,PAPER)
	label_at(Vector2(807,52),"TURN   %02d  /  10"%turn,22,PAPER)
	draw_rect(BACK,PAPER,false,1)
	label_at(Vector2(1357,47),"BACK",16,PAPER,true)
	var x=1082
	label_at(Vector2(x,48),"WEST COMMAND",17,GOLD)
	label_at(Vector2(x,121),"MISSION",16,GOLD)
	label_at(Vector2(x,159),"Take East HQ",28,PAPER)
	label_at(Vector2(x,191),"Hold West HQ. Break through",18,PAPER)
	label_at(Vector2(x,216),"before turn ten ends.",18,PAPER)
	box(x,244,323,1,Color("66716a"))
	label_at(Vector2(x,280),"FIELD ORDERS",16,GOLD)
	var id=selected
	if id<0 and hover>=0: id=at_node(hover)
	if result!="":
		label_at(Vector2(x,330),result,28,PAPER)
		label_at(Vector2(x,370),"Start a new operation below.",18,PAPER)
	elif id>=0:
		label_at(Vector2(x,322),["12th Rifles","3rd Armour","8th Rifles","21st Rifles","4th Guards","7th Armour","9th Guards","2nd Guards"][id],26,PAPER)
		label_at(Vector2(x,358),NAMES[forces[id][0]]+"    /    "+str(forces[id][1])+" strength",18,PAPER)
		label_at(Vector2(x,393),str(forces[id][2])+" action points",18,PAPER)
		if legal(selected,hover):
			var enemy=at_node(hover)
			var hint="Move to "+NAMES[hover]
			if enemy>=0: hint="Attack %d   /   Defence %d"%[power(selected,hover,false),power(enemy,hover,true)]
			label_at(Vector2(x,432),hint,19,GOLD)
	else:
		for j in 4:
			label_at(Vector2(x,322+j*32),["Blue counters are yours.","Crossed lines mark infantry.","Ovals mark armour.","Gold dots show actions left."][j],18,PAPER)
	box(x,463,323,1,Color("66716a"))
	label_at(Vector2(x,501),"COMBAT",16,GOLD)
	for j in 4:
		label_at(Vector2(x,533+j*25),["Armour adds 3 power.","Adjacent allies add 2 each.","Crossings and HQs defend at +2.","Attacking ends a unit’s move."][j],17,PAPER)
	draw_rect(RESET,GOLD,false,1)
	label_at(Vector2(1245,673),"CONFIRM RESTART" if confirm_reset else "RESTART OPERATION",16,GOLD,true)
	draw_rect(END,GOLD)
	label_at(Vector2(1245,761),"END TURN" if result=="" else "OPERATION CLOSED",21,INK,true)
	label_at(Vector2(32,753),notice,20,PAPER)
	label_at(Vector2(32,787),"LEFT CLICK   Select / order      WHEEL   Zoom      RIGHT DRAG   Pan      ESC   Back",15,GOLD)
