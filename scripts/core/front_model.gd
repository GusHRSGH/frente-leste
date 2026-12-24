extends RefCounted
# East-front atlas. Positions are schematic and independent of the tactical world.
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
var points=[]
var roads=[]
var adj=[]
var units=[]
var owner=[]
var sites=[]
var stock=[]
var moves=[]
var log=[]  # the engagements since it was last cleared, for the reports
var objectives=[]
var turn=0
var scenario=0
var side=0
var result=""
var note=""

func _init():
	for c in COORD:
		points.append(Vector2(c[0],c[1]))
		adj.append([])
	for n in 64:
		if n%8<7: link(n,n+1)
		if n<56 and n not in [1,6,11,15,20,26,30,33,37,44,50,54]: link(n,n+8)
	for e in [[1,10],[2,11],[3,12],[4,13],[5,14],[10,19],[11,20],[14,23],[18,25],[19,26],[20,27],[21,28],[22,29],[24,33],[26,35],[27,36],[28,37],[30,39],[34,43],[35,44],[36,45],[38,47],[42,51],[44,53],[45,54],[46,55],[50,59],[51,60],[53,62],[54,63]]:
		link(e[0],e[1])

func link(a,b):
	adj[a].append(b)
	adj[b].append(a)
	roads.append([a,b])

func new_game(s,f):
	scenario=s
	side=f
	turn=0
	units=[]
	owner=[]
	sites=[]
	moves=[]
	result=""
	stock=[[20,26,24,22,17],[20,26,24,22,17]]
	objectives=[23,27,45] if s==0 else [19,24,27]
	for n in 64:
		var r=n/8
		var border=STARTS[s][r]
		var team=0 if n%8<=border else 1
		owner.append(team)
		var base=n%8 in [0,7] or n in [10,27,29,42,45,51]
		sites.append([0,1,3] if base else [])
		if n%8 in [border,border+1] or (r in [2,4,6] and n%8 in [border-1,border+2]):
			var tank=r in [1,3,5] and n%8 in [border,border+1]
			var number=units.size()+1
			units.append({"team":team,"n":n,"id":number,"men":6200 if tank else 8400,"tanks":96 if tank else 0,"arm":tank,"fuel":100,"ammo":100,"food":100,"morale":88,"ap":2 if tank else 1,"rank":1,"army":1+r/2,"cmd":(["Weber","Hartmann","Keller","Brandt","Bauer","Hoffmann","Kraus","Vogel","Braun","Klein","Roth","Beck"] if team==0 else ["Orlov","Sokolov","Volkov","Lebedev","Popov","Pavlov","Ivanov","Morozov","Smirnov","Kozlov","Fedorov","Antonov"])[number/2%12]})
	note="Select a friendly counter. Right-click a connected city."

func stamp():
	return Time.get_datetime_dict_from_unix_time(Time.get_unix_time_from_datetime_string(DATES[scenario]+"T06:00:00")+turn*43200)

func winter():
	var d=stamp()
	return d.month in [12,1,2]

func at(n):
	for i in units.size():
		if units[i].men>0 and units[i].n==n: return i
	return -1

func known(n,team):
	for j in adj[n]:
		var i=at(j)
		if i>=0 and units[i].team==team: return true
	return false

func connected(team):
	# Friendly road network from the home edge. Captured roads cut supply.
	var nodes=[]
	for n in 64:
		if n%8==team*7 and owner[n]==team: nodes.append(n)
	var k=0
	while k<nodes.size():
		for t in adj[nodes[k]]:
			if owner[t]==team and not nodes.has(t): nodes.append(t)
		k+=1
	return nodes

func control(n,team):
	owner[n]=team
	# A single front through each latitude. Occupied positions cannot flip.
	var direction=-1 if team==0 else 1
	var j=n+direction
	while j>=0 and j<64 and j/8==n/8:
		var i=at(j)
		if i>=0 and units[i].team!=team: break
		owner[j]=team
		j+=direction

