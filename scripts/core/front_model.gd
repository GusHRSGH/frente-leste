extends RefCounted
## The rules of the grand campaign, by the hour. Formations stand anywhere on the map and march freely
## over its ground (data/campaign_ground.json); the front is a fine grid of who holds which square and
## bends round wherever they go. order() gives a march of any length, step() lets one hour go by for both
## sides at once: marches, fights that take most of a day, trains, weather and what happened in history.
## The map is a real one of 1944 (tools/campaign_map.py); its distances are in units of KM kilometres.
const NAMES=[
	"Memel","Liepaja","Riga","Tartu","Narva","Leningrad","Tikhvin","Vologda",
	"Königsberg","Tilsit","Kaunas","Daugavpils","Pskov","Novgorod","Valdai","Rybinsk",
	"Allenstein","Suwałki","Grodno","Vilnius","Polotsk","Vitebsk","Rzhev","Moscow",
	"Warsaw","Białystok","Brest","Minsk","Orsha","Smolensk","Vyazma","Tula",
	"Lublin","Chełm","Kovel","Pinsk","Gomel","Bryansk","Orel","Voronezh",
	"Kraków","Przemyśl","Lviv","Rivne","Zhytomyr","Kyiv","Kursk","Belgorod",
	"Košice","Uzhhorod","Ternopil","Vinnytsia","Uman","Cherkasy","Poltava","Kharkiv",
	"Cluj","Chernivtsi","Iași","Chișinău","Odesa","Mykolaiv","Dnipro","Donetsk"]
## How the two sides stood along the front on the first day: how many formations each, which cities
## the armour of the Germans and of the Soviets stood before.
const LINE_UP=[{"each":13,"armour":[[9,17,26,33],[10,25,42]]},{"each":15,"armour":[[34,50,58],[21,28,36,34]]}]
## Where the cities were on the drawn map of older versions: only for their saves.
const OLD_COORD=[
	[132,240],[208,174],[365,148],[503,103],[651,74],[800,63],[932,95],[1096,126],
	[82,347],[228,300],[359,274],[485,224],[625,186],[765,194],[902,226],[1088,263],
	[83,462],[205,411],[340,397],[476,343],[610,300],[763,332],[906,355],[1083,403],
	[68,580],[208,531],[341,525],[479,469],[617,430],[757,464],[901,493],[1077,534],
	[84,703],[212,658],[348,650],[484,603],[622,579],[758,608],[902,628],[1080,682],
	[74,834],[218,789],[351,775],[494,735],[635,727],[766,747],[920,768],[1072,823],
	[77,956],[223,924],[355,907],[498,874],[637,868],[772,881],[909,906],[1070,966],
	[95,1092],[231,1057],[368,1041],[502,1019],[642,1031],[777,1021],[915,1053],[1061,1107]]
const TITLES=["Barbarossa","Bagration"]
const DATES=["1941-06-22","1944-06-23"]
const PROJECTS=["Depot","Rail link","Truck pool","Factory","Recruitment","Airfield","Hospital","Fort","Road","Bridge"]
const COST=[[3,0,1,1,2],[5,0,0,2,3],[3,2,0,1,2],[6,1,1,2,4],[2,0,3,4,2],[6,3,1,2,4],[2,0,3,2,2],[4,0,1,1,2],[2,1,0,1,1],[4,0,0,2,2]]
# A dug-in garrison sits in each objective and fights on where others would fall back.
const GARRISONS=[[23,27,45],[19,24,27]]
## What a formation has been told to do about the enemy.
const ATTACK:=0
const DEFEND:=1
const FORCED:=2
const RETREAT:=3
const POSES:=["Attack","Defend","Forced march","Retreat"]
const PACE:=[1.0,1.0,1.55,1.2]  # how fast each of them marches
const EASY:=0.3  # the cheapest a square can be, for the path finder
const LIMIT:=1440  # hours: sixty days

const N:=121  # squares along each side of the map
const CELL:=10.0
const LO:=-20.0
const CONTACT:=50.0  # nobody comes nearer to an enemy than this
const REACH:=64.0  # and from here he can be attacked
const ZONE:=77.0  # marching this close past an enemy is slow
const SPACE:=Vector2(54.0,37.0)  # room a formation needs beside another of ours
const SWEEP:=32.0  # how wide a march clears the country
const HOLD:=66.0  # an enemy keeps the ground round him
const SPREAD:=92.0  # how far a formation at rest pushes the line into empty country
const SIGHT:=185.0
const SUPPORT:=118.0
static var MARCH=[4.0,7.3]  # rifle and armour: an hour's march over open ground
const GROUND:={".":[1.0,1.0],"w":[1.6,2.2],"m":[2.2,3.4],"h":[2.0,2.5],"r":[2.6,3.0]}
const SHELTER:={"w":"woods","m":"marsh","h":"hills"}
const TERRAIN:={".":"Open country","w":"Forest","m":"Marsh","h":"Hills","r":"River","s":"Water"}
const WAYS:=["no road","a track","a road"]
const TRAIN:=17.0  # units an hour for a division on the railway
const BOARDING:=4  # hours to load one
const QUIET:=135.0  # no nearer to the enemy than this
const BIG:=[2,5,8,19,23,24,27,29,31,39,40,42,45,55,60,62]  # cities that swallow a division

## What made each offensive possible: surprise in 1941, numbers in 1944.
## men: the attacker's strength, second: his formations behind the line, morale, stores and xp: the defender's.
static var EDGE=[{"men":1.07,"second":2,"morale":75,"stores":77,"xp":[58,28]},{"men":1.10,"second":2,"morale":84,"stores":85,"xp":[45,55]}]
static var TEMPO:=44.0  # how fast a fight leans over to the stronger side
static var BLOOD:=0.0042  # the share of its men an hour of even fighting costs a formation

## What a tank counts for on paper, and how the armoured divisions were made up.
const TANK:={"pz2":0.20,"pz38t":0.36,"pz3":0.46,"pz4":0.52,"t26":0.28,"bt7":0.30,"t40":0.16,"t34":0.62,"kv1":0.78,"stug3":0.54,"pz4_h":0.62,"panther":0.86,"t34_85":0.74,"su76":0.42,"is2":0.95}
const TANK_NAME:={"pz2":"Pz II","pz38t":"Pz 38(t)","pz3":"Pz III","pz4":"Pz IV","t26":"T-26","bt7":"BT-7","t40":"T-40","t34":"T-34","kv1":"KV-1","stug3":"StuG III","pz4_h":"Pz IV H","panther":"Panther","t34_85":"T-34-85","su76":"SU-76","is2":"IS-2"}
const PARK:=[[[{"pz3":46,"pz4":20,"pz2":30},{"pz38t":56,"pz4":18,"pz2":22}],[{"t26":46,"bt7":30,"t34":16,"t40":4},{"bt7":52,"t34":24,"kv1":10,"t40":10}]],
	[[{"pz4_h":54,"stug3":42}],[{"t34":50,"t34_85":30,"su76":16}]]]
## The divisions that can be raised. gear: what its infantry carries. park: by operation and side.
const NEW:=[
	{"name":"Rifle division","gear":"rifle","men":8400,"cost":[4,1,4,9,3],"days":3},
	{"name":"Machine-gun division","gear":"guns","men":7000,"cost":[7,1,4,8,6],"days":4},
	{"name":"Anti-tank division","gear":"atr","men":7000,"cost":[7,2,4,8,6],"days":4},
	{"name":"Light armoured division","gear":"rifle","men":5200,"cost":[10,6,4,6,9],"days":5,"park":[[{"pz38t":70,"pz2":26},{"t26":60,"bt7":36}],[{"stug3":80},{"su76":30,"t34":36}]]},
	{"name":"Heavy armoured division","gear":"rifle","men":6200,"cost":[16,9,4,7,14],"days":7,"park":[[{"pz3":60,"pz4":36},{"t34":66,"kv1":30}],[{"pz4_h":70,"panther":26},{"t34_85":80,"is2":16}]]}]
const NAMESAKES:=[["Weber","Hartmann","Keller","Brandt","Bauer","Hoffmann","Kraus","Vogel","Braun","Klein","Roth","Beck","Lindner","Otto","Ritter","Ziegler"],
	["Orlov","Sokolov","Volkov","Lebedev","Popov","Pavlov","Ivanov","Morozov","Smirnov","Kozlov","Fedorov","Antonov","Zhukovsky","Mironov","Danilov","Kuzmin"]]

const SKIES:=["Clear","Overcast","Rain","Storm"]
const LOAD:=260.0  # what a train brings, in the same points as a formation's stores
const FULL:=700.0  # and what a depot holds
const CARTS:=270.0  # how far from a depot the lorries and carts still reach

## What happened in those weeks: [hours after the start, headline, text, effects].
## Effects: ["ground", side, hours] no aircraft; ["morale", side, points]; ["arrive", side, city, division];
## ["stock", side, five goods]; ["rails", side, hours] no trains; ["block", side, city, hours]; ["stand", side].
const HISTORY:=[[
	[2,"AIRFIELDS UNDER ATTACK","Hundreds of Soviet aircraft burn on the ground in the first hours. No Soviet air support for four days.",[["ground",1,96]]],
	[50,"FACTORIES MOVE EAST","A council in Moscow begins to evacuate industry and skilled workers beyond the reach of the front.",[["stock",1,[4,0,0,3,8]]]],
	[96,"COUNTER-ATTACK IN UKRAINE","The Soviet mechanised corps strike towards Dubno and Brody. A fresh armoured division joins the battle.",[["arrive",1,43,4]]],
	[264,"\"BROTHERS AND SISTERS\"","Stalin speaks on the radio for the first time since the invasion and calls for a people's war.",[["morale",1,10]]],
	[432,"THE RESERVE ARMIES","Armies raised in the interior reach the upper Dnieper.",[["arrive",1,30,0],["arrive",1,37,2]]],
	[912,"DIRECTIVE 34","Army Group Centre is told to halt, rest and refit its armoured divisions.",[["stock",0,[6,8,6,6,6]],["morale",0,6]]],
	[1320,"ORDER No. 270","Surrender is declared treason. Soviet troops who are cut off fight on longer.",[["stand",1]]]],
	[[2,"THE RAIL WAR","In the nights before the offensive partisans blew up the track at thousands of places. No German trains for two days.",[["rails",0,48],["ground",0,72]]],
	[122,"MODEL TAKES COMMAND","Field Marshal Model takes over Army Group Centre and scrapes together what is left.",[["morale",0,8]]],
	[264,"RESERVES FROM OTHER FRONTS","Armoured divisions are pulled out of quieter sectors and unloaded behind the broken front.",[["arrive",0,24,4],["arrive",0,8,4]]],
	[577,"PRISONERS IN MOSCOW","Some 57,000 German prisoners are marched through the streets of Moscow.",[["morale",1,6]]],
	[648,"A BOMB AT RASTENBURG","Officers have tried to kill Hitler at his headquarters. The staffs are in turmoil.",[["morale",0,-6]]],
	[936,"WARSAW RISES","The Polish Home Army rises against the occupiers. No trains get through Warsaw for five days.",[["block",0,24,120]]]]]

static var ground:PackedByteArray
static var ways:PackedByteArray  # 0 no road, 1 a track, 2 a road
static var wood:PackedByteArray  # tenths of the square under trees
static var field:PackedByteArray  # and under the plough
static var hard:=[PackedFloat32Array(),PackedFloat32Array()]  # what a square costs rifle and armour to cross
static var fronts:=[]  # who holds each square on the first day, by operation
static var lines:=[]  # and the front itself, from north to south
static var spots:=PackedVector2Array()  # the cities
static var KM:=1.0
static var edges:=[]  # the railways between the cities: {a, b, line, far, cells}
static var _spans:=[]  # per row, the stretches of dry land
static var _maps:=[]  # path finders, by side and arm
static var _marks:=[null,null]

