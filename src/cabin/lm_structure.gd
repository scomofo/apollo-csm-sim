## Static crew compartment hardware in the LM body frame. Counts, profiles,
## fastenings and finishes are estimates. No collision or flight inputs.
extends RefCounted

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const SEAL := Color("212526")
const FRAME := Color("8e9692")
const SHADE := Color("4b5455")
const LIGHT := Color("c1c2b7")
const WEB := Color("ac9368")
const HOUSING := Color("56646a")


static func build(cabin: LmCabin) -> void:
	var front := Transform3D(LmCabin.FACE_BASIS, Vector3(0, 0, LmCabin.FRONT_Z))
	for window in LmCabin.WINDOWS:
		_window(cabin, window, front)
	_bulkhead(cabin, front)
	_overhead(cabin)
	_hatch(cabin, front)
	_floor(cabin)
	_lockers(cabin)


## Formed retainers follow the outside of the clockwise aperture, leaving
## the two centre sightlines and the full LPD untouched.
static func _window(cabin: LmCabin, key: String, front: Transform3D) -> void:
	var trim := Hardware.new()
	var corners: Array = LmCabin.WINDOWS[key]
	for i in 3:
		var a: Vector2 = corners[i] * 1000
		var b: Vector2 = corners[(i + 1) % 3] * 1000
		var along := b - a
		var normal := Vector2(-along.y, along.x).normalized()
		var mid := (a + b) / 2
		# Inboard black seal, metallic lip and fastened flange.
		for spec in [[15, 30, 6, SEAL], [17, 22, 11, FRAME], [6, 4, 13, LIGHT],
				[28, 3, 9, SHADE]]:
			var point: Vector2 = mid + normal * float(spec[0])
			var depth: float = spec[2]
			trim.block(Vector3(point.x, point.y, depth / 2 - 0.5),
				Vector3(along.length(), spec[1], depth + 1), spec[3], 0.9, along.angle())
		var count := ceili(along.length() / 81)
		for j in count:
			var p := a + along * ((j + 0.5) / count) + normal * 17
			trim.screw(Vector3(p.x, p.y, 11), j * 1.73)
	# The outer angles tie each shade into the bulkhead. A toothed
	# tape at each end rolls into the keeper above the window.
	for side in [-1, 1]:
		var end: float = corners[0].x * 1000 + 22 if side < 0 else corners[1].x * 1000 - 22
		trim.block(Vector3(end, -1370, 4), Vector3(51, 68, 8), SEAL, 3)
		trim.block(Vector3(end, -1346, 10), Vector3(48, 19, 9), FRAME, 2)
		for j in [-1, 1]:
			trim.screw(Vector3(end + 14 * j, -1346, 14.5), j * side)
	# Rolled sunshade, two trunnions and the pull tab above the glass.
	var x: float = (corners[0].x + corners[1].x) * 500
	trim.block(Vector3(x, -1372, 11), Vector3(455, 29, 23), SHADE, 6)
	trim.block(Vector3(x, -1377, 22), Vector3(405, 9, 6), SEAL, 1.4)
	trim.block(Vector3(x, -1380, 28), Vector3(52, 18, 8), WEB, 2)
	for sign_x in [-1, 1]:
		trim.block(Vector3(x + 207 * sign_x, -1372, 13), Vector3(22, 39, 29), FRAME, 4)
		trim.screw(Vector3(x + 207 * sign_x, -1372, 27.5), sign_x * 0.5)
	for j in range(-7, 8):
		trim.block(Vector3(x + j * 25, -1361, 21), Vector3(1.5, 5, 3), SEAL)
	trim.block(Vector3(x, -1387, 32), Vector3(38, 6, 3), LIGHT, 1)
	trim.mount(cabin, key + "Frame").transform = front


