extends RefCounted
## The rules of the grand campaign. Formations stand anywhere on the map and march freely over its
## ground (data/campaign_ground.json); the front is a fine grid of who holds which square and bends
## round wherever they go. Nobody fights before he touches the enemy. plan() works a march out
## without doing it, go() does it. Distances are in the map's own units, about a kilometre each.
const NAMES=[
	"Memel","Liepaja","Riga","Tartu","Narva","Leningrad","Tikhvin","Vologda",
	"Königsberg","Tilsit","Kaunas","Daugavpils","Pskov","Novgorod","Valdai","Rybinsk",
	"Allenstein","Suwałki","Grodno","Vilnius","Polotsk","Vitebsk","Rzhev","Moscow",
	"Warsaw","Białystok","Brest","Minsk","Orsha","Smolensk","Vyazma","Tula",
	"Lublin","Chełm","Kovel","Pinsk","Gomel","Bryansk","Orel","Voronezh",
	"Kraków","Przemyśl","Lviv","Rivne","Zhytomyr","Kyiv","Kursk","Belgorod",
	"Košice","Uzhhorod","Ternopil","Vinnytsia","Uman","Cherkasy","Poltava","Kharkiv",
	"Cluj","Chernivtsi","Iași","Chișinău","Odesa","Mykolaiv","Dnipro","Donetsk"]
const COORD=[
	[132,240],[208,174],[365,148],[503,103],[651,74],[800,63],[932,95],[1096,126],
	[82,347],[228,300],[359,274],[485,224],[625,186],[765,194],[902,226],[1088,263],
	[83,462],[205,411],[340,397],[476,343],[610,300],[763,332],[906,355],[1083,403],
	[68,580],[208,531],[341,525],[479,469],[617,430],[757,464],[901,493],[1077,534],
	[84,703],[212,658],[348,650],[484,603],[622,579],[758,608],[902,628],[1080,682],
	[74,834],[218,789],[351,775],[494,735],[635,727],[766,747],[920,768],[1072,823],
	[77,956],[223,924],[355,907],[498,874],[637,868],[772,881],[909,906],[1070,966],
	[95,1092],[231,1057],[368,1041],[502,1019],[642,1031],[777,1021],[915,1053],[1061,1107]]
const STARTS=[[1,1,1,1,1,1,1,2],[3,3,4,4,3,2,2,2]]
const TITLES=["Barbarossa","Bagration"]
const DATES=["1941-06-22","1944-06-23"]
const PROJECTS=["Depot","Rail link","Truck pool","Factory","Recruitment","Airfield","Hospital","Fort","Road","Bridge"]
const COST=[[3,0,1,1,2],[5,0,0,2,3],[3,2,0,1,2],[6,1,1,2,4],[2,0,3,4,2],[6,3,1,2,4],[2,0,3,2,2],[4,0,1,1,2],[2,1,0,1,1],[4,0,0,2,2]]
# A dug-in garrison sits in each objective and fights on where others would fall back.
const GARRISONS=[[23,27,45],[19,24,27]]
# What made each offensive possible: surprise in 1941, numbers in 1944.
# men: the attacker's strength, second: his formations behind the line, morale and stores: the defender's.
static var EDGE=[{"men":1.0,"second":0,"morale":80,"stores":80},{"men":1.0,"second":1,"morale":88,"stores":100}]
static var LOSS=[0.04,0.10]  # the share a fight costs the winner and the loser, left to the staff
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
static var MARCH=[48.0,88.0]  # rifle and armour: a turn's march over open ground
const GROUND:={".":[1.0,1.0],"w":[1.5,1.9],"m":[2.2,3.2],"h":[2.0,2.4],"r":[2.6,3.0],"+":[0.62,0.62]}
const SHELTER:={"w":"woods","m":"marsh","h":"hills"}
static var ground:PackedByteArray

var points=[]
var units=[]
var land:=PackedByteArray()  # who holds each square
var sites=[]
var stock=[]
var moves=[]  # [formation, the places it marched through], to be shown
var log=[]  # the engagements since it was last cleared, for the reports
var objectives=[]
var turn=0
var scenario=0
var side=0
var result=""
var note=""
var _nets=[null,null]  # the supply networks, until the line moves again
var _swift=false  # the enemy orders: the line is tidied once, at the end of his turn

