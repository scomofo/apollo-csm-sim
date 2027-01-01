## Audio centre groups. AOH Vol. 1 Fig. 3-1 sheets 1 and 6 and NASA ad019 put
## PAD COMM and S-BAND on the left, POWER and VHF on the right. A single
## detented master represents the volume thumbwheel. Relative spacing and
## switch guards are estimated for the simulator's fingertip reach.
extends RefCounted

const STATIONS := {"MDC9": "CDR", "MDC10": "CMP", "MDC6": "LMP"}


static func build(console, panel: String) -> void:
	var width := 181.0 if panel == "MDC10" else 160.0
	var parts = console._parts
	if panel == "MDC10":
		console._field(0, 0, width, 168)
	else:
		# The smaller enclosures already carry the four corner screws.
		parts.block(Vector3(0, 0, 0.15), Vector3(154, 140, 0.4), console.INSET)
		for sign_x in [-1, 1]:
			parts.block(Vector3(77 * sign_x, 0, 1), Vector3(2, 158, 2), console.FRAME, 0.4)
	console._title("AUDIO    %s    %s" % [panel.trim_prefix("MDC"), STATIONS[panel]], 0, 73, width - 35)
	# Raised paired guard strips flank each toggle, as in the panel 10
	# rack. Leave the lever throw and the printing above and below clear.
	for at in [Vector2(-53, 29), Vector2(53, 29), Vector2(-53, -42), Vector2(0, -42), Vector2(53, -42)]:
		var centre := Vector3(at.x, at.y, 0)
		parts.block(centre + Vector3(0, 0, 0.6), Vector3(32, 30, 0.6), console.GRAPHITE)
		for side in [-1, 1]:
			parts.block(centre + Vector3(side * 14, 0, 2.8), Vector3(2.6, 29, 4.6), console.FRAME, 0.7)
	# Index ticks between the four engraved detents on the volume arc.
	var pivot := Vector3(0, 29, 0)
	parts.turned([[18, 0.5], [18, 1.3, console.GRAPHITE], [16, 2, console.FRAME],
		[15, 2.2, console.DARK]], 28, Vector2(0, 29))
	for i in 13:
		var a := deg_to_rad(-57.0 + i * 9.5)
		var arm := Vector3(sin(a), cos(a), 0)
		var major := i % 4 == 0
		parts.block(pivot + arm * 21 + Vector3.BACK, Vector3(1, 5 if major else 2.5, 0.5),
			console.LIGHT, 0.0, -a)
