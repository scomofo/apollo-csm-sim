## Printed scales, moving tapes and flag windows, in millimetres from
## the upper left of the face. Both stations use the same instrument feed.
extends Node2D

const SIZE := Vector2i(172, 210)
const PX := 4
const PAPER := Color("e9e5d4")
const MARK := Color("bebbb0")
const AMBER := Color("ffb34c")
const BLUE := Color("73c7ff")
const GREEN := Color("b6efb0")
const WELL := Color("0c1012")
const DIAL := Vector2(128, 93)
const TRAVEL := 26.0
const MID := 105.0
var data: Dictionary
var span := 20
var _font := ThemeDB.fallback_font


## A fixed graduation within each band. Resolve one foot and a fifth
## of a foot per second on final approach without a continuously resizing scale.
static func major(value: float, altitude: bool) -> float:
	if altitude:
		return 10.0 if value < 200 else (100.0 if value < 2000 else 1000.0)
	return 1.0 if absf(value) < 10 else (10.0 if absf(value) < 100 else 100.0)


static func cross_range(forward: float, right: float) -> int:
	var speed := maxf(absf(forward), absf(right))
	for limit in [10, 50, 200, 1000, 6000]:
		if speed <= limit:
			return limit
	return 6000


## Estimated bands in degrees. The widest one covers the full Mode I
## shaft and trunnion travel. The narrow one resolves manual peaking.
static func angle_range(shaft: float, trunnion: float) -> int:
	var maximum := maxf(absf(shaft), absf(trunnion))
	return 5 if maximum <= 5 else (20 if maximum <= 20 else 75)


func _text(x: float, y: float, s: String, height: float, ink := PAPER) -> void:
	var size := roundi(PX * height)
	var width := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var rise := (_font.get_ascent(size) - _font.get_descent(size)) / 2
	draw_string(_font, Vector2(x * PX - width / 2, y * PX + rise).round(), s,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)


func _line(a: Vector2, b: Vector2, ink: Color, width: float) -> void:
	draw_line(a * PX, b * PX, ink, width * PX, true)


func _window(x: float, y: float, w: float, h: float, colour := WELL) -> void:
	var rect := Rect2(x - w / 2, y - h / 2, w, h)
	draw_rect(Rect2(rect.position * PX, rect.size * PX), colour)


func _draw() -> void:
	if data.is_empty():
		return
	_window(86, 105, 172, 210, Color("272c2d"))
	var rr := bool(data.get("rendezvous", false))
	_text(86, 8, "R E N D E Z V O U S    R A D A R" if rr else "L A N D I N G    R A D A R", 6.3)
	_window(34, 23, 59, 14)
	_window(85, 23, 38, 14)
	_window(138, 23, 62, 14)
	if rr:
		_rendezvous()
		return
	if data.powered:
		var status: String = data.status
		var signal_colour := GREEN if status == "TRACK" else AMBER
		if status in ["ALT", "VEL"]:
			status += " ONLY"
		_text(34, 23, status, 7.5, BLUE if data.landed else signal_colour)
		if data.radar_powered and not data.landed:
			_text(85, 23, "ANT %d" % data.antenna, 6.3)
			_text(138, 23, "LOW SCALE" if data.low_scale else "HIGH SCALE", 6.3)
	_tape(23, true, data.alt_good, data.alt_ft)
	_tape(64, false, data.vel_good, data.rate_fps)
	_cross_pointer()
	_guidance()


func _rendezvous() -> void:
	if data.powered:
		_text(34, 23, data.status, 7.4, GREEN if data.data_good else AMBER)
		_text(85, 23, data.mode, 6.3)
		_text(138, 23, data.cue, 6.3, BLUE if data.data_good else AMBER)
	# A dispersed close-in return can pass through zero. Keep the
	# rate but flag the range rather than imply a precise zero.
	_tape(23, true, data.data_good and data.range_ft >= 0.0, data.range_nmi if data.nautical else data.range_ft)
	_tape(64, false, data.data_good, data.rate_fps)
	_cross_pointer(true)
	_text(20, 180, "PROG", 5.5)
	_text(87, 180, "SIGNAL  STRENGTH", 5.5)
	_text(149, 180, "PCT", 5.5)
	_window(20, 195, 31, 16)
	_window(87, 195, 92, 16)
	_window(151, 195, 31, 16)
	for i in 11:
		_window(45 + 8.4 * i, 190.5, 0.65, 3 if i % 5 == 0 else 1.8, MARK)
	if data.program >= 0:
		_text(20, 195, "P%02d" % data.program, 8.8, GREEN)
	if not data.radar_powered:
		return
	var bar: Color = GREEN if data.data_good else AMBER
	_line(Vector2(45, 197), Vector2(129, 197), MARK, 0.6)
	_window(45 + 84 * data.signal, 197, 1.4, 9, bar)
	_text(151, 195, "%03d" % roundi(data.signal * 100), 8.8, bar)


