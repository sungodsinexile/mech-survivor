extends "res://tests/probe_base.gd"
const Run = preload("res://campaign/run.gd")
const Store = preload("res://campaign/storage.gd")
const TEST_PATH = "user://campaign_probe.json"

func result(place := 1, crashes := 0, deaths := 0, armor := 0.0, seconds := 90.0) -> Dictionary:
	return {"place":place,"crashes":crashes,"deaths":deaths,"armor":armor,"time":seconds}

func _run() -> void:
	var c: Dictionary = Campaign.Config.snapshot()
	var error := Run.Calendar.validate(c)
	check("stock and Shipyard eligibility",error=="",error)
	if error != "":
		get_tree().quit(1)
		return
	var run := Run.new()
	run.start(c,"medium",42)
	var s := run.s
	check("seeded calendar",s.schedule == Run.Calendar.generate(c,42))
	for night in s.schedule:
		var ids := {}
		var pack := false
		for e in night:
			ids[e.id] = true
			pack = pack or e.mode=="pack"
		check("three courses and pack",ids.size()==3 and pack)
	var small := c.duplicate(true)
	small.pool = {"absent":1}
	check("missing course rejected",Run.Calendar.validate(small)!="")
	small.pool = {"speedway":2}
	check("missing medals rejected",Run.Calendar.validate(small)!="")
	small.pool = {"descent":2}
	check("one trial course valid",Run.Calendar.validate(small)=="")
	check("fallback pool",Run.Calendar.generate(small,1)[0].all(func(e): return e.id=="descent" and e.mode=="trial"))
	for i in 4:
		var trial := Run.new()
		trial.start(small,"light",9)
		trial.decide("start")
		trial.finish(result(0,0,0,0,[104.767,115.25,125.75,126.0][i]))
		check("medal "+str(i),trial.s.gross==c.medals[0][i] and trial.s.results[0].result==Run.MEDALS[i])
	small.pool = {"descent":2,"ridgeline":1}
	Run.Calendar.validate(small)
	for night in Run.Calendar.generate(small,22):
		check("independent flags",night.all(func(e): return (e.mode=="pack")== (e.id=="ridgeline")))
	var ids := [TrackCatalog.id_for("res://courses/Shipyard (1st level).tscn"),"ridgeline","descent"]
	for i in 3:
		s.schedule[0][i] = {"id":ids[i],"mode":"pack","payout":c.prizes[i]}
	check("start",run.decide("start"))
	run.finish(result(1,2,0,8.791))
	check("Shipyard",s.integrity==39 and s.gross==120 and s.results.back().wear==61)
	check("no duplicate result",not run.finish(result()) and s.results.size()==1)
	check("write",Store.write(s,TEST_PATH)==OK)
	run.s = Store.read(TEST_PATH)
	s = run.s
	check("resume exact calendar",s.phase=="decision" and s.schedule==Store.read(TEST_PATH).schedule and s.integrity==39)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	run.decide("continue")
	run.finish(result())
	check("Ridgeline",s.integrity==39 and s.gross==300)
	run.decide("continue")
	run.finish(result(3,0,0,4.654))
	check("Mountain",s.results.back().wear==28 and s.results.back().remaining==11 and s.results.back().prize==165)
	check("human night",s.nights[0].gross==465 and s.nights[0].repair==267 and s.balance==198 and s.integrity==100)
	check("settle once",not run.finish(result()) and not run.decide("leave") and run.advance() and not run.advance())
	for day in range(1,5):
		run.decide("start")
		run.finish(result(1,1))
		check("one patch",run.decide("patch") and not run.decide("patch") and s.patches==75 and s.integrity==100)
		run.finish(result())
		check("no full patch",not run.decide("patch"))
		run.decide("leave")
		run.advance()
	check("five days",s.phase=="summary" and s.totals.nights.left==4 and s.totals.patches==300 and s.totals.completed==11 and not run.decide("start"))
	c.pool = {"ridgeline":1}
	for place in range(1,7):
		run.start(c,"heavy",10)
		run.decide("start")
		run.finish(result(place,1))
		check("place %d"%place,run.s.gross==c.prizes[0][place-1])
	check("insufficient patch",not run.decide("patch"))
	run.decide("continue")
	run.finish(result(1,2,4))
	check("failure keeps earnings",run.s.balance==-280 and run.s.nights.back().reason=="failure" and run.s.results.back().prize==0)
	check("debt playable",run.advance() and run.decide("start"))
	var interrupted := result(0,1)
	interrupted.dnf = true
	run.finish(interrupted)
	check("retirement charges wear once",run.s.nights.back().reason=="retired" and run.s.balance==-292 and not run.finish(interrupted))
	run.start(c,"light",53)
	run.s.erase("livery")
	run.s.erase("sticker_bill")
	Run.Livery.ensure(run.s)
	var file: String = Run.Livery.designs().keys()[0]
	check("old save defaults",run.available()==0 and run.s.livery.spent==0)
	check("no free credit",not Run.Livery.change(run.s,"Plate",file))
	run.decide("start")
	check("race locked",not Run.Livery.change(run.s,"shell","Ivory"))
	run.finish(result(2,1))
	check("patch before sticker",run.patch_issue()=="")
	check("sticker can cost a patch",Run.Livery.change(run.s,"Plate",file) and not run.decide("patch"))
	check("no duplicate payment",not Run.Livery.change(run.s,"Plate",file) and run.available()==70)
	run.decide("leave")
	run.advance()
	check("night bill reset",run.s.balance==58 and run.s.sticker_bill==0)
	check("remove freely",Run.Livery.change(run.s,"Plate","") and run.s.balance==58)
	check("garage purchase",Run.Livery.change(run.s,"Plate",Run.Livery.designs().keys()[1]) and run.s.balance==33 and run.totals().stickers==50)
	run.s.livery.slots = {"Left":"","Right":file}
	Run.Livery.ensure(run.s)
	check("single legacy sticker",run.s.livery.slots.Plate==file and run.s.livery.owned.size()==2)
	run.s.livery.slots = {"Left":file,"Right":Run.Livery.designs().keys()[1]}
	Run.Livery.ensure(run.s)
	check("preserve both purchases",run.s.livery.slots.Plate==file and run.s.livery.owned.size()==2 and run.s.balance==33)
	get_tree().quit(1 if fails else 0)
