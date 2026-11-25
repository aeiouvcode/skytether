class_name Hero
extends CharacterBody3D
## Player controller: ground sprint, jump, pendulum web-swing, wall climb / wall run, ledge vault.
## The tether is a distance constraint solved every physics tick (a rope/pin constraint on the
## CharacterBody3D), with the anchor found by raycasting building facades.

enum St { GROUND, AIR, SWING, WALL }
const G := 26.0
const RUN := 8.0
const SPRINT := 17.0
const MAX_SPEED := 52.0

signal landed(speed: float)
signal web_fired
signal web_released

var st := St.AIR
var orient_log := false   # QA-only (C22): print ORIENTGUARD when a sanitizer branch fires
# QA-only (C23): full-orientation motion telemetry - consecutive-frame quaternion deltas
# (covers yaw/roll, not just the up axis), per-state maxima, and context dumps around guard events
var _orient_frames := 0
var _phys_tick := 0
var _prev_q := Quaternion.IDENTITY
var _prev_st := -1
var _ctx_dump := 0
var _max_deg := {}
var cam_yaw := 0.0
var input_dir := Vector2.ZERO   # x = right, y = forward
var swing_held := false
var jump_pressed := false
var sprint := false

var anchor := Vector3.ZERO
var rope_len := 0.0
var rope_show := 0.0
var swing_side := 1
var swing_cool := 0.0
var wall_cool := 0.0
var wall_n := Vector3.ZERO
var air_time := 0.0
var face := Vector3.FORWARD
var model: HeroModel
var rope: MeshInstance3D
var rope_sag: Node
var rope_segs: Array = []
var rope_sagged := false
var sag_log := false
var swings := 0

func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.35
	model = HeroModel.new()
	add_child(model)
	rope = MeshInstance3D.new()
	rope.mesh = U.cyl(0.028, 1.0, 5)
	rope.material_override = U.unshaded(Color(0.95, 0.97, 1.0))
	rope.top_level = true
	rope.visible = false
	rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rope)
	# C32: slack-rope sag segments. Plain container (not recorded itself); segments are
	# top_level Node3D children so the C25 recorder captures their global transforms.
	rope_sag = Node.new()
	rope_sag.name = "rope_sag"
	add_child(rope_sag)
	for i in 6:
		var seg := MeshInstance3D.new()
		seg.name = "seg%d" % i
		seg.mesh = rope.mesh
		seg.material_override = rope.material_override
		seg.top_level = true
		seg.visible = false
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rope_sag.add_child(seg)
		rope_segs.append(seg)

func fwd_cam() -> Vector3:
	return Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))

func wish() -> Vector3:
	var f := fwd_cam()
	var r := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
	var w := r * input_dir.x + f * input_dir.y
	return w.limit_length(1.0)

func hvel() -> Vector3:
	return Vector3(velocity.x, 0, velocity.z)

func chest() -> Vector3:
	return global_position + Vector3(0, 1.3, 0)

func _physics_process(dt: float) -> void:
	_phys_tick += 1
	swing_cool -= dt
	wall_cool -= dt
	match st:
		St.GROUND: _ground(dt)
		St.AIR: _air(dt)
		St.SWING: _swing(dt)
		St.WALL: _wall(dt)
	jump_pressed = false
	if velocity.length() > MAX_SPEED:
		velocity = velocity.normalized() * MAX_SPEED
	_orient(dt)
	_rope_visual(dt)
	if orient_log: _record_motion_tick(dt)

func _ground(dt: float) -> void:
	var w := wish()
	var hv := hvel()
	var target := w * (SPRINT if sprint else RUN)
	var acc := 70.0 if w.length() > 0.1 else 45.0
	if hv.length() > SPRINT + 1.0:
		acc = 12.0  # keep momentum from a swing landing
	hv = hv.move_toward(target, acc * dt)
	velocity.x = hv.x
	velocity.z = hv.z
	velocity.y -= G * dt
	if jump_pressed:
		velocity.y = 12.0 if sprint else 9.5
		st = St.AIR
	elif swing_held and swing_cool <= 0.0 and _try_attach(true):
		return
	move_and_slide()
	if not is_on_floor():
		air_time += dt
		if air_time > 0.12:
			st = St.AIR
	else:
		air_time = 0.0
	if st == St.GROUND and w.length() > 0.5 and wall_cool <= 0.0:
		_try_wall(w)