var points=[]
var units=[]
var land:=PackedByteArray()  # who holds each square
var sites=[]
var store=[]  # what lies in each city's depot
var stock=[]
var fights=[]  # {d: who is attacked, a: by whom, tilt: -100 beaten off .. 100 broken, ...}
var trains=[]  # {team, path: cities, k: which leg, at: how far along it, load}
var forming=[]  # divisions being raised: {team, city, kind, due}
var scouts=[]  # country under our aircraft: {team, p, until}
var news=[]  # {h, kind, text, good, p}: what the player's staff has to report, newest last
var objectives=[]
var auto=[false,true]  # the sides whose orders are given by the staff
var hour=0
var scenario=0
var side=0
var sky=0
var wet=0.0  # how deep the mud is, 0 to 100
var result=""
var note=""
var past=0  # how many of HISTORY's entries have happened
var grounded=[0,0]  # until when a side's aircraft stay down
var halted=[0,0]  # and its trains
var blocked={}  # city: until when no train gets through
var stands=[false,false]
var rng:=RandomNumberGenerator.new()
var _nets=[null,null]  # the supply networks, until the line moves again
var _seen=[null,null]
var _calm=[null,null]
var _in={}  # formation: the fights it is in
var _rail=[null,null]
var _tracks=[null,null]  # the squares where a side's trains run
var _held:=PackedByteArray()
var _aims={}  # what the staff of a side has in mind for each formation

func _init():
	if ground.is_empty(): _survey()
	points=Array(spots)

static func _survey():
	var d:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign_ground.json"))
	ground=d.cells.to_ascii_buffer()
	ways=_digits(d.ways)
	wood=_digits(d.wood)
	field=_digits(d.field)
	KM=d.km
	for c in d.cities: spots.append(Vector2(c[0],c[1]))
	for k in 2:
		fronts.append(_digits(d.fronts[k]))
		var line:=PackedVector2Array()
		for q in d.lines[k]: line.append(Vector2(q[0],q[1]))
		lines.append(line)
	for arm in 2:
		var cost_:=PackedFloat32Array()
		for c in N*N:
			var g:float=GROUND[char(ground[c])][arm] if ground[c]!=115 else 4.0
			cost_.append([g,0.85+(g-1.0)*0.55,0.62+(g-1.0)*0.28][ways[c]])
		hard[arm]=cost_
	for y in N:
		var row=[]
		var x=0
		while x<N:
			while x<N and ground[y*N+x]==115: x+=1
			var a=x
			while x<N and ground[y*N+x]!=115: x+=1
			if x>a: row.append(Vector2i(y*N+a,y*N+x))
		_spans.append(row)
	for r in JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign_roads.json")):
		var line:=PackedVector2Array()
		var far:=0.0
		var cells:=PackedInt32Array()
		for q in r.p:
			line.append(Vector2(q[0],q[1]))
			if line.size()>1: far+=line[-1].distance_to(line[-2])
			if ground[cell(line[-1])]!=115: cells.append(cell(line[-1]))
		edges.append({"a":int(r.a),"b":int(r.b),"line":line,"far":far,"cells":cells})
	for team in 2:
		_maps.append([])
		for arm in 2:
			var g:=AStarGrid2D.new()
			g.region=Rect2i(0,0,N,N)
			g.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
			g.default_compute_heuristic=AStarGrid2D.HEURISTIC_OCTILE
			g.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
			g.update()
			for c in N*N:
				var at:=Vector2i(c%N,c/N)
				if ground[c]==115: g.set_point_solid(at)
				else: g.set_point_weight_scale(at,hard[arm][c]/EASY)
			_maps[team].append(g)

static func _digits(s:String)->PackedByteArray:
	var out:=s.to_ascii_buffer()
	for k in out.size(): out[k]-=48
	return out

func new_game(s,f,dice=1):
	scenario=s
	side=f
	hour=0
	rng.seed=dice
	units=[]
	sites=[]
	store=[]
	fights=[]
	trains=[]
	forming=[]
	scouts=[]
	news=[]
	result=""
	past=0
	sky=0
	wet=0.0
	grounded=[0,0]
	halted=[0,0]
	blocked={}
	stands=[false,false]
	auto=[f!=0,f!=1]
	stock=[[24,26,24,22,20],[24,26,24,22,20]]
	objectives=GARRISONS[s].duplicate()
	land=fronts[s].duplicate()
	for n in 64:
		var base=n%8 in [0,7] or n in [10,27,29,42,45,51]
		sites.append([0,1,3] if base else [])
		store.append(FULL if base else 0.0)
	_line_up(s)
	_garrison()
	var edge=EDGE[s]
	var front:PackedVector2Array=lines[s]
	for k in edge.second:  # the attacker's reserves
		var p:Vector2=_along(front,(k+1.0)/(edge.second+1.0))[0]
		var n=-1
		for c in 64:
			if land[cell(points[c])]==s and points[c].distance_to(p)>85.0 and at(points[c],45.0)<0 and (n<0 or points[c].distance_to(p)<points[n].distance_to(p)): n=c
		if n>=0: _muster(s,points[n],8400,{},2+k)
	for u in units:
		u.xp=clampf(edge.xp[u.team]+rng.randf_range(-10.0,10.0),5.0,95.0)
		if u.team==s:
			u.men=roundi(u.men*edge.men)
			u.full=u.men
		else:
			u.pose=DEFEND
			u.dig=35.0
			u.morale=float(edge.morale)
			for key in ["fuel","ammo","food"]: u[key]=float(edge.stores)
	_fresh()
	note=""

## A point of a line at a share of its length, and which way is west of it.
static func _along(line:PackedVector2Array,share:float)->Array:
	var far:=0.0
	for k in line.size()-1: far+=line[k].distance_to(line[k+1])
	var left:=far*share
	for k in line.size()-1:
		var d:=line[k].distance_to(line[k+1])
		if left<=d or k==line.size()-2: return [line[k].move_toward(line[k+1],left),(line[k+1]-line[k]).normalized().rotated(PI/2)]
		left-=d
	return [line[-1],Vector2.LEFT]

## Both armies along the front of the first day, their depots behind them.
func _line_up(s):
	var front:PackedVector2Array=lines[s]
	var spots_:=[]
	for k in 240:  # the part of the line that runs over land, and in the map
		var q:=_along(front,(k+0.5)/240.0)
		var p:Vector2=q[0]
		if p.y>5.0 and p.y<1165.0 and ground[cell(p)]!=115: spots_.append(q)
	var each:int=LINE_UP[s].each
	for team in 2:
		var mine:=[]
		for k in each:
			var q:Array=spots_[int((k+0.5)*spots_.size()/each)]
			for step_ in range(0,9):
				var p:Vector2=q[0]+q[1]*(1 if team==0 else -1)*(33.0+step_*8.0)
				if p.x<-8.0 or p.y<-8.0 or p.y>1178.0 or ground[cell(p)]==115 or land[cell(p)]!=team or not _free(-1,p,[],team): continue
				if units.any(func(u):return u.team!=team and u.p.distance_to(p)<CONTACT+8.0): continue
				mine.append(_muster(team,p,8400,{},1+k*4/each))
				break
		for n in LINE_UP[s].armour[team]:
			var best=-1
			for i in mine:
				if not units[i].arm and (best<0 or units[i].p.distance_to(points[n])<units[best].p.distance_to(points[n])): best=i
			var u=units[best]
			u.kinds=PARK[s][team][mine.find(best)%PARK[s][team].size()].duplicate()
			u.men=6200
			u.erase("full")
			u.erase("full_tanks")
			_outfit(u)
		for k in range(0,each,3):  # a depot behind each part of the front
			var p:Vector2=spots_[int((k+0.5)*spots_.size()/each)][0]
			var best=-1
			for n in 64:
				var d:float=points[n].distance_to(p)
				if land[cell(points[n])]==team and d>38.0 and (best<0 or d<points[best].distance_to(p)): best=n
			if best>=0 and 0 not in sites[best]: sites[best].append(0)
	for n in 64:
		if 0 in sites[n]: store[n]=maxf(store[n],480.0)

## Puts a formation on the map.
func _muster(team,p,men,park,army,gear="rifle",xp=30.0):
	var u={"team":team,"p":p,"id":units.size()+1,"men":men,"tanks":0,"arm":not park.is_empty(),"kinds":park.duplicate(),"rank":1,"army":army,"cmd":NAMESAKES[team][units.size()/2%16],"gear":gear}
	units.append(u)
	_outfit(u)
	u.xp=xp
	return units.size()-1

## Gives a formation whatever this version of the rules expects of it.
func _outfit(u):
	if not u.has("kinds"):
		u["kinds"]={}
		if u.tanks>0:
			var park=PARK[scenario][u.team][0]
			for k in park: u.kinds[k]=roundi(park[k]*u.tanks/96.0)
	for k in {"fuel":100.0,"ammo":100.0,"food":100.0,"morale":88.0,"xp":35.0,"dig":0.0}:
		u[k]=float(u.get(k,{"morale":88.0,"xp":35.0,"dig":0.0}.get(k,100.0)))
	for k in {"pose":0,"aim":0,"rout":0,"wait":0,"rest":0,"won":0,"lost":0,"fell":0}:
		if not u.has(k): u[k]=-1 if k=="aim" else 0
	if not u.has("gear"): u["gear"]="rifle"
	for k in ["route","trail"]: u[k]=u.get(k,PackedVector2Array())
	u["was"]=u.get("was",u.p)
	_count(u)
	if not u.has("full"): u["full"]=maxi(u.men,8400 if not u.arm else 6200)
	if not u.has("full_tanks"): u["full_tanks"]=maxi(u.tanks,96 if u.arm else 0)

func _count(u):
	u.tanks=0
	for k in u.kinds: u.tanks+=u.kinds[k]
	u.arm=u.tanks>0

func _garrison():
	for k in objectives.size():
		var n=objectives[k]
		var team=1-scenario
		for s in [7,0]:
			if s not in sites[n]: sites[n].append(s)
		store[n]=maxf(store[n],500.0)
		var i=at(points[n],20.0)
		if i<0: i=_muster(team,points[n],8400,{},1+n/16)
		units[i]["hold"]=true

func _fresh():
	_nets=[null,null]
	_seen=[null,null]
	_calm=[null,null]
	_rail=[null,null]
	_tracks=[null,null]
	_aims={}
	_index()
	_held.resize(64)
	for n in 64: _held[n]=held(n)

## The land by cities: every square goes with the city nearest to it.
func _parcel(holders):
	land.resize(N*N)
	for c in N*N:
		var p=mid(c)
		var best=0
		var near=INF
		for n in 64:
			var d=p.distance_squared_to(points[n])
			if d<near:
				near=d
				best=n
		land[c]=holders[best]

# ---------------------------------------------------------------- the map

static func cell(p:Vector2)->int:
	return clampi(int((p.y-LO)/CELL),0,N-1)*N+clampi(int((p.x-LO)/CELL),0,N-1)

static func mid(c:int)->Vector2:
	return Vector2(c%N+0.5,c/N+0.5)*CELL+Vector2(LO,LO)

static func sea(c:int)->bool:
	return ground[c]==115

func held(n):
	return land[cell(points[n])]

func city(p,far=INF):
	var best=-1
	var near=far
	for n in 64:
		var d=points[n].distance_to(p)
		if d<near:
			near=d
			best=n
	return best

## A place in words: "Lviv", or "north of Lviv".
func place(p):
	var n=city(p)
	var d=p-points[n]
	if d.length()<26.0: return NAMES[n]
	return ["east","south-east","south","south-west","west","north-west","north","north-east"][wrapi(roundi(d.angle()/(PI/4)),0,8)]+" of "+NAMES[n]

func at(p,far=30.0):
	var best=-1
	var near=far
	for i in units.size():
		if units[i].men<=0: continue
		var d=units[i].p.distance_to(p)
		if d<near:
			near=d
			best=i
	return best

func stamp(h=hour):
	return Time.get_datetime_dict_from_unix_time(Time.get_unix_time_from_datetime_string(DATES[scenario]+"T06:00:00")+int(h)*3600)

func night():
	return stamp().hour<4 or stamp().hour>=22

func flying(team):
	return sky<2 and hour>=grounded[team]

func seen(team)->PackedByteArray:
	if _seen[team]!=null: return _seen[team]
	var out:=PackedByteArray()
	out.resize(units.size())
	var ours:=PackedVector2Array()
	for u in units:
		if u.team==team and u.men>0: ours.append(u.p)
	for j in units.size():
		var u=units[j]
		if u.team==team:
			out[j]=1
			continue
		if u.men<=0: continue
		var p:Vector2=u.p
		var far:=SIGHT*(0.68 if ground[cell(p)]==119 and u.route.is_empty() else 1.0)  # woods hide those who sit still
		for q in ours:
			if p.distance_squared_to(q)<far*far:
				out[j]=1
				break
		for s in scouts:
			if s.team==team and p.distance_to(s.p)<170.0: out[j]=1
		if out[j]: u["mem"]=[p,hour,u.men]
	_seen[team]=out
	return out

