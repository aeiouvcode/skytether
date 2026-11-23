class_name Traffic
extends Node3D
## Instanced cars, vans and pedestrians moving along the street grid.

var city: City
var cars: Array = []   # {lane, dir, off, s, v, kind, idx, stopped}
var peds: Array = []
var car_mm: MultiMeshInstance3D
var van_mm: MultiMeshInstance3D
var ped_mm: MultiMeshInstance3D
var blob_mm: MultiMeshInstance3D
var blob_basis := Basis.IDENTITY   # sun-aligned: one shared orientation so discs read as cast shadows, not decals
var rng := RandomNumberGenerator.new()
var t := 0.0
var hero_pos := Vector3(1e9, 0, 1e9)   # set by main each frame

func build(c: City, n_cars := 150, n_peds := 220) -> void:
	city = c
	rng.seed = 77
	var lanes := city.lanes()
	var body := U.vmat(0.35)
	body.metallic = 0.3
	var glass := U.mat(Color(0.08, 0.1, 0.13), 0.1, 0.5)
	var tyre := U.mat(Color(0.05, 0.05, 0.05), 0.9)
	var lights := U.emissive(Color(1.0, 0.9, 0.7), 0.6)
	var parts := [
		[U.box(Vector3(1.9, 0.75, 4.4)), Transform3D(Basis(), Vector3(0, 0.62, 0)), 0],
		[_sedan_cabin(), Transform3D.IDENTITY, 1],
		[U.box(Vector3(1.45, 0.07, 1.45)), Transform3D(Basis(), Vector3(0, 1.55, 0.22)), 0],
		[U.box(Vector3(1.7, 0.13, 0.10)), Transform3D(Basis(), Vector3(0, 0.48, -2.23)), 2],
		[U.box(Vector3(1.7, 0.13, 0.10)), Transform3D(Basis(), Vector3(0, 0.48, 2.23)), 2]]
	for side in [-1.0, 1.0]:
		parts.append([U.box(Vector3(0.38, 0.15, 0.06)), Transform3D(Basis(), Vector3(side * 0.64, 0.79, -2.23)), 3])
		# rear light uses existing emissive material; red tone is a later separate material decision
		parts.append([U.box(Vector3(0.32, 0.12, 0.06)), Transform3D(Basis(), Vector3(side * 0.67, 0.8, 2.23)), 3])
		parts.append([U.box(Vector3(0.065, 0.57, 0.10)), Transform3D(Basis(), Vector3(side * 0.79, 1.26, 0.3)), 0])

	for wx in [-0.88, 0.88]:
		for wz in [-1.35, 1.35]:
			parts.append([U.cyl(0.34, 0.26, 10), Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(wx, 0.34, wz)), 2])
	var car_mesh := U.merge(parts, [body, glass, tyre, lights])
	if "--car" in OS.get_cmdline_user_args():
		var triangles := 0
		for i in car_mesh.get_surface_count():
			var count := car_mesh.surface_get_array_index_len(i)
			triangles += (count if count > 0 else car_mesh.surface_get_array_len(i)) / 3
		print("CARSTATS surfaces=", car_mesh.get_surface_count(), " triangles=", triangles, " parts=", parts.size())
	var vparts := [
		[U.box(Vector3(2.1, 2.1, 5.4)), Transform3D(Basis(), Vector3(0, 1.35, 0.2)), 0],
		[U.box(Vector3(1.95, 0.8, 0.05)), Transform3D(Basis(), Vector3(0, 1.75, -2.52)), 1]]
	for wx in [-0.95, 0.95]:
		for wz in [-1.7, 1.8]:
			vparts.append([U.cyl(0.38, 0.28, 10), Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(wx, 0.38, wz)), 2])
	var van_mesh := U.merge(vparts, [body, glass, tyre])
	var palette := [Color(0.95, 0.75, 0.1), Color(0.95, 0.75, 0.1), Color(0.95, 0.75, 0.1),
		Color(0.85, 0.85, 0.87), Color(0.1, 0.1, 0.12), Color(0.55, 0.08, 0.08), Color(0.2, 0.3, 0.5),
		Color(0.5, 0.52, 0.55), Color(0.9, 0.9, 0.92)]
	var nv := 0
	for n in n_cars:
		var lane: Array = lanes[n % lanes.size()]
		var dir := 1.0 if (n / lanes.size()) % 2 == 0 else -1.0
		var kind := 1 if rng.randf() < 0.18 else 0
		var e := {"lane": lane, "dir": dir, "off": 3.5 * dir, "s": rng.randf_range(-city.H, city.H),
			"v": rng.randf_range(9.0, 14.0), "kind": kind, "idx": 0, "stopped": false,
			"flee": false, "flee_v": 18.0,
			"col": palette[rng.randi() % palette.size()] if kind == 0 else Color(0.92, 0.92, 0.9)}
		cars.append(e)
		if kind == 1:
			nv += 1
	car_mm = U.mm(car_mesh, n_cars - nv, true)
	car_mm.name = "mm_cars"
	van_mm = U.mm(van_mesh, nv, true)
	van_mm.name = "mm_vans"
	var ci := 0
	var vi := 0
	for e in cars:
		if e.kind == 0:
			e.idx = ci
			car_mm.multimesh.set_instance_color(ci, e.col)
			ci += 1
		else:
			e.idx = vi
			van_mm.multimesh.set_instance_color(vi, e.col)
			vi += 1
	add_child(car_mm)
	add_child(van_mm)
	# pedestrians: capsule body (instance colour) + head
	var cloth := U.vmat(0.9)
	var skin := U.mat(Color(0.72, 0.55, 0.42), 0.8)
	var ped_mesh := U.merge([
		[U.caps(0.22, 1.35), Transform3D(Basis(), Vector3(0, 0.72, 0)), 0],
		[U.sph(0.13, 8, 5), Transform3D(Basis(), Vector3(0, 1.55, 0)), 1]], [cloth, skin])
	ped_mm = U.mm(ped_mesh, n_peds, true)
	ped_mm.name = "mm_peds"
	var cloth_cols := [Color(0.15, 0.18, 0.25), Color(0.5, 0.2, 0.15), Color(0.8, 0.78, 0.7), Color(0.25, 0.35, 0.3),
		Color(0.1, 0.1, 0.1), Color(0.6, 0.45, 0.25), Color(0.3, 0.3, 0.55)]
	for n in n_peds:
		var lane: Array = lanes[rng.randi() % lanes.size()]
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var p := {"lane": lane, "off": side * rng.randf_range(8.2, 9.4), "s": rng.randf_range(-city.H, city.H),
			"v": rng.randf_range(1.0, 1.7) * (1.0 if rng.randf() < 0.5 else -1.0), "ph": rng.randf() * TAU,
			"dive": 0.0, "ddir": 1.0}
		peds.append(p)
		ped_mm.multimesh.set_instance_color(n, cloth_cols[rng.randi() % cloth_cols.size()].lightened(rng.randf_range(-0.1, 0.15)))
	add_child(ped_mm)
	ped_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# blob shadows: one instanced disc grounds every car/van/ped regardless of sun shadow range
	blob_mm = U.mm(U.cyl(1.0, 0.02, 14), cars.size() + peds.size(), false)
	blob_mm.name = "mm_blobs"
	blob_mm.material_override = U.unshaded(Color(0.02, 0.02, 0.03, 0.34), true)
	blob_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in cars.size():
		cars[i]["blob"] = i
	# sun direction must match main.gd's DirectionalLight3D (rotation -48, -32): elongate along the light's horizontal travel
	var sun_z: Vector3 = -Basis.from_euler(Vector3(deg_to_rad(-48.0), deg_to_rad(-32.0), 0.0)).z
	blob_basis = Basis.looking_at(Vector3(sun_z.x, 0.0, sun_z.z).normalized(), Vector3.UP)
	add_child(blob_mm)