func _air(dt: float) -> void:
	velocity.y -= G * dt
	var w := wish()
	var hv := hvel()
	hv += w * 11.0 * dt
	var cap: float = max(hv.length(), SPRINT)
	hv = hv.limit_length(cap)
	velocity.x = hv.x
	velocity.z = hv.z
	if swing_held and swing_cool <= 0.0 and _try_attach(false):
		return
	move_and_slide()
	if is_on_floor():
		landed.emit(-velocity.y)
		st = St.GROUND
		air_time = 0.0
		return
	if wall_cool <= 0.0:
		var into := w if w.length() > 0.3 else hv.normalized()
		if is_on_wall():
			_try_wall(into)

func _try_attach(from_ground: bool) -> bool:
	var space := get_world_3d().direct_space_state
	var hv := hvel()
	var f := hv.normalized() if hv.length() > 4.0 else fwd_cam()
	if wish().length() > 0.3 and hv.length() < 10.0:
		f = wish().normalized()
	var origin := chest()
	var best := Vector3.ZERO
	var best_score := -1e9
	var best_side := 0
	for side in [-1, 1]:
		for yaw_off in [10.0, 22.0, 38.0]:
			for elev in [42.0, 56.0, 70.0]:
				var d := f.rotated(Vector3.UP, deg_to_rad(yaw_off) * side)
				var e := deg_to_rad(elev)
				d = (d * cos(e) + Vector3.UP * sin(e)).normalized()
				var q := PhysicsRayQueryParameters3D.create(origin, origin + d * 95.0, 1)
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					continue
				var p: Vector3 = hit.position
				var dist := origin.distance_to(p)
				var hgt := p.y - origin.y
				if hgt < 6.0 or dist < 9.0:
					continue
				var score: float = -abs(dist - 36.0) * 0.7 + min(hgt, 40.0) * 0.25
				var flat := Vector3(p.x - origin.x, 0, p.z - origin.z).normalized()
				score += flat.dot(f) * 14.0
				if side == swing_side:
					score += 5.0
				if score > best_score:
					best_score = score
					best = p
					best_side = side
	if best_score < -1e8:
		return false
	anchor = best
	rope_len = origin.distance_to(anchor) * 0.94
	swing_side = best_side
	st = St.SWING
	rope_show = 0.0
	swings += 1
	web_fired.emit()
	if sag_log:
		motion_guard = true   # QA (C32): arm actual-pose recorder at attach so sag windows replay exactly
	# attach kick: pull forward so a standing start becomes a swing
	var boost := f * (7.0 if hv.length() < 20.0 else 2.5)
	if from_ground:
		boost += Vector3.UP * 9.0
	velocity += boost
	return true

func release(extra := true) -> void:
	st = St.AIR
	web_released.emit()
	swing_cool = 0.28
	swing_side = -swing_side
	if extra:
		velocity.y += 5.0
		velocity += hvel().normalized() * 2.5

func _swing(dt: float) -> void:
	if not swing_held:
		release()
		return
	velocity.y -= G * dt
	var w := wish()
	velocity += w * 6.0 * dt
	# pump: steering WITH the motion feeds energy into the arc, against it brakes
	if w.length() > 0.2 and velocity.length() > 3.0:
		var along: float = w.normalized().dot(velocity.normalized())
		if along > 0.1:
			velocity += velocity.normalized() * along * 13.0 * dt
	# gentle reel-in keeps tension and lifts the arc
	rope_len = max(rope_len - 3.0 * dt, 7.0)
	var origin := chest()
	var pred := origin + velocity * dt
	var r := pred - anchor
	if r.length() > rope_len:
		pred = anchor + r.normalized() * rope_len
		velocity = (pred - origin) / dt
	move_and_slide()
	if origin.y > anchor.y - 2.5 and velocity.y > 0.0:
		release()
		return
	if is_on_floor():
		st = St.GROUND
		swing_cool = 0.3
		return
	if is_on_wall() and wall_cool <= 0.0:
		if _try_wall(hvel().normalized() if hvel().length() > 1.0 else fwd_cam()):
			swing_cool = 0.3
			return