## Whether a side knows where formation j stands.
func known(j,team):
	return units[j].team==team or (j<seen(team).size() and seen(team)[j]==1)

## The enemies of a side: all of them, or only those it knows about.
func foes(team,all=false):
	var out=[]
	var eyes=seen(team)
	for j in units.size():
		if units[j].team!=team and units[j].men>0 and (all or (j<eyes.size() and eyes[j]==1)): out.append(j)
	return out

## The squares each side's supplies reach by land: its own ground, joined to its home edge.
## Works with whole stretches of a row at a time, so it can be asked often.
func _webs(grid:PackedByteArray)->Array:
	var from:=PackedInt32Array()
	var to:=PackedInt32Array()
	var up:=PackedInt32Array()
	var above:=0
	for y in N:
		var first:=from.size()
		for s in _spans[y]:
			var c:int=s.x
			while c<s.y:
				var e:=grid.find(1-grid[c],c)
				if e<0 or e>s.y: e=s.y
				from.append(c)
				to.append(e)
				up.append(from.size()-1)
				c=e
		var a:=above
		for b in range(first,from.size()):
			while a<first and to[a]+N<=from[b]: a+=1
			var k:=a
			while k<first and from[k]+N<to[b]:
				if grid[from[k]]==grid[from[b]]:
					var r:=k
					while up[r]!=r: r=up[r]
					var q:=b
					while up[q]!=q: q=up[q]
					up[r]=q
				k+=1
		above=first
	var home:={}
	for k in from.size():
		var r:=k
		while up[r]!=r:
			up[r]=up[up[r]]
			r=up[r]
		up[k]=r
		if (from[k]%N<3 if grid[from[k]]==0 else (to[k]-1)%N>=N-3): home[r]=true
	var out:=[PackedByteArray(),PackedByteArray()]
	out[0].resize(N*N)
	out[1].resize(N*N)
	var blue:PackedByteArray=out[0]
	var red:PackedByteArray=out[1]
	for k in from.size():
		if not home.has(up[k]): continue
		if grid[from[k]]==0:
			for c in range(from[k],to[k]): blue[c]=1
		else:
			for c in range(from[k],to[k]): red[c]=1
	return [blue,red]

func connected(team,grid=land)->PackedByteArray:
	return _webs(grid)[team]

func network(team)->PackedByteArray:
	if _nets[team]==null: _nets=_webs(land)
	return _nets[team]

func supplied(u,net):
	var c=cell(u.p)
	for t in [c,c-1,c+1,c-N,c+N]:
		if t>=0 and t<N*N and net[t]==1: return true
	return false

## Moves the line for a side whose formation marched along path. foe: where its enemies stand.
func occupy(grid:PackedByteArray,team:int,path:PackedVector2Array,foe:PackedVector2Array)->void:
	var last:=path[-1]
	var box:=Rect2(last,Vector2.ZERO).grow(SPREAD)
	for p in path: box=box.merge(Rect2(p,Vector2.ZERO).grow(SWEEP))
	var near:=PackedVector2Array()
	var wide:=box.grow(SPREAD*1.75)
	for q in foe:
		if wide.has_point(q): near.append(q)
	var x0:=clampi(int((box.position.x-LO)/CELL),0,N-1)
	var x1:=clampi(int((box.end.x-LO)/CELL),0,N-1)
	var y0:=clampi(int((box.position.y-LO)/CELL),0,N-1)
	var y1:=clampi(int((box.end.y-LO)/CELL),0,N-1)
	for y in range(y0,y1+1):
		for x in range(x0,x1+1):
			var c:=y*N+x
			if grid[c]==team: continue
			var p:=Vector2(x+0.5,y+0.5)*CELL+Vector2(LO,LO)
			var way:=INF
			for q in path: way=minf(way,p.distance_squared_to(q))
			way=sqrt(way)
			var rest:=p.distance_to(last)
			if way>SWEEP and rest>SPREAD: continue
			var them:=INF
			for q in near: them=minf(them,p.distance_squared_to(q))
			them=sqrt(them)
			if (way<=SWEEP and (them>HOLD or way<them)) or (rest<=SPREAD and them>rest*1.7): grid[c]=team

## Country that is cut off and holds no troops changes hands. One without a road home cannot be held.
func settle(grid:PackedByteArray)->void:
	var nets:=_webs(grid)
	var blue:PackedByteArray=nets[0]
	var red:PackedByteArray=nets[1]
	var safe:=[PackedVector2Array(),PackedVector2Array()]
	for u in units:
		if u.men>0: safe[u.team].append(u.p)
	var firm:=PackedByteArray()
	firm.resize(N*N)
	var lost:=[]
	for y in N:
		for s in _spans[y]:
			for c in range(s.x,s.y):
				if blue[c]==1 or red[c]==1:
					firm[c]=1
					continue
				var p:=mid(c)
				var keep:=false
				for q in safe[grid[c]]:
					if p.distance_squared_to(q)<2704.0:
						keep=true
						break
				if not keep: lost.append(c)
	while not lost.is_empty():
		var left:=[]
		var won:=[]
		for c in lost:
			var x:int=c%N
			var turned:=false
			for t in [c-1 if x>0 else -1,c+1 if x<N-1 else -1,c-N,c+N]:
				if t>=0 and t<N*N and firm[t]==1 and grid[t]!=grid[c]:
					turned=true
					break
			if turned: won.append(c)
			else: left.append(c)
		if won.is_empty(): break
		for c in won:
			grid[c]=1-grid[c]
			firm[c]=1
		lost=left

# ---------------------------------------------------------------- marching

func pace(i)->float:
	var u=units[i]
	var v:float=MARCH[int(u.arm)]*PACE[u.pose]*lerpf(1.0,0.45 if u.arm else 0.62,clampf((wet-35.0)/50.0,0.0,1.0))
	if sky>=2: v*=0.88
	if night() and u.pose!=FORCED: v*=0.72
	if u.fuel<4.0: v*=0.12 if u.arm else 0.55
	if u.food<10.0: v*=0.8
	if u.rout>hour: v*=1.9
	return v

## Fuel for twelve hours on the march.
func cost(i)->float:
	var u=units[i]
	var n=city(u.p,40.0)
	return (27.0 if u.arm else 9.0)*(1.5 if u.pose==FORCED else 1.0)*(1.0+wet*0.004)-(5.0 if n>=0 and 8 in sites[n] else 0.0)

## What the ground at a square costs formation i to cross, against open ground. Mud spares the roads.
func _toughness(u,c:int)->float:
	return hard[int(u.arm)][c]*(1.0 if land[c]==u.team else 1.15)*(lerpf(1.0,0.72,clampf((wet-35.0)/50.0,0.0,1.0)) if ways[c]==2 else 1.0)

## The squares where the trains of a side run: railways between two cities of its own that are joined to its home.
func tracks(team)->PackedByteArray:
	if _tracks[team]!=null: return _tracks[team]
	var out:=PackedByteArray()
	out.resize(N*N)
	var map:=rails(team)
	var net:=network(team)
	if hour>=halted[team]:
		for e in edges:
			if not map.has(e.a) or not map.has(e.b): continue
			if not Array(e.cells).all(func(c):return net[c]==1): continue
			for c in e.cells:
				for t in [c,c-1,c+1,c-N,c+N]:
					if t>=0 and t<N*N and land[t]==team and ground[t]!=115: out[t]=1
	_tracks[team]=out
	return out

## Whether troops of a side could be on a train at p: on its own railway and well away from the enemy it knows.
func quiet(team,p:Vector2)->bool:
	if _calm[team]==null:  # once an hour, for all who ask
		var out:PackedByteArray=tracks(team).duplicate()
		for j in foes(team):
			var e:Vector2=units[j].p
			var m:=cell(e)
			for y in range(maxi(0,m/N-14),mini(N,m/N+15)):
				for x in range(maxi(0,m%N-14),mini(N,m%N+15)):
					if out[y*N+x]==1 and mid(y*N+x).distance_squared_to(e)<QUIET*QUIET: out[y*N+x]=0
		_calm[team]=out
	return _calm[team][cell(p)]==1

## How many points of a way, from the k-th on, a formation can go by train. Short hops are not worth the loading.
func ride(u,way:PackedVector2Array,k:=0)->int:
	var from:=k
	while k<way.size() and quiet(u.team,way[k]): k+=1
	return k-from if k>from and way[from].distance_to(way[k-1])>75.0 else 0

func _guide(team:int,arm:int)->AStarGrid2D:
	var key=[get_instance_id(),hour/3]
	if _marks[team]==null or _marks[team].key!=key:
		if _marks[team]!=null:
			for c in _marks[team].cells:
				for a in 2: _maps[team][a].set_point_weight_scale(Vector2i(c%N,c/N),hard[a][c]/EASY)
		var cells:={}
		var loud:={}
		for j in foes(team):  # the country round the enemies it knows about is to be avoided
			var e:Vector2=units[j].p
			var m:=cell(e)
			for dy in range(-13,14):
				for dx in range(-13,14):
					var x:=m%N+dx
					var y:=m/N+dy
					if x<0 or y<0 or x>=N or y>=N or ground[y*N+x]==115: continue
					var d:=mid(y*N+x).distance_to(e)
					if d<QUIET: loud[y*N+x]=true
					if d<ZONE: cells[y*N+x]=maxf(cells.get(y*N+x,0.0),7.0 if d<CONTACT else 2.4)
		for c in cells:
			for a in 2: _maps[team][a].set_point_weight_scale(Vector2i(c%N,c/N),hard[a][c]/EASY*cells[c])
		var lines_:=tracks(team)
		for c in N*N:  # and the railways away from them are the quickest way of all
			if lines_[c]==1 and not loud.has(c):
				cells[c]=1.0
				for a in 2: _maps[team][a].set_point_weight_scale(Vector2i(c%N,c/N),minf(1.0+0.4*a,hard[a][c]/EASY))
		_marks[team]={"key":key,"cells":cells}
	return _maps[team][arm]

## The nearest square to p that is not sea.
func ashore(p:Vector2)->Vector2:
	p=p.clamp(Vector2(-14.0,-14.0),Vector2(1184.0,1184.0))
	if ground[cell(p)]!=115: return p
	for r in range(1,14):
		for k in 16:
			var q:=p+Vector2.from_angle(k*TAU/16.0)*r*9.0
			if q.x>-15.0 and q.y>-15.0 and q.x<1185.0 and q.y<1185.0 and ground[cell(q)]!=115: return q
	return p

## The way the staff would send formation i, on roads where it can and round the enemies it knows.
func route(i,want:Vector2,from=null)->PackedVector2Array:
	var u=units[i]
	var here:Vector2=u.p if from==null else from
	want=ashore(want)
	var a:=cell(ashore(here))
	var b:=cell(want)
	var out:=PackedVector2Array()
	for q in _guide(u.team,int(u.arm)).get_id_path(Vector2i(a%N,a/N),Vector2i(b%N,b/N),true): out.append(mid(q.y*N+q.x))
	if out.size()>0: out[0]=here
	if out.size()>1 and out[-1].distance_to(want)<CELL: out[-1]=want
	return _soften(out).slice(1)

func _soften(out:PackedVector2Array)->PackedVector2Array:
	for _k in 2:  # rounds the corners off
		if out.size()<3: break
		var soft:=PackedVector2Array([out[0]])
		for k in range(1,out.size()-1):
			var q:Vector2=(out[k-1]+out[k]*2.0+out[k+1])/4.0
			soft.append(out[k] if wades(soft[-1],q) or wades(q,out[k+1]) else q)
		soft.append(out[-1])
		out=soft
	return out

## Does a straight line clip the sea anywhere? A formation walks all of it, not only from square to square.
static func wades(a:Vector2,b:Vector2)->bool:
	for k in range(1,ceili(a.distance_to(b)/2.0)+1):
		if sea(cell(a.move_toward(b,k*2.0))): return true
	return false

