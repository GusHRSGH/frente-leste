extends SceneTree
const Model = preload("res://scripts/core/front_model.gd")
func _init():
	for s in 2:
		for side in 2:
			var m=Model.new()
			m.new_game(s,side)
			assert(m.points.size()==64 and m.units.size()==22)
			for e in m.roads:
				assert(e[0] in m.adj[e[1]])
			for n in 64:
				if n%8==7*side: assert(n in m.connected(side))
			var army=m.units.filter(func(u):return u.team==side)
			var count=0
			for u in army: count+=u.men
			var idx=m.units.find(army[0])
			var u=m.units[idx]
			var dest=-1
			for n in m.adj[u.n]:
				if m.owner[n]==side and m.at(n)<0:
					dest=n
					break
			if dest>=0:
				m.split(idx,dest)
				assert(m.units.size()==23)
				m.units[22].ap=1
				m.merge(22,idx)
				var after=0
				for v in m.units:
					if v.team==side: after+=v.men
				assert(count==after)
			var cf=ConfigFile.new()
			cf.set_value("atlas","state",m.snapshot())
			var restore=ConfigFile.new()
			assert(restore.parse(cf.encode_to_text())==OK)
			m=Model.new()
			assert(m.restore(restore.get_value("atlas","state")))
			assert(m.objectives.size()==3)
			assert(m.stamp().hour==6)
			m.enemy_turn()
			assert(m.stamp().hour==18)
			for t in 120:
				if m.result!="": break
				for j in m.units.size():
					var a=m.units[j]
					if a.team!=side or a.men==0: continue
					for n in m.adj[a.n]:
						if not m.can(j,n): continue
						var b=m.at(n)
						if b>=0: m.engage(j,b)
						elif m.owner[n]!=side: m.move(j,n)
						else: continue
						break
				m.enemy_turn()
				var occupied=[]
				for v in m.units:
					if v.men<=0: continue
					assert(v.n not in occupied)
					assert(v.team==m.owner[v.n])
					occupied.append(v.n)
			assert(m.result!="")
			print("PASS ",s," / ",side,"  ",m.turn,"  ",m.result)
	var m=Model.new()
	m.new_game(0,0)
	var i=m.at(25)
	var j=m.at(26)
	m.engage(i,j,0,[5,9],[1,2])
	assert(m.units[i].men==6195 and m.units[j].men==6191)
	assert(m.units[i].tanks==95 and m.units[j].tanks==94)
	assert(m.units[i].ap==0)
	print("CASUALTIES PASS")
	quit()