func _try_wall(dir: Vector3) -> bool:
	if dir.length() < 0.1:
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(chest(), chest() + dir.normalized() * 1.2, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	var n: Vector3 = hit.normal
	if abs(n.y) > 0.3:
		return false
	wall_n = Vector3(n.x, 0, n.z).normalized()
	st = St.WALL
	velocity = Vector3(0, max(velocity.y, 2.0), 0) + (hvel() - wall_n * hvel().dot(wall_n)) * 0.5
	return true

func _wall(dt: float) -> void:
	var facing := -wall_n
	var right := facing.cross(Vector3.UP)
	var up_speed := 13.0 if sprint else 6.0
	var target_up := input_dir.y * up_speed
	if input_dir.y <= 0.05:
		target_up = -1.5 if input_dir.y > -0.5 else -8.0
	velocity.y = move_toward(velocity.y, target_up, 40.0 * dt)
	var lat := right * input_dir.x * (9.0 if sprint else 5.0)
	var cur_lat := velocity - wall_n * velocity.dot(wall_n)
	cur_lat.y = 0
	cur_lat = cur_lat.move_toward(lat, 30.0 * dt)
	velocity.x = cur_lat.x - wall_n.x * 2.0
	velocity.z = cur_lat.z - wall_n.z * 2.0
	if jump_pressed:
		velocity = wall_n * 9.0 + Vector3.UP * 10.0 + fwd_cam() * 3.0
		st = St.AIR
		wall_cool = 0.4
		return
	if swing_held and swing_cool <= 0.0:
		wall_cool = 0.4
		st = St.AIR
		if _try_attach(false):
			return
	move_and_slide()
	var space := get_world_3d().direct_space_state
	var hi := space.intersect_ray(PhysicsRayQueryParameters3D.create(chest() + Vector3.UP * 0.6, chest() + Vector3.UP * 0.6 + facing * 1.3, 1))
	var lo := space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3, global_position + Vector3.UP * 0.3 + facing * 1.3, 1))
	if hi.is_empty() and not lo.is_empty() and velocity.y > 0.0:
		# ledge vault onto the roof
		velocity = Vector3.UP * 8.5 + facing * 6.0
		st = St.AIR
		wall_cool = 0.6
		return
	if hi.is_empty() and lo.is_empty():
		st = St.AIR
		wall_cool = 0.3
		return
	if not hi.is_empty():
		var n: Vector3 = hi.normal
		if abs(n.y) < 0.3:
			wall_n = Vector3(n.x, 0, n.z).normalized()
	if is_on_floor() and input_dir.y <= 0.05:
		st = St.GROUND
		wall_cool = 0.5

func _valid_dir(v: Vector3) -> bool:
	# C23: both blend inputs must be finite and unit-ish (length in [0.5, 2]) before dot/slerp.
	# Rejects NaN/Inf, zero, denormalized-beyond-tolerance and scaled inputs. A tolerance band
	# (not == 1.0) because legit sources carry f32 rounding (~0.9994 axes observed in C22).
	if not v.is_finite():
		return false
	var l2 := v.length_squared()
	return l2 >= 0.25 and l2 <= 4.0

func _mark_guard() -> void:
	# C23: after any ORIENTGUARD print, record the pre-event orientation and arm a context dump.
	# C23c: pixel evidence must come from DRAWN frames - _orient runs at 60Hz physics while the
	# renderer draws far slower headless, so viewport readback here would return one stale
	# texture for several ticks (the C23b identical-panels defect). Guard pixels are captured
	# post-draw via arm_guard_shots() instead; telemetry ticks are paired with draw indices.
	if not orient_log:
		return
	motion_guard = true
	print("ORIENTCTX pre tick=", _orient_frames, " st=", _prev_st, " q=", _prev_q)
	# C25: dump the full pre-event state for the fixed-step replay (--replay consumes this):
	# hero kinematics + facing/up state + world position, keyed by tick
	var rec := {
		"tick": _orient_frames, "st": st, "prev_st": _prev_st,
		"pos": [global_position.x, global_position.y, global_position.z],
		"vel": [velocity.x, velocity.y, velocity.z],
		"face": [face.x, face.y, face.z],
		"basis_q": [_prev_q.x, _prev_q.y, _prev_q.z, _prev_q.w],
		"anchor": [anchor.x, anchor.y, anchor.z],
		"wall_n": [wall_n.x, wall_n.y, wall_n.z],
		"sprint": sprint,
	}
	if cam_ref != null:
		var cq: Quaternion = cam_ref.global_transform.basis.get_rotation_quaternion()
		var cp: Vector3 = cam_ref.global_position
		rec["cam_q"] = [cq.x, cq.y, cq.z, cq.w]
		rec["cam_pos"] = [cp.x, cp.y, cp.z]
	var f := FileAccess.open("/tmp/qa/guard_state_%d.json" % _orient_frames, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(rec))
		f.close()
	_ctx_dump = 4
	guard_shots = 5

