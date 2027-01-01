## The headset-run evidence recorder (docs/VR_ACCEPTANCE.md) runs on the
## desktop rig too, so its record and objective rows are checked here
## without hardware. The desktop rig reads as S1 FAIL, and a pointer click
## is not a touch. Fingertip crossings on CMC MODE, the DSKY and the wrist
## menu are, and aboard Eagle a recentre, its DSKY and ENG ARM count as
## Eagle's. At the lower equipment bay the optics turned by hand and MARK
## count. The thumbsticks' pitch and roll response is measured, the lock
## above 100x holds, and the tables are written.
## Adapted from gemini-capsule's tests/scenarios/test_vr_acceptance_recorder.gd
## at 40e449c.
extends GutTest

const MAIN := preload("res://scenes/main.tscn")
const OUT := "user://vr_acceptance_test"

## This observer alone simulates focus for the R7 wiring test. It does not
## set the desktop rig to XR or write a record.
class FocusedObserver extends VrAcceptanceRecorder:
	func _focused_xr() -> bool:
		return true


var _main: Node
var _rec: VrAcceptanceRecorder


func before_each() -> void:
	Bus.reset()
	SimClock.reset()
	_main = MAIN.instantiate()
	_main.start_phase = "lunar_orbit"
	add_child_autofree(_main)
	_main.set_view(2)
	_rec = _main.recorder
	_rec.out_dir = OUT
	await get_tree().process_frame


func after_each() -> void:
	var dir := DirAccess.open(OUT)
	if dir:
		for f in dir.get_files():
			dir.remove(f)


## A fingertip crossing [param control] with [param v_local] (the control's
## axes), then leaving it.
func _touch(control: ControlBase, v_local: Vector3) -> void:
	var finger := Interactor.new()
	finger.set_physics_process(false)
	_main.add_child(finger)
	finger.velocity = control.global_basis * v_local
	control._on_area_entered(finger)
	control._on_area_exited(finger)
	finger.free()


func test_the_desktop_rig_reads_as_s1_fail_and_a_click_is_not_a_touch() -> void:
	assert_eq(_rec.record["rig"], "desktop")
	assert_eq(int(_rec.record["reference_space"]), VrAcceptanceRecorder.LOCAL_SPACE, "the seated Local space")
	assert_false(_rec.write_on_exit, "a desktop session writes no record")
	var mode: ControlBase = _main.cabin.items["P1_CMC_MODE"]
	mode.actuate_far(1)
	assert_eq(Bus.get_value("ctl.cmc.mode"), 2, "the click worked")
	assert_lt(float(_rec.record["switch_by_touch"]["at_s"]), 0.0, "but it was no touch")
	var md := _rec.markdown()
	assert_string_contains(md, "| S1 | OpenXR runtime detected; `--xr-mode on` starts the XR rig in the cabin | | evidence: FAIL (`player.rig` = desktop) |")
	assert_string_contains(md, "no panel switch touched")


func test_fingertip_crossings_on_a_switch_the_dsky_and_the_menu_count_as_touch() -> void:
	var mode: ControlBase = _main.cabin.items["P1_CMC_MODE"]
	_touch(mode, Vector3(0.0, 0.5, 0.0))
	assert_eq(Bus.get_value("ctl.cmc.mode"), 2, "pushed up from HOLD to AUTO")
	assert_eq(_rec.record["switch_by_touch"]["channel"], "ctl.cmc.mode")
	assert_eq(_rec.record["switch_by_touch"]["label"], "CMC MODE")
	assert_eq(_rec.record.panel_touches[0].panel, "MDC1")
	var dsky: CabinDsky = _main.cabin.items["P2_DSKY"]
	for k in ["VERB", "1", "6", "NOUN", "2", "0", "ENTR"]:
		_touch(dsky.keys[k], Vector3(0.0, 0.0, -0.5))
	var typed: Dictionary = _rec.record["dsky_by_touch"]
	assert_eq([typed["typed"], typed["verb"], typed["noun"]], ["V16N20E", "16", "20"])
	await get_tree().process_frame
	assert_true(typed["shown"], "the CMC shows V16N20")
	_main.menu.call("_set_shown", true)
	_touch(_main.menu.button("next"), Vector3(0.0, 0.0, -0.5))
	assert_eq(_rec.record["menu_by_touch"]["label"], "NEXT STEP")
	assert_eq(int(_rec.record["touch"]["count"]), 9)
	var md := _rec.markdown()
	for row in ["| A1 |", "| A2 |", "| A7 |"]:
		var line: String = Array(md.split("\n")).filter(func(l: String) -> bool: return l.begins_with(row))[0]
		assert_string_contains(line, "evidence: pass", row)


