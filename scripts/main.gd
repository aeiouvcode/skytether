extends Node3D
## SKYTETHER: builds the world, routes input, runs crime encounters and district sync.

var city: City
var traffic: Traffic
var hero: Hero
var rig: Node3D
var arm: SpringArm3D
var cam: Camera3D
var hud: Hud
var pad: TouchPad
var yaw := 0.0
var door_yaw := 0.0
var hero_orient_log := false
var pitch := -0.22
var manual_t := 0.0
var touch_mode := false
var demo := false
var qa_freeze := false
var demo_t := 0.0
var demo_hold := 0.0
var demo_frames := 0
var shot_every := 0
var demo_max := 480
# C38 QA-only measurement flags (no visual change to normal runs)
var qa_hide_hero := false
var qa_hide_peds := false
var qa_hudrects := false
var qa_freeze_world := false
var qa_report := false
var web_max_touch := -1
var qa_boot_printed := false
var qa_world_frozen := false
var qa_frames := 0
var qa_freeze_at := 30
var qa_hud_done := false
var shot_frames: Array = [60, 180, 300, 420]
var qa_hide_hero_at := -1
var qa_hide_peds_at := -1
var qa_dpr := 0.0
var evt_shot := ""
var evt_delay := 0
var cam_track := 0.0
var bench_dts: Array = []
var crime: Dictionary = {}
var crime_wait := 2.0
var crimes_stopped := 0
var crimes_fled := 0
var xp := 0
var enc: Dictionary = {}
var runners: Array = []
var drone: Node3D = null
var bag: Node3D = null
var demo_air := false
var tree_view := ""
var demo_car := false
var qa_car_pos := Vector3.ZERO
var demo_street := false   # QA-only: pinned roadside vantage for traffic/blob-shadow proof frames
var demo_foot := false   # QA-only: pinned view straight at a building foot across the sidewalk (AO pair proof)
var demo_duo := false   # QA-only: pinned view of adjacent brick + glass towers (facade-variety proof)
var demo_door := false   # QA-only: pinned closeup of the nearest CPU-discoverable entrance bay
var car_bump := 0.0
var synced := [false, false, false, false]
var cur_district := -1
var district_cool := 0.0
var rng := RandomNumberGenerator.new()
var synth: Synth
var started := false
var step_phase := 0.0
var last_status := ""
var marker_mat := U.emissive(Color(1.0, 0.18, 0.2), 2.5)
var beam_mat := U.unshaded(Color(1.0, 0.2, 0.2, 0.22), true)
var runner_mat := U.mat(Color(0.4, 0.07, 0.09), 0.75)
var skin_mat := U.mat(Color(0.72, 0.55, 0.42), 0.8)
var loot_mat := U.emissive(Color(1.0, 0.72, 0.2), 1.6)
const CRIME_NAMES := [["STREET THEFT", "Bag snatch in progress"], ["MUGGING", "Civilian cornered"],
	["CAR PURSUIT", "Stolen vehicle fleeing"], ["STOREFRONT ROBBERY", "Alarm tripped"],
	["SKY SNATCH", "Drone hauling stolen goods"]]

