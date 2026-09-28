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
var pitch := -0.22
var manual_t := 0.0
var touch_mode := false
var demo := false
var demo_t := 0.0
var demo_hold := 0.0
var demo_frames := 0
var bench_dts: Array = []
var crime: Dictionary = {}
var crime_wait := 2.0
var crimes_stopped := 0
var crimes_fled := 0
var xp := 0
var enc: Dictionary = {}
var runners: Array = []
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
const CRIME_NAMES := [["STREET THEFT", "Bag snatch in progress"], ["MUGGING", "Civilian cornered"],
	["CAR PURSUIT", "Stolen vehicle fleeing"], ["STOREFRONT ROBBERY", "Alarm tripped"]]

func _ready() -> void:
	rng.randomize()
	var args := OS.get_cmdline_user_args()
	demo = "--demo" in args
	touch_mode = "--touch" in args
	if OS.has_feature("web"):
		# read the query string without eval, so the strict CSP (no unsafe-eval) holds
		var loc = JavaScriptBridge.get_interface("location")
		var q = str(loc.search) if loc != null else ""
		if q != "":
			demo = demo or q.find("demo=1") != -1
			touch_mode = q.find("touch=1") != -1
	touch_mode = touch_mode or DisplayServer.is_touchscreen_available()
	_inputs()
	_environment()
	city = City.new()
	add_child(city)
	city.build()
	traffic = Traffic.new()
	add_child(traffic)
	traffic.build(city, 110 if touch_mode else 150, 150 if touch_mode else 220)
	hero = Hero.new()
	add_child(hero)
	hero.landed.connect(_on_landed)
	synth = Synth.new()
	add_child(synth)
	hero.web_fired.connect(synth.web)
	var start := Vector3(city.line(4), 0.3, city.line(6) - 20.0)
	if demo:
		start = Vector3(city.line(4), 26.0, city.line(8) - 30.0)
		hero.velocity = Vector3(0, 2, -22)
	hero.global_position = start
	yaw = 0.0
	_camera()
	hud = Hud.new()
	add_child(hud)
	hud.build(get_world_3d())
	hud.mute_btn.pressed.connect(_on_mute)
	if touch_mode:
		pad = TouchPad.new()
		hud.add_child(pad)
		get_viewport().scaling_3d_scale = 0.75
	get_viewport().scaling_3d_scale = 0.85   # raster is the bottleneck on weak GPUs; slight softness, real speed
	get_viewport().size_changed.connect(_resized)
	started = demo
	hud.set_start_prompt(not started, touch_mode)
	_load()
	_resized()

func _resized() -> void:
	var win := get_window()
	var real := Vector2(win.size)
	var s: float = clamp(min(real.x, real.y) / 620.0, 0.6, 3.0)
	win.content_scale_size = Vector2i(real / s)
	var logical := real / s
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

func _input(ev: InputEvent) -> void:
	if started:
		return
	if (ev is InputEventMouseButton or ev is InputEventScreenTouch or ev is InputEventKey) and ev.is_pressed():
		started = true
		hud.set_start_prompt(false, touch_mode)
		synth.chime()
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

func _on_mute() -> void:
	var m := synth.toggle_mute()
	hud.mute_btn.text = "MUTED" if m else "SND"
	hud.toast("SOUND OFF  ·  M to unmute" if m else "SOUND ON", Color(0.8, 0.9, 1.0))

func _look(d: Vector2) -> void:
	yaw -= d.x
	pitch = clamp(pitch - d.y, -1.2, 0.5)
	manual_t = 1.6