func _init():
	for c in COORD: points.append(Vector2(c[0],c[1]))
	if ground.is_empty():
		ground=JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign_ground.json")).cells.to_ascii_buffer()

func new_game(s,f):
	scenario=s
	side=f
	turn=0
	units=[]
	sites=[]
	moves=[]
	log=[]
	result=""
	stock=[[20,26,24,22,17],[20,26,24,22,17]]
	objectives=GARRISONS[s].duplicate()
	var holders=[]
	for n in 64:
		var r=n/8
		var border=STARTS[s][r]
		var team=0 if n%8<=border else 1
		holders.append(team)
		var base=n%8 in [0,7] or n in [10,27,29,42,45,51]
		sites.append([0,1,3] if base else [])
		if n%8 in [border,border+1] or (r in [2,4,6] and n%8 in [border-1,border+2]):
			var tank=r in [1,3,5] and n%8 in [border,border+1]
			var number=units.size()+1
			units.append({"team":team,"p":points[n],"id":number,"men":6200 if tank else 8400,"tanks":96 if tank else 0,"arm":tank,"fuel":100,"ammo":100,"food":100,"morale":88,"ap":1,"mp":1.0,"rank":1,"army":1+r/2,"cmd":(["Weber","Hartmann","Keller","Brandt","Bauer","Hoffmann","Kraus","Vogel","Braun","Klein","Roth","Beck"] if team==0 else ["Orlov","Sokolov","Volkov","Lebedev","Popov","Pavlov","Ivanov","Morozov","Smirnov","Kozlov","Fedorov","Antonov"])[number/2%12]})
	_parcel(holders)
	_nets=[null,null]
	_garrison()
	var edge=EDGE[s]
	for r in [3,5,1,6,4,2].slice(0,edge.second):
		var n=r*8+STARTS[s][r]+(2 if s==1 else -1)
		if at(points[n])>=0: n+=1 if s==1 else -1
		if n<0 or n/8!=r or at(points[n])>=0: continue
		units.append(units[0].duplicate())
		units[-1].merge({"team":s,"p":points[n],"id":units.size(),"army":1+r/2,"cmd":(["Lindner","Otto","Ritter","Ziegler"] if s==0 else ["Zhukovsky","Mironov","Danilov","Kuzmin","Panin","Rybakov"])[units.size()%4]},true)
		units[-1].erase("hold")
	for u in units:
		if u.team==s:
			u.men=roundi(u.men*edge.men)
			u.tanks=roundi(u.tanks*edge.men)
		else:
			u.morale=edge.morale
			for key in ["fuel","ammo","food"]: u[key]=edge.stores
	note=""

func _garrison():
	for k in objectives.size():
		var n=objectives[k]
		var team=1-scenario
		if 7 not in sites[n]: sites[n].append(7)
		var i=at(points[n],20.0)
		if i<0:
			i=units.size()
			units.append({"team":team,"p":points[n],"id":i+1,"men":8400,"tanks":0,"arm":false,"fuel":100,"ammo":100,"food":100,"morale":88,"ap":1,"mp":1.0,"rank":1,"army":1+n/16,"cmd":(["Lang","Vogt","Seidel"] if team==0 else ["Belov","Gusev","Titov"])[k]})
		units[i]["hold"]=true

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

func stamp():
	return Time.get_datetime_dict_from_unix_time(Time.get_unix_time_from_datetime_string(DATES[scenario]+"T06:00:00")+turn*43200)

func winter():
	return stamp().month in [12,1,2]

## Whether a side knows where formation j stands.
func known(j,team):
	if units[j].team==team: return true
	for u in units:
		if u.team==team and u.men>0 and u.p.distance_to(units[j].p)<SIGHT: return true
	return false

## The enemies of a side: all of them, or only those it knows about.
func foes(team,all=false):
	var out=[]
	for j in units.size():
		if units[j].team!=team and units[j].men>0 and (all or known(j,team)): out.append(j)
	return out

## The squares a side's supplies reach: its own ground, joined to its home edge.
func connected(team,grid=land)->PackedByteArray:
	var got:=PackedByteArray()
	got.resize(N*N)
	var queue:=PackedInt32Array()
	for y in N:
		for x in ([0,1,2] if team==0 else [N-1,N-2,N-3]):
			var c:int=y*N+x
			if grid[c]==team and ground[c]!=115:
				got[c]=1
				queue.append(c)
	var k:=0
	while k<queue.size():
		var c:=queue[k]
		k+=1
		var x:=c%N
		for t in [c-1 if x>0 else -1,c+1 if x<N-1 else -1,c-N,c+N]:
			if t>=0 and t<N*N and got[t]==0 and grid[t]==team and ground[t]!=115:
				got[t]=1
				queue.append(t)
	return got

