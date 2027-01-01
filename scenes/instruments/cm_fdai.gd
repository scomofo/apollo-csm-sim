## CM presentation only. The existing Ball still owns the attitude transform.
## The round case and top/right/bottom tracks follow AOH
## Vol I Fig 3-1 sheets 2 and 3. Dimensions, index colours, graduations
## and finish are estimates. The rate scales use the same axes and
## ±2°/s range as the desktop HUD.
extends RefCounted

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const BALL_INK := preload("res://scenes/instruments/cm_fdai.gdshader")
const RATE_TRAVEL := 0.020
const MARK := Color("ffb43d")
const RATE_ORIGINS := [Vector3(0, 49, 10), Vector3(49, 0, 10), Vector3(0, -49, 10)]


static func build(dial: Node3D, ball: MeshInstance3D) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.041
	sphere.height = 0.082
	sphere.radial_segments = 48
	sphere.rings = 24
	ball.mesh = sphere
	ball.position.z = -0.011
	var paint := ShaderMaterial.new()
	paint.shader = BALL_INK
	ball.material_override = paint

	var case := Hardware.new()
	# Black mounting gasket, alloy shoulder and four retained screws.
	case.turned([[54.8, 0], [54.8, 2.2, Hardware.RUBBER], [54.2, 2.7, Hardware.DARK],
		[54.2, 5, Hardware.ENAMEL], [53.5, 6.5, Hardware.STEEL, Hardware.RIM],
		[52.5, 7, Hardware.ENAMEL], [38.2, 7, Hardware.ENAMEL],
		[40.8, 0, Hardware.DARK]], 72, Vector2.ZERO, false)
	for x in [-35.8, 35.8]:
		for y in [-35.8, 35.8]:
			case.screw(Vector3(x, y, 7), x * 0.03 + y * 0.019)
	# A narrow seal separates the housing from the retaining ring.
	# The undercut clears the sphere at each change in depth.
	case.turned([[45, 7], [45, 15.7, Hardware.ENAMEL], [45.8, 16.6, Hardware.STEEL],
		[45.8, 18, Hardware.RUBBER], [47, 19, Hardware.ENAMEL], [47, 21.2, Hardware.ENAMEL],
		[46.1, 22.65, Hardware.STEEL, Hardware.RIM], [45.6, 23, Hardware.RIM, Hardware.POLISH],
		[35.5, 23, Hardware.DARK], [34.5, 22, Hardware.STEEL, Hardware.ALLOY],
		[34.5, 13, Hardware.DARK], [38.2, 7, Hardware.DARK]], 72, Vector2.ZERO, false)
	# Fixed roll scale around the aperture, labelled in tens of degrees.
	for i in 72:
		var angle := TAU * i / 72.0
		var along := Vector3(sin(angle), cos(angle), 0)
		var length_mm := 4.6 if i % 6 == 0 else 3.2 if i % 2 == 0 else 1.6
		case.stroke(along * (35.7 + length_mm * 0.5) + Vector3.BACK * 23.4,
			Vector2(1.1 if i % 6 == 0 else 0.6, length_mm), Hardware.IVORY, -angle)
		if i % 6 == 0:
			var label := Label3D.new()
			label.name = "Graduation%d" % (i * 5)
			label.text = str(i / 2)
			label.font_size = 64
			label.outline_size = 0
			label.pixel_size = 0.000075
			label.modulate = Hardware.IVORY
			label.position = along * 0.043 + Vector3.BACK * 0.0235
			label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dial.add_child(label)
	# Fixed reference wings, with a dark edge over the pale hemisphere.
	for side in [-1, 1]:
		case.block(Vector3(12 * side, 0, 31), Vector3(16, 2.7, 0.6), Hardware.DARK)
		case.block(Vector3(12 * side, 0, 31.5), Vector3(15, 1.5, 0.5), MARK)
		case.block(Vector3(5 * side, -1.5, 31.6), Vector3(1.5, 3, 0.6), MARK)
	case.turned([[1.8, 30.4], [1.8, 31, Hardware.DARK], [1.1, 31.5, MARK]])
	for i in 3:
		var vertical := i == 1
		var angle := PI / 2.0 if vertical else 0.0
		var origin: Vector3 = RATE_ORIGINS[i]
		var along := Vector3.UP if vertical else Vector3.RIGHT
		case.block(origin - Vector3.BACK * 2.5, Vector3(42, 4.0, 1.2), Hardware.DARK, 0.5, angle)
		for t in range(-4, 5):
			case.stroke(origin + along * (5 * t) - Vector3.BACK * 1.3,
				Vector2(0.7, 3.8 if t % 2 == 0 else 2), Hardware.IVORY, angle)
		var pointer := Hardware.new()
		pointer.block(Vector3.ZERO, Vector3(1.9, 6.0, 1.3), MARK, 0.35, angle)
		var needle := pointer.mount(dial, ["RollRate", "PitchRate", "YawRate"][i], true)
		needle.position = origin * 0.001
	case.fit(dial.get_node("Bezel"), "FdaiCase")