func test_aboard_eagle_a_recentre_its_dsky_and_eng_arm_are_eagles() -> void:
	Bus.set_value("ctl.seq.undock", true)
	SimClock.advance(0.1)
	Bus.set_value("ctl.seq.undock", false)
	SimClock.advance(60.0)
	await get_tree().process_frame
	assert_eq(Bus.get_value("player.vehicle"), "lm", "aboard Eagle as it undocks")
	Bus.set_value("player.recenter_count", 1)
	var recs: Array = _rec.record["recenters"]
	assert_eq(recs[recs.size() - 1]["vehicle"], "lm", "recentred at Eagle's station")
	var dsky: CabinDsky = _main.lm_cabin.items["P4_DSKY"]
	for k in ["VERB", "1", "6", "NOUN", "4", "3", "ENTR"]:
		_touch(dsky.keys[k], Vector3(0.0, 0.0, -0.5))
	var typed: Dictionary = _rec.record["lgc_dsky_by_touch"]
	assert_eq([typed["typed"], typed["verb"], typed["noun"]], ["V16N43E", "16", "43"])
	assert_lt(float(_rec.record["dsky_by_touch"]["at_s"]), 0.0, "not the CMC's")
	SimClock.advance(0.1)
	await get_tree().process_frame
	assert_true(typed["shown"], "the LGC shows V16N43")
	var arm: ControlBase = _main.lm_cabin.items["P1_ENG_ARM"]
	_touch(arm, Vector3(0.0, -0.5, 0.0))
	assert_eq(Bus.get_value("ctl.lm.engine_arm"), 0, "the first crossing pulls the lever out")
	await wait_seconds(arm.retrigger_s + 0.05)
	_touch(arm, Vector3(0.0, -0.5, 0.0))
	assert_eq(Bus.get_value("ctl.lm.engine_arm"), 2, "the second moves it to DES")
	var md := _rec.markdown()
	var line := func(row: String) -> String:
		return Array(md.split("\n")).filter(func(l: String) -> bool: return l.begins_with(row))[0]
	for row in ["| E1 |", "| E3 |"]:
		assert_string_contains(line.call(row), "evidence: pass", row)
	assert_string_contains(line.call("| E2 |"), "Eagle's switches touched 2 times")
	assert_string_contains(line.call("| E4 |"), "`ctl.lm.engine_arm` touched 2 times")
	assert_string_contains(line.call("| A2 |"), "no VxxNxxE typed by touch", "nothing typed on the CMC's")


func test_at_the_lower_equipment_bay_the_optics_turned_by_hand_and_mark_count() -> void:
	_main.cabin.set_seat("LEB")
	var hci: Node = _main.get_node("HandControllerInput")
	hci.set_process(false)
	_touch(_main.cabin.items["LEB_OPTICS_MODE"], Vector3(0.0, -0.5, 0.0))
	assert_eq(Bus.get_value("ctl.optics.mode"), 0, "OPTICS MODE pushed down to MAN")
	Bus.set_value("ctl.optics.hc", Vector3(1.0, 1.0, 0.0))
	for i in 3:
		SimClock.advance(1.0)
		await get_tree().process_frame
	Bus.set_value("ctl.optics.hc", Vector3.ZERO)
	hci.set_process(true)
	_touch(_main.cabin.items["LEB_MARK"], Vector3(0.0, 0.0, -0.5))
	var turned := float(_rec.record["optics"]["manual_travel_deg"])
	assert_almost_eq(turned, 3.0, 0.6, "the shaft and the trunnion 0.5 deg/s each for 3 s")
	var line: String = Array(_rec.markdown().split("\n")).filter(func(l: String) -> bool: return l.begins_with("| R5 |"))[0]
	assert_string_contains(line, "tester; at the lower equipment bay; the optics turned %.1f° by hand; `ctl.optics.mark` touched 1 times" % turned)


func test_only_right_couch_fingertip_actuation_counts_for_r6() -> void:
	var feeds: Dictionary = _rec.record["cm_right_breaker_touches"]
	_touch(_main.cabin.items.P3_CB_FC1, Vector3.BACK)
	assert_true(feeds.is_empty())
	_main.cabin.set_seat("LMP")
	_main.cabin.items.P3_CB_FC1.actuate_far(-1)
	assert_true(feeds.is_empty())
	await wait_seconds(0.30)
	for suffix in ["FC1", "FC2", "FC3", "MAIN_A", "MAIN_B"]:
		var cb: ControlBase = _main.cabin.items["P3_CB_" + suffix]
		_touch(cb, Vector3.BACK)
		assert_false(Bus.get_value(cb.channel))
		assert_eq(feeds.get(cb.channel), 1)
	assert_string_contains(_rec.markdown(), "5 of 5 touched here")
	await wait_seconds(0.30)
	Bus.set_value("player.vehicle", "lm")
	_touch(_main.cabin.items.P3_CB_FC2, Vector3.FORWARD)
	assert_eq(feeds.get("ctl.eps.cb_fc2"), 1)