func _ready() -> void:
	rng.randomize()
	var args := OS.get_cmdline_user_args()
	demo = "--demo" in args
	demo_air = "--air" in args
	tree_view = "park" if "--treepark" in args else ("street" if "--treestreet" in args else "")
	demo_car = "--car" in args
	demo_street = "--street" in args or demo_car or tree_view != ""
	demo_foot = "--foot" in args
	demo_duo = "--duo" in args
	demo_door = "--door" in args
	qa_hide_hero = "--qa-hide-hero" in args
	qa_hide_peds = "--qa-hide-peds" in args
	qa_hudrects = "--qa-hudrects" in args
	qa_freeze_world = "--qa-freeze-world" in args
	for a in args:
		if a.begins_with("--qa-freeze-at="):
			qa_freeze_at = int(a.get_slice("=", 1))
		elif a.begins_with("--qa-dpr="):
			qa_dpr = float(a.get_slice("=", 1))
		elif a.begins_with("--qa-hide-hero-at="):
			qa_hide_hero_at = int(a.get_slice("=", 1))
		elif a.begins_with("--qa-hide-peds-at="):
			qa_hide_peds_at = int(a.get_slice("=", 1))
		elif a.begins_with("--shot-frames="):
			shot_frames = []
			for v in a.get_slice("=", 1).split(","):
				shot_frames.append(int(v))
	if "--orientlog" in args:
		hero_orient_log = true
	if "--peds" in args:
		demo_street = true   # CLI --extra carries a single flag; --peds implies the street vantage
	for a in args:
		if a.begins_with("--shot-every="):
			shot_every = int(a.get_slice("=", 1))
		elif a.begins_with("--demo-max="):
			demo_max = int(a.get_slice("=", 1))
		elif a.begins_with("--audiodump="):
			audiodump_path = a.get_slice("=", 1)
		elif a.begins_with("--motion-out="):
			motion_out = a.get_slice("=", 1)
		elif a.begins_with("--replay="):
			replay_path = a.get_slice("=", 1)
	if demo and demo_air:
		crime_wait = 0.5   # QA reel: get the drone on camera early
	touch_mode = "--touch" in args
	web_max_touch = -1
	if OS.has_feature("web"):
		# read the query string without eval, so the strict CSP (no unsafe-eval) holds
		var loc = JavaScriptBridge.get_interface("location")
		var q = str(loc.search) if loc != null else ""
		if q != "":
			demo = demo or q.find("demo=1") != -1
			demo_air = demo_air or q.find("air=1") != -1
			touch_mode = q.find("touch=1") != -1
		# C39: neither the query param nor DisplayServer.is_touchscreen_available() fires on a
		# real phone browser, so the web build greeted phone users with "CLICK TO PLAY" and a
		# WASD hint. navigator.maxTouchPoints is the standard capability test and is a plain
		# property read, so the strict CSP still holds.
		var nav = JavaScriptBridge.get_interface("navigator")
		if nav != null:
			var mt = nav.maxTouchPoints
			web_max_touch = int(mt) if mt != null else 0
			touch_mode = touch_mode or web_max_touch > 0
		# C39: browser QA reporting. Console output is the only channel out of a canvas page,
		# so markers are printed only when the URL asks for them (qa=1).
		qa_report = q.find("qa=1") != -1
	touch_mode = touch_mode or DisplayServer.is_touchscreen_available()
	if "--qa-touch-report" in args:
		print("SKYTOUCH maxTouchPoints=", web_max_touch, " engine_touch=", DisplayServer.is_touchscreen_available(), " touch_mode=", touch_mode)
	_inputs()
	_environment()
	city = City.new()
	add_child(city)
	city.build()
	if "--probe" in args:
		for b in city.buildings:
			var r: Rect2 = b["rect"]
			print("PROBE x=", snappedf(r.get_center().x, 0.1), " z=", snappedf(r.get_center().y, 0.1), " d=", b["district"], " style=", b.get("style", -1), " h=", b["h"], " w=", snappedf(r.size.x, 0.1))
		get_tree().quit()
		return
	if "--treeaudit" in args:
		var rows := []
		for node in city.find_children("*", "MultiMeshInstance3D", true, false):
			var mm: MultiMesh = node.multimesh
			var digest: int = 0
			var first_transform := ""
			for i in mm.instance_count:
				var xf: Transform3D = mm.get_instance_transform(i)
				if i == 0: first_transform = str(xf)
				digest = hash(str(digest) + str(xf))
			var tris := 0
			for j in mm.mesh.get_surface_count():
				var arrays: Array = mm.mesh.surface_get_arrays(j)
				var indices = arrays[Mesh.ARRAY_INDEX]
				tris += (indices.size() if indices != null else arrays[Mesh.ARRAY_VERTEX].size())/3
			rows.append({"name":str(node.name),"instances":mm.instance_count,"triangles_each":tris,"transform_hash":digest,"first_transform":first_transform})
		print("TREEAUDIT " + JSON.stringify({"rng_state":str(city.rng.state),"rows":rows}))
		set_process(false)
		get_tree().quit()
		return
	if "--geomprobe" in args:
		# QA-only: per-mesh triangle census (multimesh instances multiplied) for geometry optimization targeting
		var rows: Array = []
		var total := 0
		for node in find_children("*", "MultiMeshInstance3D", true, false):
			var mmi: MultiMeshInstance3D = node
			if mmi.multimesh == null or mmi.multimesh.mesh == null:
				continue
			var m := mmi.multimesh.mesh
			var tris := 0
			for s in m.get_surface_count():
				var idx = m.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
				var vc: int = m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size()
				tris += (idx.size() if idx != null else vc) / 3
			var inst := mmi.multimesh.instance_count
			total += tris * inst
			rows.append([tris * inst, "MM %s parent=%s mesh=%s tris=%d x%d total=%d shadow=%d first=%s" % [mmi.name, mmi.get_parent().name, mmi.multimesh.mesh.get_class(), tris, inst, tris * inst, mmi.cast_shadow, str(mmi.multimesh.get_instance_transform(0).origin)]])
		for node in find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = node
			if mi.mesh == null:
				continue
			var tris := 0
			for s in mi.mesh.get_surface_count():
				var idx = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
				var vc: int = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size()
				tris += (idx.size() if idx != null else vc) / 3
			total += tris
			if tris >= 100:
				rows.append([tris, "MESH %s tris=%d shadow=%d" % [mi.name, tris, mi.cast_shadow]])
		rows.sort()
		rows.reverse()
		print("GEOM TOTAL ", total)
		for r in rows:
			print("GEOM ", r[1])
		get_tree().quit()
		return
	traffic = Traffic.new()
	add_child(traffic)
	traffic.build(city, 110 if touch_mode else 150, 150 if touch_mode else 220)
	if (demo_street or demo_foot) and "--peds" in args:
		traffic.qa_peds_near(city.line(4), city.line(5) + 12.0)
	if qa_hide_peds:
		traffic.ped_mm.visible = false
	hero = Hero.new()
	hero.sag_log = "--saglog" in args
	hero.orient_log = hero_orient_log
	add_child(hero)
	if qa_hide_hero:
		hero.visible = false
	if hero_orient_log or replay_path != "":
		# C23c/C25: guard pixel evidence and replay samples are captured on frame_post_draw -
		# actual rendered frames with their physics-tick identity, not stale mid-physics readback
		RenderingServer.frame_post_draw.connect(_on_frame_post_draw)
	hero.landed.connect(_on_landed)
	synth = Synth.new()
	add_child(synth)
	hero.web_fired.connect(synth.web)
	hero.web_released.connect(synth.whoosh)
	if audiodump_path != "":
		# QA-only (C33): render the production synth mix offline to a 16-bit mono WAV.
		# Deterministic (fixed seed), no audio server or ALSA involved.
		synth.rng.seed = 7
		synth.speed = 22.0   # representative swing-speed wind feed for the bed mix
		var total := int(Synth.RATE * 3.0)
		var f := FileAccess.open(audiodump_path, FileAccess.WRITE)
		assert(f != null, "audiodump cannot open output")
		var data_bytes := total * 2
		f.store_buffer("RIFF".to_ascii_buffer()); f.store_32(36 + data_bytes); f.store_buffer("WAVE".to_ascii_buffer())
		f.store_buffer("fmt ".to_ascii_buffer()); f.store_32(16); f.store_16(1); f.store_16(1)
		f.store_32(int(Synth.RATE)); f.store_32(int(Synth.RATE) * 2); f.store_16(2); f.store_16(16)
		f.store_buffer("data".to_ascii_buffer()); f.store_32(data_bytes)
		var peak := 0.0
		var fired := {}
		for i in total:
			var t := float(i) / Synth.RATE
			if t >= 0.5 and not fired.has("web"): synth.web(); fired["web"] = true
			if t >= 1.2 and not fired.has("whoosh"): synth.whoosh(); fired["whoosh"] = true
			if t >= 2.0 and not fired.has("thud"): synth.thud(12.0); fired["thud"] = true
			if t >= 2.5 and not fired.has("chime"): synth.chime(); fired["chime"] = true
			var y: float = synth.mix_frame()
			peak = max(peak, absf(y))
			f.store_16(int(clamp(y, -1.0, 1.0) * 32767.0) & 0xFFFF)
		f.close()
		print("AUDIODUMP path=", audiodump_path, " frames=", total, " peak_dbfs=", snappedf(20.0 * log(peak) / log(10.0), 0.01))
		set_process(false)
		get_tree().quit()
		return
	var start := Vector3(city.line(4), 0.3, city.line(6) - 20.0)
	if demo and not demo_street and not demo_foot and not demo_duo and not demo_door:
		start = Vector3(city.line(4), 26.0, city.line(8) - 30.0)
		hero.velocity = Vector3(0, 2, -22)
	elif demo_door:
		# C29 production-selected physical hardware location, same point used by QA.
		var door_pos: Vector3 = city.entrance_pos
		var door_n: Vector3 = city.entrance_normal
		start = door_pos + door_n * 5.0 + Vector3(door_n.z, 0.0, -door_n.x) * 2.5 + Vector3(0.0, 0.3, 0.0)
		door_yaw = atan2(door_n.x, door_n.z)

	elif demo_street or demo_foot:
		start = Vector3(city.line(4) + 9.0, 0.3, city.line(5) + 12.0)   # sidewalk just short of an intersection, so red-phase car queues sit in frame
	elif demo_duo:
		start = Vector3(0.0, 0.3, -120.0)   # mid-road on the z=-120 street: masonry tower (-15,-160) and glass tower (15,-160) side by side ahead
	if demo_car:
		for e in traffic.cars:
			if e.kind == 0:
				e.lane = [1, city.line(4)]
				e.off = 3.5
				e.s = city.line(5) + 8.0
				e.dir = -1.0
				e.stopped = true
				qa_car_pos = traffic.lane_pos(e.lane, e.s, e.off)
				break
	hero.global_position = start
	yaw = 0.0
	_camera()
	hud = Hud.new()
	add_child(hud)
	hud.build(get_world_3d())
	if "--qa-hide-hud" in args:
		hud.visible = false
	hud.mute_btn.pressed.connect(_on_mute)
	if touch_mode:
		pad = TouchPad.new()
		hud.add_child(pad)
		get_viewport().scaling_3d_scale = 0.75
	get_viewport().scaling_3d_scale = 0.85   # raster is the bottleneck on weak GPUs; slight softness, real speed
	get_viewport().size_changed.connect(_resized)
	_resized()   # C38: apply the HUD type scale at startup, not only on a later resize
	started = demo or replay_active
	hud.set_start_prompt(not started, touch_mode)
	if replay_active: hud.visible = false
	_load()
	if "--qa-freeze" in args:
		# QA-only (C34): freeze the autopilot so a camera capture shows restored state with no
		# gameplay progression - no crime stops, no district syncs, no save writes, at any fps.
		qa_freeze = true
	if "--qa-sync0" in args:
		# QA-only: mark district 0 synced through the same statements the encounter win path uses,
		# so a two-process run can prove the synced field round-trips through the save file
		synced[0] = true
		city.district_fog[0].visible = false
		for b in city.beacons:
			if b.district == 0:
				b.node.get_node("Beam").visible = false
		_save()
	if "--loadreport" in args:
		# QA-only: print the state _load restored and quit before any gameplay - deterministic restore probe
		print("LOADREPORT " + JSON.stringify({"xp": xp, "crimes": crimes_stopped, "synced": synced}))
		get_tree().quit()
		return
	if "--fallbacktest" in args:
		var max_step := 0.0
		var previous := Basis.IDENTITY
		var target := Basis(Vector3.UP, deg_to_rad(167.0))
		var ticks := 0
		for i in 24:
			var current: Basis = hero._continuous_fallback(previous, target, 1.0/60.0, i == 0)
			var step := rad_to_deg(previous.get_rotation_quaternion().angle_to(current.get_rotation_quaternion()))
			max_step = max(max_step, step)
			assert(step <= 12.01, "fallback step exceeded cap")
			assert(_basis_sane(current), "fallback basis invalid")
			previous = current
			if not hero.fallback_recovering:
				ticks = i+1
				break
		assert(ticks > 1 and ticks <= 15, "fallback did not converge")
		assert(previous.is_equal_approx(target), "fallback target not reached")
		var plain: Basis = hero._continuous_fallback(Basis.IDENTITY, target, 1.0/60.0, false)
		assert(plain.is_equal_approx(target), "ordinary reversal changed")
		print("FALLBACKTEST PASS max_deg=", max_step, " converge_ticks=", ticks, " ordinary_reversal=unchanged")
		get_tree().quit()
		return
	if "--orienttest" in args:
		# QA-only (C22): drive hero._orient with degenerate inputs; assert a finite orthonormal
		# basis after every case. Exits nonzero on any failure so the CLI can assert rc==0.
		var fails := 0
		var cases: Array = []
		# C23: fixture reset between cases - sequential cases share hero state, so each case starts
		# from a known fixture and a failure is attributable to that case alone
		var reset := func() -> void:
			hero.st = Hero.St.GROUND
			hero.velocity = Vector3.ZERO
			hero.face = Vector3.FORWARD
			hero.sprint = false
			hero.wall_n = Vector3.ZERO
			hero.anchor = Vector3.ZERO
			hero.model.global_transform.basis = Basis.IDENTITY
		# 1. ground, zero velocity, no input: dir falls back to face (baseline)
		reset.call()
		hero.st = Hero.St.GROUND; hero.velocity = Vector3.ZERO; hero.face = Vector3.FORWARD
		cases.append("ground-zero")
		hero._orient(0.016)
		if not _basis_sane(hero.model.global_transform.basis): fails += 1; cases[-1] += " FAIL"
		# 2. face parallel to up: slide projection is zero, exercises the perpendicular fallback
		reset.call()
		hero.face = Vector3.UP; hero.velocity = Vector3.ZERO
		cases.append("parallel-face-up")
		hero._orient(0.016)
		if not _basis_sane(hero.model.global_transform.basis): fails += 1; cases[-1] += " FAIL"
		# 3. previous basis antiparallel to target up: slerp midpoint is degenerate, exercises the snap
		reset.call()
		hero.face = Vector3.FORWARD
		hero.model.global_transform.basis = Basis.from_euler(Vector3(PI, 0.0, 0.0))
		cases.append("antiparallel-up")
		hero._orient(0.016)
		if not _basis_sane(hero.model.global_transform.basis): fails += 1; cases[-1] += " FAIL"
		# 4. swing with anchor just below chest: target up ~ -UP (antiparallel swing), zero horizontal speed
		reset.call()
		hero.st = Hero.St.SWING; hero.velocity = Vector3.ZERO; hero.anchor = hero.chest() + Vector3(0.0, -0.5, 0.0)
		cases.append("swing-inverted-up")
		hero._orient(0.016)
		hero._orient(0.016)   # second tick: previous basis now near the inverted up
		if not _basis_sane(hero.model.global_transform.basis): fails += 1; cases[-1] += " FAIL"
		# 5. wall with vertical wall normal + sprint rise: up becomes parallel to the wall-slide dir
		reset.call()
		hero.st = Hero.St.WALL; hero.wall_n = Vector3.UP; hero.sprint = true; hero.velocity = Vector3(0.0, 5.0, 0.0)
		cases.append("wall-vertical-normal")
		hero._orient(0.016)
		if not _basis_sane(hero.model.global_transform.basis): fails += 1; cases[-1] += " FAIL"
		# 6. transition sweep: ground -> swing -> wall -> ground with ordinary inputs, watching for pose
		reset.call()
		# snaps. C23: the metric is the FULL-orientation quaternion angle per tick (covers yaw/roll, not
		# just the up axis), with per-state maxima tied to tick IDs. Threshold reasoning: face and up each
		# blend at most t = 1-exp(-10*0.016) = 0.148 of their remaining gap per tick (observed sweep
		# entry maximum 55.3 deg at 0.017 dt, same magnitude on the old code's continuous slerps).
		# C23 verdict:
		# the 60 deg/tick threshold is EMPIRICAL only - near-parallel projection/normalization can
		# amplify small vector changes into large basis rotation, so no structural separation proof is
		# claimed; it is a regression gate tuned above observed continuous motion.
		hero.sprint = false
		var last_q: Quaternion = hero.model.global_transform.basis.get_rotation_quaternion()
		var snap := false
		for s in [Hero.St.GROUND, Hero.St.SWING, Hero.St.WALL, Hero.St.GROUND]:
			hero.st = s
			# non-antiparallel wall normal: sweeping THROUGH designed-snap transitions would measure
			# the snap branch, not blend continuity; antiparallel reversals get dedicated cases 12/13
			hero.wall_n = Vector3(0.3, 0.0, 0.95).normalized() if s == Hero.St.WALL else Vector3.ZERO
			hero.anchor = hero.chest() + Vector3(2.0, 6.0, 1.0)
			hero.velocity = Vector3(6.0, 1.0, 0.0)
			var smax := 0.0
			var stick := -1
			for i in 30:
				hero._orient(0.016)
				var b: Basis = hero.model.global_transform.basis
				var q: Quaternion = b.get_rotation_quaternion()
				var deg := rad_to_deg(2.0 * acos(clamp(abs(last_q.dot(q)), 0.0, 1.0)))
				if not _basis_sane(b): fails += 1; snap = true
				elif deg > 60.0: snap = true
				if deg > smax: smax = deg; stick = i
				last_q = q
			print("TRANSMAX st=", s, " max_deg=", snapped(smax, 0.01), " tick=", stick)
		cases.append("transition-sweep" + (" FAIL" if snap else ""))
		# 7. regression pin crafted from the observed defect inputs (previous up denormalized +
		# near-parallel face). C23 verdict: it does NOT fail the old code path, so it is a
		# regression pin only, not a reproduction of the defect - no reproduction claim is made.
		reset.call()
		hero.st = Hero.St.GROUND; hero.sprint = false; hero.velocity = Vector3.ZERO
		var d := Vector3(-0.999307, 0.0, 0.000012)
		var bx := d.cross(Vector3.UP).normalized()
		hero.model.global_transform.basis = Basis(bx, d, bx.cross(d).normalized())
		hero.face = d
		cases.append("denormalized-prev-parallel")
		hero._orient(0.016)
		if not _basis_sane(hero.model.global_transform.basis): fails += 1; cases[-1] += " FAIL"
		# 8-11. invalid-input coverage (C23): these FAIL on the pre-C22 code path (Basis.looking_at with
		# NaN/zero/scaled inputs produces a broken basis), so unlike cases 1-7 they are falsifying.
		reset.call()
		hero.st = Hero.St.GROUND; hero.sprint = false; hero.velocity = Vector3.ZERO
		hero.face = Vector3(NAN, 0.0, 0.0)
		cases.append("nan-face")
		hero._orient(0.016)
		if not _basis_sane(hero.model.global_transform.basis): fails += 1; cases[-1] += " FAIL"
		reset.call()
		hero.face = Vector3.ZERO
		cases.append("zero-face")
		hero._orient(0.016)
		if not _basis_sane(hero.model.global_transform.basis): fails += 1; cases[-1] += " FAIL"
		reset.call()
		hero.face = Vector3(50.0, 0.0, 0.0)   # scaled input: length bounds must reject, not normalize-and-accept
		cases.append("scaled-face")
		hero._orient(0.016)
		var b8: Basis = hero.model.global_transform.basis
		if not _basis_sane(b8): fails += 1; cases[-1] += " FAIL"
		# invalid previous basis (NaN y-axis) must trigger the prev-up reset, not poison the blend
		reset.call()
		hero.face = Vector3.FORWARD
		hero.model.global_transform.basis = Basis(Vector3.RIGHT, Vector3(0.0, NAN, 0.0), Vector3.BACK)
		cases.append("nan-prev-basis")
		hero._orient(0.016)
		if not _basis_sane(hero.model.global_transform.basis): fails += 1; cases[-1] += " FAIL"
		# NaN target up via swing anchor at infinity-offset: exercises up-sanitize
		reset.call()
		hero.st = Hero.St.SWING; hero.velocity = Vector3.ZERO
		hero.anchor = hero.chest() + Vector3(NAN, 1.0, 0.0)
		cases.append("nan-swing-up")
		hero._orient(0.016)
		if not _basis_sane(hero.model.global_transform.basis): fails += 1; cases[-1] += " FAIL"
		# 12. designed face reversal (pre-C22 behavior: antiparallel face target snaps instantly).
		# The snap tick is exempt from the 30-deg rule by design; every later tick must be bounded
		# and the basis must stay sane throughout.
		reset.call()
		hero.st = Hero.St.GROUND; hero.sprint = false
		hero.face = Vector3.RIGHT; hero.velocity = Vector3(6.0, 0.0, 0.0)
		hero._orient(0.016); hero._orient(0.016)
		last_q = hero.model.global_transform.basis.get_rotation_quaternion()
		hero.velocity = Vector3(-6.0, 0.0, 0.0)
		var rev_ok := true
		for i in 10:
			hero._orient(0.016)
			var br: Basis = hero.model.global_transform.basis
			var qr: Quaternion = br.get_rotation_quaternion()
			var degr := rad_to_deg(2.0 * acos(clamp(abs(last_q.dot(qr)), 0.0, 1.0)))
			if not _basis_sane(br): fails += 1; rev_ok = false
			if i > 0 and degr > 30.0: fails += 1; rev_ok = false
			last_q = qr
		cases.append("face-reversal-snap" + ("" if rev_ok else " FAIL"))
		# 13. up reversal: swing anchor flips overhead -> below, so the target up reverses ~180 deg.
		# C23 rot-step keeps this CONTINUOUS (unlike the C22 snap): with the face settled by a long
		# warmup, the composed per-tick delta is the up motion alone and must stay <= 30 deg.
		reset.call()
		hero.st = Hero.St.SWING; hero.velocity = Vector3(0.0, 0.0, 6.0)
		hero.anchor = hero.chest() + Vector3(0.0, 5.0, 0.0)
		for i in 15:
			hero._orient(0.016)
		last_q = hero.model.global_transform.basis.get_rotation_quaternion()
		hero.anchor = hero.chest() + Vector3(0.0, -5.0, 0.0)
		var upmax := 0.0
		var uptick := -1
		for i in 30:
			hero._orient(0.016)
			var bu: Basis = hero.model.global_transform.basis
			var qu: Quaternion = bu.get_rotation_quaternion()
			var degu := rad_to_deg(2.0 * acos(clamp(abs(last_q.dot(qu)), 0.0, 1.0)))
			if not _basis_sane(bu): fails += 1
			if degu > upmax: upmax = degu; uptick = i
			last_q = qu
		print("UPREV max_deg=", snapped(upmax, 0.01), " tick=", uptick)
		if upmax > 30.0: fails += 1
		cases.append("up-reversal-continuity" + (" FAIL" if upmax > 30.0 else ""))
		# 14. explicit Inf inputs (C23 gap: cases had NaN but no Inf)
		reset.call()
		hero.face = Vector3(INF, 0.0, 0.0)
		cases.append("inf-face")
		hero._orient(0.016)
		if not _basis_sane(hero.model.global_transform.basis): fails += 1; cases[-1] += " FAIL"
		reset.call()
		hero.st = Hero.St.SWING; hero.velocity = Vector3.ZERO
		hero.anchor = hero.chest() + Vector3(INF, 1.0, 0.0)
		cases.append("inf-swing-up")
		hero._orient(0.016)
		if not _basis_sane(hero.model.global_transform.basis): fails += 1; cases[-1] += " FAIL"
		# 15-16. accepted non-unit inputs are NORMALIZED before angular math (C23: the [0.5, 2]
		# acceptance band must not leak magnitude into dot/axis calculations). nonunit-face checks
		# BRANCH SELECTION VIA RESULT (C23c): a 1.5-length face at 40 deg must take the slerp branch
		# (dot = cos40 = 0.766 < 0.999) and move t*40 = 5.92 deg in one tick; unnormalized it reads
		# dot 1.149 and takes the lerp branch, moving ~2.3 deg - the angle assertion separates them.
		reset.call()
		hero.face = Vector3(1.5, 0.0, 0.0)   # inside the band: accepted, must be normalized
		hero.velocity = Vector3(cos(deg_to_rad(40.0)), 0.0, sin(deg_to_rad(40.0))) * 5.0   # dir at 40 deg
		cases.append("nonunit-face")
		hero._orient(0.016)
		var fang := rad_to_deg(hero.face.angle_to(Vector3.RIGHT))
		if not _basis_sane(hero.model.global_transform.basis) or abs(hero.face.length() - 1.0) > 0.01 or abs(fang - 5.92) > 0.5:
			fails += 1; cases[-1] += " FAIL"
		print("NONUNIT face_len=", snapped(hero.face.length(), 0.001), " angle_deg=", snapped(fang, 0.01), " expect=5.92")
		reset.call()
		var bx2 := Vector3.RIGHT * 1.6
		var by2 := Vector3.UP * 1.6
		hero.model.global_transform.basis = Basis(bx2, by2, bx2.cross(by2))   # prev-up length 1.6: accepted band
		cases.append("nonunit-prev-up")
		hero._orient(0.016)
		var bnu: Basis = hero.model.global_transform.basis
		if not _basis_sane(bnu): fails += 1; cases[-1] += " FAIL"
		print("ORIENTTEST " + ("PASS" if fails == 0 and not snap else "FAIL") + " cases=" + ", ".join(cases))
		get_tree().quit(0 if fails == 0 and not snap else 1)
		return
	_resized()