# QA only: park a few peds on the sidewalk beside the pinned street vantage (ped blob proof)
func qa_peds_near(x_line: float, z0: float) -> void:
	var spread := [-7.0, -3.5, 2.5, 6.0]
	for n in min(4, peds.size()):
		var p: Dictionary = peds[n]
		p.lane = [1, x_line]
		p.off = -8.6
		p.s = z0 + spread[n]
		p.v = 0.4 * (1.0 if n % 2 == 0 else -1.0)

func lane_pos(lane: Array, s: float, off: float) -> Vector3:
	if lane[0] == 0:
		return Vector3(s, 0.0, lane[1] + off)
	return Vector3(lane[1] - off, 0.0, s)

func set_flee(i: int, on: bool, spd := 18.0) -> void:
	cars[i].flee = on
	cars[i].flee_v = spd

func car_pos(i: int) -> Vector3:
	var e: Dictionary = cars[i]
	return lane_pos(e.lane, e.s, e.off)

func _process(dt: float) -> void:
	t += dt
	var span := city.H * 2.0
	# signal phase: streets along x go for 9 s, then streets along z (1 s all-red between)
	var ph := fmod(t, 20.0)
	var green_axis := 0 if ph < 9.0 else (1 if ph >= 10.0 and ph < 19.0 else -1)
	for e in cars:
		var hold := false
		if e.lane[0] != green_axis:
			var rel: float = fposmod(e.s + city.H, City.P) if e.dir > 0 else fposmod(-(e.s + city.H), City.P)
			var ahead: float = City.P - rel
			hold = ahead > 9.5 and ahead < 13.0
		if not e.stopped and (e.flee or not hold):
			e.s += (e.flee_v if e.flee else e.v) * e.dir * dt
			if e.s > city.H:
				e.s -= span
			elif e.s < -city.H:
				e.s += span
		var pos := lane_pos(e.lane, e.s, e.off)
		var fwd := Vector3(e.dir, 0, 0) if e.lane[0] == 0 else Vector3(0, 0, e.dir)
		var b := Basis.looking_at(fwd, Vector3.UP)
		var xf := Transform3D(b, pos)
		if e.kind == 0:
			car_mm.multimesh.set_instance_transform(e.idx, xf)
		else:
			van_mm.multimesh.set_instance_transform(e.idx, xf)
		blob_mm.multimesh.set_instance_transform(e.blob, Transform3D(blob_basis * Basis.from_scale(Vector3(1.15, 1.0, 2.5) if e.kind == 1 else Vector3(1.0, 1.0, 2.2)), Vector3(pos.x, 0.06, pos.z)))
	for n in peds.size():
		var p: Dictionary = peds[n]
		p.s += p.v * dt
		if p.s > city.H:
			p.s -= span
		elif p.s < -city.H:
			p.s += span
		var pos := lane_pos(p.lane, p.s, p.off)
		var dhx: float = pos.x - hero_pos.x
		var dhz: float = pos.z - hero_pos.z
		if dhx * dhx + dhz * dhz < 6.76 and p.dive <= 0.0:
			p.dive = 1.0
			p.ddir = -sign(dhz if p.lane[0] == 0 else dhx)
			if p.ddir == 0.0:
				p.ddir = 1.0
		p.dive = max(p.dive - dt * 1.4, 0.0)
		if p.dive > 0.0:
			var hop: float = p.dive * 2.1 * p.ddir
			if p.lane[0] == 0:
				pos.z += hop
			else:
				pos.x -= hop
		if city.park_rect.grow(2).has_point(Vector2(pos.x, pos.z)):
			pos.y = 0.3
		else:
			pos.y = 0.2
		pos.y += abs(sin(t * 6.0 + p.ph)) * 0.06
		var dir: float = sign(p.v)
		var fwd := Vector3(dir, 0, 0) if p.lane[0] == 0 else Vector3(0, 0, dir)
		ped_mm.multimesh.set_instance_transform(n, Transform3D(Basis.looking_at(fwd, Vector3.UP), pos))
		blob_mm.multimesh.set_instance_transform(cars.size() + n, Transform3D(blob_basis * Basis.from_scale(Vector3(0.42, 1.0, 0.62)), Vector3(pos.x, pos.y + 0.02, pos.z)))

# Original low-poly sedan cabin, glass wedge with inset roof footprint and sloped screens.
func _sedan_cabin() -> ArrayMesh:
	var v := [Vector3(-0.84,0.99,-1.15),Vector3(0.84,0.99,-1.15),Vector3(0.84,0.99,1.4),Vector3(-0.84,0.99,1.4),Vector3(-0.72,1.53,-0.5),Vector3(0.72,1.53,-0.5),Vector3(0.72,1.53,0.93),Vector3(-0.72,1.53,0.93)]
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(-1)
	# Winding follows Godot's clockwise front faces, matching BoxMesh convention.
	for face in [[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0],[4,7,6,5],[3,0,1,2]]:
		for i in [0,2,1,0,3,2]: mesh.add_vertex(v[face[i]])
	mesh.generate_normals()
	return mesh.commit()