## A way drawn by hand, taken as it is except where it leads through the sea.
func traced(i,line:PackedVector2Array,from=null)->PackedVector2Array:
	var here:Vector2=units[i].p if from==null else from
	var out:=PackedVector2Array()
	for p in line:
		p=ashore(p)
		var last:Vector2=out[-1] if not out.is_empty() else here
		var d:=last.distance_to(p)
		if d<CELL: continue
		if wades(last,p): out.append_array(route(i,p,last))
		else:
			for k in range(1,int(d/CELL)+1): out.append(last.move_toward(p,k*CELL))
			if out[-1]!=p: out.append(p)
	return out

## How many hours formation i needs along a way.
func eta(i,way:PackedVector2Array)->float:
	var u=units[i]
	var sum:=0.0
	var rail:=0.0
	var last:Vector2=u.p
	var left:=0
	for k in way.size():
		if left==0:
			left=ride(u,way,k)
			if left>0 and not (k==0 and u.get("train",0)>=BOARDING): rail+=BOARDING
		if left>0:
			left-=1
			rail+=last.distance_to(way[k])/TRAIN
		else: sum+=last.distance_to(way[k])*_toughness(u,cell(way[k]))
		last=way[k]
	var v:=pace(i)
	if night() and u.pose!=FORCED: v/=0.72
	return rail+sum/maxf(0.1,v*(0.93 if u.pose!=FORCED else 1.0))

## The share of a way that goes by rail, by road and across country, and its length in kilometres.
func means(i,way:PackedVector2Array)->Dictionary:
	var out:={"rail":0.0,"road":0.0,"land":0.0,"wood":0.0}
	var last:Vector2=units[i].p
	var left:=0
	for k in way.size():
		var d:=last.distance_to(way[k])*KM
		var c:=cell(way[k])
		if left==0: left=ride(units[i],way,k)
		if left>0:
			left-=1
			out.rail+=d
		else:
			out["road" if ways[c]==2 else "land"]+=d
			if ground[c]==119 and ways[c]<2: out.wood+=d
		last=way[k]
	return out

## Where a formation will stand when it has carried out its orders.
func dest(k)->Vector2:
	return units[k].route[-1] if units[k].route.size()>0 else units[k].p

func _free(i,p,by=[],team=-1)->bool:
	if team<0: team=units[i].team
	for k in units.size():
		if k!=i and units[k].men>0 and units[k].team==team and k not in by and ((dest(k)-p)/SPACE).length_squared()<1.0: return false
	return true

## The nearest place to p where formation i has room.
func room(i,p:Vector2,by=[])->Vector2:
	for r in range(0,7):
		for k in (1 if r==0 else 6+r*2):
			var q:Vector2=p+Vector2.from_angle(k*TAU/(6+r*2)+0.4)*r*20.0
			if q.x>-10.0 and q.y>-10.0 and q.x<1180.0 and q.y<1180.0 and ground[cell(q)]!=115 and _free(i,q,by): return q
	return ashore(p)

## Orders for one formation or many. want: a place, or an enemy who stands there. line: the way drawn
## by hand, if there is one. more: after what it has been told already. They keep their places in the group.
func order(who:Array,want:Vector2,line:=PackedVector2Array(),more:=false)->int:
	var list=who.filter(func(i):return units[i].men>0 and units[i].rout<=hour)
	if list.is_empty() or result!="": return -1
	var team=units[list[0]].team
	var aim:=-1
	for j in foes(team):
		if units[j].p.distance_to(want)<30.0 and (aim<0 or units[j].p.distance_to(want)<units[aim].p.distance_to(want)): aim=j
	var mean:=Vector2.ZERO
	for i in list: mean+=dest(i) if more else units[i].p
	mean/=list.size()
	var left=list.duplicate()
	for i in list:
		var u=units[i]
		var from:Vector2=dest(i) if more else u.p
		var off:Vector2=(from-mean).limit_length(130.0) if list.size()>1 else Vector2.ZERO
		var old:PackedVector2Array=u.route.duplicate() if more else PackedVector2Array()
		var to:=want
		if aim<0: to=room(i,want+off,left)
		left.erase(i)
		if line.size()>2:
			var own:=PackedVector2Array()
			for p in line: own.append(p+off)
			if aim<0: own[-1]=to
			old.append_array(traced(i,own,from))
		else: old.append_array(route(i,to,from))
		u.route=old
		u.aim=aim
		if aim>=0 and u.pose!=ATTACK: u.pose=ATTACK
		elif u.pose==DEFEND and u.route.size()>0 and not auto[team]: u.pose=ATTACK if aim>=0 else DEFEND
	return aim

func halt(who:Array):
	for i in who:
		if units[i].rout<=hour:
			units[i].route=PackedVector2Array()
			units[i].aim=-1

func set_pose(who:Array,pose:int):
	for i in who:
		var u=units[i]
		if u.men<=0 or u.rout>hour: continue
		u.pose=pose
		if pose==RETREAT and engaged(i): break_off(i)
		elif pose==DEFEND and not engaged(i) and u.aim>=0:
			u.aim=-1
			u.route=PackedVector2Array()

## Out of a fight, and not without loss.
func break_off(i):
	var u=units[i]
	var foe=-1
	for f in _in.get(i,[]): foe=f.a[0] if f.d==i else f.d
	if foe<0: return
	_bleed(i,0.025,1)
	for f in _in.get(i,[]).duplicate():
		if f.d==i: _broken(f)
		else:
			f.a.erase(i)
			if f.a.is_empty(): _drop(f)
	_index()
	if u.men>0 and u.rout<=hour: _run(i,units[foe].p)

func _run(i,from:Vector2)->bool:
	var u=units[i]
	var back:=_retreat(i,from)
	if back.size()<2: return false
	u.route=back.slice(1)
	u.aim=-1
	u.rout=hour+9
	u.pose=DEFEND
	return true

func _march(i):
	var u=units[i]
	if u.men<=0 or u.route.is_empty() or (engaged(i) and u.rout<=hour): return
	if u.aim>=0 and hour%6==i%6:  # the one it was sent against does not stand still
		if units[u.aim].men<=0: u.aim=-1
		elif known(u.aim,u.team) and units[u.aim].p.distance_to(u.route[-1])>24.0: u.route=route(i,units[u.aim].p)
	if u.rout<=hour and ride(u,u.route)>0:
		u["train"]=u.get("train",0)+1
		u.dig=0.0
		if u.train>BOARDING: _travel(u)
		return
	u["train"]=0
	var left:=pace(i)
	var full:=left
	while left>0.02 and u.route.size()>0:
		var next:Vector2=u.route[0]
		var d:float=u.p.distance_to(next)
		if d<0.05:
			u.route=u.route.slice(1)
			continue
		var hard:=_toughness(u,cell(next))
		if u.rout<=hour:
			for f in _near(i):
				if f<ZONE: hard=maxf(hard,1.9)
		var go:=minf(d,left/hard)
		var to:Vector2=u.p.move_toward(next,go)
		var met:=_barrier(i,to)
		if met>=0:
			_meet(i,met)
			break
		u.p=to
		left-=go*hard
	if left<full:
		u.dig=0.0
		u.fuel=maxf(0.0,u.fuel-cost(i)/12.0*(1.0-left/full))
		if u.pose==FORCED: u.morale=maxf(18.0,u.morale-0.75)
		u.trail.append(u.p)
	if u.route.is_empty() and not engaged(i):
		if u.rout>hour: u.rout=0
		if not _free(i,u.p):
			var spot:=room(i,u.p)
			if spot.distance_to(u.p)>4.0 and foes(u.team,true).all(func(e):return units[e].p.distance_to(spot)>CONTACT): u.route=PackedVector2Array([spot])
		if u.route.is_empty() and u.team==side and not auto[side]: tell("arrived","%s has reached its place %s."%[title(i),where(u.p)],0,u.p)

## An hour on the railway: no fuel burnt, nobody tired.
func _travel(u):
	var left:=TRAIN
	while left>0.02 and not u.route.is_empty() and quiet(u.team,u.route[0]):
		var d:float=u.p.distance_to(u.route[0])
		u.p=u.p.move_toward(u.route[0],left)
		if d<=left: u.route=u.route.slice(1)
		left-=minf(d,left)
	u.trail.append(u.p)

## The country round a place, for those who fight there.
func country(p:Vector2)->Dictionary:
	var c:=cell(p)
	var trees:=0.0
	var crops:=0.0
	var n:=0
	var river:=false
	var marsh:=false
	for t in [c,c-1,c+1,c-N,c+N]:
		if t<0 or t>=N*N or ground[t]==115: continue
		var w:=2 if t==c else 1
		trees+=wood[t]*w/9.0
		crops+=field[t]*w/9.0
		n+=w
		river=river or ground[t]==114
		marsh=marsh or ground[t]==109
	var near=city(p,18.0)
	return {"woods":clampf(trees/maxi(1,n),0.0,1.0),"fields":clampf(crops/maxi(1,n),0.0,1.0),"river":river,"marsh":marsh,"hills":ground[c]==104,"town":0 if near<0 else (2 if near in BIG else 1),"city":near,"ground":char(ground[c]),"way":ways[c]}

## The same in words.
func lie(p:Vector2)->String:
	var c:=country(p)
	var what:String=TERRAIN[c.ground]
	if c.town==2: what="Large city"
	elif c.town==1: what="Town"
	elif c.ground==".": what="Open country" if c.woods<0.2 else "Fields and woods"
	return "%s, %d%% wooded, %s"%[what,roundi(c.woods*100.0),WAYS[c.way]]

func where(p):
	var s=place(p)
	return ("at " if not s.contains(" of ") else "")+s

func _near(i)->Array:
	var out:=[]
	for e in units:
		if e.team!=units[i].team and e.men>0:
			var d:float=e.p.distance_to(units[i].p)
			if d<ZONE: out.append(d)
	return out

## The enemy who bars the way to a place, or -1.
func _barrier(i,to:Vector2)->int:
	var u=units[i]
	var best:=-1
	var near:=CONTACT
	for j in units.size():
		var e=units[j]
		if e.team==u.team or e.men<=0: continue
		var d:float=e.p.distance_to(to)
		if d<near and d<e.p.distance_to(u.p)-0.001:
			near=d
			best=j
	return best

func _meet(i,j):
	var u=units[i]
	var new=not known(j,u.team)
	if new and u.team==side: tell("contact","%s has run into %s %s."%[title(i),title(j),where(units[j].p)],-1,u.p)
	if u.rout>hour or units[j].rout>hour or hour<u.wait: return
	if u.aim==j or u.pose==ATTACK:
		if auto[u.team] and u.aim!=j and _promise([i],j)<0.95:
			u.route=PackedVector2Array()
			return
		if can_attack(i,j):
			attack(i,j)
			return
	elif u.route.size()>0:
		u.route=PackedVector2Array()
		if u.team==side and not auto[side] and not new: tell("contact","%s has halted in front of %s."%[title(i),title(j)],0,u.p)

# ---------------------------------------------------------------- fighting

func _index():
	_in={}
	for f in fights:
		for i in f.a+[f.d]:
			if not _in.has(i): _in[i]=[]
			_in[i].append(f)

func engaged(i)->bool:
	return _in.has(i)

## The fight formation i is in, or null.
func fight_of(i):
	return _in[i][0] if _in.has(i) else null

func can_attack(i,j):
	var u=units[i]
	return result=="" and u.men>0 and units[j].men>0 and u.team!=units[j].team and u.ammo>=6.0 and hour>=u.wait and u.rout<=hour and units[j].rout<=hour and u.p.distance_to(units[j].p)<=REACH+4.0

func attack(i,j):
	for f in fights:
		if f.d==j:
			if i not in f.a:
				f.a.append(i)
				_index()
			return
		if f.d==i and j in f.a: return  # they are at it already
	fights.append({"d":j,"a":[i],"tilt":0.0,"since":hour,"led":-99,"dead":[0,0],"lost":[0,0]})
	units[i].aim=j
	_index()
	if side in [units[i].team,units[j].team]:
		tell("fight",("%s attacks %s %s." if units[i].team==side else "%s is attacking %s %s.")%[title(i),title(j),where(units[j].p)],0 if units[i].team==side else -1,units[j].p)

func _worth(u)->float:
	var sum:float=u.men/100.0
	for k in u.kinds: sum+=u.kinds[k]*TANK.get(k,0.4)
	return sum