func network(team)->PackedByteArray:
	if _nets[team]==null: _nets[team]=connected(team)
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
			for q in foe: them=minf(them,p.distance_squared_to(q))
			them=sqrt(them)
			if (way<=SWEEP and (them>HOLD or way<them)) or (rest<=SPREAD and them>rest*1.7): grid[c]=team

## Country that is cut off and holds no troops changes hands. One without a road home cannot be held.
func settle(grid:PackedByteArray)->void:
	var nets:=[connected(0,grid),connected(1,grid)]
	var safe:=[[],[]]
	for u in units:
		if u.men>0: safe[u.team].append(u.p)
	var queue:=PackedInt32Array()
	var lost:=PackedByteArray()
	lost.resize(N*N)
	for c in N*N:
		if ground[c]==115: continue
		var team:=grid[c]
		if nets[team][c]==1: continue
		var p:=mid(c)
		var keep:=false
		for q in safe[team]:
			if p.distance_to(q)<52.0:
				keep=true
				break
		if not keep: lost[c]=1
	for c in N*N:
		if ground[c]!=115 and lost[c]==0 and nets[grid[c]][c]==1: queue.append(c)
	var k:=0
	while k<queue.size():
		var c:=queue[k]
		k+=1
		var x:=c%N
		for t in [c-1 if x>0 else -1,c+1 if x<N-1 else -1,c-N,c+N]:
			if t>=0 and t<N*N and lost[t]==1 and grid[t]!=grid[c]:
				lost[t]=0
				grid[t]=grid[c]
				queue.append(t)

## Overnight the line settles between the formations of both sides.
func consolidate()->void:
	var who:=[PackedVector2Array(),PackedVector2Array()]
	for u in units:
		if u.men>0: who[u.team].append(u.p)
	for i in units.size():
		var u=units[i]
		if u.men>0: occupy(land,u.team,PackedVector2Array([u.p]),who[1-u.team])

# ---------------------------------------------------------------- marching

## How far a formation can still go this turn, in the map's units over open ground.
func range_of(i):
	var u=units[i]
	return MARCH[int(u.arm)]*minf(u.mp,u.fuel/float(cost(i)))

## Fuel for a full turn's march.
func cost(i):
	var u=units[i]
	var n=city(u.p,40.0)
	return (16 if u.arm else 5)+(5 if winter() and (n<0 or 9 not in sites[n]) else 0)-(3 if n>=0 and 8 in sites[n] else 0)

## Everywhere formation i can get to: {square: what the way costs}, and the squares it comes from.
func field(i,all=false)->Dictionary:
	var u=units[i]
	var arm:=int(u.arm)
	var budget:=int(range_of(i)*10.0)
	var here:Vector2=u.p
	var near:=PackedVector2Array()
	for j in foes(u.team,all):
		if units[j].p.distance_to(here)<budget*0.17+ZONE+20.0: near.append(units[j].p)
	var frost:=1.25 if winter() else 1.0
	var rate:={}
	for ch in GROUND: rate[ch.unicode_at(0)]=GROUND[ch][arm]*frost
	var start:=cell(here)
	var done:={start:0}
	var from:={start:-1}
	var price:={}
	var buckets:=[]
	buckets.resize(budget+1)
	buckets[0]=[start]
	var closed:={}
	for b in budget+1:
		if buckets[b]==null: continue
		for c in buckets[b]:
			if closed.has(c): continue
			closed[c]=true
			var x:int=c%N
			var y:int=c/N
			for dy in [-1,0,1]:
				for dx in [-1,0,1]:
					if (dx==0 and dy==0) or x+dx<0 or x+dx>=N or y+dy<0 or y+dy>=N: continue
					var t:int=c+dy*N+dx
					if closed.has(t): continue
					if not price.has(t):
						var v:float=-1.0
						if ground[t]!=115:
							v=rate[ground[t]]*(1.0 if land[t]==u.team else 1.2)
							var p:=mid(t)
							for q in near:
								var d:=p.distance_to(q)
								if d<CONTACT and d<here.distance_to(q)-1.0: v=-1.0
								elif d<ZONE and v>0.0 and d<here.distance_to(q): v=maxf(v,rate[ground[t]]*2.2)
								if v<0.0: break
						price[t]=v
					if price[t]<0.0: continue
					var a:int=b+int(price[t]*(141.0 if dx!=0 and dy!=0 else 100.0))
					if a<=budget and a<int(done.get(t,1<<30)):
						done[t]=a
						from[t]=c
						if buckets[a]==null: buckets[a]=[]
						buckets[a].append(t)
	return {"cost":done,"from":from,"unit":i}