static func _bulkhead(cabin: LmCabin, front: Transform3D) -> void:
	var frame := Hardware.new()
	# Bridge from the angled flight instruments to the telescope pedestal.
	frame.block(Vector3(0, -1415, 27), Vector3(455, 369, 62), SHADE, 7)
	frame.block(Vector3(0, -1440, 58), Vector3(407, 266, 11), SEAL, 4)
	frame.block(Vector3(0, -1440, 65), Vector3(396, 255, 12), HOUSING, 3)
	frame.block(Vector3(0, -1780, 57), Vector3(35, 369, 114), SHADE, 5)
	frame.block(Vector3(0, -1780, 116), Vector3(24, 350, 7), FRAME, 3)
	for row in range(-2, 3):
		frame.screw(Vector3(0, -1780 + row * 79, 119.5), row * 0.81)
	for side in [-1, 1]:
		var x: int = 96 * side
		frame.block(Vector3(x, -1452, 72), Vector3(159, 128, 4), SEAL, 1.6)
		for row in 11:
			frame.block(Vector3(x, -1507 + row * 11, 76), Vector3(152, 6, 9), FRAME, 1.8)
		for row in [-1, 1]:
			frame.screw(Vector3(side * 185, -1440 + row * 113, 71), row * 0.6)
			frame.block(Vector3(215 * side, -1440 + 83 * row, 61), Vector3(17, 33, 14), LIGHT, 3)
		# Cable runs and standoffs along the jamb, outboard of both windows.
		for i in 3:
			frame.block(Vector3((760 + i * 13) * side, -1665, 8), Vector3(11, 475, 17),
				SEAL if i != 1 else WEB, 3)
		for y in [-1460, -1665, -1860]:
			frame.block(Vector3(773 * side, y, 10), Vector3(65, 18, 24), FRAME, 3)
			for end in [-1, 1]:
				frame.screw(Vector3(773 * side + end * 25, y, 22), end * 0.61)
		# Support brackets beneath the outboard hand controllers.
		frame.block(Vector3(side * 705, -2260, 55), Vector3(115, 94, 117), HOUSING, 7)
	frame.mount(cabin, "ConsoleSupports").transform = front
	# Angled harnesses, riveted strain reliefs and insulated service
	# lines on the two jambs. Keep each run outside the pane triangle.
	var service := Hardware.new()
	for s in [-1, 1]:
		for i in 4:
			var x: int = (830 + i * 16) * s
			var jacket: Color = [LIGHT, SHADE, Color("ad8253"), SEAL][i]
			service.block(Vector3(x, -1660, 11), Vector3(15, 550, 19), jacket, 4)
			for y in [-1410, -1760, -1850]:
				service.block(Vector3(x, y, 16), Vector3(16, 22, 19), SEAL, 3)
				service.block(Vector3(x, y, 18), Vector3(16, 12, 20), FRAME, 3)
		for y in [-1490, -1690]:
			service.block(Vector3(854 * s, y, 18), Vector3(101, 24, 17), SHADE, 4)
			for j in [-1, 1]:
				service.screw(Vector3(854 * s + 42 * j, y, 26.5), j)
		# The strut lies below the narrowing window, behind the
		# pedestal and the hand controllers.
		service.block(Vector3(611 * s, -2230, 19), Vector3(258, 42, 38), SHADE, 5, 0.25 * s)
		service.block(Vector3(611 * s, -2230, 39), Vector3(245, 22, 6), FRAME, 2, 0.25 * s)
		for j in [-1, 1]:
			service.screw(Vector3(611 * s + 103 * j, -2230 + 26 * j * s, 42), j)
	service.mount(cabin, "WindowServices").transform = front