func _tape(x: float, altitude: bool, valid: bool, value: float) -> void:
	var rr := bool(data.get("rendezvous", false))
	var nmi: bool = rr and altitude and data.nautical
	_text(x, 38, ("RANGE" if rr else "ALT") if altitude else "RATE", 7.2)
	_text(x, 46, ("N MI" if nmi else "FT") if altitude else "FT / SEC", 5.3, MARK)
	_window(x, MID, 36, 108)
	if not valid:
		var flag_visible: bool = data.radar_powered if rr else data.powered and not data.landed
		if flag_visible:
			_window(x, MID, 32, 12, Color("683724"))
			var flag := "NO ALT" if altitude else "NO VEL"
			if rr:
				flag = "NO RNG" if altitude else "NO RATE"
			_text(x, MID, flag, 6.4, AMBER)
		return
	var step := major(value, altitude)
	if nmi:
		step = 1.0 if value < 50 else (10.0 if value < 100 else 50.0)
	var interval := step / 5.0
	var centre := floori(value / interval)
	for k in range(centre - 14, centre + 15):
		if altitude and k < 0:
			continue
		var y := MID - (k * interval - value) * 20.0 / step
		if absf(y - MID) > 52 or absf(y - MID) < 8:
			continue
		var large := k % 5 == 0
		_window(x + (12 if large else 14), y, 9 if large else 5, 0.8 if large else 0.45, PAPER if large else MARK)
		if large and absf(y - MID) < 50 and absf(y - MID) > 11:
			_text(x - 5, y, str(roundi(k * interval)), 6.1)
	# The edge of the command bug stops at the end of the visible scale.
	if not rr and not altitude and data.rod_valid:
		var bug := MID - clampf((data.rod_fps - value) * 20.0 / step, -50.0, 50.0)
		_window(x - 17, bug, 2, 6, BLUE)
		_window(x - 15.5, bug, 3, 1.2, BLUE)
	_window(x + 1, MID, 32, 14, Color("464743"))
	_window(x + 1, MID, 31, 12.8, Color("151819"))
	var reading := str(roundi(value)) if altitude else ("%+.1f" % value if absf(value) < 100 else "%+d" % roundi(value))
	if nmi:
		reading = "%.2f" % value if value < 100 else "%.1f" % value
	_text(x + 1, MID, reading, 8.2)
	for s in [-1, 1]:
		_window(x + 1, MID + 7 * s, 31, 0.6, AMBER)
	_text(x, 166, "DIV  " + ("%.1f" % interval if interval < 1.0 else str(roundi(interval))), 5.4, MARK)


func _cross_pointer(rr := false) -> void:
	_text(128, 38, "ANTENNA" if rr else "HORIZ  VEL", 7.2)
	_text(128, 46, "DEGREES" if rr else "FT / SEC", 5.3, MARK)
	draw_circle(DIAL * PX, 37 * PX, WELL, true, -1, true)
	for s in [-1, 1]:
		_text(DIAL.x + 32 * s, DIAL.y, "R" if s > 0 else "L", 5.4)
		var legend := ("U" if s > 0 else "D") if rr else ("F" if s > 0 else "A")
		_text(DIAL.x, DIAL.y - 32 * s, legend, 5.4)
	for axis: Vector2 in [Vector2.RIGHT, Vector2.UP]:
		_line(DIAL - TRAVEL * axis, DIAL + TRAVEL * axis, MARK, 0.42)
		for i in range(-10, 11):
			var p := DIAL + TRAVEL * axis * i / 10.0
			var d := axis.orthogonal() * (2.8 if i % 5 == 0 else 1.3)
			_line(p - d, p + d, PAPER, 0.5)
	draw_circle(DIAL * PX, 3.5 * PX, PAPER, false, 0.55 * PX, true)
	_window(128, 140, 76, 11)
	_window(128, 155, 76, 12)
	if rr:
		if data.cdu:
			_text(128, 140, "SHAFT  %+.1f°" % data.shaft_deg, 7.3)
			_text(128, 155, "TRUN  %+.1f°" % data.trunnion_deg, 7.3)
			_text(128, 166, "FULL SCALE  %d°" % span, 5.4, MARK)
		elif data.radar_powered:
			_text(128, 140, "NO CDU", 6.5, AMBER)
	elif data.vel_good:
		_text(128, 140, "FWD  %+.1f" % data.fwd_fps, 7.3)
		_text(128, 155, "RGT  %+.1f" % data.right_fps, 7.3)
		_text(128, 166, "FULL SCALE  %d" % span, 5.4, MARK)
	elif data.powered and not data.landed:
		_text(128, 140, "NO VEL", 6.5, AMBER)


func _guidance() -> void:
	_text(20, 180, "PROG", 5.5)
	_text(82, 180, "GUIDANCE", 5.5)
	_text(148, 180, "PROBE", 5.5)
	_window(20, 195, 31, 16)
	_window(82, 195, 87, 16)
	_window(148, 195, 39, 16, Color("21303b"))
	if not data.powered:
		return
	if data.program in [63, 64, 65, 66, 68]:
		_text(20, 195, "P%d" % data.program, 8.8, GREEN)
	if data.landed:
		_text(82, 195, "LANDED", 8.2, BLUE)
	elif data.lpd_valid:
		_text(82, 195, "LPD %02d°   %02d S" % [roundi(data.lpd_deg), floori(minf(data.lpd_time_s, 99.0))], 8.0, AMBER)
	elif data.rod_valid:
		_text(82, 195, "SET %+.1f FPS" % data.rod_fps, 8.0, BLUE)
	elif data.program in [63, 64, 65]:
		_text(82, 195, {63: "BRAKING" if data.braking else "PRE PDI", 64: "APPROACH", 65: "AUTO LAND"}[data.program], 7.8, GREEN)
	if data.contact:
		_window(148, 195, 37, 14, BLUE)
	_text(148, 195, "CONTACT", 6.4, WELL if data.contact else Color("798690"))