func _free(i,p)->bool:
	for k in units.size():
		if k!=i and units[k].men>0 and units[k].team==units[i].team and ((units[k].p-p)/SPACE).length_squared()<1.0: return false
	return true

func _way(f:Dictionary,c:int,here:Vector2)->PackedVector2Array:
	var out:=PackedVector2Array()
	while c>=0 and f.from[c]>=0:
		out.append(mid(c))
		c=f.from[c]
	out.append(here)
	out.reverse()
	for _k in 2:  # rounds the corners off
		if out.size()<3: break
		var soft:=PackedVector2Array([out[0]])
		for a in range(1,out.size()-1): soft.append((out[a-1]+out[a]*2.0+out[a+1])/4.0)
		soft.append(out[-1])
		out=soft
	return out

## Works out what happens if formation i is sent to a place, as far as its side can know.
## Gives the way, where it ends, whom it runs into (contact) and the line as it would then be.
func plan(i,want:Vector2,f={},all=false,brief=false)->Dictionary:
	var u=units[i]
	if f.is_empty(): f=field(i,all)
	var aim:=-1  # sent straight at an enemy
	for j in foes(u.team,all):
		if units[j].p.distance_to(want)<CONTACT-6.0 and (aim<0 or units[j].p.distance_to(want)<units[aim].p.distance_to(want)): aim=j
	var best:=-1
	var score:=INF
	for c in f.cost:
		var p:=mid(c)
		var v:=p.distance_to(want)
		if aim>=0:
			v=p.distance_to(units[aim].p)
			if v<=REACH-3.0: v=f.cost[c]*0.004
			else: v+=100.0
		else: v+=f.cost[c]*0.0008
		if v<score and (_free(i,p) or f.cost[c]==0):
			score=v
			best=c
	var stay:bool=f.cost[best]==0
	var path:=PackedVector2Array([u.p]) if stay else _way(f,best,u.p)
	var end:=path[-1]
	var contact:=-1
	if aim>=0:
		if end.distance_to(units[aim].p)<=REACH: contact=aim
	elif end.distance_to(want)>16.0:  # stopped short: by whom?
		for j in foes(u.team,all):
			var to:Vector2=units[j].p-end
			if to.length()<=REACH and to.normalized().dot((want-end).normalized())>0.45: contact=j
	if brief: return {"unit":i,"path":path,"end":end,"stay":stay,"part":f.cost[best]/(MARCH[int(u.arm)]*10.0),"contact":contact}
	var grid:=land.duplicate()
	var who:=PackedVector2Array()
	for j in foes(u.team,all): who.append(units[j].p)
	occupy(grid,u.team,path,who)
	var old:Vector2=u.p
	u.p=end
	settle(grid)
	var cities:=[]
	for n in 64:
		if grid[cell(points[n])]==u.team and held(n)!=u.team: cities.append(n)
	var gain:=0
	for c in N*N:
		if grid[c]!=land[c] and ground[c]!=115: gain+=1 if grid[c]==u.team else -1
	var before:=network(1-u.team)
	var after:=connected(1-u.team,grid)
	var cut:=[]
	for j in foes(u.team,all):
		if supplied(units[j],before) and not supplied(units[j],after): cut.append(j)
	var fed:bool=supplied(u,connected(u.team,grid))
	u.p=old
	return {"unit":i,"path":path,"end":end,"stay":stay,"part":f.cost[best]/(MARCH[int(u.arm)]*10.0),"contact":contact,"aim":aim,"short":end.distance_to(want)>16.0 and aim<0,
		"land":grid,"cities":cities,"gain":gain,"cut":cut,"fed":fed}

