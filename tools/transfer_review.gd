## Read the checkpoints recorded by transfer_flight.gd through the actual
## player, transfer menu and chase camera. --movie records one crossing.
extends "res://tools/rendezvous_review.gd"


func _default_stages() -> Array:
	_saves = "user://transfer"
	return ["capture", "retract", "latching", "hard", "fill", "balanced", "opening", "cm",
		"passage", "outbound", "aboard", "passing", "stowed", "inbound", "sealed",
		"vented", "go", "released", "clear", "away"]


func _movie_start() -> String:
	return "passage"


func _pose(label: String) -> bool:
	_main.menu.close()
	_main.vehicles.update()
	_main.rig.recenter()
	_main.passage.inspecting = false
	Bus.set_value("present.checklist.highlight_enabled", false)
	_main.set_view(2)
	await get_tree().process_frame
	if _movie:
		_main._transfer_action("cross")
		for i in 176:
			if not await _draw("frame-%03d" % i):
				return false
			_crew.run(2.0 * SimClock.FIXED_DT, false)
		return Bus.get_value("dock.transfer.location") == "lm"
	if label in ["capture", "retract", "latching", "hard", "go", "released", "clear", "away"]:
		_main.set_view(1)
		_main.view.chase_yaw = -2.02
		_main.view.chase_pitch = -0.32
		_main.view.inspect_collar = label in ["capture", "retract", "latching", "hard"]
	elif label in ["fill", "balanced", "vented"]:
		if not _main.menu.open_transfer():
			return false
	elif label in ["opening", "cm", "passage", "sealed"]:
		if not _main.passage.inspect():
			return false
	elif label in ["passing", "stowed"]:
		# Observer at the CM end watches the returning sample case.
		_camera.global_transform = _main.cabin.global_transform * Transform3D(CmCabin.FACE_BASIS, _main.passage.CM_EYE)
		if label == "stowed":
			_camera.look_at(_main.cabin.to_global(Vector3(2.04, -0.58, 0)), -_main.cabin.global_basis.z)
	if not await _draw(label):
		return false
	if label == "passing":
		_main.rig.recenter()
		if not _main.passage.inspect():
			return false
		return await _draw("shoulder")
	if label == "aboard":
		if not _main.passage.inspect():
			return false
		return await _draw("sample")
	return true


func _log_frame(label: String) -> void:
	print(label, " GET ", SimClock.get_seconds, "  ", Bus.get_value("dock.transfer.status"),
		"  progress=", Bus.get_value("dock.transfer.position"), "  psi=", Bus.get_value("dock.transfer.psi"))
