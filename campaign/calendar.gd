extends RefCounted

static func validate(c: Dictionary) -> String:
	if c.pool.is_empty(): return "Select courses in campaign/default.tres."
	if c.ai not in Game.AI_POLICIES: return "Unknown AI policy."
	var roster := str(c.roster).split(",",false)
	if roster.is_empty() or roster.size() >= Game.MAX_RACERS: return "Invalid roster size."
	for frame in roster:
		if frame not in Game.RIVAL_FRAME_CHOICES: return "Unknown rival frame."
	if c.days < 1 or c.events < 1 or c.racers < 2 or c.racers > Game.MAX_RACERS or c.integrity <= 0 or minf(c.pack_weight,c.trial_weight) <= 0:
		return "Check event counts, weights, racers and integrity."
	for key in ["patch_cost","patch_gain","repair","crash","death","armor"]:
		if c[key] < 0: return "Invalid "+key
	for table in [c.prizes,c.medals]:
		if table.is_empty(): return "Missing prize table."
		for row in table:
			if not row is Array or row.size() < 4: return "Incomplete prize row."
			for amount in row:
				if typeof(amount) not in [TYPE_FLOAT,TYPE_INT] or amount < 0: return "Invalid prize."
	c.courses = {}
	for id in c.pool:
		var flags := int(c.pool[id])
		if flags not in [1,2,3]: return "Invalid eligibility for "+id
		var laps := 1 if id == "descent" else RacePack.LAPS
		if id not in TrackCatalog.STOCK:
			var data := TrackCatalog.compile(id)
			if data == null: return "Missing course: "+id
			var issues := data.errors + data.session_errors(false,flags & 1 != 0)
			if data.is_test_road(): return "Section only: "+id
			if not issues.is_empty(): return id+" / "+issues[0]
			if not data.closed: laps = 1
		if flags & 2:
			var t = c.targets.get(id,[])
			if not t is Array or t.size()!=3: return "Set three trial times for "+id
			var prev := 0.0
			for seconds in t:
				if typeof(seconds) not in [TYPE_FLOAT,TYPE_INT] or seconds <= prev: return "Check medal order: "+id
				prev = seconds
		c.courses[id] = {"title":Race.course_name(id),"laps":laps}
	return ""

static func generate(c: Dictionary, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var ids: Array = c.pool.keys()
	ids.sort()
	var packs := ids.filter(func(id): return int(c.pool[id]) & 1)
	var nights := []
	var recent := []
	for day in int(c.days):
		var night := []
		var used := []
		var need_pack := not packs.is_empty()
		for slot in int(c.events):
			var choices := ids.filter(func(id): return id not in used)
			if choices.is_empty(): choices = ids.duplicate()
			var last_chance: bool = need_pack and slot == c.events-1
			if last_chance: choices = choices.filter(func(id): return id in packs)
			var best := -INF
			var event := {}
			for id in choices:
				for mode in ["pack","trial"]:
					var pack: bool = mode == "pack"
					if (int(c.pool[id]) & (1 if pack else 2)) == 0: continue
					if not pack and need_pack and (last_chance or (id in packs and choices.filter(func(other): return other in packs).size()==1)): continue
					var score := pow(rng.randf(),1.0/float(c[mode+"_weight"]))
					if recent.size():
						if recent.back().id == id: score -= 2.0
						if recent.back().mode == mode:
							if recent.back().id == id: score -= 4.0
							if recent.size()>1 and recent[-2].mode == mode: score -= 1.0
					if day and nights[-1][slot].id == id: score -= 0.35
					if score > best:
						best = score
						var table: Array = c.prizes if pack else c.medals
						event = {"id":id,"mode":mode,"title":c.courses[id].title,"laps":c.courses[id].laps,
							"payout":table[mini(slot,table.size()-1)],"targets":[] if pack else c.targets[id]}
			night.append(event)
			recent.append(event)
			used.append(event.id)
			if event.mode == "pack": need_pack = false
		nights.append(night)
	return nights