## Carries a plan out. Enemies nobody knew of stop the march where it meets them.
## Returns the formation it is now in contact with, or -1.
func go(way:Dictionary)->int:
	var i:int=way.unit
	var u=units[i]
	var path:PackedVector2Array=way.path
	var contact:int=way.contact
	var walked:=PackedVector2Array([path[0]])
	var hidden:=[]
	for j in foes(u.team,true):
		if not known(j,u.team): hidden.append(j)
	for k in range(1,path.size()):
		var met:=-1
		for j in hidden:
			if units[j].p.distance_to(path[k])<CONTACT+3.0: met=j
		if met>=0:
			contact=met
			note="Contact! %s was waiting %s."%[title(met).strip_edges(),place(units[met].p)]
			break
		walked.append(path[k])
	if walked.size()>1:
		while walked.size()>1 and not _free(i,walked[-1]): walked.remove_at(walked.size()-1)
		var part:float=way.part*(walked.size()-1)/float(path.size()-1)
		u.mp=maxf(0.0,u.mp-part)
		u.fuel=maxi(0,u.fuel-ceili(cost(i)*part))
		u.erase("hold")
		_step(i,walked)
	check()
	return contact if contact>=0 and u.p.distance_to(units[contact].p)<=REACH+4.0 else -1

func _step(i,path:PackedVector2Array):
	var u=units[i]
	moves.append([i,path])
	u.p=path[-1]
	var who:=PackedVector2Array()
	for j in foes(u.team,true): who.append(units[j].p)
	occupy(land,u.team,path,who)
	if not _swift: settle(land)
	_nets=[null,null]

# ---------------------------------------------------------------- fighting

## What a formation's strength in a fight is made of: [[words, points], ...]. The sum is its strength.
func factors(i,foe)->Array:
	var u=units[i]
	var defends:bool=foe.get("attacks",false)
	var spot:Vector2=u.p if defends else foe.p
	var out:=[["Men and tanks",u.men/100.0+u.tanks*0.42]]
	var allies:=0
	for k in units.size():
		if k!=i and units[k].men>0 and units[k].team==u.team and units[k].p.distance_to(spot)<SUPPORT: allies+=1
	if allies>0: out.append(["Neighbours in support",8.0*mini(allies,3)])
	if defends:
		var n=city(u.p,28.0)
		if n>=0 and 7 in sites[n]: out.append(["Fort",15.0])
	else:
		var n=city(u.p,75.0)
		if n>=0 and 5 in sites[n] and held(n)==u.team: out.append(["Aircraft",6.0])
	var sum:=0.0
	for e in out: sum+=e[1]
	var tired:float=(0.3+u.morale*0.007)*(0.5+u.ammo*0.005)
	if tired<0.985: out.append(["Morale and ammunition",sum*(tired-1.0)])
	sum*=tired
	if defends:
		var ch:=char(ground[cell(u.p)])
		if SHELTER.has(ch): out.append(["In the "+SHELTER[ch],sum*0.15])
		elif _river(foe.p,u.p): out.append(["Behind a river",sum*0.15])
		if not supplied(u,network(u.team)): out.append(["Cut off",-sum*0.25])
	return out

func _river(a:Vector2,b:Vector2)->bool:
	for k in range(1,12):
		if ground[cell(a.lerp(b,k/12.0))]==114: return true
	return false

func strength(i,foe)->int:
	var sum:=0.0
	for e in factors(i,foe): sum+=e[1]
	return maxi(1,roundi(sum))

## The strength of attacker i and defender j when they meet.
func odds(i,j)->Array:
	return [strength(i,{"p":units[j].p}),strength(j,{"p":units[i].p,"attacks":true})]

## Whether a formation still has something to do this turn.
func idle(i):
	var u=units[i]
	if u.men<=0 or u.ap<=0: return false
	return range_of(i)>9.0 or foes(u.team).any(func(j):return can_attack(i,j))

func can_attack(i,j):
	var u=units[i]
	return result=="" and u.men>0 and units[j].men>0 and u.team!=units[j].team and u.ap>0 and u.ammo>=10 and u.p.distance_to(units[j].p)<=REACH+4.0

## The share of a formation that a battle fought in 3D costs it. fallen: the share of its men there
## who fell. The loser gives up ground in a hurry and never gets off lightly.
static func toll(fallen:float,won:bool,lost:bool,parts:int)->float:
	return (0.0 if won else (0.04 if lost else 0.02))/parts+clampf(fallen,0.0,1.0)*0.11/parts

