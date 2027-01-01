## Texture layout for the lower equipment bay. The two patches are wider
## apart than the fields so an SCT star name never prints inside the SXT.
## The HUD keeps its own layout. Both use the same navigation projection.
extends OpticsView

const PIXELS := Vector2i(768, 384)
const CENTRES := [Vector2(160, 160), Vector2(608, 160)]
const RADIUS := 152.0
const WINDOWS := [Rect2(32, 326, 192, 52), Rect2(288, 326, 192, 52), Rect2(544, 326, 192, 52)]


func _draw() -> void:
	var axes := view_axes_eci()
	var near := bodies()
	_field(CENTRES[0], RADIUS, Optics.FIELD_SCT_DEG, axes, near, names, [], 2.5)
	_field(CENTRES[1], RADIUS, Optics.FIELD_SXT_DEG, axes, near, false, view_axes_eci(true), 2.5)
	var f := get_theme_default_font()
	var data := readings()
	for i in WINDOWS.size():
		var box: Rect2 = WINDOWS[i]
		draw_string(f, box.position + Vector2(0, 39), data[i], HORIZONTAL_ALIGNMENT_CENTER,
			box.size.x, 36, Color("fbe6bc"))


## Power loss stops the motors (Optics.tick) and blanks these aids.
## The passive optical paths remain usable at their last shaft angles.
static func readings() -> PackedStringArray:
	if not bool(Bus.get_value("sys.powered", true)):
		return PackedStringArray(["", "", ""])
	return PackedStringArray(["%06.2f" % float(Bus.get_value("optics.shaft_deg", 0.0)),
		"%06.3f" % float(Bus.get_value("optics.trunnion_deg", 0.0)),
		str(Bus.get_value("optics.mode", "")).to_upper()])