var guard_shots := 0   # QA-only (C23c): number of post-draw frames to capture around a guard event
var cam_ref: Camera3D = null   # QA-only (C25): set by main so guard records carry the event camera

func _rot_step(a: Vector3, b: Vector3, max_rad: float, spin_ref: Vector3) -> Vector3:
	# C23: deterministic bounded-rate rotation for the near-antiparallel band where slerp's
	# axis (a x b) is ill-conditioned. Rotates a around spin_ref (the facing direction) by at
	# most max_rad: the angle between a and spin_ref is preserved, so the facing projection
	# fdir = face.slide(up) stays stable through the inversion (pure roll, no facing whip).
	# After a step or two the pair is out of the band and slerp re-engages. Per-tick motion
	# stays <= the blend's normal max rate (t * gap), matching the continuity the old
	# always-slerp up path gave when it was well-conditioned. Falls back to a fixed
	# perpendicular axis if spin_ref is parallel to a (rotation would have no effect).
	var axis := spin_ref
	if abs(a.dot(axis)) > 0.9:
		axis = a.cross(Vector3.FORWARD)
		if axis.length() < 0.1:
			axis = a.cross(Vector3.RIGHT)
		axis = axis.normalized()
	return a.rotated(axis, min(a.angle_to(b), max_rad)).normalized()

func _dir_blend(a: Vector3, b: Vector3, t: float) -> Vector3:
	# C22: Vector3.slerp's internal axis (a x b) is ill-conditioned for near-parallel inputs and
	# Godot 4.5 rejects the denormalized axis in set_axis_angle - lerp there, slerp in the
	# well-conditioned band, snap when antiparallel (matches the previous face behavior).
	var d := a.dot(b)
	if d > 0.999:
		return a.lerp(b, t).normalized()
	if d > -0.95:
		return a.slerp(b, t).normalized()
	if orient_log: print("ORIENTGUARD blend-antiparallel-snap st=", st, " a=", a, " b=", b)
	_mark_guard()
	return b

