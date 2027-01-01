## The audio centres have dedicated receive paths. Exercise the fitted
## controls and AudioDirector together without requiring an audio driver.
extends SimTest

var cabin: CmCabin
var director: AudioDirector


func _install() -> void:
	cabin = CmCabin.create()
	add_child_autofree(cabin)
	director = AudioDirector.new()
	add_child_autofree(director)


func test_three_independent_headsets_follow_the_listener_and_protect_alarm_audio() -> void:
	Bus.reset()
	SimClock.reset()
	Bus.set_value("sys.powered", true)
	Bus.set_value("sys.master_alarm", true)
	Bus.set_value("dyn.g_load", 5.0)
	Bus.set_value("player.sound_db", -8.0)
	_install()
	var panels := {"CDR": 9, "CMP": 10, "LMP": 6}
	for seat in panels:
		cabin.set_seat(seat)
		var key := "P%d_AUDIO_" % panels[seat]
		var master: Node3D = cabin.items[key + "MASTER"]
		assert_eq(master.get_parent(), cabin.panel_node("MDC%d" % panels[seat]))
		assert_eq(master.position_index, 3)
		assert_eq(director.headset_gain("sband"), 1.0)
		assert_almost_eq(director.gains().breath, 0.5, 1e-6)
		for i in [2, 1, 0]:
			master.actuate(-1)
			assert_almost_eq(director.gains().breath, 0.5 * i / 3.0, 1e-6)
			assert_almost_eq(director.headset_gain("sband"), i / 3.0, 1e-6)
		assert_eq(director.gains().alarm, 0.3)
		assert_eq(director.gains().fan, 0.25)
		master.actuate(1)
		cabin.items[key + "INTERCOM"].actuate(-1)
		assert_eq(director.gains().breath, 0.0)
		assert_gt(director.headset_gain("vhf"), 0.0)
		cabin.items[key + "POWER"].actuate(-1)
		assert_eq(director.headset_gain("vhf"), 0.0)
		assert_eq(director.gains().alarm, 0.3)
	assert_eq(Bus.get_value("player.sound_db"), -8.0)
	cabin.set_seat("LEB")
	assert_eq(director.headset_gain("sband"), 0.0)
	cabin.items.P10_AUDIO_POWER.actuate(1)
	assert_almost_eq(director.headset_gain("sband"), 1.0 / 3.0, 1e-6)
	Bus.set_value("ecs.fan_fail", true)
	assert_eq(director.gains().fan, 0.0)


func test_pad_capcom_and_lm_cues_follow_their_own_receivers() -> void:
	build("launch")
	_install()
	run(-8.0 - SimClock.get_seconds, false)
	assert_string_contains(str(Bus.get_value("mission.capcom")), "Ignition")
	assert_eq(director.counts.get("pad", 0), 1)
	cabin.items.P9_AUDIO_PAD.actuate(-1)
	run(-0.5 - SimClock.get_seconds, false)
	assert_string_contains(str(Bus.get_value("mission.capcom")), "engine")
	assert_eq(director.counts.get("pad", 0), 1)
	assert_eq(director.counts.get("sband", 0), 0)
	run(1.0, false)
	assert_string_contains(str(Bus.get_value("mission.capcom")), "liftoff")
	assert_eq(director.counts.get("sband", 0), 1)
	cabin.items.P9_AUDIO_SBAND.actuate(-1)
	Bus.set_value("mission.capcom", "Call still written")
	assert_eq(Bus.get_value("mission.capcom"), "Call still written")
	assert_eq(director.counts.get("sband", 0), 1)
	Bus.set_value("dock.state", "free")
	Bus.set_value("lm.sys.powered", true)
	Bus.set_value("mission.event.lm_landing", 1.0)
	assert_eq(director.counts.get("vhf", 0), 1)
	cabin.items.P9_AUDIO_VHF.actuate(-1)
	Bus.set_value("mission.event.lm_liftoff", 2.0)
	assert_eq(director.counts.get("vhf", 0), 1)
	cabin.set_seat("LMP")
	Bus.set_value("mission.event.lm_insertion", 3.0)
	assert_eq(director.counts.get("vhf", 0), 2)
	Bus.set_value("player.vehicle", "lm")
	Bus.set_value("dock.state", "docked")
	Bus.set_value("mission.capcom", "Heard from Eagle")
	assert_eq(director.counts.get("sband", 0), 1)
	Bus.set_value("player.vehicle", "csm")
	Bus.set_value("sys.powered", false)
	Bus.set_value("mission.capcom", "Unpowered CM")
	assert_eq(director.counts.get("sband", 0), 1)


func test_headset_selection_survives_checkpoint_without_replaying_calls() -> void:
	build("parking_orbit")
	_install()
	run(SimClock.FIXED_DT, false)
	cabin.items.P6_AUDIO_MASTER.actuate(-1)
	cabin.items.P10_AUDIO_POWER.actuate(-1)
	cabin.items.P9_AUDIO_SBAND.actuate(-1)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(rt.snapshot()))
	cabin.items.P6_AUDIO_MASTER.actuate(1)
	cabin.items.P10_AUDIO_POWER.actuate(1)
	cabin.items.P9_AUDIO_SBAND.actuate(1)
	var heard := director.counts.duplicate()
	assert_eq(director.hush(rt.restore.bind(saved)), "")
	assert_eq(director.counts, heard)
	assert_eq(director.headset_gain("sband"), 0.0)
	cabin.set_seat("LMP")
	assert_almost_eq(director.headset_gain("sband"), 2.0 / 3.0, 1e-6)
	rt.sequencer._say("Houston, radio check")
	assert_eq(director.counts.get("sband", 0), int(heard.get("sband", 0)) + 1)
	cabin.set_seat("CMP")
	assert_eq(director.headset_gain("sband"), 0.0)