## What the strength of one side of a fight is made of: [[words, points], ...]. The sum is its strength.
## who: the formations on that side, against: the other side's, defends: whether they are the ones attacked.
func factors(who:Array,against:Array,defends:bool)->Array:
	var lead:int=who[0]
	for i in who:
		if _worth(units[i])>_worth(units[lead]): lead=i
	var u=units[lead]
	var spot:Vector2=units[who[0]].p if defends else units[against[0]].p
	var base:=_worth(u)
	var out:=[["Men and tanks",base]]
	var lie_:=country(units[against[0]].p if not defends else u.p)
	var steel:float=base-u.men/100.0
	if steel>4.0 and (lie_.town>0 or lie_.woods>0.45): out.append(["Tanks in the streets" if lie_.town>0 else "Tanks among the trees",-steel*(0.45 if defends else 0.6)*(1.0 if lie_.town!=1 else 0.6)])
	var more:=0.0
	for i in who:
		if i!=lead: more+=_worth(units[i])*0.6
	if more>0.0: out.append(["Others who attack with it",more])
	var allies:=0
	for k in units.size():
		if units[k].men>0 and units[k].team==u.team and k not in who and units[k].rout<=hour and units[k].p.distance_to(spot)<SUPPORT: allies+=1
	if allies>0: out.append(["Neighbours in support",8.0*mini(allies,3)])
	if not defends:
		for a in who:
			for b in who:
				if b>a and absf((units[a].p-spot).angle_to(units[b].p-spot))>1.75:
					out.append(["From two sides",(base+more)*0.18])
					break
			if out[-1][0]=="From two sides": break
	else:
		var n=city(u.p,28.0)
		if n>=0 and 7 in sites[n]: out.append(["Fort",15.0])
	if flying(u.team):
		for n in 64:
			if 5 in sites[n] and _held[n]==u.team and points[n].distance_to(spot)<200.0:
				out.append(["Aircraft",7.0])
				break
	var sum:=0.0
	for e in out: sum+=e[1]
	out.append(["Experience",sum*(u.xp-40.0)*0.004])
	var tired:float=(0.3+u.morale*0.007)*(0.5+u.ammo*0.005)
	if tired<0.985: out.append(["Morale and ammunition",sum*(tired-1.0)])
	sum*=tired
	if u.pose==FORCED: out.append(["Caught on the march",-sum*0.25])
	if defends:
		if u.dig>4.0: out.append(["Dug in",sum*u.dig*0.0028])
		var ch:=char(ground[cell(u.p)])
		if lie_.town>0: out.append(["Street fighting" if lie_.town==2 else "In the town",sum*(0.24 if lie_.town==2 else 0.12)])
		elif SHELTER.has(ch): out.append(["In the "+SHELTER[ch],sum*0.15])
		elif _river(units[against[0]].p,u.p): out.append(["Behind a river",sum*0.15])
	elif wet>60.0: out.append(["Mud",-sum*0.12])
	if not supplied(u,network(u.team)): out.append(["Cut off",-sum*0.22])
	return out

func _river(a:Vector2,b:Vector2)->bool:
	for k in range(1,12):
		if ground[cell(a.lerp(b,k/12.0))]==114: return true
	return false

static func total(list:Array)->float:
	var sum:=0.0
	for e in list: sum+=e[1]
	return maxf(1.0,sum)

## The strength of the attackers and of the one attacked, when they meet.
func odds(who:Array,j:int)->Array:
	return [roundi(total(factors(who,[j],false))),roundi(total(factors([j],who,true)))]

func _promise(who:Array,j:int)->float:
	var o=odds(who,j)
	return o[0]/float(o[1])

## Takes a share of its men and tanks off a formation. Returns [men, tanks].
func _bleed(i,share:float,_by:int)->Array:
	var u=units[i]
	var men:int=mini(u.men,int(u.men*share)+(1 if rng.randf()<fmod(u.men*share,1.0) else 0))
	u.men-=men
	u.fell+=men
	var tanks:int=int(u.tanks*share*1.15)+(1 if rng.randf()<fmod(u.tanks*share*1.15,1.0) else 0)
	for _k in tanks: _wreck(u)
	return [men,mini(tanks,u.tanks+tanks)]

## One tank less, of a kind it has.
func _wreck(u,kind=""):
	if u.kinds.get(kind,0)<=0:
		var pick:=rng.randi_range(1,maxi(1,u.tanks))
		for k in u.kinds:
			pick-=u.kinds[k]
			if pick<=0 and u.kinds[k]>0:
				kind=k
				break
	if u.kinds.get(kind,0)>0: u.kinds[kind]-=1
	_count(u)

func _hour_of(f):
	var d=units[f.d]
	f.a=f.a.filter(func(i):return units[i].men>0 and units[i].ammo>=1.0 and units[i].morale>14.0 and units[i].p.distance_to(d.p)<=REACH+8.0)
	if f.a.is_empty() or d.men<=0:
		_drop(f)
		return
	var o=odds(f.a,f.d)
	var share:float=o[0]/float(o[0]+o[1])
	f["odds"]=o
	f.tilt+=(share-0.5)*TEMPO*(0.6 if night() else 1.0)+rng.randf_range(-1.6,1.6)
	for i in f.a+[f.d]:
		var u=units[i]
		var against:float=o[0]/float(o[1]) if i==f.d else o[1]/float(o[0])
		var hurt=_bleed(i,BLOOD*clampf(pow(against,0.8),0.35,2.6)/(1.0 if i==f.d else sqrt(f.a.size())),0)
		f.dead[u.team]+=hurt[0]
		f.lost[u.team]+=hurt[1]
		u.ammo=maxf(0.0,u.ammo-2.0)
		u.morale=clampf(u.morale-0.5*clampf(against,0.4,2.0),0.0,100.0)
		u.xp=minf(95.0,u.xp+0.22)
	if d.morale<10.0: f.tilt=100.0
	if f.tilt>=100.0: _broken(f)
	elif f.tilt<=-100.0 or hour-f.since>60: _beaten_off(f)

func _drop(f):
	fights.erase(f)
	for i in f.a:
		if units[i].aim==f.d: units[i].aim=-1
	_index()

## The attack has failed.
func _beaten_off(f):
	var d=units[f.d]
	for i in f.a:
		var u=units[i]
		if f.tilt<=-100.0:
			var hurt=_bleed(i,0.02,0)
			f.dead[u.team]+=hurt[0]
			f.lost[u.team]+=hurt[1]
			u.morale=maxf(0.0,u.morale-9.0)
			u.lost+=1
		u.wait=hour+14
		u.route=PackedVector2Array()
	d.won+=1
	d.morale=minf(100.0,d.morale+5.0)
	_report(f,"held")
	_drop(f)

## The one attacked can hold no longer.
func _broken(f):
	var j:int=f.d
	var d=units[j]
	var a=units[f.a[0]]
	var end:="taken"
	if d.get("hold",false) and d.men>3600 and d.morale>22.0:  # dug in: it has to be worn down
		var hurt=_bleed(j,0.11,0)
		f.dead[d.team]+=hurt[0]
		d.morale=maxf(0.0,d.morale-11.0)
		f.tilt=25.0
		f.since=hour
		_report(f,"besieged")
		return
	var hurt=_bleed(j,0.045,0)
	f.dead[d.team]+=hurt[0]
	f.lost[d.team]+=hurt[1]
	d.morale=maxf(0.0,d.morale-12.0)
	d.dig=0.0
	d.lost+=1
	if d.men<1200 or not _run(j,a.p):  # nowhere to go
		var taken:int=int(d.men*(0.4 if d.men>=2600 else 1.0))
		f.dead[d.team]+=taken
		d.men-=taken
		if d.men>0:
			f.tilt=45.0
			d.morale=maxf(0.0,d.morale-8.0)
			_report(f,"surrounded")
			return
		d.kinds={}
		_count(d)
		end="destroyed"
	d.erase("hold")
	for i in f.a:
		units[i].won+=1
		units[i].morale=minf(100.0,units[i].morale+5.0)
		units[i].xp=minf(95.0,units[i].xp+1.5)
	_report(f,end)
	_drop(f)
	for i in f.a:
		if units[i].aim==j: units[i].aim=-1
	for g in fights.duplicate():  # it was itself attacking somebody
		if j in g.a:
			g.a.erase(j)
			if g.a.is_empty(): _drop(g)
	_index()

func _report(f,end):
	var ours=units[f.a[0]].team==side
	var d=units[f.d]
	var good=ours!=(end=="held")
	var how={"held":["The attack on %s has failed","%s has beaten the attack off"],"taken":["%s is falling back","%s is driven back"],"besieged":["The garrison %s holds on","The garrison %s holds on"],"surrounded":["%s is surrounded and giving up men","%s is surrounded and losing men"],"destroyed":["%s has ceased to exist","%s has ceased to exist"]}[end][0 if ours else 1]
	if end=="besieged": good=not ours
	tell("won" if good else "lost","%s. We lost %d men, the enemy %d."%[how%(title(f.d) if end!="besieged" else place(d.p)),f.dead[side],f.dead[1-side]],1 if good else -1,d.p)

## The share of a formation that a battle fought in 3D costs it. fallen: the share of its men there
## who fell. The loser gives up ground in a hurry and never gets off lightly.
static func toll(fallen:float,won:bool,lost:bool)->float:
	return (0.0 if won else (0.022 if lost else 0.01))+clampf(fallen,0.0,1.0)*0.06

func can_lead(f)->bool:
	return result=="" and hour-f.led>=6

## A battle of this fight was fought in 3D. i: who fought it for its attackers. share: [side]: the share of
## its men there who fell. wrecks: [side]: the kinds of the tanks it lost there. survivors: persistent veteran crews/squads!
func led(f,i:int,winner:int,share:Array,wrecks:Array,survivors:Array=[[],[]]):
	f.led=hour
	for k in [i,f.d]:
		var u=units[k]
		var t=u.team
		var men:int=roundi(u.men*toll(share[t],winner==t,winner==1-t))
		u.men=maxi(1,u.men-men)
		u.fell+=men
		f.dead[t]+=men
		for kind in wrecks[t]:  # a tank on the field stands for a company
			for _n in 4:
				if u.tanks>0:
					_wreck(u,kind)
					f.lost[t]+=1
		u.xp=minf(95.0,u.xp+(5.0 if winner==t else 3.0))
		u.morale=clampf(u.morale+(5.0 if winner==t else (-8.0 if winner==1-t else 0.0)),0.0,100.0)
		# Grand Campaign 2.0: persist surviving veteran tank crews, squad leaders, kills & stars between battles!
		if survivors.size() > t and survivors[t] is Array and not (survivors[t] as Array).is_empty():
			var kept: Array = []
			for sv in (survivors[t] as Array):
				if sv is Dictionary:
					var rec: Dictionary = sv.duplicate(true)
					rec["battles"] = int(rec.get("battles", 0)) + 1
					kept.append(rec)
			kept.sort_custom(func(a, b): return int(a.get("kills", 0)) > int(b.get("kills", 0)))
			u["company_veterans"] = kept.slice(0, 8)
	if winner<0: return
	f.tilt+=70.0 if winner==units[i].team else -70.0
	if f.tilt>=100.0: _broken(f)
	elif f.tilt<=-100.0: _beaten_off(f)
	check()

## Who stands for a formation in a battle in 3D: what it really has, in the shop's own terms (including Wave 1-4 attachments!).
func platoon(i)->Dictionary:
	var u=units[i]
	var out:={"rifle":2 if u.men>3000 else 1,"mg":2 if u.gear=="guns" else 1}
	if u.gear=="guns" and u.men>3000: out["mortar"]=1
	if u.gear=="atr": out["atr"]=2
	if u.men>2200: out["medics"]=1
	if u.xp>=62.0 and u.men>3000: out["assault"]=1
	for att_id in u.get("attachments", []):
		var ak: String = str(att_id)
		out[ak] = int(out.get(ak, 0)) + 1
	var park:Dictionary=u.kinds.duplicate()
	for _k in clampi(ceili(u.tanks/34.0),0,3):
		var best:=""
		for k in park:
			if park[k]>0 and (best=="" or park[k]*TANK[k]>park[best]*TANK[best]): best=k
		if best=="": break
		out[best]=int(out.get(best,0))+1
		park[best]-=34
	return out