func strength(i,n):
	var u=units[i]
	var count=u.men/100.0+u.tanks*0.42
	for t in adj[n]:
		var ally=at(t)
		if ally>=0 and ally!=i and units[ally].team==u.team: count+=8
	if u.n==n and 7 in sites[n]: count+=15
	if 5 in sites[u.n]: count+=6
	return maxi(1,roundi(count*(0.3+u.morale*0.007)*(0.5+u.ammo*0.005)))

func cost(i):
	var u=units[i]
	return (16 if u.arm else 5)+(5 if winter() else 0)-(3 if 8 in sites[u.n] else 0)

func can(i,n):
	if i<0 or i>=units.size() or n<0 or result!="": return false
	var u=units[i]
	if u.men<=0 or u.ap<=0 or n not in adj[u.n] or u.fuel<cost(i): return false
	var b=at(n)
	return b<0 or (units[b].team!=u.team and u.ammo>=10)

func move(i,n):
	if not can(i,n) or at(n)>=0: return
	var u=units[i]
	u.fuel-=cost(i)
	u.ap-=1
	moves.append([i,u.n,n])
	u.n=n
	control(n,u.team)
	note="Arrived at "+NAMES[n]
	check()

func engage(i,j,winner=-2,dead=[],lost=[]):
	var a=units[i]
	var b=units[j]
	if not can(i,b.n) or a.team==b.team: return
	var n=b.n
	var p=strength(i,n)
	var q=strength(j,n)
	var automatic=winner==-2
	if automatic:
		winner=a.team if p>q else b.team
		dead=[0,0]
		lost=[0,0]
		for u in [a,b]:
			var ratio=0.075 if winner==u.team else 0.19
			dead[u.team]=ceili(u.men*ratio)
			lost[u.team]=ceili(u.tanks*ratio)
	log.append({"n":n,"attacker":a.team,"winner":winner,"dead":[dead[0],dead[1]],"lost":[lost[0],lost[1]]})
	for u in [a,b]:
		u.men=maxi(0,u.men-int(dead[u.team]))
		u.tanks=maxi(0,u.tanks-int(lost[u.team]))
		u.ammo=maxi(0,u.ammo-18)
		u.morale=clampi(u.morale+(3 if winner==u.team else -14),0,100)
	a.fuel-=cost(i)
	a.ap=0
	if winner==a.team and a.men>0:
		if b.men>0:
			var best=-1
			for t in adj[n]:
				if at(t)<0 and owner[t]==b.team:
					if best<0 or abs(t%8-b.team*7)<abs(best%8-b.team*7): best=t
			if best>=0:
				moves.append([j,n,best])
				b.n=best
		if at(n)<0:
			moves.append([i,a.n,n])
			a.n=n
			control(n,a.team)
	note="%s   /   %s   /   Losses: %d men, %d tanks"%[NAMES[n],"Draw" if winner<0 else ("Won" if winner==side else "Lost"),dead[side],lost[side]]
	check()

func production(team):
	var network=connected(team)
	var income=[2,2,3,1,2]
	for n in network:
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
		var n=u.n
		var supplied=n in network
		var logistics=sites[n].has(0) or sites[n].has(1) or sites[n].has(2)
		var rate=32 if logistics else 15
		u.food=maxi(0,u.food-12)
		if supplied:
			for k in 3:
				var key=["ammo","fuel","food"][k]
				if u[key]<100 and stock[team][k]>0:
					stock[team][k]-=1
					u[key]=mini(100,u[key]+rate)
			u.morale=mini(100,u.morale+(6 if 6 in sites[n] else 2))
		else:
			u.morale=maxi(0,u.morale-8)
			u.fuel=maxi(0,u.fuel-4)
			u.ammo=maxi(0,u.ammo-5)
		if u.food==0: u.morale=maxi(0,u.morale-10)
		u.ap=2 if u.arm and u.tanks>0 and (not winter() or 8 in sites[n] or 9 in sites[n]) else 1