func _basis_sane(b: Basis) -> bool:
	# QA-only (C22 orienttest): finite, unit axes, mutually orthogonal within 1%
	if not (b.x.is_finite() and b.y.is_finite() and b.z.is_finite()):
		return false
	if abs(b.x.length() - 1.0) > 0.01 or abs(b.y.length() - 1.0) > 0.01 or abs(b.z.length() - 1.0) > 0.01:
		return false
	return abs(b.x.dot(b.y)) <= 0.01 and abs(b.y.dot(b.z)) <= 0.01 and abs(b.x.dot(b.z)) <= 0.01

func _device_pixel_ratio() -> float:
	# QA override first; then the real browser DPR (property read, no eval - CSP safe); native = 1
	if qa_dpr > 0.0:
		return qa_dpr
	if OS.has_feature("web"):
		var w = JavaScriptBridge.get_interface("window")
		if w != null:
			var d: float = float(w.devicePixelRatio)
			if d >= 1.0:
				return d
	return 1.0

func _resized() -> void:
	var win := get_window()
	var real := Vector2(win.size)
	var s: float = clamp(min(real.x, real.y) / 620.0, 0.6, 3.0)
	win.content_scale_size = Vector2i(real / s)
	var logical := real / s
	# C38: HUD type scale. css_per_logical is what the player actually sees: the phone renders
	# the logical canvas at 0.664 CSS px per logical px, a desktop window at ~1.16. One mechanism:
	# the whole HUD scales by the factor that brings the primary readout to its CSS target.
	var css_per_logical: float = (real.x / _device_pixel_ratio()) / logical.x
	hud.css_per_logical = css_per_logical
	hud.set_ui_scale(maxf(1.0, 13.0 / (14.0 * css_per_logical)))
	hud.layout(logical)
	hud.set_touch_mode(touch_mode, logical)
	if pad:
		pad.position = Vector2.ZERO
		pad.size = logical
		pad.queue_redraw()

