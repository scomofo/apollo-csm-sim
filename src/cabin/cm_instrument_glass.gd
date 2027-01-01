## Stationary glass, formed around moving instruments. The local contours,
## antireflection finish and aperture images are estimates. One transparent
## surface per fitted panel, independent of the live ball, needles and ink.
extends RefCounted

const GLASS := preload("res://src/cabin/cm_instrument_glass.gdshader")
const FIXTURES := {
	"MDC1": "FloodLeft", "MDC2": "FloodCentre", "MDC3": "FloodRight",
	"MDC4": "FloodRight", "MDC12": "FloodCentre",
}


static func build(cabin: CmCabin) -> void:
	var surfaces: Array[ShaderMaterial] = []
	for key: String in FIXTURES:
		var panel := cabin.panel_node(key)
		if panel.has_node("InstrumentGlass"):
			surfaces.append(panel.get_node("InstrumentGlass").material_override)
			continue
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var index := 0
		for instrument: Node3D in panel.get_children():
			if not instrument.has_meta("row"):
				continue
			var pose := instrument.transform
			match instrument.get_meta("row").type:
				"fdai":
					# Fixed wings pass 31.9 mm above the plane at ±20 mm.
					index = _dome(surface, index, pose, 34.55, 22.0, 15.6, 64)
				"gauge":
					index = _dome(surface, index, pose, 26.25, 8.55, 3.45, 40)
				"strip":
					# Cover the parked index below the scale as well.
					index = _pane(surface, index, pose, Vector2(16.6, 48.6), 10.4, 1.10, 6.3, 0.88)
				"clock", "numeric":
					var window := instrument.get_node("Window") as MeshInstance3D
					var half_width := window.mesh.get_aabb().size.x * 500.0 - 1.95
					index = _pane(surface, index, pose, Vector2(half_width, 6.05), 5.45, 0.27, 4.95, 0.58)
		if index == 0:
			continue
		var glass := MeshInstance3D.new()
		glass.name = "InstrumentGlass"
		glass.mesh = surface.commit()
		glass.set_meta("visual_only", true)
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var finish := ShaderMaterial.new()
		finish.shader = GLASS
		finish.render_priority = 1 # Over the existing transparent scale lettering.
		finish.set_shader_parameter("panel_to_body", panel.transform)
		finish.set_shader_parameter("rendezvous", _aperture("RightRendezvous"))
		finish.set_shader_parameter("hatch", _aperture("Hatch"))
		finish.set_shader_parameter("side_window", _aperture("RightSide"))
		finish.set_shader_parameter("light_centre", cabin.get_node(FIXTURES[key]).position)
		glass.material_override = finish
		panel.add_child(glass)
		surfaces.append(finish)
	surfaces.append(preload("res://src/cabin/cm_window.gd").glazing(cabin))
	cabin.set_meta("reflective_glass", surfaces)
	update_lights(cabin)


## Single body-frame direction to the Sun and fractional visible disc.
## The mesh and its material references remain fixed as the capsule turns.
static func update_sun(cabin: CmCabin, visibility: float, sun_body: Vector3) -> void:
	if not cabin.has_meta("reflective_glass"):
		return
	var direction := sun_body.normalized()
	var sun := Vector4(direction.x, direction.y, direction.z, clampf(visibility, 0.0, 1.0))
	for surface: ShaderMaterial in cabin.get_meta("reflective_glass"):
		surface.set_shader_parameter("solar", sun)


static func _aperture(key: String) -> Vector3:
	var win: Dictionary = CmCabin.WINDOWS[key]
	var x: float = (win.x.x + win.x.y) * 0.5
	var radial := Vector2.from_angle(deg_to_rad(win.phi_deg)) * CmCabin.wall_radius(x)
	return Vector3(x, radial.x, radial.y)


## Called after the cabin drives its floods. Use the actual warm-up curve
## and separate electrical feeds, without adding another bus subscription.
static func update_lights(cabin: CmCabin) -> void:
	var glazing := cabin.get_node_or_null("WindowGlazing") as MeshInstance3D
	for key: String in FIXTURES:
		var glass := cabin.panel_node(key).get_node_or_null("InstrumentGlass") as MeshInstance3D
		if not glass:
			continue
		var lamp := cabin.get_node(FIXTURES[key]) as OmniLight3D
		var c := lamp.light_color
		var level := Vector3(c.r, c.g, c.b) * (lamp.light_energy / 0.39)
		glass.material_override.set_shader_parameter("light_colour", level)
		if glazing and key in ["MDC1", "MDC2", "MDC3"]:
			var source := "lamp_" + str(FIXTURES[key]).trim_prefix("Flood").to_lower()
			glazing.material_override.set_shader_parameter(source, level)


## Clockwise concentric rings. Smooth spherical normals across the crown,
## extra support at the machined edge. All section dimensions are in mm.
static func _dome(st: SurfaceTool, start: int, pose: Transform3D, radius: float,
		rim_z: float, rise: float, sides: int) -> int:
	var sphere := (radius * radius + rise * rise) / (2.0 * rise)
	_vertex(st, pose, Vector2.ZERO, rim_z + rise, Vector3.BACK, radius, 1.0)
	var next := start + 1
	for r: float in [0.20 * radius, 0.40 * radius, 0.60 * radius, 0.78 * radius, 0.92 * radius, radius]:
		var h := sqrt(sphere * sphere - r * r)
		for i in sides:
			var p := Vector2.from_angle(-TAU * i / sides) * r
			_vertex(st, pose, p, rim_z + rise - sphere + h, Vector3(p.x, p.y, h), radius - r, 1.0)
		_join(st, start, next, sides)
		next += sides
	return next


## Gently bowed rectangular face with a chamfer down to its recess.
static func _pane(st: SurfaceTool, start: int, pose: Transform3D, half: Vector2,
		peak: float, bow: float, seat: float, finish: float) -> int:
	_vertex(st, pose, Vector2.ZERO, peak, Vector3.BACK, minf(half.x, half.y), finish)
	var next := start + 1
	for inset: float in [1.6, 0.70, 0.0]:
		var x := half.x - inset
		var y := half.y - inset
		var c := 0.45
		var ring := [Vector2(x, 0), Vector2(x, -y + c), Vector2(x - c, -y), Vector2(0, -y),
			Vector2(-x + c, -y), Vector2(-x, -y + c), Vector2(-x, 0), Vector2(-x, y - c),
			Vector2(-x + c, y), Vector2(0, y), Vector2(x - c, y), Vector2(x, y - c)]
		for p: Vector2 in ring:
			var q := p / half
			var h := peak - 0.5 * bow * q.length_squared()
			var slope := q * bow / half
			if inset == 0.0:
				h = seat
				slope = q * 0.62
			_vertex(st, pose, p, h, Vector3(slope.x, slope.y, 1.0), inset, finish)
		_join(st, start, next, ring.size())
		next += ring.size()
	return next


static func _vertex(st: SurfaceTool, pose: Transform3D, p: Vector2, z: float,
		normal: Vector3, edge: float, finish: float) -> void:
	st.set_normal((pose.basis * normal).normalized())
	st.set_uv(Vector2(edge, finish))
	st.add_vertex(pose * (Vector3(p.x, p.y, z) * 0.001))


static func _join(st: SurfaceTool, start: int, next: int, count: int) -> void:
	for i in count:
		var a := next + i
		var b := next + (i + 1) % count
		if next == start + 1:
			st.add_index(start)
		else:
			st.add_index(a - count)
			st.add_index(b)
			st.add_index(b - count)
			st.add_index(a - count)
		st.add_index(a)
		st.add_index(b)