func engage(i,j,winner=-2,dead=[],lost=[]):
	if not can_attack(i,j): return
	var a=units[i]
	var b=units[j]
	var o=odds(i,j)
	if winner==-2:
		winner=a.team if o[0]>o[1] else b.team
		dead=[0,0]
		lost=[0,0]
		for u in [a,b]:
			var ratio=LOSS[0] if winner==u.team else LOSS[1]
			dead[u.team]=ceili(u.men*ratio)
			lost[u.team]=ceili(u.tanks*ratio)
	for u in [a,b]:
		u.men=maxi(0,u.men-int(dead[u.team]))
		u.tanks=maxi(0,u.tanks-int(lost[u.team]))
		u.ammo=maxi(0,u.ammo-18)
		u.morale=clampi(u.morale+(3 if winner==u.team else -14),0,100)
	a.fuel=maxi(0,a.fuel-cost(i)/2)
	a.ap=0
	a.mp=0.0
	var spot:Vector2=b.p
	var end="held"
	if winner==a.team and a.men>0:
		end="taken"
		if b.men>0 and b.get("hold",false) and b.men>3600: end="besieged"  # dug in: it has to be worn down
		elif b.men>0:
			var back=_retreat(j,a.p)
			if back.size()>1: _step(j,back)
			else:  # nowhere to go
				var taken=int(b.men*0.35)
				dead[b.team]+=taken
				b.men-=taken
				end="surrounded"
				if b.men<3000:
					dead[b.team]+=b.men
					b.men=0
					b.tanks=0
					end="taken"
			b.erase("hold")
		if b.men<=0 or b.p.distance_to(spot)>CONTACT:
			var way:=PackedVector2Array()
			for k in 7: way.append(a.p.lerp(spot,k/6.0))
			while way.size()>1 and not _free(i,way[-1]): way.remove_at(way.size()-1)
			for k in range(way.size()-1,0,-1):  # never into the arms of the next one
				if foes(a.team,true).any(func(e):return units[e].p.distance_to(way[-1])<CONTACT and units[e].p.distance_to(way[-1])<units[e].p.distance_to(a.p)): way.remove_at(way.size()-1)
			if way.size()>1: _step(i,way)
	log.append({"at":place(spot),"attacker":a.team,"winner":winner,"end":end,"dead":[dead[0],dead[1]],"lost":[lost[0],lost[1]]})
	check()

## The way back for a beaten formation: away from the enemy, over its own ground.
func _retreat(j,from:Vector2)->PackedVector2Array:
	var u=units[j]
	var away:float=(u.p-from).angle()
	var home:=Vector2(-1,0) if u.team==0 else Vector2(1,0)
	var best:=Vector2.INF
	var score:=-INF
	for step in range(-7,8):
		for far in [88.0,72.0,58.0]:
			var p:Vector2=u.p+Vector2.from_angle(away+step*0.2)*far
			if p.x<-8.0 or p.y<-8.0 or p.x>1178.0 or p.y>1178.0: continue
			if ground[cell(p)]==115 or ground[cell(u.p.lerp(p,0.5))]==115 or land[cell(p)]!=u.team or not _free(j,p): continue
			if foes(u.team,true).any(func(e):return units[e].p.distance_to(p)<CONTACT+4.0): continue
			var v:float=(p-u.p).dot(home)*0.7+far*0.3-absf(step)*2.0
			if v>score:
				score=v
				best=p
	var out:=PackedVector2Array([u.p])
	if best!=Vector2.INF:
		for k in range(1,7): out.append(u.p.lerp(best,k/6.0))
	return out

# ---------------------------------------------------------------- supply and building

func production(team):
	var network=connected(team)
	var income=[2,2,3,1,2]
	for n in 64:
		if network[cell(points[n])]==0: continue
		if 3 in sites[n]:
			income[0]+=1
			income[4]+=1
		if 4 in sites[n]: income[3]+=2
		if 0 in sites[n]:
			income[1]+=1
			income[2]+=1
	for k in 5: stock[team][k]=mini(99,stock[team][k]+income[k])
	for u in units:
		if u.team!=team or u.men<=0: continue
		var n=city(u.p,75.0)
		var has=sites[n] if n>=0 and held(n)==team else []
		var rate=32 if has.has(0) or has.has(1) or has.has(2) else 15
		u.food=maxi(0,u.food-12)
		if supplied(u,network):
			for k in 3:
				var key=["ammo","fuel","food"][k]
				if u[key]<100 and stock[team][k]>0:
					stock[team][k]-=1
					u[key]=mini(100,u[key]+rate)
			u.morale=mini(100,u.morale+(6 if 6 in has else 2))
		else:
			u.morale=maxi(0,u.morale-8)
			u.fuel=maxi(0,u.fuel-4)
			u.ammo=maxi(0,u.ammo-5)
		if u.food==0: u.morale=maxi(0,u.morale-10)
		u.ap=1
		u.mp=1.0

