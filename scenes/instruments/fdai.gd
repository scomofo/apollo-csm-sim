## Flight Director Attitude Indicator. The ball stands for the reference
## frame and the case for the vehicle. Like the flown instrument, it shows
## the view from inside the ball: nose up puts sky at the centre, a right
## roll turns the horizon counter-clockwise, and a right yaw moves the
## markings left.
## Reads [member channel] (Quaternion): for the CSM's cabin
## scs.fdai.attitude, the CMC's guid.indicator.attitude (the CSM's
## attitude relative to the IMU's stable member, the ICDU angles, so the
## ball shows total attitude against REFSMMAT) or with ATT SOURCE at SCS
## the GDC's (slice 9c). Or, with [member vehicle]
## "lm", the LGC's lm.guid.indicator.attitude, relative to LVLH (orbit-rate
## mode): the LM flies level with its windows forward along the track and
## its +X up (Frames.LM_LEVEL), so that attitude reads level on its ball.
## Adapted from gemini-capsule at 40e449c (README.md lists the port). Its
## ball shows the outside view, as a gimballed sphere seen from behind:
## pitch and yaw read reversed. INSIDE_VIEW corrects that. Its ball is also
## set in world axes; here it turns relative to the case, so an instrument
## mounted on a tilted panel still shows a level horizon across its centre.
extends Node3D

@export var channel: String = "guid.indicator.attitude"
## Whose attitude the channel is: "csm" or "lm".
@export var vehicle: String = "csm"

## Mirror through the face plane. Conjugating the outside-view rotation by it
## reverses its pitch and yaw and keeps its roll: the inside view.
const INSIDE_VIEW: Basis = Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))

const LmFace := preload("res://scenes/instruments/lm_fdai.gd")
const CmFace := preload("res://scenes/instruments/cm_fdai.gd")

@onready var _ball: MeshInstance3D = $Ball


func _ready() -> void:
	if vehicle == "csm":
		CmFace.build(self, _ball)
		Bus.subscribe("dyn.omega", _on_rates)
	else:
		LmFace.build(self, _ball)
		Bus.subscribe("lm.dyn.omega", _on_lm_rates)
	Bus.subscribe(channel, _on_attitude)


func _on_rates(rates: Variant) -> void:
	if rates is Vector3:
		var travel: Vector3 = (rates / deg_to_rad(2.0)).clampf(-1.0, 1.0) * CmFace.RATE_TRAVEL
		$RollRate.position.x = travel.x
		$PitchRate.position.y = travel.y
		$YawRate.position.x = travel.z


func _on_lm_rates(rates: Variant) -> void:
	if rates is Vector3:
		var crew := Fdai.crew_axes(rates, "lm")
		var travel := (crew / deg_to_rad(2.0)).clampf(-1.0, 1.0) * LmFace.RATE_TRAVEL
		$RollTape.position.x = travel.x
		$PitchTape.position.y = travel.y
		$YawTape.position.x = travel.z


func _on_attitude(q: Variant) -> void:
	if not (q is Quaternion):
		return
	# q maps LVLH-aligned body vectors to actual body vectors (in the LVLH
	# frame); taken from the vehicle's level attitude and into Godot axes,
	# it is the turn the ball shows.
	var r_godot := Frames.level_turn(q as Quaternion, vehicle)
	# r_godot.inverse() is the reference frame as seen from the case: the
	# outside view. The crew reads the inside view.
	_ball.basis = INSIDE_VIEW * r_godot.inverse() * INSIDE_VIEW