## Grand Campaign 2.0 Company Management: repair vehicles & restore full ammo/fuel/morale at supply depot.
func repair_company(i: int) -> bool:
	if i < 0 or i >= units.size() or engaged(i):
		return false
	var u = units[i]
	if depot(i) < 0:
		note = "Move near a supplied depot to repair and refit."
		return false
	if hour < int(u.get("mended", 0)):
		note = "The workshops are still busy with it: again in %d hours." % (int(u.mended) - hour)
		return false
	var short: int = u.full_tanks - u.tanks if u.tanks > 0 else 0
	if short <= 0 and minf(minf(u.ammo, u.fuel), u.food) >= 99.0 and u.morale >= 99.0:
		note = "%s lacks nothing." % title(i)
		return false
	if not pay([1, 1, 0, 0, 1], u.team):
		note = "Need 1 steel, 1 oil, 1 industry to refit the company."
		return false
	u.ammo = 100.0
	u.fuel = 100.0
	u.food = 100.0
	u.morale = minf(100.0, float(u.morale) + 12.0)
	var back := mini(4, short)
	if back > 0:  # wrecks towed in: of the kind it has most of
		var most: String = u.kinds.keys()[0]
		for k in u.kinds:
			if u.kinds[k] > u.kinds[most]:
				most = k
		u.kinds[most] += back
		_count(u)
	u["mended"] = hour + 12
	for v in u.get("company_veterans", []):
		if v is Dictionary:
			v["hull_pct"] = 100
	note = "%s refitted: ammunition, fuel and food full%s." % [title(i), ", %d tanks repaired" % back if back > 0 else ""]
	return true


## Grand Campaign 2.0 Company Management: decorate surviving veterans (+XP, +morale, boost star tier).
func promote_company(i: int) -> bool:
	if i < 0 or i >= units.size() or engaged(i):
		return false
	var u = units[i]
	if not pay([0, 0, 1, 1, 0], u.team):
		note = "Need 1 food and 1 manpower reserve to decorate and rotate veterans."
		return false
	u.xp = minf(95.0, float(u.xp) + 6.0)
	u.morale = minf(100.0, float(u.morale) + 14.0)
	var vets: Array = u.get("company_veterans", [])
	if vets.is_empty():
		var leader_nm := ("Fw. " if u.team == 0 else "Sgt. ") + str(u.cmd)
		vets.append({"kind": "infantry", "name": leader_nm, "kills": 3, "vet": 1, "battles": 1, "hull_pct": 100})
		u["company_veterans"] = vets
	else:
		for v in vets:
			if v is Dictionary:
				v["vet"] = mini(3, int(v.get("vet", 0)) + 1)
				v["kills"] = maxi(int(v.get("kills", 0)), int(v["vet"]) * 2)
				break
	note = "Veterans of %s decorated (+XP, +Morale)." % title(i)
	return true


## Grand Campaign 2.0 Company Management: attach Wave 1-4 specialty support (AT gun, SPAA, Rocket Arty, Flamethrower).
const COMPANY_ATTACHMENTS_1941 := {
	0: [
		{"id": "pak36", "label": "+ PaK 36 AT", "cost": [1, 0, 0, 1, 1]},
		{"id": "sdkfz7_1", "label": "+ Sd.Kfz. 7/1 AA", "cost": [2, 1, 0, 1, 1]},
		{"id": "sdkfz251_2", "label": "+ 251/2 Mortar", "cost": [2, 1, 0, 1, 1]},
		{"id": "sdkfz222", "label": "+ Sd.Kfz. 222", "cost": [1, 1, 0, 1, 1]},
	],
	1: [
		{"id": "m45_at", "label": "+ 45 mm AT", "cost": [1, 0, 0, 1, 1]},
		{"id": "gaz_aaa_4m", "label": "+ GAZ-AAA AA", "cost": [1, 1, 0, 1, 1]},
		{"id": "bm13_katyusha", "label": "+ Katyusha", "cost": [3, 1, 0, 1, 2]},
		{"id": "kv2", "label": "+ KV-2", "cost": [4, 2, 0, 1, 2]},
	],
}
const COMPANY_ATTACHMENTS := {
	0: [
		{"id": "pak40", "label": "+ PaK 40 AT", "cost": [2, 0, 0, 1, 1]},
		{"id": "sdkfz7_1", "label": "+ Sd.Kfz. 7/1 AA", "cost": [2, 1, 0, 1, 1]},
		{"id": "panzerwerfer", "label": "+ Panzerwerfer", "cost": [3, 1, 0, 1, 2]},
		{"id": "sdkfz251_16", "label": "+ 251/16 Flamm", "cost": [2, 1, 0, 1, 1]},
	],
	1: [
		{"id": "zis3", "label": "+ ZiS-3 AT", "cost": [2, 0, 0, 1, 1]},
		{"id": "gaz_aaa_4m", "label": "+ GAZ-AAA AA", "cost": [1, 1, 0, 1, 1]},
		{"id": "bm13_katyusha", "label": "+ Katyusha", "cost": [3, 1, 0, 1, 2]},
		{"id": "ot34", "label": "+ OT-34 Flamm", "cost": [3, 1, 0, 1, 2]},
	],
}


## What a side can attach in the year of this campaign.
func support_for(team: int) -> Array:
	var all: Array = (COMPANY_ATTACHMENTS_1941 if scenario == 0 else COMPANY_ATTACHMENTS).get(team, [])
	if scenario == 0 and hour < 22 * 24:  # the first salvo of the Katyusha: Orsha, 14 July 1941
		return all.filter(func(e): return e["id"] != "bm13_katyusha")
	return all


## Attachments destroyed in a battle in 3D are gone; the company's own tanks do not pay for them.
func lose_support(i: int, ids: Array) -> void:
	var atts: Array = units[i].get("attachments", [])
	for id in ids:
		atts.erase(id)


func attach_support(i: int, slot_idx: int) -> bool:
	if i < 0 or i >= units.size() or engaged(i):
		return false
	var u = units[i]
	if depot(i) < 0:
		note = "Move near a depot to attach specialty support."
		return false
	var opts: Array = support_for(u.team)
	if slot_idx < 0 or slot_idx >= opts.size():
		return false
	var atts: Array = u.get("attachments", [])
	if atts.size() >= 3:
		note = "Company already holds maximum 3 specialty attachments."
		return false
	var spec: Dictionary = opts[slot_idx]
	if not pay(spec["cost"], u.team):
		note = "Insufficient campaign stocks for %s." % str(spec["label"])
		return false
	atts.append(str(spec["id"]))
	u["attachments"] = atts
	note = "Attached %s to %s (with it in battle until lost)." % [str(spec["label"]).trim_prefix("+ "), title(i)]
	return true

## The way back for a beaten formation: away from the enemy, over its own ground.
func _retreat(j,from:Vector2)->PackedVector2Array:
	var u=units[j]
	var away:float=(u.p-from).angle()
	var home:=Vector2(-1,0) if u.team==0 else Vector2(1,0)
	var best:=Vector2.INF
	var score:=-INF
	for step_ in range(-7,8):
		for far in [96.0,78.0,60.0]:
			var p:Vector2=u.p+Vector2.from_angle(away+step_*0.2)*far
			if p.x<-8.0 or p.y<-8.0 or p.x>1178.0 or p.y>1178.0: continue
			if wades(u.p,p) or land[cell(p)]!=u.team or not _free(j,p): continue
			if foes(u.team,true).any(func(e):return units[e].p.distance_to(p)<CONTACT+4.0): continue
			var v:float=(p-u.p).dot(home)*0.7+far*0.3-absf(step_)*2.0
			if v>score:
				score=v
				best=p
	var out:=PackedVector2Array([u.p])
	if best!=Vector2.INF:
		for k in range(1,9): out.append(u.p.lerp(best,k/8.0))
	return out

# ---------------------------------------------------------------- railways, depots and stores

func base(n,team)->bool:
	return n%8==(0 if team==0 else 7) and _held[n]==team

## The railways a side can use: {city: [the city before it, the edge]} from its home cities outwards.
func rails(team)->Dictionary:
	if _rail[team]!=null: return _rail[team]
	var net:=network(team)
	var open:={}
	for k in edges.size():
		var e=edges[k]
		if _held[e.a]!=team or _held[e.b]!=team or blocked.get(e.a,0)>hour or blocked.get(e.b,0)>hour: continue
		var ok:=true
		for c in e.cells:
			if net[c]==0:
				ok=false
				break
		if not ok: continue
		for pair in [[e.a,e.b],[e.b,e.a]]:
			if not open.has(pair[0]): open[pair[0]]=[]
			open[pair[0]].append([pair[1],k])
	var far:={}
	var out:={}
	for n in 64:
		if base(n,team):
			far[n]=0.0
			out[n]=[-1,-1]
	var queue:=far.keys()
	while not queue.is_empty():
		var best=queue[0]
		for n in queue:
			if far[n]<far[best]: best=n
		queue.erase(best)
		for o in open.get(best,[]):
			var d:float=far[best]+edges[o[1]].far
			if d<far.get(o[0],INF):
				far[o[0]]=d
				out[o[0]]=[best,o[1]]
				if o[0] not in queue: queue.append(o[0])
	_rail[team]=out
	return out

## From its home city to city n, by rail.
func line_to(team,n)->Array:
	var map:=rails(team)
	var out:=[]
	while n>=0 and map.has(n):
		out.push_front(n)
		n=map[n][0]
	return out

static func edge(a:int,b:int)->Dictionary:
	for e in edges:
		if (e.a==a and e.b==b) or (e.a==b and e.b==a): return e
	return {}

func _dispatch(team):
	if hour<halted[team]: return
	var running:=0
	var due:={}
	for t in trains:
		if t.team==team:
			running+=1
			due[t.path[-1]]=due.get(t.path[-1],0.0)+t.load
	if running>=9: return
	for k in 3:
		if stock[team][k]<2: return
	var best:=-1
	var want:=0.0
	var map:=rails(team)
	for n in 64:
		if 0 not in sites[n] or _held[n]!=team or base(n,team) or not map.has(n): continue
		var gap:float=1.0-(store[n]+due.get(n,0.0))/FULL
		if gap<0.2: continue
		for u in units:
			if u.team==team and u.men>0 and u.p.distance_to(points[n])<CARTS*0.7: gap+=0.12
		if gap>want:
			want=gap
			best=n
	if best<0: return
	for k in 3: stock[team][k]-=2
	trains.append({"id":hour*2+team,"team":team,"path":line_to(team,best),"k":0,"at":0.0,"load":LOAD})

## Where a train is.
func train_at(t)->Vector2:
	if t.k>=t.path.size()-1: return points[t.path[-1]]
	var e:=edge(t.path[t.k],t.path[t.k+1])
	var f:float=clampf(t.at/e.far,0.0,1.0)
	if e.a!=t.path[t.k]: f=1.0-f
	var k:float=f*(e.line.size()-1)
	var i:=mini(int(k),e.line.size()-2)
	return e.line[i].lerp(e.line[i+1],k-i)

func _roll():
	for t in trains.duplicate():
		if hour<halted[t.team] or blocked.get(t.path[t.k],0)>hour: continue
		if t.k<t.path.size()-1:
			t.at+=20.0*(1.6 if 1 in sites[t.path[t.k]] or 1 in sites[t.path[t.k+1]] else 1.0)
			var e:=edge(t.path[t.k],t.path[t.k+1])
			if t.at>=e.far:
				t.at=0.0
				t.k+=1
		var p:=train_at(t)
		if ground[cell(p)]!=115 and land[cell(p)]!=t.team:
			trains.erase(t)
			tell("supply","A supply train of ours was lost %s."%where(p) if t.team==side else "Our troops have taken a supply train %s."%where(p),-1 if t.team==side else 1,p)
			var k=2 if t.team==side else 0
			stock[1-t.team][k]=mini(99,stock[1-t.team][k]+2)
		elif t.k>=t.path.size()-1:
			trains.erase(t)
			store[t.path[-1]]=minf(FULL,store[t.path[-1]]+t.load)