func test_thumbstick_response_and_the_time_rate_lock_are_measured() -> void:
	var hci: Node = _main.get_node("HandControllerInput")
	hci.set_process(false)
	for rhc in [Vector3(0.0, 0.8, 0.0), Vector3(0.8, 0.0, 0.0)]:
		Bus.set_value("ctl.rhc", rhc)
		for i in 3:
			SimClock.advance(1.0)
			await get_tree().process_frame
		Bus.set_value("ctl.rhc", Vector3.ZERO)
	var s: Dictionary = _rec.record["sticks"]
	assert_almost_eq(float(s["max_pitch"]), 0.8, 1e-6)
	assert_gt(float(s["max_pitch_rate_deg_s"]), 0.5, "CMC MODE HOLD: the pitch rate followed the stick")
	assert_gt(float(s["max_roll_rate_deg_s"]), 0.5, "and the roll rate")
	assert_eq(int(_rec.record["origin_moves_outside_recenter"]), 0)
	hci.set_process(true)
	for i in 3:
		SimClock.faster()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(s["locked_seen"])
	assert_eq(float(s["max_while_locked"]), 0.0, "the hand controllers are locked above 100x")


func test_the_record_is_written_as_json_and_tables() -> void:
	Bus.set_value("present.menu.visible", true)
	assert_true(_rec.record["menu_opened"])
	assert_eq(_rec.record["comfort"]["horizon_at_start"], false, "the horizon aid starts off")
	var base := _rec.write()
	assert_true(FileAccess.file_exists(base + ".json"))
	assert_true(FileAccess.file_exists(base + ".md"))
	var d = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
	assert_eq(d["rig"], "desktop")
	assert_eq(int(d.format_version), 2)
	assert_eq(d.pacing_stretches, [])
	assert_eq(d.panel_touches, [])
	assert_gt(int(d["frames"]["count"]), 0)
	var md := FileAccess.get_file_as_string(base + ".md")
	for heading in ["## Session", "## Reach and cabin", "## Actuation", "## Comfort and pacing", "## Eagle's cabin",
			"## Standalone headset (Quest 3)"]:
		assert_string_contains(md, heading)
	for row in ["S1", "S2", "S3", "S4", "S5", "S6", "R1", "R2", "R3", "R4", "R5", "R6", "R7", "A1", "A2", "A3", "A4", "A5", "A6", "A7",
			"C1", "C2", "C3", "C4", "C5", "E1", "E2", "E3", "E4", "E5", "Q1", "Q2", "Q3", "Q4"]:
		assert_string_contains(md, "| %s |" % row)
	assert_gt(int(d["frames_by"]["csm:lunar_orbit"]["count"]), 0, "the frames timed by where they were drawn too")
	assert_string_contains(md, "at `csm:lunar_orbit`", "Q2's evidence")
	Bus.set_value("player.seat", "CMP")
	assert_eq(_rec.write(), base, "a later write rewrites the same record")
	assert_eq(DirAccess.get_files_at(OUT).size(), 2)
	d = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
	assert_has(d["seats"], "CMP", "with what happened since")