func _process(dt: float) -> void:
	if demo:
		demo_frames += 1
		if demo_frames > 30:
			bench_dts.append(dt)
		if demo_frames in [60, 180, 300, 420]:
			get_viewport().get_texture().get_image().save_png("/tmp/qa/c4_f%d.png" % demo_frames)
		if demo_frames >= 480:
			bench_dts.sort()
			var n := bench_dts.size()
			var sum := 0.0
			for x in bench_dts:
				sum += x
			print("BENCH " + JSON.stringify({"frames": n, "avg_fps": snappedf(n / sum, 0.1),
				"p50_ms": snappedf(bench_dts[n / 2] * 1000.0, 0.1),
				"p95_ms": snappedf(bench_dts[int(n * 0.95)] * 1000.0, 0.1),
				"worst_ms": snappedf(bench_dts[n - 1] * 1000.0, 0.1)}))
			get_tree().quit()
	_read_input(dt)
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
	# scripted player for QA frames: sprint forward along avenues, chain swings, turn at the edge,
	# and steer into an active encounter so QA frames show real chases
	demo_t += dt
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
	var close := tgt != Vector3.INF and Vector3(tgt.x - p.x, 0, tgt.z - p.z).length() < 40.0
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
	var tp := hero.global_position + Vector3(0, 1.6, 0)
	rig.global_position = rig.global_position.lerp(tp, 1.0 - exp(-14.0 * dt))
	manual_t -= dt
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
	if not OS.has_feature("web"):
		return
	var ls = JavaScriptBridge.get_interface("localStorage")
	if ls == null:
		return
	ls.setItem("skytether_save", JSON.stringify({"xp": xp, "crimes": crimes_stopped, "synced": synced}))

func _load() -> void:
	if not OS.has_feature("web"):
		return
	var ls = JavaScriptBridge.get_interface("localStorage")
	if ls == null:
		return
	var raw = ls.getItem("skytether_save")
	if raw == null or str(raw) == "":
		return
	var data = JSON.parse_string(str(raw))
	if typeof(data) != TYPE_DICTIONARY:
		return
	xp = int(data.get("xp", 0))
	crimes_stopped = int(data.get("crimes", 0))
	var sv = data.get("synced", [])
	if typeof(sv) == TYPE_ARRAY and sv.size() == 4:
		for d in 4:
			if sv[d]:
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
	var hp := hero.global_position
	var dist := Vector2(hp.x - pos.x, hp.z - pos.z).length()
	hud.obj_title.text = "// %s" % crime.name
	hud.obj_sub.text = "%s · %d m" % [crime.sub, int(dist)]
	var trig_r := 13.0 if demo else 9.0
	var trig_h := 15.0 if demo else 8.0
	if dist < trig_r and hp.y < pos.y + trig_h:
		_enc_start()

func _enc_start() -> void:
	if crime.car >= 0:
		traffic.set_flee(crime.car, true, 17.5)
		enc = {"mode": "car", "t": 45.0, "catch": 0.0}
		hud.toast("PURSUIT  ·  stay on the car to web it", Color(1.0, 0.72, 0.3))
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
	crime.node.queue_free()
	crime.map.queue_free()
	synth.danger(false)
	synth.sting(win)
	if win:
		crimes_stopped += 1
		xp += 150
		hud.show_banner("CRIME STOPPED", crime.name)
		hud.toast("CRIME STOPPED  ·  %s  ·  +150 XP" % crime.name, Color(1.0, 0.72, 0.3))
		crime_wait = 4.0
		_save()
	else:
		crimes_fled += 1
		hud.toast("SUSPECTS ESCAPED  ·  %s" % crime.name, Color(1.0, 0.45, 0.45))
		crime_wait = 6.0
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
	var kind := 0 if demo else rng.randi() % CRIME_NAMES.size()
	var pos := Vector3.ZERO
	var car := -1
	if kind == 2:
		car = rng.randi() % traffic.cars.size()
		pos = traffic.car_pos(car)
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
	if car < 0:
		for k in 3:
			var t := MeshInstance3D.new()
			t.mesh = U.caps(0.26, 1.7)
			t.material_override = runner_mat
			t.position = Vector3(cos(k * 2.1) * 1.8, 0.85, sin(k * 2.1) * 1.8)
			node.add_child(t)
	add_child(node)
	node.global_position = pos
	var mk := MeshInstance3D.new()
	mk.mesh = U.cyl(5.0, 1.0, 12)
	mk.material_override = U.unshaded(Color(1.0, 0.2, 0.22))
	mk.layers = City.MAP_LAYER
	add_child(mk)
	crime = {"pos": pos, "car": car, "name": CRIME_NAMES[kind][0], "sub": CRIME_NAMES[kind][1], "node": node, "map": mk}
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