func pay(price):
	for k in 5:
		if stock[side][k]<price[k]:
			note="Insufficient resources."
			return false
	for k in 5: stock[side][k]-=price[k]
	return true

func build(n,k):
	if result!="" or owner[n]!=side or k in sites[n]: return
	if pay(COST[k]):
		sites[n].append(k)
		note=PROJECTS[k]+" completed in "+NAMES[n]

func reinforce(i):
	var u=units[i]
	if u.team!=side or result!="" or u.n not in connected(side): return
	if 4 not in sites[u.n] and 3 not in sites[u.n]:
		note="Build a recruitment centre or factory here first."
		return
	if pay([3,1,1,3,2]):
		if 4 in sites[u.n] or not u.arm: u.men+=300
		if 3 in sites[u.n] and u.arm: u.tanks+=6
		note="Reinforcements delivered to "+NAMES[u.n]

func split(i,n):
	var u=units[i]
	if result!="" or u.team!=side or u.rank>=3 or u.men<600 or u.ap<1: return
	if n not in adj[u.n] or owner[n]!=side or at(n)>=0: return
	var v=u.duplicate(true)
	v.id=units.size()+1
	v.n=n
	v.rank+=1
	for key in ["men","tanks"]:
		v[key]=u[key]/2
		u[key]-=v[key]
	u.ap=0
	v.ap=0
	units.append(v)
	moves.append([units.size()-1,u.n,n])
	note="Detached "+title(units.size()-1)

func merge(i,j):
	var u=units[i]
	var v=units[j]
	if result!="" or u.team!=side or v.team!=side or u.ap<1 or v.n not in adj[u.n]: return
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
		if owner[t]!=offensive: win=false
	if active[1-offensive]==0: win=true
	if win: result="VICTORY" if side==offensive else "DEFEAT"
	elif turn>=120 or active[offensive]==0: result="VICTORY" if side!=offensive else "DEFEAT"

func enemy_turn():
	if result!="": return
	moves.clear()
	var fights=0
	for i in units.size():
		var u=units[i]
		if u.team==side or u.men<=0: continue
		var last=-1
		while u.ap>0 and result=="":
			var best=-1
			var score=-INF
			for t in adj[u.n]:
				if not can(i,t) or t==last: continue
				var value=(t%8-u.n%8)*(1-2*u.team)*11
				if owner[t]!=u.team: value+=22
				if t in objectives: value+=34
				var defender=at(t)
				if defender>=0:
					value+=clampi(strength(i,t)-strength(defender,t),-50,30)
				if value>score:
					best=t
					score=value
			if best<0 or score<0: break
			last=u.n
			if at(best)>=0:
				engage(i,at(best))
				fights+=1
			else: move(i,best)
	if result=="":
		turn+=1
		production(0)
		production(1)
		check()
	note="Enemy phase complete   /   %d engagements   /   Supplies updated"%fights

func snapshot():
	return {"version":2,"turn":turn,"scenario":scenario,"side":side,"units":units,"stock":stock,"sites":sites,"owner":owner,"result":result}

func restore(d):
	if not d is Dictionary or d.get("version")!=2: return false
	for key in ["units","sites","owner","stock"]:
		if not d.get(key) is Array: return false
	if d.owner.size()!=64 or d.sites.size()!=64 or d.stock.size()!=2 or d.units.size()<2: return false
	if d.get("side") not in [0,1] or d.get("scenario") not in [0,1]: return false
	for u in d.units:
		if not u is Dictionary or not u.get("n") in range(64) or not u.get("team") in [0,1]: return false
		for k in ["men","tanks","rank","id","army","fuel","ammo","food","morale","ap","arm","cmd"]:
			if not u.has(k): return false
	turn=d.turn
	side=d.side
	scenario=d.scenario
	objectives=[23,27,45] if scenario==0 else [19,24,27]
	units=d.units
	owner=d.owner
	stock=d.stock
	sites=d.sites
	result=d.result
	moves.clear()
	note="Campaign restored."
	return true