## Exercise the interval arithmetic without sleeping or asserting that the
## host running GUT has a headset. Synthetic device tags live only here.
func test_quest_budget_requires_a_single_focused_stretch_with_its_own_refresh() -> void:
	var where := "csm:lunar_orbit"
	var record := _rec.record
	assert_true(record.pacing_stretches.is_empty(), "desktop frames never enter the headset evidence")
	record.platform = "Android"
	record.device_model = "Quest 3"
	record.xr_runtime = "OpenXR"
	record.rig = "xr"
	for i in 201:
		_rec._sample_frame(where, i * 10000, 100.0)
	Bus.set_value("player.xr_focus", false)
	Bus.set_value("player.xr_focus", true)
	_rec._sample_frame(where, 2_010_000, 100.0)
	_rec._sample_frame(where, 2_020_000, 100.0)
	SimClock.paused = true
	SimClock.paused = false
	_rec._sample_frame(where, 2_030_000, 100.0)
	_rec._sample_frame(where, 2_040_000, 100.0)
	SimClock.rate = 10.0
	SimClock.rate = 1.0
	_rec._sample_frame(where, 2_050_000, 100.0)
	_rec._sample_frame(where, 2_060_000, 100.0)
	assert_eq(record.pacing_stretches.size(), 4, "focus, pause and rate changes each interrupt a run")
	_rec._sample_frame(where, 2_070_000, 0.0)
	_rec._sample_frame(where, 2_080_000, 100.0)
	_rec._sample_frame(where, 2_090_000, 100.0)
	_rec._sample_frame(where, 5_000_000, 100.0)
	for i in range(1, 30000):
		_rec._sample_frame(where, 5_000_000 + i * 10000, 100.0)
	assert_eq(record.pacing_stretches.size(), 6, "unknown refresh and a suspension each split the run")
	assert_string_contains(_rec._budget_note(where), "FAIL", "299.99 s plus short fragments never passes")
	_rec._sample_frame(where, 305_000_000, 100.0)
	_rec._sample_frame(where, 305_013_889, 72.0)
	_rec._sample_frame(where, 305_027_778, 72.0)
	assert_eq(record.pacing_stretches.size(), 7)
	var note := _rec._budget_note(where)
	assert_string_contains(note, "evidence: pass")
	assert_string_contains(note, "100.00 Hz", "a refresh change leaves the older frame budget alone")
	record.platform = "Linux"
	assert_string_contains(_rec._budget_note(where), "FAIL", "PC XR is not a standalone measurement")
	var other := "lm:lunar_descent"
	_rec._sample_frame(other, 306_000_000, 100.0)
	_rec._sample_frame(other, 306_015_000, 100.0)
	_rec._sample_frame(other, 306_030_001, 100.0)
	var last: Dictionary = record.pacing_stretches.back()
	assert_eq(last.count, 2)
	assert_eq(last.dropped, 1, "exactly 1.5 budgets is within the threshold")
	assert_eq(last.worst_us, 15001)
	assert_string_contains(_rec._budget_note(other), "FAIL")


func test_panel_touches_are_distinct_by_cabin_station_and_control() -> void:
	for vehicle in ["csm", "lm"]:
		Bus.set_value("player.vehicle", vehicle)
		for seat in ["LMP", "CDR"]:
			Bus.set_value("player.seat", seat)
			Bus.set_value("player.last_touch_panel", "MDC4")
			Bus.set_value("player.last_touch_channel", "ctl.test")
			for i in 2:
				Bus.set_value("player.touch_actuations", int(Bus.get_value("player.touch_actuations", 0)) + 1)
	var events: Array = _rec.record.panel_touches
	assert_eq(events.size(), 4)
	assert_eq(events[0].vehicle, "csm")
	assert_eq(events[0].seat, "LMP")
	assert_eq(events[0].count, 2)
	assert_eq(events[0].xr_count, 0, "the desktop cannot supply focused headset touches")
	assert_eq(events[3].vehicle, "lm")
	assert_eq(events[3].seat, "CDR")
	assert_string_contains(_rec._reach_note(), "Missing")
	assert_string_contains(_rec._reach_note(), "LMP/MDC4")


func test_r7_matches_installed_controls_and_their_assigned_couches() -> void:
	var observer := FocusedObserver.new()
	add_child_autofree(observer)
	observer.set_process(false)
	var targets := CockpitLayout._read_csv(VrAcceptanceRecorder.REACH_PATH)
	assert_eq(targets.size(), CmCabin.AUX.size())
	for target in targets:
		assert_eq(CmCabin.AUX[target.panel].seat, target.seat)
		_main.cabin.set_seat(target.seat)
		var control: ControlBase
		for item in _main.cabin.items.values():
			if item is ControlBase and item.get_meta("row", {}).get("panel") == target.panel:
				control = item
				break
		assert_not_null(control, "installed target for " + target.panel)
		if control:
			_touch(control, Vector3(1, 1, -1))
	assert_string_contains(observer._reach_note(), "11 of 11 panels reached")
	assert_string_contains(_rec._reach_note(), "0 of 11 panels reached", "desktop touches alone cannot pass")
	# Distinct from R6, even when MDC5 contributes an EPS breaker.
	Bus.set_value("player.last_touch_panel", "MDC5")
	Bus.set_value("player.last_touch_channel", "ctl.eps.cb_ac1")
	Bus.set_value("player.touch_actuations", int(Bus.get_value("player.touch_actuations")) + 1)
	assert_true(observer.record.cm_right_breaker_touches.is_empty())
	if not observer.record.panel_touches.is_empty():
		var first: Dictionary = observer.record.panel_touches[0]
		first.seat = "LEB"
		assert_string_contains(observer._reach_note(), "Missing CDR/MDC7")