func pay(price):
	for k in 5:
		if stock[side][k]<price[k]:
			note="Insufficient resources."
			return false
	for k in 5: stock[side][k]-=price[k]
	return true

func build(n,k):
	if result!="" or held(n)!=side or k in sites[n]: return
	if pay(COST[k]):
		sites[n].append(k)
		note=PROJECTS[k]+" completed in "+NAMES[n]

## The city a formation can be reinforced from, or -1.
func depot(i):
	var u=units[i]
	var n=city(u.p,45.0)
	return n if n>=0 and held(n)==u.team and (4 in sites[n] or 3 in sites[n]) and supplied(u,network(u.team)) else -1

func reinforce(i):
	var u=units[i]
	var n=depot(i)
	if u.team!=side or result!="" or n<0: return
	if pay([3,1,1,3,2]):
		if 4 in sites[n] or not u.arm: u.men+=300
		if 3 in sites[n] and u.arm: u.tanks+=6
		note="Reinforcements delivered to "+title(i)

## Half of a formation goes its own way, beside the other half.
func split(i):
	var u=units[i]
	if result!="" or u.team!=side or u.rank>=3 or u.men<600 or u.ap<1: return -1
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
	for key in ["men","tanks"]:
		v[key]=u[key]/2
		u[key]-=v[key]
	units.append(v)
	moves.append([units.size()-1,PackedVector2Array([u.p,spot])])
	note="Detached "+title(units.size()-1)
	return units.size()-1

## Whether i can be taken in by j.
func can_merge(i,j):
	return i!=j and result=="" and units[i].men>0 and units[j].men>0 and units[i].team==units[j].team and units[i].ap>0 and units[i].p.distance_to(units[j].p)<95.0

func merge(i,j):
	if not can_merge(i,j) or units[i].team!=side: return
	var u=units[i]
	var v=units[j]
	var total=u.men+v.men
	for key in ["ammo","food","fuel","morale"]:
		v[key]=roundi((u[key]*u.men+v[key]*v.men)/float(total))
	v.men=total
	v.tanks+=u.tanks
	v.arm=v.tanks>0
	v.rank=maxi(0,mini(v.rank,u.rank)-1)
	u.men=0
	u.tanks=0
	v.ap=0
	v.mp=0.0
	note="Combined as "+title(j)

func title(i):
	var u=units[i]
	return "%02d  %s %s"%[u.id,"Armoured" if u.arm else "Rifle",["Army","Div.","Regt.","Bn."][u.rank]]

func check():
	var active=[0,0]
	for u in units:
		if u.men>0: active[u.team]+=1
	var offensive=scenario
	var win=true
	for t in objectives:
		if held(t)!=offensive: win=false
	if active[1-offensive]==0: win=true
	if win: result="VICTORY" if side==offensive else "DEFEAT"
	elif turn>=120 or active[offensive]==0: result="VICTORY" if side!=offensive else "DEFEAT"

# ---------------------------------------------------------------- the enemy

## Gives the orders of one side. The attacker drives at the objectives, the defender puts himself
## between them and whoever comes nearest, and both strike where the odds are good.
func command(team):
	var fights=0
	var busy={}  # how many are already sent there
	var order=range(units.size())
	order.sort_custom(func(a,b):return int(units[a].arm)*1000-a>int(units[b].arm)*1000-b)
	for i in order:
		var u=units[i]
		if result!="": return fights
		if u.team!=team or u.men<=0: continue
		if _strike(i,team):
			fights+=1
			continue
		if u.get("hold",false) or u.ammo<38 or u.morale<38: continue
		var goal=_goal(i,team,busy)
		if goal==Vector2.INF: continue
		var f=field(i)
		var best=-1
		var score=u.p.distance_to(goal)-6.0
		var attack=-1
		for j in foes(team):  # somebody within reach whom it can beat
			if units[j].p.distance_to(u.p)>range_of(i)*1.7+REACH: continue
			var o=odds(i,j)
			if o[0]>o[1]+(2 if team!=scenario else 0): attack=j if attack<0 or o[0]-o[1]>odds(i,attack)[0]-odds(i,attack)[1] else attack
		if attack>=0:
			var way=plan(i,units[attack].p,f,false,true)
			if way.contact==attack:
				if not way.stay: go(way)
				if _strike(i,team): fights+=1
				continue
		for c in f.cost:
			if c%3!=0: continue
			var p=mid(c)
			var v=p.distance_to(goal)+f.cost[c]*0.006
			if v<score and _free(i,p):
				score=v
				best=c
		if best>=0:
			var path=_way(f,best,u.p)
			go({"unit":i,"path":path,"part":f.cost[best]/(MARCH[int(u.arm)]*10.0),"contact":-1})
			if _strike(i,team): fights+=1
	return fights