func _orient(dt: float) -> void:
	var up := Vector3.UP
	var dir := face
	var hv := hvel()
	match st:
		St.WALL:
			dir = -wall_n
			# body leans into the wall; feet on the facade while wall-running
			up = (Vector3.UP * 0.35 + wall_n * 0.94).normalized() if (sprint and velocity.y > 4.0) else Vector3.UP
		St.SWING:
			if hv.length() > 1.0:
				dir = hv.normalized()
			up = (anchor - chest()).normalized().lerp(Vector3.UP, 0.35).normalized()
		_:
			var w := wish()
			if hv.length() > 1.0:
				dir = hv.normalized()
			elif w.length() > 0.2:
				dir = w.normalized()
	# C23 order fix (critic finding): validate up BEFORE any slide consumes it - the old order
	# slid dir against the raw branch up, so a NaN up emitted a "normal must be normalized"
	# engine diagnostic mid-frame even though the later sanitation recovered the basis.
	if not _valid_dir(up):
		if orient_log: print("ORIENTGUARD up-sanitize st=", st, " up=", up)
		_mark_guard()
		up = Vector3.UP
	up = up.normalized()
	# projections against the now-validated up (invalid lean-up reset to UP above skips the
	# WALL lean projection, keeping -wall_n; the SWING slide can still zero dir, caught below)
	match st:
		St.WALL:
			if up != Vector3.UP:
				dir = Vector3.UP.slide(up).normalized()
		St.SWING:
			dir = dir.slide(up).normalized()
	# C22/C23: sanitize every input before use - the old Basis.looking_at path engine-errored on
	# denormalized or near-parallel axes. Guaranteed by construction below: finite, unit-length
	# dir/up, a validated previous-up, and a nondegenerate cross product, or we keep the
	# previous pose for this frame. Both _dir_blend inputs are validated BEFORE dot/slerp:
	# an invalid dir falls back to face only when face itself is valid, else FORWARD (C23:
	# falling back to a bad face is not sanitation).
	if not _valid_dir(dir):
		if orient_log: print("ORIENTGUARD dir-sanitize st=", st, " dir=", dir)
		_mark_guard()
		dir = face if _valid_dir(face) else Vector3.FORWARD
	dir = dir.normalized()   # C23: accepted non-unit inputs are normalized BEFORE dot/axis math
	var t := 1.0 - exp(-10.0 * dt)
	if not _valid_dir(face):
		if orient_log: print("ORIENTGUARD face-sanitize st=", st, " face=", face)
		_mark_guard()
		face = dir
	face = face.normalized()   # C23c: accepted non-unit face normalized BEFORE _dir_blend's dot -
	# a 1.5-length face at 40 deg reads dot 1.149 instead of cos .766 and selects the wrong branch
	face = _dir_blend(face, dir, t)
	if not _valid_dir(face):
		face = dir   # dir is validated above, so this fallback is always sane
	var prev_y: Vector3 = model.global_transform.basis.y
	if not _valid_dir(prev_y):
		# C23: invalid/degenerate previous-up resets to UP rather than entering the blend
		if orient_log: print("ORIENTGUARD prevy-reset st=", st, " prev_y=", prev_y)
		_mark_guard()
		prev_y = Vector3.UP
	prev_y = prev_y.normalized()   # C23: accepted non-unit previous-up normalized before the blend
	# C23: the up path keeps the pre-C22 always-slerp CONTINUITY - no snapping. Near-parallel
	# uses lerp (ill-conditioned slerp axis), the well-conditioned band slerps, and the
	# antiparallel band takes a bounded-rate rot-step (<= t*180 deg/tick, same cap as slerp).
	var dup := prev_y.dot(up)
	var cur_up: Vector3
	if dup > 0.999:
		cur_up = prev_y.lerp(up, t).normalized()
	elif dup > -0.95:
		cur_up = prev_y.slerp(up, t).normalized()
	else:
		if orient_log:
			print("ORIENTGUARD up-antiparallel-rotstep st=", st, " prev_y=", prev_y, " up=", up)
			_mark_guard()
		cur_up = _rot_step(prev_y, up, t * PI, face)
	if not _valid_dir(cur_up):
		if orient_log: print("ORIENTGUARD up-slerp-sanitize st=", st, " cur_up=", cur_up)
		_mark_guard()
		cur_up = up
	cur_up = cur_up.normalized()
	var fallback_triggered := false
	var fdir := face.slide(cur_up)
	if not fdir.is_finite() or fdir.length() < 0.2:
		fallback_triggered = true
		# face ~parallel to up: derive a guaranteed-perpendicular fallback from cur_up
		if orient_log:
			print("ORIENTGUARD fdir-parallel-fallback st=", st, " face=", face, " cur_up=", cur_up, " slide_len=", fdir.length() if fdir.is_finite() else -1.0)
			_mark_guard()
		fdir = cur_up.cross(Vector3.FORWARD)
		if fdir.length() < 0.2:
			fdir = cur_up.cross(Vector3.RIGHT)
		if not fdir.is_finite() or fdir.length() < 0.2:
			if orient_log:
				print("ORIENTGUARD keep-pose st=", st)
				_mark_guard()
			return   # keep the previous pose this frame rather than feed looking_at garbage
	fdir = fdir.normalized()
	var xchk := cur_up.cross(fdir)
	if not xchk.is_finite() or xchk.length() < 0.1:
		if orient_log:
			print("ORIENTGUARD cross-keep-pose st=", st)
			_mark_guard()
		return   # nondegenerate cross check: keep previous pose
	# C22: build the basis explicitly - Basis.looking_at's internal fallback passes a
	# denormalized axis to set_axis_angle under Godot 4.5's tightened is_normalized() check
	# (observed 385 engine errors in one demo run with otherwise-sane inputs).
	# Same convention as looking_at: model faces -Z, so z = -fdir.
	var zb := -fdir
	var xb := cur_up.cross(zb).normalized()
	var yb := zb.cross(xb).normalized()
	model.global_transform.basis = _continuous_fallback(model.global_transform.basis, Basis(xb, yb, zb), dt, fallback_triggered)
	if orient_log:
		# C23 telemetry: full-orientation delta (quaternion angle covers yaw/roll/pitch, not just
		# the up axis), per-state maxima tied to frame IDs, state-transition records, and the
		# armed post-guard context dump. Angle via 2*acos(|q1.q2|) is double-cover safe.
		_orient_frames += 1
		var q: Quaternion = model.global_transform.basis.get_rotation_quaternion()
		if st != _prev_st and _prev_st != -1:
			print("ORIENTSTATE ", _prev_st, "->", st, " frame=", _orient_frames)
		var deg := 0.0
		if _orient_frames > 1:
			deg = rad_to_deg(2.0 * acos(clamp(abs(_prev_q.dot(q)), 0.0, 1.0)))
			if deg > _max_deg.get(st, 0.0):
				_max_deg[st] = deg
				print("ORIENTMAX st=", st, " deg=", snapped(deg, 0.01), " dt=", snapped(dt, 0.001), " frame=", _orient_frames)
		if _ctx_dump > 0:
			print("ORIENTCTX post tick=", _orient_frames, " st=", st, " q=", q, " ddeg=", snapped(deg, 0.01), " dt=", snapped(dt, 0.001))
			_ctx_dump -= 1
		_prev_q = q
		_prev_st = st
	var rise := 0.0
	if st == St.SWING:
		rise = velocity.y / 20.0
	model.pose(int(st), dt, hv.length(), {"vy": velocity.y, "side": 1 if swing_side > 0 else 0, "rise": rise})