## The depot formation u is fed from: [city, distance], or [] if none is near enough.
func depot_of(u)->Array:
	var best:=[]
	for n in 64:
		if 0 not in sites[n] or _held[n]!=u.team or (store[n]<4.0 and not base(n,u.team)): continue
		var d:float=points[n].distance_to(u.p)
		if d<CARTS*(1.5 if 2 in sites[n] else 1.0)*lerpf(1.0,0.65,clampf((wet-35.0)/50.0,0.0,1.0)) and (best.is_empty() or d<best[1]): best=[n,d]
	return best

func _feed(i):  # every three hours
	var u=units[i]
	if u.men<=0: return
	u.food=maxf(0.0,u.food-2.4)
	var still:bool=u.route.is_empty() and not engaged(i)
	if supplied(u,network(u.team)):
		var from=depot_of(u)
		var rate:=0.6
		if not from.is_empty(): rate=lerpf(8.0,1.4,clampf(from[1]/CARTS,0.0,1.0))
		for key in ["ammo","fuel","food"]:
			var add:float=minf(100.0-u[key],rate if key!="food" else rate*0.7)
			if not from.is_empty() and not base(from[0],u.team):
				add=minf(add,store[from[0]])
				store[from[0]]-=add*0.62
			u[key]+=add
		var n=city(u.p,75.0)
		if still: u.morale=minf(100.0,u.morale+(2.6 if n>=0 and _held[n]==u.team and 6 in sites[n] else 0.9))
	else:
		u.morale=maxf(0.0,u.morale-(1.0 if stands[u.team] else 1.9))
		u.fuel=maxf(0.0,u.fuel-1.0)
		u.ammo=maxf(0.0,u.ammo-1.2)
		if hour%24<3 and u.team==side: tell("supply","%s is cut off."%title(i),-1,u.p)
	if u.food<=0.0: u.morale=maxf(0.0,u.morale-2.4)
	if still: u.dig=minf(100.0 if u.pose==DEFEND else 40.0,u.dig+(6.0 if u.pose==DEFEND else 3.0))

func _income(team):
	var net:=network(team)
	var income=[5.0,3.0,4.0,3.0,2.0]
	for n in 64:
		if net[cell(points[n])]==0: continue
		if 3 in sites[n]:
			income[0]+=1.0
			income[4]+=0.6
		if 4 in sites[n]: income[3]+=2.0
		if 0 in sites[n] and (base(n,team) or 3 in sites[n]):
			income[1]+=0.8
			income[2]+=0.8
	for k in 5: stock[team][k]=mini(99,stock[team][k]+roundi(income[k]))

func pay(price,team=side):
	for k in 5:
		if stock[team][k]<price[k]:
			note="Insufficient resources."
			return false
	for k in 5: stock[team][k]-=price[k]
	return true

func build(n,k,team=side):
	if result!="" or held(n)!=team or k in sites[n]: return
	if pay(COST[k],team):
		sites[n].append(k)
		_rail=[null,null]
		_tracks=[null,null]
		_calm=[null,null]
		if team==side: note=PROJECTS[k]+" completed in "+NAMES[n]

func can_raise(n,k,team=side)->bool:
	return result=="" and held(n)==team and (3 if NEW[k].has("park") else 4) in sites[n] and network(team)[cell(points[n])]==1

## Begins to raise a division in city n.
func raise(n,k,team=side):
	if not can_raise(n,k,team) or not pay(NEW[k].cost,team): return false
	forming.append({"team":team,"city":n,"kind":k,"due":hour+NEW[k].days*24})
	if team==side: note="%s is being raised in %s."%[NEW[k].name,NAMES[n]]
	return true

func _arrive(team,n,k):
	if held(n)!=team or network(team)[cell(points[n])]==0:  # the city is gone: the nearest one that is not
		var best=-1
		for c in 64:
			if held(c)==team and network(team)[cell(points[c])]==1 and (best<0 or points[c].distance_to(points[n])<points[best].distance_to(points[n])): best=c
		if best<0: return
		n=best
	var new=NEW[k]
	var i=_muster(team,points[n],new.men,new.park[scenario][team] if new.has("park") else {},1+n/16,new.gear,18.0)
	units[i].p=room(i,points[n])
	units[i].was=units[i].p
	_seen=[null,null]
	_calm=[null,null]
	if team==side: tell("raised","%s stands ready %s."%[title(i),where(units[i].p)],1,units[i].p)
	return i

## The city a formation can be reinforced from, or -1.
func depot(i):
	var u=units[i]
	var n=city(u.p,60.0)
	return n if n>=0 and held(n)==u.team and (4 in sites[n] or 3 in sites[n]) and supplied(u,network(u.team)) else -1

func reinforce(i):
	var u=units[i]
	var n=depot(i)
	if result!="" or n<0 or engaged(i): return false
	if hour<u.rest:
		note="The last draft is still finding its feet: another one in %d hours."%(u.rest-hour)
		return false
	if not pay([3,1,1,3,2],u.team): return false
	var men=u.men
	u.men=mini(u.full,u.men+900) if u.men<u.full else u.men
	if 3 in sites[n] and u.kinds.size()>0 and u.tanks<u.full_tanks:
		var best=u.kinds.keys()[0]
		for k in u.kinds:
			if TANK[k]>TANK[best]: best=k
		u.kinds[best]+=mini(8,u.full_tanks-u.tanks)
		_count(u)
	u.xp=lerpf(12.0,u.xp,men/float(maxi(1,u.men)))  # the new men have seen nothing yet
	u.rest=hour+12
	if u.team==side: note="Reinforcements delivered to "+title(i)
	return true

## Aircraft over a place for the next ten hours.
func can_scout(p,team=side)->bool:
	return flying(team) and stock[team][1]>=2 and range(64).any(func(n):return 5 in sites[n] and held(n)==team and points[n].distance_to(p)<480.0)

func scout(p,team=side):
	if not can_scout(p,team): return false
	stock[team][1]-=2
	scouts.append({"team":team,"p":p,"until":hour+10})
	_seen[team]=null
	_calm[team]=null
	return true

## Half of a formation goes its own way, beside the other half.
func split(i):
	var u=units[i]
	if result!="" or u.rank>=3 or u.men<600 or engaged(i): return -1
	var spot:=Vector2.INF
	for k in 16:
		var p:Vector2=u.p+Vector2.from_angle(PI/2+k*PI/8*(1 if k%2 else -1))*(SPACE*1.08)
		if ground[cell(p)]!=115 and land[cell(p)]==u.team and _free(i,p) and not foes(u.team,true).any(func(e):return units[e].p.distance_to(p)<CONTACT):
			spot=p
			break
	if spot==Vector2.INF:
		note="There is no room for it here."
		return -1
	var v=u.duplicate(true)
	v.erase("hold")
	v.id=units.size()+1
	v.p=spot
	v.rank+=1
	v.men=u.men/2
	u.men-=v.men
	for k in u.kinds:
		v.kinds[k]=u.kinds[k]/2
		u.kinds[k]-=v.kinds[k]
	for w in [u,v]:
		w.full=maxi(w.men,w.full/2)
		w.full_tanks/=2
		_count(w)
	v.route=PackedVector2Array()
	for key in ["attachments","company_veterans"]:  # each goes with one half, never with both
		var every:Array=u.get(key,[])
		if every.is_empty(): continue
		u[key]=[]
		v[key]=[]
		for k in every.size(): (v if k%2 else u)[key].append(every[k])
	units.append(v)
	_seen=[null,null]
	_calm=[null,null]
	note="Detached "+title(units.size()-1)
	return units.size()-1

## Whether i can be taken in by j.
func can_merge(i,j):
	return i!=j and result=="" and units[i].men>0 and units[j].men>0 and units[i].team==units[j].team and not engaged(i) and not engaged(j) and units[i].p.distance_to(units[j].p)<95.0

func merge(i,j):
	if not can_merge(i,j): return
	var u=units[i]
	var v=units[j]
	var all=float(u.men+v.men)
	for key in ["ammo","food","fuel","morale","xp"]: v[key]=(u[key]*u.men+v[key]*v.men)/all
	v.men+=u.men
	v.full+=u.full
	v.full_tanks+=u.full_tanks
	for k in u.kinds: v.kinds[k]=int(v.kinds.get(k,0))+u.kinds[k]
	_count(v)
	for key in ["attachments","company_veterans"]:
		if not u.get(key,[]).is_empty(): v[key]=v.get(key,[])+u[key]
	v.rank=maxi(0,mini(v.rank,u.rank)-1)
	v.won+=u.won
	v.lost+=u.lost
	v.fell+=u.fell
	u.men=0
	u.kinds={}
	u.route=PackedVector2Array()
	_count(u)
	note="Combined as "+title(j)

func title(i):
	var u=units[i]
	return "%02d %s %s"%[u.id,"Armoured" if u.arm else "Rifle",["Army","Div.","Regt.","Bn."][u.rank]]

func grade(i):
	var x=units[i].xp
	return "Raw" if x<22.0 else ("Green" if x<38.0 else ("Trained" if x<52.0 else ("Seasoned" if x<66.0 else ("Veteran" if x<82.0 else "Elite"))))

# ---------------------------------------------------------------- the clock

func tell(kind,text,good,p=null):
	news.append({"h":hour,"kind":kind,"text":text.left(1).to_upper()+text.substr(1),"good":good,"p":p})
	if news.size()>60: news=news.slice(-60)

## One hour goes by.
func step():
	if result!="": return
	hour+=1
	_seen=[null,null]
	_calm=[null,null]
	scouts=scouts.filter(func(s):return s.until>hour)
	for u in units: u.was=u.p
	_weather()
	_history()
	_roll()
	for i in units.size(): _march(i)
	for f in fights.duplicate():
		if f in fights: _hour_of(f)
	_line()
	for i in units.size():
		if i%3==hour%3: _feed(i)
	for e in forming.duplicate():
		if hour>=e.due:
			forming.erase(e)
			_arrive(e.team,e.city,e.kind)
	if hour%3==0:
		_dispatch(0)
		_dispatch(1)
	if hour%24==0:
		_income(0)
		_income(1)
	for team in 2:
		if auto[team] and result=="": think(team)
	check()

## The front follows the troops.
func _line():
	var who:=[PackedVector2Array(),PackedVector2Array()]
	for u in units:
		if u.men>0: who[u.team].append(u.p)
	var moved:=false
	for i in units.size():
		var u=units[i]
		if u.men<=0 or i%3!=hour%3 or (u.trail.is_empty() and hour%12>2): continue
		var way:PackedVector2Array=u.trail
		way.append(u.p)
		occupy(land,u.team,way,who[1-u.team])
		u.trail=PackedVector2Array()
		moved=true
	if hour%6==0: settle(land)
	if moved or hour%6==0: _nets=[null,null]
	for n in 64:
		var t:int=land[cell(points[n])]
		if t==_held[n]: continue
		_held[n]=t
		_rail=[null,null]
		_tracks=[null,null]
		_calm=[null,null]
		store[n]*=0.4
		for k in [3,4,5]: sites[n].erase(k)  # nobody leaves the enemy a working factory
		blocked[n]=maxi(blocked.get(n,0),hour+30)  # the track has to be repaired first
		if t==side: tell("city","%s is ours."%NAMES[n],1,points[n])
		else: tell("city","%s has been lost."%NAMES[n],-1,points[n])
	if hour%6==0:
		_rail=[null,null]
		_tracks=[null,null]
		_calm=[null,null]

func _weather():
	if hour%12==0:
		var r:=rng.randf()
		var was:int=sky
		if sky<2: sky=2 if r<0.13 else (1 if r<0.42 else 0)
		else: sky=(3 if r<0.18 else 2) if r<0.52 else 1
		if sky>=2 and was<2: tell("weather","It has begun to rain. No flying, and the roads are softening.",0)
		elif sky<2 and was>=2: tell("weather","The rain has stopped. The roads will take a day or two to dry.",0)
	wet=clampf(wet+([-1.3,-0.7,2.2,3.4][sky]),0.0,100.0)

func _history():
	var list=HISTORY[scenario]
	while past<list.size() and hour>=list[past][0]:
		var e=list[past]
		past+=1
		for f in e[3]:
			match f[0]:
				"ground": grounded[f[1]]=hour+f[2]
				"rails": halted[f[1]]=hour+f[2]
				"stand": stands[f[1]]=true
				"morale":
					for u in units:
						if u.team==f[1]: u.morale=clampf(u.morale+f[2],0.0,100.0)
				"stock":
					for k in 5: stock[f[1]][k]=mini(99,stock[f[1]][k]+f[2][k])
				"arrive": _arrive(f[1],f[2],f[3])
				"block":
					if held(f[2])==f[1]: blocked[f[2]]=hour+f[3]
		_rail=[null,null]
		_tracks=[null,null]
		_calm=[null,null]
		tell("event",e[1]+"\n"+e[2],0)