func _strike(i,team):
	var best=-1
	var margin=0
	for j in foes(team):
		if not can_attack(i,j): continue
		var o=odds(i,j)
		var d=o[0]-o[1]+(6 if team==scenario and units[j].p.distance_to(points[city(units[j].p)])<30.0 and city(units[j].p) in objectives else 0)
		if d>margin:
			margin=d
			best=j
	if best<0: return false
	engage(i,best)
	return true

func _goal(i,team,busy):
	var u=units[i]
	var best=Vector2.INF
	var score=INF
	var pick=-1
	if team==scenario:
		for n in objectives:
			if held(n)==team: continue
			var v=u.p.distance_to(points[n])+100.0*busy.get(n,0)
			if v<score:
				score=v
				pick=n
				best=points[n]
	else:
		for j in foes(team):
			var e=units[j]
			var n=-1
			for t in objectives:
				if held(t)==team and (n<0 or e.p.distance_to(points[t])<e.p.distance_to(points[n])): n=t
			if n<0: continue
			var v=e.p.distance_to(points[n])*0.7+u.p.distance_to(e.p)+150.0*busy.get(100+j,0)
			if v<score:
				score=v
				pick=100+j
				best=e.p+(points[n]-e.p).normalized()*68.0
		for n in objectives:  # one that was lost is won back
			if held(n)==team: continue
			var v=u.p.distance_to(points[n])+90.0*busy.get(n,0)
			if v<score:
				score=v
				pick=n
				best=points[n]
	busy[pick]=busy.get(pick,0)+1
	return best

func enemy_turn():
	if result!="": return
	moves.clear()
	_swift=true
	var fights=command(1-side)
	_swift=false
	if result=="":
		consolidate()
	settle(land)
	_nets=[null,null]
	if result=="":
		turn+=1
		production(0)
		production(1)
		check()
	note=""
	return fights

# ---------------------------------------------------------------- the save

func snapshot():
	return {"version":3,"turn":turn,"scenario":scenario,"side":side,"units":units,"stock":stock,"sites":sites,"land":land,"result":result}

func restore(d):
	if not d is Dictionary or d.get("version") not in [2,3]: return false
	for key in ["units","sites","stock"]:
		if not d.get(key) is Array: return false
	if d.sites.size()!=64 or d.stock.size()!=2 or d.units.size()<2: return false
	if d.get("side") not in [0,1] or d.get("scenario") not in [0,1]: return false
	if d.version==3 and (not d.get("land") is PackedByteArray or d.land.size()!=N*N): return false
	if d.version==2 and (not d.get("owner") is Array or d.owner.size()!=64): return false
	for u in d.units:
		if not u is Dictionary or not u.get("team") in [0,1]: return false
		for k in ["men","tanks","rank","id","army","fuel","ammo","food","morale","ap","arm","cmd"]:
			if not u.has(k): return false
		if d.version==3 and not (u.get("p") is Vector2 and u.has("mp")): return false
		if d.version==2 and not u.get("n") in range(64): return false
	turn=d.turn
	side=d.side
	scenario=d.scenario
	objectives=GARRISONS[scenario].duplicate()
	units=d.units
	stock=d.stock
	sites=d.sites
	result=d.result
	if d.version==3: land=d.land.duplicate()
	else:  # a campaign from the days when formations went from city to city
		for u in units:
			u["p"]=points[u.n]
			u["mp"]=1.0 if u.ap>0 else 0.0
			u.ap=mini(u.ap,1)
			u.erase("n")
		_parcel(d.owner)
	_nets=[null,null]
	moves.clear()
	note=""
	return true