func _inputs() -> void:
	var keys := {"fwd": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT],
		"right": [KEY_D, KEY_RIGHT], "jump": [KEY_SPACE], "sprint": [KEY_SHIFT], "swing": [KEY_E, KEY_Q]}
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in keys[a]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a, ev)
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("swing", mb)

func _environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.74, 0.82, 0.9)
	env.fog_density = 0.0021
	env.fog_sky_affect = 0.15
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-32), 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 130.0   # past this the fog swallows shadow detail anyway
	sun.shadow_bias = 0.06
	add_child(sun)

func _camera() -> void:
	rig = Node3D.new()
	add_child(rig)
	rig.top_level = true
	rig.global_position = hero.global_position + Vector3(0, 1.6, 0)
	arm = SpringArm3D.new()
	arm.spring_length = 6.0
	arm.collision_mask = 1
	arm.margin = 0.3
	var sp := SphereShape3D.new()
	sp.radius = 0.25
	arm.shape = sp
	arm.add_excluded_object(hero.get_rid())
	rig.add_child(arm)
	cam = Camera3D.new()
	cam.fov = 72
	cam.far = 1400.0
	cam.near = 0.1
	cam.cull_mask = 0xFFFFF & ~City.MAP_LAYER
	arm.add_child(cam)
	cam.current = true
	hero.cam_ref = cam   # C25: guard records carry the event camera transform
	if replay_path != "":
		var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(replay_path))
		replay_samples = rec["samples"]
		assert(replay_samples.size() >= 14 and replay_samples.size() <= 120)
		var hierarchy := {}
		hero._motion_nodes(hero.model, hero, hierarchy)
		hero._motion_nodes(hero.rope, hero, hierarchy)
		hero._motion_nodes(hero.rope_sag, hero, hierarchy)
		for sample in replay_samples:
			assert(sample["nodes"].size() == hierarchy.size(), "hierarchy count mismatch")
			for path in hierarchy:
				assert(sample["nodes"].has(path), "hierarchy path mismatch")
		hero.set_physics_process(false)
		replay_active = true
		print("REPLAY loaded actual event=", rec["event_tick"], " samples=", replay_samples.size())

func _input(ev: InputEvent) -> void:
	if started:
		return
	if (ev is InputEventMouseButton or ev is InputEventScreenTouch or ev is InputEventKey) and ev.is_pressed():
		started = true
		hud.set_start_prompt(false, touch_mode)
		synth.chime()
		if qa_report:
			print("SKYPLAY frames=", Engine.get_frames_drawn(), " touch_mode=", touch_mode)
		get_viewport().set_input_as_handled()

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_M:
		_on_mute()
		get_viewport().set_input_as_handled()
		return
	if touch_mode or demo:
		return
	if ev is InputEventMouseButton and ev.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look(ev.relative * 0.0035)

var _draw_idx := 0
var replay_path := ""
var audiodump_path := ""
var motion_out := "/tmp/qa"
var replay_active := false
var replay_tick := 0
var replay_samples: Array = []
var replay_done := false
var replay_cam_xf := Transform3D.IDENTITY
func _on_frame_post_draw() -> void:
	# QA-only (C23c): synchronized post-draw guard capture. Each saved frame is a genuinely
	# rendered frame; the GUARDSHOT line pairs it with the physics tick and pose it shows.
	_draw_idx += 1
	if replay_active:
		if replay_done: return
		var sample: Dictionary = replay_samples[replay_tick]
		var path := motion_out.path_join("actual_%02d.png" % replay_tick)
		assert(get_viewport().get_texture().get_image().save_png(path) == OK, "PNG save failed")
		var actual_nodes := {}
		hero._motion_nodes(hero.model, hero, actual_nodes)
		hero._motion_nodes(hero.rope, hero, actual_nodes)
		hero._motion_nodes(hero.rope_sag, hero, actual_nodes)
		print("REPLAYACTUAL " + JSON.stringify({"sample":replay_tick,"tick":sample["tick"],"hero":hero._xf_values(hero.global_transform),"camera":hero._xf_values(cam.global_transform),"nodes":actual_nodes}))
		print("REPLAYSHOT sample=", replay_tick, " tick=", sample["tick"], " st=", sample["st"], " q=", hero.model.global_transform.basis.get_rotation_quaternion())
		replay_tick += 1
		if replay_tick == replay_samples.size():
			replay_done = true
			get_tree().quit()
		return

	if hero != null and hero.guard_shots > 0:
		hero.guard_shots -= 1
		get_viewport().get_texture().get_image().save_png("/tmp/qa/gdraw_%d_tick%d.png" % [_draw_idx, hero._orient_frames])
		print("GUARDSHOT draw=", _draw_idx, " tick=", hero._orient_frames, " st=", hero.st, " q=", hero.model.global_transform.basis.get_rotation_quaternion())

func _on_mute() -> void:
	var m := synth.toggle_mute()
	hud.mute_btn.text = "MUTED" if m else "SND"
	hud.toast("SOUND OFF  ·  M to unmute" if m else "SOUND ON", Color(0.8, 0.9, 1.0))

func _look(d: Vector2) -> void:
	yaw -= d.x
	pitch = clamp(pitch - d.y, -1.2, 0.5)
	manual_t = 1.6