func check():
	if result!="": return
	var active=[0,0]
	for u in units:
		if u.men>0: active[u.team]+=1
	var offensive=scenario
	var win=true
	for t in objectives:
		if held(t)!=offensive: win=false
	if active[1-offensive]==0: win=true
	if win: result="VICTORY" if side==offensive else "DEFEAT"
	elif hour>=LIMIT or active[offensive]==0: result="VICTORY" if side!=offensive else "DEFEAT"

# ---------------------------------------------------------------- the staff of a side

## Every twelve hours the staff looks at the whole front and shares out the tasks; in between each
## formation is looked after in its turn.
func think(team):
	if hour%12==(1 if team==0 else 7): _strategy(team)
	for i in units.size():
		var u=units[i]
		if u.team==team and u.men>0 and i%6==hour%6 and u.rout<=hour: _decide(i,team)

func _fit(i)->bool:
	var u=units[i]
	return u.men>0 and u.rout<=hour and u.ammo>34.0 and u.morale>36.0 and u.fuel>14.0 and u.men>u.full*0.33

## Whom to attack, with whom and from where. The attacker goes for what stands between him and his
## objectives, the defender for spearheads that have come too far; both look for flanks.
func _strategy(team):
	var push:bool=team==scenario
	var spare={}
	for i in units.size():
		if units[i].team!=team or units[i].men<=0: continue
		if not engaged(i): _aims.erase(i)
		if _fit(i) and not engaged(i) and not units[i].get("hold",false): spare[i]=true
	var list=[]
	var net:=network(1-team)
	for j in foes(team):
		var e=units[j]
		var v:=0.0
		var friends:=0
		for k in units.size():
			if k!=j and units[k].team==e.team and units[k].men>0 and units[k].p.distance_to(e.p)<SUPPORT: friends+=1
		v-=friends*0.18  # an open flank
		if not supplied(e,net): v+=0.5
		if e.rout>hour: v-=1.0
		for n in objectives:
			var d:float=points[n].distance_to(e.p)
			if push and held(n)!=team: v=maxf(v,v+0.55-d/900.0)
			elif not push: v+=clampf(0.5-d/700.0,0.0,0.5)*(1.3 if held(n)!=team else 1.0)
		list.append([v,j])
	list.sort_custom(func(a,b):return a[0]>b[0])
	for t in list:
		var j:int=t[1]
		var e=units[j]
		var near=spare.keys().filter(func(i):return units[i].p.distance_to(e.p)<(230.0 if units[i].arm else 135.0))
		near.sort_custom(func(a,b):return units[a].p.distance_to(e.p)-(60.0 if units[a].arm else 0.0)<units[b].p.distance_to(e.p)-(60.0 if units[b].arm else 0.0))
		var who=[]
		for f in fights:
			if f.d==j: who=f.a.duplicate()
		var had=who.size()
		var need:float=(1.08 if push else 1.22)
		while not near.is_empty() and who.size()<4 and (who.is_empty() or _promise(who,j)<need): who.append(near.pop_front())
		if who.is_empty() or (had==0 and _promise(who,j)<need*0.96): continue
		for k in range(had,who.size()):
			spare.erase(who[k])
			_aims[who[k]]=j
			_send(who[k],j,k)
	_economy(team)

## Sends formation i against j. The second and third go round to his side.
func _send(i,j,rank_):
	var u=units[i]
	var e=units[j]
	u.pose=ATTACK
	u.aim=j
	var way:=PackedVector2Array()
	if rank_>0:
		var a:float=(u.p-e.p).angle()+(1.9 if rank_%2==1 else -1.9)
		var p:Vector2=e.p+Vector2.from_angle(a)*(CONTACT+16.0)
		if ground[cell(p)]!=115 and not foes(u.team).any(func(k):return k!=j and units[k].p.distance_to(p)<CONTACT+6.0): way=route(i,p)
	way.append_array(route(i,e.p,way[-1] if not way.is_empty() else null))
	u.route=way

func _decide(i,team):
	var u=units[i]
	if engaged(i):
		var f=fight_of(i)  # a lost cause is broken off in time
		if f.d==i and f.tilt>55.0 and not u.get("hold",false) and u.men<u.full*0.45: break_off(i)
		return
	if u.aim>=0 and units[u.aim].men>0 and _fit(i) and not u.route.is_empty():
		if _aims.get(i,-1)==u.aim: return
	if u.get("hold",false): return
	if not supplied(u,network(team)):  # back to our own lines
		var best:=Vector2.INF
		for n in 64:
			if _held[n]==team and network(team)[cell(points[n])]==1 and points[n].distance_to(u.p)<best.distance_to(u.p): best=points[n]
		if best!=Vector2.INF and u.route.is_empty():
			u.pose=ATTACK
			u.route=route(i,best)
		return
	if depot(i)>=0 and (u.men<u.full*0.8 or u.tanks<u.full_tanks*0.7) and hour>=u.rest: reinforce(i)
	if not _fit(i):
		u.pose=DEFEND
		if u.men<u.full*0.33 or u.fuel<15.0 or u.ammo<20.0:  # off to the nearest depot, if the enemy lets it
			var d=depot_of(u)
			if not d.is_empty() and d[1]>40.0 and u.route.is_empty(): u.route=route(i,room(i,points[d[0]]))
		elif u.aim>=0: halt([i])
		return
	if team!=scenario:  # is it about to be run over?
		var threat:=0.0
		for j in foes(team):
			if units[j].p.distance_to(u.p)<125.0: threat+=_worth(units[j])
		var help:=_worth(u)
		for k in units.size():
			if k!=i and units[k].team==team and units[k].men>0 and units[k].p.distance_to(u.p)<100.0: help+=_worth(units[k])*0.7
		if threat>help*2.7:
			var from:=Vector2.ZERO
			for j in foes(team):
				if units[j].p.distance_to(u.p)<125.0: from=units[j].p
			var back:=_retreat(i,from)
			if back.size()>1:
				u.pose=DEFEND
				u.aim=-1
				u.route=back.slice(1)
				return
	var goal=_goal(i,team)
	if goal==Vector2.INF or goal.distance_to(u.p)<22.0: return
	if u.route.is_empty() or dest(i).distance_to(goal)>45.0:
		u.aim=-1
		u.pose=DEFEND  # carefully: it stops where it meets somebody
		u.route=route(i,room(i,goal))

func _goal(i,team):
	var u=units[i]
	var best=Vector2.INF
	var score=INF
	var pick=-1
	var busy={}
	for k in _aims:
		if k!=i and units[k].team==team and units[k].men>0: busy[_aims[k]]=busy.get(_aims[k],0)+1
	if team==scenario:
		for n in objectives:
			if held(n)==team: continue
			var v=u.p.distance_to(points[n])+75.0*busy.get(1000+n,0)
			if v<score:
				score=v
				pick=1000+n
				best=points[n]
		if best==Vector2.INF: return best
		if not u.arm:  # the infantry keeps the line closed behind the armour
			var to:Vector2=(best-u.p)
			best=u.p+to.limit_length(120.0)
	else:
		for j in foes(team):
			var e=units[j]
			var n=-1
			for t in objectives:
				if held(t)==team and (n<0 or e.p.distance_to(points[t])<e.p.distance_to(points[n])): n=t
			if n<0: continue
			var v=e.p.distance_to(points[n])*0.7+u.p.distance_to(e.p)+140.0*busy.get(2000+j,0)
			if v<score:
				score=v
				pick=2000+j
				best=e.p+(points[n]-e.p).limit_length(76.0)
		for n in objectives:  # one that was lost is won back
			if held(n)==team: continue
			var v=u.p.distance_to(points[n])+80.0*busy.get(1000+n,0)
			if v<score:
				score=v
				pick=1000+n
				best=points[n]
		if pick>=2000 and score>420.0: return Vector2.INF  # nobody near: stay and dig
	_aims[i]=pick
	return best

## What the staff does with its goods: depots behind the troops, aircraft, new divisions.
func _economy(team):
	var hungry=null
	for u in units:
		if u.team==team and u.men>0 and supplied(u,network(team)):
			var d=depot_of(u)
			if d.is_empty() or d[1]>170.0: hungry=u
	if hungry!=null:
		var best=-1
		for n in 64:
			if _held[n]==team and 0 not in sites[n] and rails(team).has(n) and points[n].distance_to(hungry.p)<190.0 and (best<0 or points[n].distance_to(hungry.p)<points[best].distance_to(hungry.p)): best=n
		if best>=0:
			build(best,0,team)
			return
	if hour%24>=12: return
	var men=0
	for u in units:
		if u.team==team and u.men>0: men+=1
	if men+forming.filter(func(f):return f.team==team).size()<20:
		var order_=[4,0,2] if (hour/24)%2==0 else [0,3,1]
		for k in order_:
			for n in 64:
				if _held[n]==team and can_raise(n,k,team) and stock[team][3]>=NEW[k].cost[3]+3 and raise(n,k,team): return
		if stock[team][3]>=9 and not range(64).any(func(n):return _held[n]==team and 4 in sites[n]):
			for n in 64:
				if _held[n]==team and 0 in sites[n] and network(team)[cell(points[n])]==1:
					build(n,4,team)
					return

# ---------------------------------------------------------------- the save

const KEPT:=["hour","scenario","side","units","stock","sites","store","land","fights","trains","forming","scouts","news","auto","sky","wet","result","past","grounded","halted","blocked","stands"]

func snapshot():
	var d={"version":5,"dice":[rng.seed,rng.state]}
	for k in KEPT: d[k]=get(k)
	return d

func restore(d):
	if not d is Dictionary or d.get("version") not in [2,3,5]: return false
	for key in ["units","sites","stock"]:
		if not d.get(key) is Array: return false
	if d.sites.size()!=64 or d.stock.size()!=2 or d.units.size()<2: return false
	if d.get("side") not in [0,1] or d.get("scenario") not in [0,1]: return false
	if d.version>=3 and (not d.get("land") is PackedByteArray or d.land.size()!=N*N): return false
	if d.version==2 and (not d.get("owner") is Array or d.owner.size()!=64): return false
	if d.version==5:
		for k in KEPT:
			if not d.has(k): return false
	for u in d.units:
		if not u is Dictionary or not u.get("team") in [0,1]: return false
		for k in ["men","tanks","rank","id","army","fuel","ammo","food","morale","arm","cmd"]:
			if not u.has(k): return false
		if d.version>=3 and not u.get("p") is Vector2: return false
		if d.version==2 and not u.get("n") in range(64): return false
	new_game(d.scenario,d.side)
	d=d.duplicate(true)
	if d.version==5:
		for k in KEPT: set(k,d[k])
		rng.seed=d.dice[0]
		rng.state=d.dice[1]
	else:  # a campaign from the days of turns
		units=d.units
		stock=d.stock
		sites=d.sites
		result=d.result
		hour=mini(LIMIT-1,int(d.turn)*12)
		past=HISTORY[scenario].filter(func(e):return e[0]<=hour).size()
		if d.version==3:  # its map was drawn otherwise: everything moves with the cities near it
			var who=[]
			for c in OLD_COORD: who.append(d.land[cell(Vector2(c[0],c[1]))])
			_parcel(who)
			for u in units:
				var by:=Vector2.ZERO
				var sum:=0.0
				for n in 64:
					var q:=Vector2(OLD_COORD[n][0],OLD_COORD[n][1])
					var w:=1.0/pow(maxf(1.0,q.distance_to(u.p)),3.0)
					by+=(points[n]-q)*w
					sum+=w
				u.p=ashore(u.p+by/sum)
		else:
			for u in units:
				u["p"]=points[u.n]
				u.erase("n")
			_parcel(d.owner)
		for n in 64: store[n]=300.0 if 0 in sites[n] else 0.0
		for n in objectives:
			if 0 not in sites[n]: sites[n].append(0)
		for u in units:
			for k in ["ap","mp"]: u.erase(k)
	for u in units: _outfit(u)
	_fresh()
	note=""
	return true