## Local X runs along the cylinder axis, Y around the wall and +Z inward.
static func _overhead(cabin: LmCabin) -> void:
	var angles: Vector2 = LmCabin.OVERHEAD.theta_deg
	var limits: Vector2 = LmCabin.OVERHEAD.z
	var length := 1000 * (limits.y - limits.x)
	for i in 2:
		var a := angles[i] + (-1 if i == 0 else 1)
		var radial := Vector3(cos(deg_to_rad(a)), sin(deg_to_rad(a)), 0)
		var rail := Hardware.new()
		rail.block(Vector3(0, 0, 2), Vector3(length + 70, 34, 8), SEAL, 2)
		rail.block(Vector3(0, 0, 8), Vector3(length + 70, 25, 13), FRAME, 3)
		rail.block(Vector3(0, 0, 15), Vector3(length + 62, 20, 3), SHADE, 1)
		for side in [-1, 1]:
			rail.block(Vector3(0, 11 * side, 16), Vector3(length + 62, 2, 6), LIGHT, 0.5)
		for j in range(-2, 3):
			rail.screw(Vector3(j * 90, 0, 16.5), j * 1.8)
		var axes := Basis(Vector3.BACK, Vector3.BACK.cross(radial), -radial)
		rail.mount(cabin, "OverheadJamb%d" % i, true).transform = Transform3D(axes,
			LmCabin._on_wall(a, (limits.x + limits.y) / 2))
	# Short chord sections follow the ceiling instead of spanning the opening.
	var centre := (angles.x + angles.y) / 2
	var radial := Vector3(cos(deg_to_rad(centre)), sin(deg_to_rad(centre)), 0)
	var bow := Hardware.new()
	for i in 9:
		var a := deg_to_rad((angles.y - angles.x) * ((i + 0.5) / 9 - 0.5))
		var r := LmCabin.CC_R * 1000
		var span := r * deg_to_rad(angles.y - angles.x) / 9
		# Local Y points inward. Turn each segment in the cross-section
		# and keep the thickness along the cylinder axis.
		for band in [[3, 9, 32, SEAL], [10, 10, 24, FRAME], [16, 4, 12, SHADE]]:
			var radius := r - float(band[0])
			bow.block(Vector3(sin(a) * radius, r - cos(a) * radius, 0),
				Vector3(span + 0.35, band[1], band[2]), band[3], 0.7, a)
	var axes := Basis(Vector3.BACK.cross(radial), -radial, Vector3.BACK)
	var sill := bow.mount(cabin, "OverheadSill")
	sill.transform = Transform3D(axes, LmCabin._on_wall(centre, limits.x - 0.014))
	var lintel := sill.duplicate() as MeshInstance3D
	lintel.name = "OverheadLintel"
	lintel.position.z = limits.y + 0.014
	cabin.add_child(lintel)
	# Recessed cable tray and two bolted grab rails flanking the optics.
	for side in [-1, 1]:
		var t: float = 36.0 * side
		var normal := Vector3(cos(deg_to_rad(t)), sin(deg_to_rad(t)), 0)
		var rail := Hardware.new()
		rail.block(Vector3.ZERO, Vector3(746, 83, 12), SHADE, 4)
		for j in [-1, 0, 1]:
			rail.block(Vector3(0, j * 19, 10), Vector3(735, 18, 18), WEB if j == 0 else SEAL, 4)
		for j in [-3, -1, 1, 3]:
			rail.block(Vector3(108 * j, 0, 19), Vector3(30, 83, 14), FRAME, 4)
			for edge in [-1, 1]:
				rail.screw(Vector3(108 * j, 33 * edge, 26), j * edge)
		for j in [-1, 1]:
			rail.block(Vector3(108 * j, 0, 41), Vector3(20, 20, 47), FRAME, 5)
		rail.block(Vector3(0, 0, 62), Vector3(236, 21, 21), LIGHT, 5)
		rail.block(Vector3(0, 0, 62), Vector3(158, 24, 24), HOUSING, 6)
		for j in range(-5, 6):
			rail.block(Vector3(13 * j, 0, 62), Vector3(3, 25, 25), SEAL, 1)
		rail.mount(cabin, "CeilingTrayLeft" if side < 0 else "CeilingTrayRight").transform = Transform3D(
			Basis(Vector3.BACK, Vector3.BACK.cross(normal), -normal), LmCabin._on_wall(t, 1.10))


static func _hatch(cabin: LmCabin, front: Transform3D) -> void:
	var door := Hardware.new()
	for side in [-1, 1]:
		door.block(Vector3(side * 384, 0, 28), Vector3(36, 798, 25), FRAME, 5)
		door.block(Vector3(0, side * 384, 28), Vector3(727, 36, 25), FRAME, 5)
		door.block(Vector3(side * 350, 0, 25), Vector3(12, 714, 11), SEAL, 3)
		door.block(Vector3(0, side * 350, 25), Vector3(688, 12, 11), SEAL, 3)
		door.block(Vector3(side * 300, 0, 32), Vector3(38, 680, 25), SHADE, 6)
		door.block(Vector3(0, side * 270, 32), Vector3(565, 38, 25), SHADE, 6)
		for i in range(-3, 4):
			door.screw(Vector3(side * 384, i * 115, 40.5), i * 0.73)
			door.screw(Vector3(i * 110, side * 384, 40.5), i * 0.84)
		door.block(Vector3(-383, side * 215, 42), Vector3(73, 104, 20), Hardware.ALLOY, 5)
		door.block(Vector3(-397, side * 215, 50), Vector3(25, 121, 22), FRAME, 6)
	door.turned([[79, 20], [79, 36, SHADE], [71, 40, FRAME], [48, 40, SEAL],
		[44, 48, Hardware.STEEL], [31, 56, LIGHT]], 32, Vector2(165, -50))
	door.block(Vector3(109, -50, 61), Vector3(172, 24, 19), LIGHT, 5)
	door.block(Vector3(48, -50, 64), Vector3(81, 31, 23), Hardware.SAFETY, 5)
	door.mount(cabin, "HatchJamb").transform = front.translated_local(
		Vector3(0, LmCabin.HATCH.get_center().y, 0))