func _process(dt: float) -> void:
	if qa_report and not qa_boot_printed:
		qa_boot_printed = true
		print("SKYBOOT touch_mode=", touch_mode, " maxTouchPoints=", web_max_touch,
			" dpr=", _device_pixel_ratio(), " frames=", Engine.get_frames_drawn())
	if replay_active:
		if replay_done: return
		var sample: Dictionary = replay_samples[replay_tick]
		hero.global_transform = _values_xf(sample["hero"])
		for path in sample["nodes"]:
			var n: Node3D = hero.get_node(path)
			n.transform = _values_xf(sample["nodes"][path]["xf"])
			n.visible = sample["nodes"][path]["visible"]
		cam.global_transform = _values_xf(sample["camera"])
		return   # freeze all gameplay/input/camera updates during actual-pose playback

	if demo:
		demo_frames += 1
		if demo_frames > 30:
			bench_dts.append(dt)
		if shot_every > 0:
			if demo_frames % shot_every == 0 and demo_frames > 30:
				get_viewport().get_texture().get_image().save_png("/tmp/qa/seq_f%d.png" % demo_frames)
				print("SEQSHOT draw=", demo_frames, " tick=", hero._phys_tick)
		elif demo_frames in shot_frames:
			get_viewport().get_texture().get_image().save_png("/tmp/qa/c4_f%d.png" % demo_frames)
		if evt_shot != "" and demo_frames > 30:
			evt_delay -= 1
			if evt_delay <= 0:
				get_viewport().get_texture().get_image().save_png("/tmp/qa/evt_%s.png" % evt_shot)
				evt_shot = ""
		if demo_frames >= demo_max:
			bench_dts.sort()
			var n := bench_dts.size()
			var sum := 0.0
			for x in bench_dts:
				sum += x
			if n == 0:
				get_tree().quit()
				return
			print("BENCH " + JSON.stringify({"frames": n, "avg_fps": snappedf(n / sum, 0.1),
				"p50_ms": snappedf(bench_dts[n / 2] * 1000.0, 0.1),
				"p95_ms": snappedf(bench_dts[int(n * 0.95)] * 1000.0, 0.1),
				"worst_ms": snappedf(bench_dts[n - 1] * 1000.0, 0.1),
				"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
				"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))}))
			get_tree().quit()
	qa_frames += 1
	if qa_freeze_world and not qa_world_frozen and qa_frames >= qa_freeze_at:
		qa_world_frozen = true
		traffic.set_process(false)
		hero.set_physics_process(false)
		hero.set_process(false)
	if qa_hudrects and not qa_hud_done and qa_frames >= (qa_freeze_at if qa_freeze_world else 45):
		qa_hud_done = true
		_print_hud_rects()
	if qa_hide_hero_at > 0 and qa_frames == qa_hide_hero_at:
		hero.visible = false
	if qa_hide_peds_at > 0 and qa_frames == qa_hide_peds_at:
		traffic.ped_mm.visible = false
	if qa_world_frozen:
		return
	_read_input(dt)
	if not replay_active:
		_update_camera(dt)
	_crimes(dt)
	_districts(dt)
	_traffic_reactions(dt)
	var hv := Vector3(hero.velocity.x, 0, hero.velocity.z)
	hud.update(dt, hero.global_position, yaw)
	synth.speed = hero.velocity.length()
	if hero.st == Hero.St.GROUND and hv.length() > 1.5:
		var ph := hero.model.phase / PI
		if floor(ph) != floor(step_phase):
			synth.step()
		step_phase = ph
	var st_text := "XP %d   DISTRICTS %d/4   CRIMES %d\n%d km/h  ·  %d FPS" % [xp, synced.count(true), crimes_stopped, int(hero.velocity.length() * 3.6), Engine.get_frames_per_second()]
	if st_text != last_status:
		last_status = st_text
		hud.status.text = st_text

func _hero_screen_aabb() -> Array:
	# QA-only: projected AABB of the hero model in device px, an independent check on the mask bbox
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var stack: Array = [hero.model]
	var found := false
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and n.is_visible_in_tree():
			var mi := n as MeshInstance3D
			var bb: AABB = mi.global_transform * mi.get_aabb()
			lo = lo.min(bb.position)
			hi = hi.max(bb.position + bb.size)
			found = true
	if not found:
		return [0.0, 0.0, 0.0, 0.0]
	var x0 := INF; var y0 := INF; var x1 := -INF; var y1 := -INF
	for i in 8:
		var c := Vector3(hi.x if i & 1 else lo.x, hi.y if i & 2 else lo.y, hi.z if i & 4 else lo.z)
		var sp := cam.unproject_position(c)
		x0 = min(x0, sp.x); y0 = min(y0, sp.y); x1 = max(x1, sp.x); y1 = max(y1, sp.y)
	return [x0, y0, x1 - x0, y1 - y0]

func _print_hud_rects() -> void:
	# QA-only (C38): element geometry at the actual rendered scale, for the readability metrics
	var win := get_window()
	var real := Vector2(win.size)
	var logical := Vector2(win.content_scale_size)
	var s: float = real.x / logical.x
	var els := {}
	var labels := {"obj_title": hud.obj_title, "obj_sub": hud.obj_sub, "status": hud.status,
		"banner_top": hud.banner_top, "compass": hud.compass, "hint": hud.hint, "mute_btn": hud.mute_btn}
	for k in labels:
		var l: Control = labels[k]
		var r: Rect2 = l.get_global_rect()
		var txt: String = l.text if l is Label else (l as Button).text
		els[k] = {"logical": [r.position.x, r.position.y, r.size.x, r.size.y],
			"device": [r.position.x * s, r.position.y * s, r.size.x * s, r.size.y * s],
			"font": l.get_theme_font_size("font_size"), "text": txt, "visible": l.visible}
	for k2 in ["map_panel", "map_rect"]:
		var c: Control = hud.map_panel if k2 == "map_panel" else hud.map_rect
		var r2: Rect2 = c.get_global_rect()
		els[k2] = {"logical": [r2.position.x, r2.position.y, r2.size.x, r2.size.y],
			"device": [r2.position.x * s, r2.position.y * s, r2.size.x * s, r2.size.y * s], "visible": c.visible}
	var poly: PackedVector2Array = hud.arrow.polygon
	var px0 := INF; var py0 := INF; var px1 := -INF; var py1 := -INF
	for v in poly:
		var q: Vector2 = hud.arrow.position + v
		px0 = min(px0, q.x); py0 = min(py0, q.y); px1 = max(px1, q.x); py1 = max(py1, q.y)
	els["arrow"] = {"logical": [px0, py0, px1 - px0, py1 - py0],
		"device": [px0 * s, py0 * s, (px1 - px0) * s, (py1 - py0) * s], "visible": hud.arrow.visible}
	print("HUDRECTS " + JSON.stringify({"window_device": [real.x, real.y],
		"content_scale_size": [logical.x, logical.y], "device_per_logical": s,
		"scale_3d": get_viewport().scaling_3d_scale, "touch_mode": touch_mode,
		"ui_scale": hud.ui_scale, "css_per_logical": (real.x / _device_pixel_ratio()) / logical.x, "dpr": _device_pixel_ratio(),
		"hero_aabb_device": _hero_screen_aabb(), "elements": els}))

## soft body-checks against cars, and pedestrians diving out of the way
func _traffic_reactions(dt: float) -> void:
	car_bump -= dt
	traffic.hero_pos = hero.global_position
	if hero.global_position.y > 2.6 or car_bump > 0.0:
		return
	for i in traffic.cars.size():
		var e: Dictionary = traffic.cars[i]
		if e.stopped:
			continue
		var cp := traffic.car_pos(i)
		var dx: float = hero.global_position.x - cp.x
		var dz: float = hero.global_position.z - cp.z
		if dx * dx + dz * dz < 6.25:
			var away := Vector3(dx, 0, dz).normalized()
			hero.velocity = hero.velocity.slide(away.normalized()) + away * 8.0 + Vector3.UP * 4.5
			synth.thud(9.0)
			hud.toast("Bounced off traffic", Color(0.9, 0.85, 0.7))
			car_bump = 1.4
			break

func _read_input(dt: float) -> void:
	var mv := Vector2.ZERO
	var swing := false
	var jump := false
	var sprint := false
	if demo:
		_autopilot(dt)
		return
	if not started:
		hero.input_dir = Vector2.ZERO
		hero.swing_held = false
		return
	if touch_mode and pad:
		mv = pad.move
		swing = pad.swing
		jump = pad.consume_jump()
		sprint = pad.sprint
		var l := pad.consume_look()
		if l.length() > 0.0:
			_look(l * 0.006)
	mv.x += Input.get_action_strength("right") - Input.get_action_strength("left")
	mv.y += Input.get_action_strength("fwd") - Input.get_action_strength("back")
	swing = swing or Input.is_action_pressed("swing")
	jump = jump or Input.is_action_just_pressed("jump")
	sprint = sprint or Input.is_action_pressed("sprint")
	hero.input_dir = mv.limit_length(1.0)
	hero.swing_held = swing
	if jump:
		hero.jump_pressed = true
	hero.sprint = sprint
	hero.cam_yaw = yaw

func _chase_target() -> Vector3:
	if enc.is_empty():
		return Vector3.INF
	if enc.mode == "car":
		return traffic.car_pos(crime.car)
	if enc.mode == "air":
		return bag.global_position if enc.get("recover", false) else drone.global_position
	var best := Vector3.INF
	var bd := 1e9
	for r in runners:
		if r.tagged:
			continue
		var d: float = r.node.global_position.distance_squared_to(hero.global_position)
		if d < bd:
			bd = d
			best = r.node.global_position
	return best

func _autopilot(dt: float) -> void:
	if qa_freeze:
		return
	# scripted player for QA frames: sprint forward along avenues, chain swings, turn at the edge,
	# and steer into an active encounter so QA frames show real chases
	demo_t += dt
	if demo_street or demo_foot or demo_duo or demo_door:
		# QA vantage: hero holds position on the sidewalk while traffic and peds stream past
		hero.cam_yaw = yaw
		hero.input_dir = Vector2.ZERO
		hero.swing_held = false
		hero.sprint = false
		return
	hero.cam_yaw = yaw
	hero.sprint = true
	var p := hero.global_position
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var r := Vector3(cos(yaw), 0, -sin(yaw))
	var tgt := _chase_target()
	if tgt == Vector3.INF and not crime.is_empty():
		var cp: Vector3 = traffic.car_pos(crime.car) if crime.car >= 0 else crime.pos
		if Vector2(cp.x - p.x, cp.z - p.z).length() < 220.0:
			tgt = cp
	var e := Vector3.ZERO
	if tgt != Vector3.INF:
		var to := Vector3(tgt.x - p.x, 0, tgt.z - p.z)
		if to.length() > 3.0:
			var ty := atan2(-to.x, -to.z)
			yaw = lerp_angle(yaw, ty, 1.0 - exp(-2.2 * dt))
		hero.input_dir = Vector2(0, 1)
	else:
		if abs(f.z) > abs(f.x):
			e.x = p.x - (round((p.x + city.H) / City.P) * City.P - city.H)
		else:
			e.z = p.z - (round((p.z + city.H) / City.P) * City.P - city.H)
		hero.input_dir = Vector2(clamp(-e.dot(r) / 5.0, -1.0, 1.0), 1.0)
		if abs(p.x) > city.H - 60 or abs(p.z) > city.H - 60:
			var to_c := -Vector2(p.x, p.z).normalized()
			var target_yaw := atan2(-to_c.x, -to_c.y)
			yaw = lerp_angle(yaw, snappedf(target_yaw, PI / 2), dt * 2.0)
	var close: bool = tgt != Vector3.INF and not (enc.get("mode", "") == "air" and not enc.get("recover", false)) and Vector3(tgt.x - p.x, 0, tgt.z - p.z).length() < 40.0
	if hero.st == Hero.St.WALL:
		hero.jump_pressed = true
	if close:
		hero.swing_held = false   # run targets down on foot
	elif hero.st == Hero.St.SWING:
		demo_hold -= dt
		hero.swing_held = demo_hold > 0.0
	else:
		hero.swing_held = hero.velocity.y < -1.0 or hero.st == Hero.St.GROUND
		demo_hold = 1.5
	if hero.st == Hero.St.GROUND and fmod(demo_t, 3.0) < dt:
		hero.jump_pressed = true

func _update_camera(dt: float) -> void:
	if tree_view != "":
		var trunks: MultiMeshInstance3D = city.get_node("mm_trunks_"+tree_view)
		var center: Vector3 = trunks.multimesh.get_instance_transform(0).origin
		cam.global_transform = Transform3D.IDENTITY
		cam.global_position = center + Vector3(7.0,3.0,9.0)
		cam.look_at(center+Vector3.UP*2.0,Vector3.UP)
		cam.fov = 55.0
		return
	if demo_car:
		cam.global_transform = Transform3D.IDENTITY
		cam.global_position = qa_car_pos + Vector3(5.0, 2.6, 6.0)
		cam.look_at(qa_car_pos + Vector3(0, 0.85, 0), Vector3.UP)
		cam.fov = 55.0
		return
	if demo_street or demo_foot or demo_duo or demo_door:
		# QA vantage: low roadside view down the avenue so cars, peds and their blob shadows read on camera
		rig.global_position = hero.global_position + Vector3(0, 1.6, 0)
		yaw = 0.35
		pitch = -0.10
		if demo_foot:
			# QA vantage: face the building foot across the sidewalk, full pavement width in frame
			yaw = -1.5708
			pitch = -0.16
		elif demo_duo:
			# QA vantage: face north up the road, adjacent masonry (style 2) and glass (style 3) towers in one frame
			yaw = 0.0
			pitch = 0.05
		elif demo_door:
			# QA vantage: face the discovered entrance bay straight on
			yaw = door_yaw
			pitch = -0.05
		rig.rotation = Vector3(pitch, yaw, 0)
		arm.spring_length = 3.5 if demo_door else 7.5
		cam.fov = 60.0
		return
	var tp := hero.global_position + Vector3(0, 1.6, 0)
	rig.global_position = rig.global_position.lerp(tp, 1.0 - exp(-14.0 * dt))
	manual_t -= dt
	if cam_track > 0.0 and drone:
		# QA framing: brief track of the drone after a yank so the proof shot shows it
		cam_track -= dt
		var to_d: Vector3 = drone.global_position - rig.global_position
		var hd2 := Vector2(to_d.x, to_d.z).length()
		yaw = lerp_angle(yaw, atan2(-to_d.x, -to_d.z), 1.0 - exp(-8.0 * dt))
		pitch = lerp(pitch, clamp(atan2(to_d.y, hd2), -0.5, 0.6), 1.0 - exp(-8.0 * dt))
		manual_t = max(manual_t, 0.2)
	var hv := Vector2(hero.velocity.x, hero.velocity.z)
	if manual_t <= 0.0 and hv.length() > 4.0 and hero.st != Hero.St.WALL and not (demo and (abs(hero.global_position.x) > city.H - 60 or abs(hero.global_position.z) > city.H - 60)):
		var desired := atan2(-hv.x, -hv.y)
		yaw = lerp_angle(yaw, desired, 1.0 - exp(-1.6 * dt))
	if hero.st == Hero.St.WALL and manual_t <= 0.0:
		pitch = lerp(pitch, 0.25, dt * 2.0)
	elif manual_t <= 0.0:
		pitch = lerp(pitch, -0.2, dt * 1.5)
	rig.rotation = Vector3(pitch, yaw, 0)
	var speed := hero.velocity.length()
	arm.spring_length = lerp(arm.spring_length, 5.0 + clamp(speed / 40.0, 0.0, 1.0) * 3.5, dt * 3.0)
	cam.fov = lerp(cam.fov, 70.0 + clamp(speed / 45.0, 0.0, 1.0) * 16.0, dt * 3.0)

# ---------------- persistence (web localStorage; CSP-safe, no eval) ----------------
func _save() -> void:
	var data := JSON.stringify({"xp": xp, "crimes": crimes_stopped, "synced": synced})
	if OS.has_feature("web"):
		var ls = JavaScriptBridge.get_interface("localStorage")
		if ls == null:
			return
		ls.setItem("skytether_save", data)
	else:
		# temp file + rename: a crash mid-write leaves the previous save intact (not power-loss-proof)
		var f := FileAccess.open("user://skytether.save.tmp", FileAccess.WRITE)
		if f == null:
			push_warning("save: cannot open tmp file for writing")
			return
		f.store_string(data)
		f.close()
		if f.get_error() != OK:
			push_warning("save: write error, previous save kept")
			return
		if DirAccess.rename_absolute("user://skytether.save.tmp", "user://skytether.save") != OK:
			push_warning("save: rename failed, previous save kept")

func _load() -> void:
	var raw := ""
	if OS.has_feature("web"):
		var ls = JavaScriptBridge.get_interface("localStorage")
		if ls == null:
			return
		var v = ls.getItem("skytether_save")
		raw = "" if v == null else str(v)
	else:
		if not FileAccess.file_exists("user://skytether.save"):
			return
		var f := FileAccess.open("user://skytether.save", FileAccess.READ)
		if f == null:
			return
		raw = f.get_as_text()
	if raw == "":
		return
	var data = JSON.parse_string(str(raw))
	if typeof(data) != TYPE_DICTIONARY:
		return
	# schema validation BEFORE conversion: counters must be JSON numbers (bool/string/container rejected,
	# no coercion), then clamped to sane bounds; anything else leaves the default
	var xv = data.get("xp", 0)
	var cv = data.get("crimes", 0)
	if typeof(xv) == TYPE_INT or typeof(xv) == TYPE_FLOAT:
		xp = clampi(int(xv), 0, 9999999)
	if typeof(cv) == TYPE_INT or typeof(cv) == TYPE_FLOAT:
		crimes_stopped = clampi(int(cv), 0, 999999)
	var sv = data.get("synced", [])
	if typeof(sv) == TYPE_ARRAY and sv.size() == 4:
		for d in 4:
			if typeof(sv[d]) == TYPE_BOOL and sv[d]:
				synced[d] = true
				city.district_fog[d].visible = false
				for b in city.beacons:
					if b.district == d:
						b.node.get_node("Beam").visible = false

func _on_landed(v: float) -> void:
	synth.thud(v)
	if v > 22.0:
		hud.toast("Hard landing", Color(0.8, 0.85, 0.9))

# ---------------- crime encounters ----------------
func _crimes(dt: float) -> void:
	if not enc.is_empty():
		_enc_tick(dt)
		return
	if crime.is_empty():
		crime_wait -= dt
		if crime_wait <= 0.0:
			_spawn_crime()
		hud.obj_title.text = "// PATROL"
		hud.obj_sub.text = "Scanning police band..."
		return
	var pos: Vector3 = crime.pos
	if crime.car >= 0:
		pos = traffic.car_pos(crime.car)
	crime.node.global_position = pos
	crime.node.get_child(0).position.y = 4.5 + sin(Time.get_ticks_msec() * 0.004) * 0.4
	crime.node.get_child(0).rotation.y += dt * 2.0
	crime.map.global_position = Vector3(pos.x, -95, pos.z)
	if crime.get("air", false) and drone:
		drone.global_position = pos + Vector3(0, sin(Time.get_ticks_msec() * 0.003) * 0.4, 0)
		_spin_rotors(drone, dt)
		bag.global_position = drone.global_position + Vector3(0, -1.1, 0)
	var hp := hero.global_position
	var dist := Vector2(hp.x - pos.x, hp.z - pos.z).length()
	hud.obj_title.text = "// %s" % crime.name
	hud.obj_sub.text = "%s · %d m" % [crime.sub, int(dist)]
	if crime.get("air", false):
		# air trigger is a 3D band around the hover point, not a ground circle
		var trig_r4 := 14.0 if demo else 10.0
		var trig_h4 := 14.0 if demo else 9.0
		if dist < trig_r4 and abs(hp.y - pos.y) < trig_h4:
			_enc_start()
		return
	var trig_r := 13.0 if demo else 9.0
	var trig_h := 15.0 if demo else 8.0
	if dist < trig_r and hp.y < pos.y + trig_h:
		_enc_start()

func _enc_start() -> void:
	if crime.car >= 0:
		traffic.set_flee(crime.car, true, 17.5)
		enc = {"mode": "car", "t": 45.0, "catch": 0.0}
		hud.toast("PURSUIT  ·  stay on the car to web it", Color(1.0, 0.72, 0.3))
	elif crime.get("air", false):
		# drone holds its rooftop for a beat, then hops; 3 web-yanks down it
		enc = {"mode": "air", "t": 90.0 if demo else 60.0, "yanks": 0, "wp": drone.global_position,
			"pause": 4.0 if demo else 2.0, "recover": false, "bag_vy": 0.0, "yank_cd": 0.0}
		if demo:
			# QA: the first hop brings the drone to a low rooftop near the hero
			enc.wp = _pick_rooftop(hero.global_position, 15.0, 50.0)
		hud.toast("SKY SNATCH  ·  web-yank the drone x3", Color(1.0, 0.72, 0.3))
	else:
		# the crew bolts: three runners flee along the nearest street
		for m in crime.node.get_children():
			if m is MeshInstance3D and m != crime.node.get_child(0) and m != crime.node.get_child(1):
				m.queue_free()
		runners.clear()
		# the crew bolts as a group: one street, one direction, stragglers at the back
		var lane := _nearest_lane(crime.pos)
		var s0: float = crime.pos.x if lane[0] == 0 else crime.pos.z
		var away: float = crime.pos.x - hero.global_position.x if lane[0] == 0 else crime.pos.z - hero.global_position.z
		var dir: float = 1.0 if away >= 0.0 else -1.0
		for k in 3:
			var node := _runner_node()
			add_child(node)
			runners.append({"node": node, "lane": lane, "s": s0 - dir * k * 4.5,
				"off": [-5.5, 0.5, 5.5][k], "dir": dir, "ph": k * 2.1,
				"vmul": [1.0, 0.9, 0.82][k], "tagged": false})
		enc = {"mode": "street", "t": 25.0}
		hud.toast("THEY'RE RUNNING  ·  tag all 3", Color(1.0, 0.72, 0.3))
	synth.danger(true)
	synth.alert()

func _enc_tick(dt: float) -> void:
	enc.t -= dt
	var hp := hero.global_position
	if enc.mode == "car":
		var pos: Vector3 = traffic.car_pos(crime.car)
		crime.node.global_position = pos
		crime.node.get_child(0).rotation.y += dt * 2.0
		crime.map.global_position = Vector3(pos.x, -95, pos.z)
		var dist := Vector2(hp.x - pos.x, hp.z - pos.z).length()
		if dist < 8.0 and abs(hp.y - pos.y) < 7.0:
			enc.catch = min(enc.catch + dt, 2.0)
		else:
			enc.catch = max(enc.catch - dt * 0.7, 0.0)
		hud.obj_title.text = "// CAR PURSUIT"
		hud.obj_sub.text = "%ds  ·  WEB %d%%  ·  %d m" % [int(enc.t), int(enc.catch / 2.0 * 100.0), int(dist)]
		if enc.catch >= 2.0:
			_enc_end(true)
			return
	elif enc.mode == "air":
		_spin_rotors(drone, dt)
		if enc.recover:
			if bag.global_position.y > 0.35:
				enc.bag_vy += 22.0 * dt
				var bp2: Vector3 = bag.global_position
				bp2.y = max(bp2.y - enc.bag_vy * dt, 0.35)
				bag.global_position = bp2
				bag.rotation.y += dt * 3.0
				if bag.global_position.y <= 0.36 and demo and evt_shot == "":
					evt_shot = "bagdown"
					evt_delay = 2
			drone.global_position += Vector3(0, 12.0 * dt, 0)
			if drone.global_position.y > 90.0:
				drone.visible = false
			crime.node.global_position = bag.global_position
			crime.map.global_position = Vector3(bag.global_position.x, -95, bag.global_position.z)
			var dbag := bag.global_position.distance_to(hp)
			hud.obj_title.text = "// SKY SNATCH"
			hud.obj_sub.text = "%ds  ·  RECOVER THE BAG  ·  %d m" % [int(enc.t), int(dbag)]
			if dbag < 4.0:
				_enc_end(true)
				return
		else:
			var dp: Vector3 = drone.global_position
			if enc.pause > 0.0:
				enc.pause -= dt
				# winch window: the drone dips 5 m while it holds a rooftop - that is the opening
				var settled: Vector3 = dp.lerp(enc.wp, 1.0 - exp(-3.0 * dt))
				settled.y = enc.wp.y - 5.0 + sin(Time.get_ticks_msec() * 0.003) * 1.2
				drone.global_position = settled
			else:
				var spd4: float = (6.0 if demo else 9.0) * (1.0 + 0.18 * float(enc.yanks))
				var to4: Vector3 = enc.wp - dp
				if to4.length() < 2.0:
					# demo keeps the drone in the hero's neighbourhood so the reel can reach it
					enc.wp = _pick_rooftop(hp, 15.0, 60.0) if demo else _pick_rooftop(dp, 50.0, 160.0)
					enc.pause = 3.5 if demo else 2.5
				else:
					drone.global_position = dp + to4.normalized() * min(spd4 * dt, to4.length())
					drone.rotation.y = lerp_angle(drone.rotation.y, atan2(-to4.x, -to4.z), 1.0 - exp(-4.0 * dt))
			dp = drone.global_position
			bag.global_position = dp + Vector3(0, -1.1, 0)
			crime.node.global_position = dp
			crime.node.get_child(0).rotation.y += dt * 2.0
			crime.map.global_position = Vector3(dp.x, -95, dp.z)
			enc.yank_cd = max(enc.yank_cd - dt, 0.0)
			var d3 := dp.distance_to(hp)
			var yank_r := 10.0 if demo else 5.0
			if d3 < yank_r and enc.yank_cd <= 0.0:
				enc.yanks += 1
				enc.yank_cd = 1.2
				synth.chime()
				if demo:
					evt_shot = "yank%d" % enc.yanks
					evt_delay = 2
					cam_track = 0.8   # QA camera: frame the drone for the yank shot
				if enc.yanks >= 3:
					enc.recover = true
					hud.toast("DRONE DOWN  ·  grab the loot", Color(0.5, 1.0, 0.55))
				else:
					hud.toast("WEB YANK  ·  %d/3" % enc.yanks, Color(1.0, 0.72, 0.3))
					enc.wp = _pick_rooftop(hp, 20.0, 80.0) if demo else _pick_rooftop(hp, 60.0, 200.0)
					enc.pause = 0.0
			hud.obj_title.text = "// SKY SNATCH"
			hud.obj_sub.text = "%ds  ·  YANKS %d/3  ·  %d m" % [int(enc.t), enc.yanks, int(d3)]
	else:
		var left := 0
		var nearest := 1e9
		var focus: Vector3 = crime.pos
		for r in runners:
			if r.tagged:
				continue
			left += 1
			var spd: float = 7.4 * r.vmul
			if r.node.global_position.distance_to(hp) > 30.0:
				spd = 5.2 * r.vmul   # winded: they can't sprint forever
			r.s += r.dir * spd * dt
			if r.s > city.H - 12.0 or r.s < -city.H + 12.0:
				r.dir = -r.dir
			var pos: Vector3 = traffic.lane_pos(r.lane, r.s, r.off)
			pos.y = 0.2 + abs(sin(Time.get_ticks_msec() * 0.012 + r.ph)) * 0.12
			r.node.global_position = pos
			var dist := pos.distance_to(hp)
			if dist < nearest:
				nearest = dist
				focus = pos
			if dist < 3.8:
				r.tagged = true
				r.node.visible = false
				synth.chime()
				hud.toast("RUNNER TAGGED  ·  %d left" % (left - 1), Color(1.0, 0.72, 0.3))
		crime.node.global_position = focus
		crime.node.get_child(0).rotation.y += dt * 2.0
		crime.map.global_position = Vector3(focus.x, -95, focus.z)
		hud.obj_title.text = "// %s" % crime.name
		hud.obj_sub.text = "%ds  ·  %d RUNNERS LEFT  ·  %d m" % [int(enc.t), left, int(nearest)]
		if left == 0:
			_enc_end(true)
			return
	if enc.t <= 0.0:
		_enc_end(false)

func _enc_end(win: bool) -> void:
	if crime.car >= 0:
		traffic.set_flee(crime.car, false)
		if win:
			traffic.cars[crime.car].stopped = true
	for r in runners:
		r.node.queue_free()
	runners.clear()
	if drone:
		drone.queue_free()
		drone = null
	if bag:
		bag.queue_free()
		bag = null
	crime.node.queue_free()
	crime.map.queue_free()
	synth.danger(false)
	synth.sting(win)
	if win:
		var reward := 200 if enc.get("mode", "") == "air" else 150
		crimes_stopped += 1
		xp += reward
		hud.show_banner("CRIME STOPPED", crime.name)
		hud.toast("CRIME STOPPED  ·  %s  ·  +%d XP" % [crime.name, reward], Color(1.0, 0.72, 0.3))
		crime_wait = 4.0
		_save()
	else:
		crimes_fled += 1
		hud.toast("SUSPECTS ESCAPED  ·  %s" % crime.name, Color(1.0, 0.45, 0.45))
		crime_wait = 6.0
	if demo and enc.get("mode", "") == "air":
		demo_max = demo_frames + 30   # seq reel: end 30 frames after the air outcome
		if win:
			evt_shot = "clear"
	crime = {}
	enc = {}

func _runner_node() -> Node3D:
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = U.caps(0.26, 1.7)
	body.material_override = runner_mat
	body.position.y = 0.85
	node.add_child(body)
	var head := MeshInstance3D.new()
	head.mesh = U.sph(0.15, 8, 5)
	head.material_override = skin_mat
	head.position.y = 1.62
	node.add_child(head)
	return node

func _drone_node() -> Node3D:
	# quad-rotor hauler: flat body, four spinning rotors (children 1-4), red beacon
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = U.box(Vector3(1.0, 0.28, 1.0))
	body.material_override = U.mat(Color(0.12, 0.13, 0.15), 0.5, 0.6)
	node.add_child(body)
	for k in 4:
		var rot := MeshInstance3D.new()
		rot.mesh = U.cyl(0.42, 0.04, 10)
		rot.material_override = U.unshaded(Color(0.75, 0.78, 0.8, 0.5), true)
		rot.position = Vector3(0.62 if k % 2 == 0 else -0.62, 0.18, 0.62 if k < 2 else -0.62)
		node.add_child(rot)
	var beacon := MeshInstance3D.new()
	beacon.mesh = U.sph(0.09, 6, 4)
	beacon.material_override = marker_mat
	beacon.position.y = -0.2
	node.add_child(beacon)
	return node

func _bag_node() -> Node3D:
	var node := Node3D.new()
	var m := MeshInstance3D.new()
	m.mesh = U.box(Vector3(0.55, 0.4, 0.55))
	m.material_override = loot_mat
	node.add_child(m)
	return node

func _spin_rotors(node: Node3D, dt: float) -> void:
	for k in range(1, 5):
		node.get_child(k).rotation.y += dt * 30.0

func _pick_rooftop(near: Vector3, dmin: float, dmax: float) -> Vector3:
	# random building top in a distance band; demo keeps it low so the swing can reach
	for tries in 30:
		var b: Dictionary = city.buildings[rng.randi() % city.buildings.size()]
		var c: Vector2 = b.rect.get_center()
		var d := Vector2(c.x - near.x, c.y - near.z).length()
		if d < dmin or d > dmax or b.h < 14.0:
			continue
		if demo and b.h > 20.0:
			continue
		return Vector3(c.x, b.h + 5.0, c.y)
	return Vector3(near.x, 20.0 if demo else 30.0, near.z)

func _nearest_lane(pos: Vector3) -> Array:
	var best: Array = city.lanes()[0]
	var bd := 1e9
	for l in city.lanes():
		var d: float = abs((pos.z if l[0] == 0 else pos.x) - l[1])
		if d < bd:
			bd = d
			best = l
	return best

func _spawn_crime() -> void:
	var kind := 4 if (demo and demo_air) else (0 if demo else rng.randi() % CRIME_NAMES.size())
	var pos := Vector3.ZERO
	var car := -1
	if kind == 2:
		car = rng.randi() % traffic.cars.size()
		pos = traffic.car_pos(car)
	elif kind == 4:
		# rooftop anchor for the drone: ahead of the hero in demo so the reel sees it
		var f4 := Vector3(-sin(yaw), 0, -cos(yaw))
		var near4: Vector3 = hero.global_position + f4 * 80.0 if demo else hero.global_position
		pos = _pick_rooftop(near4, 0.0 if demo else 90.0, 60.0 if demo else 320.0)
	else:
		var lanes := city.lanes()
		if demo:
			# in the QA reel the crime lands on the avenue ahead so the chase is on camera
			var f := Vector3(-sin(yaw), 0, -cos(yaw))
			var want: Vector3 = hero.global_position + f * 90.0
			var lane := _nearest_lane(want)
			pos = traffic.lane_pos(lane, want.x if lane[0] == 0 else want.z, 8.8)
			kind = 0
		else:
			for tries in 20:
				var lane: Array = lanes[rng.randi() % lanes.size()]
				pos = traffic.lane_pos(lane, rng.randf_range(-city.H + 40, city.H - 40), 8.8 * (1 if rng.randf() < 0.5 else -1))
				var d := pos.distance_to(hero.global_position)
				if d > 90.0 and d < 320.0:
					break
	if kind != 4:
		pos.y = 0.2
	var node := Node3D.new()
	var gem := MeshInstance3D.new()
	gem.mesh = U.sph(0.7, 4, 2)
	gem.material_override = marker_mat
	gem.scale = Vector3(1, 1.4, 1)
	node.add_child(gem)
	var beam := MeshInstance3D.new()
	beam.mesh = U.cyl(0.5, 60.0, 6)
	beam.position.y = 30.0
	beam.material_override = beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(beam)
	if car < 0 and kind != 4:
		for k in 3:
			var t := MeshInstance3D.new()
			t.mesh = U.caps(0.26, 1.7)
			t.material_override = runner_mat
			t.position = Vector3(cos(k * 2.1) * 1.8, 0.85, sin(k * 2.1) * 1.8)
			node.add_child(t)
	add_child(node)
	node.global_position = pos
	if kind == 4:
		drone = _drone_node()
		add_child(drone)
		drone.global_position = pos
		bag = _bag_node()
		add_child(bag)
		bag.global_position = pos + Vector3(0, -1.1, 0)
		if demo:
			# QA visibility: the 1 m drone is unreadable at reel distance - scale it up (demo only)
			drone.scale = Vector3.ONE * 2.2
			bag.scale = Vector3.ONE * 1.6
	var mk := MeshInstance3D.new()
	mk.mesh = U.cyl(5.0, 1.0, 12)
	mk.material_override = U.unshaded(Color(1.0, 0.2, 0.22))
	mk.layers = City.MAP_LAYER
	add_child(mk)
	crime = {"pos": pos, "car": car, "air": kind == 4, "name": CRIME_NAMES[kind][0], "sub": CRIME_NAMES[kind][1], "node": node, "map": mk}
	synth.alert()
	hud.toast("NEW CRIME  ·  %s" % CRIME_NAMES[kind][0], Color(1.0, 0.45, 0.45))

# ---------------- districts ----------------
func _districts(dt: float) -> void:
	district_cool -= dt
	var p := hero.global_position
	var d := City.district_of(p)
	if d != cur_district:
		cur_district = d
		if district_cool <= 0.0:
			district_cool = 8.0   # border oscillation must not spam toasts
			if not synced[d]:
				hud.toast("ENTERING %s  ·  find the relay beacon" % City.DISTRICTS[d], Color(0.8, 0.9, 1.0))
			else:
				hud.toast("%s  ·  %s" % [City.DISTRICTS[d], City.DISTRICT_TAG[d]], Color(0.8, 0.9, 1.0))
	for b in city.beacons:
		var di: int = b.district
		if synced[di]:
			continue
		var bp: Vector3 = b.pos
		if Vector2(p.x - bp.x, p.z - bp.z).length() < 16.0 and p.y > bp.y - 3.0:
			synced[di] = true
			synth.chime()
			hud.show_banner("DISTRICT SYNCED", City.DISTRICTS[di])
			hud.toast("FAST TRAVEL POINT UNLOCKED  ·  %s" % City.DISTRICTS[di], Color(1.0, 0.72, 0.3))
			city.district_fog[di].visible = false
			b.node.get_node("Beam").visible = false
			_save()

func _values_xf(a: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(a[0],a[1],a[2]),Vector3(a[3],a[4],a[5]),Vector3(a[6],a[7],a[8])),Vector3(a[9],a[10],a[11]))