func _rope_seg(a: Vector3, b: Vector3, seg: MeshInstance3D) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.01:
		seg.visible = false
		return
	var y := d / L
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	seg.global_transform = Transform3D(Basis(x, y * L, z), (a + b) * 0.5)
	seg.visible = true

func _rope_visual(dt: float) -> void:
	if st != St.SWING:
		rope.visible = false
		for seg in rope_segs: seg.visible = false
		rope_sagged = false
		return
	rope_show = min(rope_show + dt * 9.0, 1.0)
	var a := model.hand_pos(1 if swing_side > 0 else 0)
	var b := a.lerp(anchor, rope_show)
	var d := b - a
	var L := d.length()
	if L < 0.05:
		rope.visible = false
		for seg in rope_segs: seg.visible = false
		return
	# C32: physical slack drives a catenary-approx droop. Physics untouched; this reads
	# the same rope_len constraint the swing solver uses. Hysteresis avoids taut/slack flicker.
	var slack: float = max(0.0, rope_len - chest().distance_to(anchor))
	var sag: float = min(sqrt(3.0 * slack * L / 8.0), L * 0.35) * rope_show * rope_show
	if not rope_sagged and sag >= 0.05:
		rope_sagged = true
	elif rope_sagged and sag < 0.02:
		rope_sagged = false
	if sag_log and rope_sagged:
		print("SAG tick=", _phys_tick, " slack=", snappedf(slack, 0.01), " sag=", snappedf(sag, 0.01), " L=", snappedf(L, 0.1))
	# QA (C32): project the rendered rope geometry to screen space for pixel anchoring.
	# Curve midpoint of the quadratic Bezier at t=0.5 is mid(a,b) - UP*sag*0.5.
	if sag_log and cam_ref != null and (rope_sagged or _phys_tick % 20 == 0):
		var m3 := (a + b) * 0.5 - Vector3.UP * (sag * 0.5 if rope_sagged else 0.0)
		var pa := cam_ref.unproject_position(a)
		var pm := cam_ref.unproject_position(m3)
		var pb := cam_ref.unproject_position(b)
		var chord_mid := (pa + pb) * 0.5
		print("SAGPROJ tick=", _phys_tick, " path=", "seg" if rope_sagged else "line",
			" a=(", snappedf(pa.x, 0.1), ",", snappedf(pa.y, 0.1), ")",
			" m=(", snappedf(pm.x, 0.1), ",", snappedf(pm.y, 0.1), ")",
			" b=(", snappedf(pb.x, 0.1), ",", snappedf(pb.y, 0.1), ")",
			" devpx=", snappedf(pm.distance_to(chord_mid), 0.1))
	if not rope_sagged:
		for seg in rope_segs: seg.visible = false
		_rope_seg(a, b, rope)
		return
	rope.visible = false
	var ctrl := (a + b) * 0.5 - Vector3.UP * sag
	var prev := a
	for i in rope_segs.size():
		var t := float(i + 1) / rope_segs.size()
		var u := 1.0 - t
		var pt := u * u * a + 2.0 * u * t * ctrl + t * t * b
		_rope_seg(prev, pt, rope_segs[i])
		prev = pt

