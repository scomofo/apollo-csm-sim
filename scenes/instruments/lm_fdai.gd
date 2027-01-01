## Eagle's square instrument. Estimated case, reticle and scale, with
## the HUD's ±2°/s proxy range. Attitude still belongs to the Ball node.
extends RefCounted

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const INK := preload("res://scenes/instruments/cm_fdai.gdshader")
const RATE_TRAVEL := 0.020
const INDEX := Color("ffbe40")
const TAPE_ORIGINS := [Vector3(0, 48, 9), Vector3(48, 0, 9), Vector3(0, -48, 9)]


static func build(dial: Node3D, ball: MeshInstance3D) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.041
	sphere.height = 0.082
	sphere.radial_segments = 48
	sphere.rings = 24
	ball.mesh = sphere
	ball.position.z = -0.016
	var paint := ShaderMaterial.new()
	paint.shader = INK
	ball.material_override = paint

	var face := Hardware.new()
	face.block(Vector3(0, 0, 2), Vector3(109, 109, 6), Color("414c51"), 3)
	for x in [-48, 48]:
		for y in [-48, 48]:
			face.screw(Vector3(x, y, 5), x * y * 0.0003)
	face.turned([[44, 5], [44, 13, Hardware.DARK], [43, 15, Hardware.ALLOY],
		[42, 16, Hardware.STEEL], [32, 16, Hardware.DARK], [31, 15, Hardware.STEEL],
		[31, 11, Hardware.DARK], [36, 5, Hardware.DARK]], 64, Vector2.ZERO, false)
	for i in 72:
		var a := i * TAU / 72
		var radius := Vector3(sin(a), cos(a), 0)
		var length := 4.0 if i % 6 == 0 else 2.8 if i % 2 == 0 else 1.4
		face.block(radius * (32 + length / 2) + Vector3.BACK * 16.2,
			Vector3(0.85, length, 0.4), INDEX if i % 18 == 0 else Hardware.IVORY, 0, -a)
		if i % 6 == 0:
			CockpitLayout._text(dial, "Roll%d" % (i * 5), str(i / 2),
				radius * 0.0387 + Vector3.BACK * 0.0165, 0.0031, Hardware.IVORY)
	# Horizontal reference bars with contrasting T-shaped ends.
	for x in [-1, 1]:
		face.block(Vector3(x * 13, 0, 25.7), Vector3(18, 2.6, 0.6), Hardware.DARK)
		face.block(Vector3(x * 13, 0, 26.2), Vector3(17, 1.4, 0.5), INDEX)
		face.block(Vector3(x * 4, 0, 26.2), Vector3(1.4, 6, 0.5), INDEX)
	face.turned([[1.7, 25.4], [1.7, 26, Hardware.DARK], [1.1, 26.5, INDEX]])
	for i in 3:
		var origin: Vector3 = TAPE_ORIGINS[i]
		var a := PI / 2 if i == 1 else 0.0
		var along := Vector3.UP if i == 1 else Vector3.RIGHT
		face.block(origin - Vector3.BACK * 3, Vector3(48, 7, 3), Hardware.DARK, 0.7, a)
		for t in range(-4, 5):
			face.block(origin + along * (5 * t) - Vector3.BACK,
				Vector3(0.75, 5 if t % 2 == 0 else 2, 0.5), Hardware.IVORY, 0, a)
		var index := Hardware.new()
		index.block(Vector3.ZERO, Vector3(2, 8, 1.2), INDEX, 0.4, a)
		var tab := index.mount(dial, ["RollTape", "PitchTape", "YawTape"][i], true)
		tab.position = origin * 0.001
	face.fit(dial.get_node("Bezel"), "LmFdaiCase")