static func _floor(cabin: LmCabin) -> void:
	var deck := Hardware.new()
	for side in [-1, 1]:
		var x: int = side * 434
		deck.block(Vector3(x, 0, 3), Vector3(443, 891, 9), SEAL, 3)
		for i in range(-8, 9):
			deck.block(Vector3(x, 49 * i, 9), Vector3(416, 18, 9), FRAME, 2)
		for edge in [-1, 1]:
			deck.block(Vector3(x + 186 * edge, 0, 14), Vector3(24, 858, 9), SHADE, 2)
			for y in [-305, 305]:
				deck.block(Vector3(x + 186 * edge, y, 23), Vector3(44, 48, 20), LIGHT, 4)
				deck.screw(Vector3(x + 186 * edge, y, 33), edge * 0.7)
	deck.mount(cabin, "StationDeck").transform = Transform3D(
		Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT), Vector3(LmCabin.FLOOR_X, 0, 1.07))


## The fixed grips mark each hand position. No change to controller input.
static func grip(cabin: LmCabin, key: String, at: Vector3, aca: bool) -> void:
	var stick := Hardware.new()
	stick.block(Vector3(0, -82, 0), Vector3(56, 30, 61), Hardware.STEEL, 6)
	stick.block(Vector3(0, -65, 0), Vector3(38, 40, 48), Hardware.ALLOY, 6)
	stick.block(Vector3(0, 0, 0), Vector3(40, 124, 48), SEAL, 9)
	for i in range(-4, 4):
		stick.block(Vector3(0, i * 10, 0), Vector3(43, 5, 50), SHADE, 2)
	stick.block(Vector3(0, 54, 0), Vector3(53 if aca else 84, 41, 58), SHADE, 7)
	if aca:
		stick.turned([[10, 29], [10, 33, SEAL], [7, 35, Hardware.SAFETY]], 16, Vector2(-8, 54))
	else:
		stick.block(Vector3(0, 54, 30), Vector3(55, 7, 4), LIGHT, 1)
	stick.mount(cabin, key).transform = Transform3D(LmCabin.FACE_BASIS, at)


## Equipment lockers, restrained soft stowage and handholds on each
## outboard wall. The locker faces sit aft of the two side consoles.
static func _lockers(cabin: LmCabin) -> void:
	var rack := Hardware.new()
	rack.block(Vector3(0, 0, -18), Vector3(890, 684, 91), SEAL, 10)
	rack.block(Vector3(0, 0, 26), Vector3(870, 665, 23), FRAME, 7)
	for side in [-1, 1]:
		var x: float = side * 204
		rack.block(Vector3(x, 153, 34), Vector3(399, 295, 14), SHADE, 5)
		rack.block(Vector3(x, 153, 41), Vector3(386, 283, 14), HOUSING, 4)
		for corner in [-1, 1]:
			for row in [33, 273]:
				rack.screw(Vector3(x + 170 * corner, row, 48), corner * row * 0.036)
			rack.block(Vector3(x + 118 * corner, 69, 60), Vector3(21, 28, 33), SHADE, 4)
		rack.block(Vector3(x, 69, 74), Vector3(252, 20, 15), LIGHT, 4)
		for i in 8:
			rack.block(Vector3(x, 127 + 15 * i, 49), Vector3(295, 8, 4), SEAL, 1.2)
			rack.block(Vector3(x, 131 + 15 * i, 51), Vector3(301, 4, 8), FRAME, 1.2)
		# Tied-down fabric bags on the lower shelf.
		rack.block(Vector3(x, -157, 44), Vector3(388, 286, 84), LIGHT, 28)
		rack.block(Vector3(x, -157, 85), Vector3(385, 24, 12), WEB, 4)
		for end in [-1, 1]:
			var at := Vector3(x + 102 * end, -157, 88)
			rack.block(at, Vector3(30, 280, 12), WEB, 3)
			rack.block(at + Vector3.BACK * 7, Vector3(42, 36, 6), SHADE, 2)
			rack.block(at + Vector3.BACK * 10, Vector3(29, 21, 4), Hardware.ALLOY, 1)
	var left := rack.mount(cabin, "CommanderStowage")
	left.transform = Transform3D(Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP),
		Vector3(LmCabin.CC_AXIS_X, -1.074, 1.077))
	var right := left.duplicate() as MeshInstance3D
	right.name = "PilotStowage"
	right.transform = Transform3D(Basis(Vector3.FORWARD, Vector3.RIGHT, Vector3.DOWN),
		Vector3(LmCabin.CC_AXIS_X, 1.074, 1.077))
	cabin.add_child(right)
