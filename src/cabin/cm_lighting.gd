## Hooded work lights on the display console and at the navigation station.
## Housings and optics are estimates. Position the effective light sources
## out from the hoods to approximate their broad reflected wash with the
## existing six unshadowed lights. Each lens follows its own circuit.
extends RefCounted

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const CASE := Color("535b63")
const TRIM := Color("858c8f")
const BAFFLE := Color("242931")

# Panel, centre in the panel plane (mm), length (mm), effective light
# centre in cabin body axes (m), falloff radius (m).
const FIXTURES := {
	"FloodLeft": ["MDC1", Vector3(79, 264, 9), 326, Vector3(0.99, -0.67, -0.60), 1.44],
	"FloodCentre": ["MDC2", Vector3(29, 294, 9), 194, Vector3(0.97, 0, -0.64), 1.38],
	"FloodRight": ["MDC3", Vector3(-172, 264, 9), 216, Vector3(0.99, 0.67, -0.60), 1.44],
	"FloodNavigation": ["LEB122", Vector3(0, 272, 45), 340, Vector3(1.27, -0.06, 0.88), 0.86],
	"UtilityLeft": ["MDC15", Vector3(0, 57, 9), 82, Vector3(1.00, -0.77, -0.52), 0.66],
	"UtilityRight": ["MDC16", Vector3(0, 57, 9), 82, Vector3(1.00, 0.77, -0.52), 0.66],
}

var _lenses := {}


func build(cabin: Cabin) -> void:
	for key: String in FIXTURES:
		var spec: Array = FIXTURES[key]
		var light := OmniLight3D.new()
		light.name = key
		light.position = spec[3]
		light.omni_range = spec[4]
		light.light_energy = 0
		light.shadow_enabled = false
		cabin.add_child(light)
		var mount := _housing(cabin.panel_node(spec[0]), key, spec[2])
		mount.position = spec[1] * 0.001


func _housing(panel: Node3D, key: String, width: float) -> MeshInstance3D:
	var body := Hardware.new()
	# Return flange over the panel edge, black inset and projecting brow.
	body.block(Vector3(0, 0, -9), Vector3(width, 23, 16), CASE, 2.5, 0, TRIM)
	body.block(Vector3(0, 0, 0), Vector3(width - 10, 17, 4), BAFFLE, 1)
	body.block(Vector3(0, 8, 5), Vector3(width - 4, 5, 18), CASE, 1.6, 0, TRIM)
	body.block(Vector3(0, 5, 12), Vector3(width - 6, 6, 3), BAFFLE, 0.6)
	for side in [-1, 1]:
		var x: float = side * (width / 2 - 8)
		body.block(Vector3(x, 0, 4), Vector3(14, 21, 13), TRIM, 2)
		body.screw(Vector3(x, 0, 10.5), 0.71 * side)
		if key != "FloodNavigation":
			body.block(Vector3(x, -9, -17), Vector3(14, 12, 12), CASE, 1)
	# Short dividers break up the strip at oblique viewing angles.
	var cells := ceili(width / 42)
	for i in range(1, cells):
		var x := (width - 30) * (float(i) / cells - 0.5)
		body.block(Vector3(x, -1, 5), Vector3(1.8, 13, 7), BAFFLE)
	var mount := body.mount(panel, key + "Hood")
	mount.material_override = CabinMaterials.get_material("cm_fittings")
	mount.set_meta("visual_only", true)
	var lens := Hardware.new()
	lens.block(Vector3.ZERO, Vector3(width - 32, 9, 2.6), Color.WHITE, 0.9)
	var strip := lens.mount(mount, "Diffuser")
	strip.position = Vector3(0, -0.002, 0.003)
	strip.rotation.x = 0.52
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("858477")
	glass.roughness = 0.57
	glass.emission_enabled = true
	strip.material_override = glass
	_lenses[key] = glass
	return mount


func drive(lamp: OmniLight3D, level: float, colour: Color, peak: float) -> void:
	lamp.light_energy = peak * level
	lamp.light_color = colour
	var glass: StandardMaterial3D = _lenses[str(lamp.name)]
	glass.emission = colour
	glass.emission_energy_multiplier = 1.8 * level