# C25 actual-pose recorder. No physics reconstruction: stores articulated local transforms,
# hero world transform and camera from the same completed physics tick.
var motion_target_error := 0.0
var motion_cap_deg := 0.0
var fallback_recovering := false
var fallback_recovery_ticks := 0
var motion_guard := false
var motion_previous: Dictionary = {}
var motion_pending: Array = []
func _xf_values(x: Transform3D) -> Array:
	return [x.basis.x.x,x.basis.x.y,x.basis.x.z,x.basis.y.x,x.basis.y.y,x.basis.y.z,x.basis.z.x,x.basis.z.y,x.basis.z.z,x.origin.x,x.origin.y,x.origin.z]
func _motion_nodes(n: Node, root: Node, out: Dictionary) -> void:
	if n is Node3D:
		out[str(root.get_path_to(n))] = {"xf": _xf_values(n.transform), "visible": n.visible}
	for child in n.get_children(): _motion_nodes(child, root, out)
func _record_motion_tick(dt: float) -> void:
	var nodes := {}
	_motion_nodes(model, self, nodes)
	_motion_nodes(rope, self, nodes)
	_motion_nodes(rope_sag, self, nodes)
	var sample := {"recovering": fallback_recovering, "target_error_deg": motion_target_error, "cap_deg": motion_cap_deg, "tick": _orient_frames, "st": st, "dt": dt, "hero": _xf_values(global_transform), "nodes": nodes}
	if cam_ref != null: sample["camera"] = _xf_values(cam_ref.global_transform)
	if motion_guard and not motion_previous.is_empty():
		motion_pending.append({"event_tick": _orient_frames, "samples": [motion_previous.duplicate(true)]})
	for event in motion_pending:
		event["samples"].append(sample.duplicate(true))
		if event["samples"].size() == 60:
			var path := "/tmp/qa/motion_%d.json" % event["event_tick"]
			var file := FileAccess.open(path, FileAccess.WRITE)
			assert(file != null, "motion recording cannot open output")
			file.store_string(JSON.stringify(event))
			file.close()
			print("MOTIONREC event=", event["event_tick"], " samples=60 path=", path)
	motion_pending = motion_pending.filter(func(e): return e["samples"].size() < 60)
	motion_guard = false
	motion_previous = sample

# C26: only fallback entry/recovery is rate limited. Ordinary facing reversals unchanged.
func _continuous_fallback(previous: Basis, target: Basis, dt: float, triggered: bool) -> Basis:
	if triggered and not fallback_recovering:
		fallback_recovery_ticks = 0
		if orient_log: print("FALLBACKREC enter_tick=", _orient_frames + 1)
	fallback_recovering = fallback_recovering or triggered
	motion_target_error = 0.0
	motion_cap_deg = rad_to_deg(deg_to_rad(720.0) * max(dt, 0.0))
	if not fallback_recovering: return target
	fallback_recovery_ticks += 1
	if not (previous.is_finite() and abs(previous.determinant() - 1.0) < 0.01):
		fallback_recovering = false
		return target # invalid prior pose has no meaningful continuity, existing sanitation owns it
	var a := previous.get_rotation_quaternion().normalized()
	var b := target.get_rotation_quaternion().normalized()
	var angle := a.angle_to(b)
	motion_target_error = rad_to_deg(angle)
	var cap: float = deg_to_rad(720.0) * max(dt, 0.0)
	if angle <= cap or angle < 0.00001:
		if orient_log: print("FALLBACKREC release_tick=", _orient_frames + 1, " ticks=", fallback_recovery_ticks)
		fallback_recovering = false
		return target
	return Basis(a.slerp(b, cap / angle).normalized())
