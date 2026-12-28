extends RefCounted
const Livery = preload("livery.gd")
const Calendar = preload("calendar.gd")
const MEDALS = ["Gold","Silver","Bronze","Participation"]
var s := {}

func start(config: Dictionary, frame: String, seed_value: int) -> void:
	s = {"version":1,"config":config,"seed":seed_value,"frame":frame,"schedule":Calendar.generate(config,seed_value),
		"day":0,"slot":0,"phase":"garage","balance":config.balance,"integrity":config.integrity,
		"gross":0,"patches":0,"results":[],"decisions":[],"nights":[],"entered":0}
	Livery.ensure(s)

func event(offset := 0) -> Dictionary:
	return s.schedule[int(s.day)][int(s.slot)+offset]

func repair() -> int:
	return (s.config.integrity-s.integrity)*s.config.repair

func available() -> int:
	return s.gross-s.patches-s.get("sticker_bill",0)

func net() -> int:
	return available()-repair()

func patch_issue() -> String:
	if s.integrity >= s.config.integrity: return "Already at full integrity"
	if available() < s.config.patch_cost: return "Insufficient night winnings"
	return ""

func decide(action: String, seconds := 0.0) -> bool:
	if s.phase == "garage":
		if action != "start": return false
	elif s.phase == "decision":
		if action not in ["leave","continue","patch"]: return false
		if action == "patch" and patch_issue() != "": return false
	else: return false
	s.decisions.append({"day":s.day+1,"slot":s.slot+1,"action":action,"seconds":seconds,
		"integrity":s.integrity,"balance":s.balance,"available":available(),"net":net(),"repair":repair()})
	if action == "leave":
		_close("left")
		return true
	if action == "patch":
		s.patches += s.config.patch_cost
		s.integrity = mini(s.config.integrity,s.integrity+s.config.patch_gain)
	if action != "start": s.slot += 1
	s.phase = "racing"
	s.entered += 1
	return true

func finish(r: Dictionary) -> bool:
	if s.phase != "racing": return false
	var e := event()
	var c: Dictionary = s.config
	var costs := [r.crashes*c.crash,r.deaths*c.death,roundi(r.armor*c.armor)]
	var wear := int(costs[0]+costs[1]+costs[2])
	var before := int(s.integrity)
	s.integrity = maxi(0,before-wear)
	var tier := int(r.place)-1
	var label := "P%d" % r.place
	if e.mode == "trial":
		tier = 0
		while tier < 3 and r.time > e.targets[tier]: tier += 1
		label = MEDALS[tier]
	var dnf: bool = r.get("dnf",false)
	if dnf: label = "DNF"
	var prize := 0
	if not dnf and s.integrity > 0 and tier >= 0 and tier < e.payout.size():
		prize = e.payout[tier]
	if dnf:
		s.decisions.append({"action":"retire","day":s.day+1,"slot":s.slot+1,"balance":s.balance,
			"integrity":s.integrity,"available":available(),"repair":repair(),"net":net()})
	s.gross += prize
	s.results.append({"day":s.day+1,"slot":s.slot+1,"event":e,"race":r,"costs":costs,
		"wear":wear,"lost":before-s.integrity,"remaining":s.integrity,"result":label,"prize":prize,
		"gross":s.gross,"repair":repair(),"net":net(),"patches":s.patches})
	if s.integrity == 0: _close("failure")
	elif dnf: _close("retired")
	elif s.slot+1 == c.events: _close("completed")
	else: s.phase = "decision"
	return true

func _close(reason: String) -> void:
	s.balance += net()
	s.nights.append({"day":s.day+1,"reason":reason,"stickers":s.get("sticker_bill",0),"gross":s.gross,"patches":s.patches,
		"repair":repair(),"net":net(),"balance":s.balance})
	s.day += 1
	s.slot = 0
	s.gross = 0
	s.patches = 0
	s.sticker_bill = 0
	s.integrity = s.config.integrity
	s.phase = "night"
	if s.day == s.config.days: s.totals = totals()

func advance() -> bool:
	if s.phase != "night": return false
	s.phase = "summary" if s.day == s.config.days else "garage"
	return true

func totals() -> Dictionary:
	var t := {"stickers":s.get("livery",{}).get("spent",0),"balance":s.balance,"entered":s.entered,"completed":0,"wins":0,"podiums":0,
		"gross":0,"patches":0,"repair":0,"crashes":0,"deaths":0,"armor":0.0,
		"trials":[0,0,0,0],"nights":{"completed":0,"left":0,"retired":0,"failure":0}}
	for n in s.nights:
		t.nights[n.reason] += 1
		for key in ["gross","patches","repair"]: t[key] += n[key]
	for row in s.results:
		for key in ["crashes","deaths","armor"]: t[key] += row.race[key]
		if row.result == "DNF": continue
		t.completed += 1
		if row.event.mode == "trial": t.trials[MEDALS.find(row.result)] += 1
		else:
			if row.race.place == 1: t.wins += 1
			if row.race.place <= 3: t.podiums += 1
	return t
