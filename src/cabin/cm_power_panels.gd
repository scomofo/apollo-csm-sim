## AOH Vol I Fig 3-1 sheets 1 and 6. Groupings follow the switch and
## breaker rows in the scans. The spacing and trim are estimated in mm.
extends RefCounted


static func build(console, panel: String) -> void:
	console._field(0, 85, 320, 90)
	console._field(0, -85, 320, 81)
	if panel == "MDC8":
		console._title("8    AUTO RCS SELECT", 0, 118, 287)
		_selector_guards(console, [-117, -39, 39, 117], -1)
		console._field(0, -2, 320, 75)
		console._title("STABILIZATION CONTROL SYSTEM   /   DIRECT", 0, 24, 287)
		var axes := ["A/C ROLL", "B/D ROLL", "PITCH", "YAW"]
		for i in axes.size():
			console._title(axes[i], (i - 1.5) * 79, 8, 66, 1, 4.4)
		console._title("RCS LOGIC", 0, -58, 287)
	elif panel == "MDC5":
		console._title("5    FUEL CELL PUMPS", 0, 118, 287)
		_selector_guards(console, [-105, 0, 105], 1)
		console._field(-59, -2, 202, 75)
		console._title("AC POWER", -59, 20, 166)
		console._field(103, -2, 114, 75)
		console._title("UMBILICAL", 103, 20, 76)
		console._title("ENVIRONMENTAL CONTROL SYSTEM", 0, -58, 287)


## Leave room on the near side for the OFF legend beside each selector.
static func _selector_guards(console, centres: Array, side: int) -> void:
	for x in centres:
		console._parts.block(Vector3(x + side * 8, 73, 0.6), Vector3(48, 28, 0.5), console.GRAPHITE)
		for dx in [-15, 31]:
			console._parts.block(Vector3(x + side * dx, 73, 3), Vector3(2, 28, 5), console.FRAME, 0.8)
