## A moving desktop eye in the CM's body frame. During return docking
## the pilot still flies the combined stack from the CM. Visiting Eagle
## changes the physical seat but never hands guidance to the LGC.
extends Node3D

const Tunnel := preload("res://src/cabin/transfer_tunnel.gd")
const CM_EYE := Vector3(1.56, 0.0, 0.0)
const LM_EYE := Vector3(Tunnel.RING_X + 1.83, 0.0, 0.0)
# From a shoulder to the side of the open hatch, clear of the case.
const SHOULDER := Vector3(Tunnel.RING_X + 2.14, 0.34, 0.39)
const INWARD := Basis(Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0))

var inspecting := false
var _linked := false
var _station := ""
var _cm: CmCabin
var _lm: LmCabin
var _rig: Node3D
var _menu: WristMenu
var _xr := false


func setup(cm: CmCabin, lm: LmCabin, rig: Node3D, menu: WristMenu, xr: bool) -> void:
	_cm = cm
	_lm = lm
	_rig = rig
	_menu = menu
	_xr = xr
	name = "TransferEye"
	cm.add_child(self)


func inspect() -> bool:
	if "inspect" not in Bus.get_value("dock.transfer.enabled", []):
		return false
	inspecting = not inspecting
	refresh()
	return true


func refresh() -> void:
	var active := bool(Bus.get_value("dock.transfer.active", false))
	if not active and not _linked:
		return
	if active != _linked:
		_linked = active
		_lm.set_mated(active)
		if not active:
			inspecting = false
			_station = ""
			if Bus.get_value("player.vehicle", "csm") == "lm":
				return # VehicleSwitch already seated the crew in the free LM.
			if _rig.get_parent() == self or _rig.get_parent() == _lm.anchor:
				_move_to(_cm.anchor)
			_menu.cabin = _cm
			_lm.visible = false
			return

	_lm.visible = _cm.visible
	var where := str(Bus.get_value("dock.transfer.location", "cm"))
	var progress := float(Bus.get_value("dock.transfer.position", 0.0))
	var returning: bool = Bus.get_value("dock.transfer.returning", false)
	if where == "transit":
		inspecting = false
		# Tracked heads stay at their departure station until arrival.
		# No continuous motion or forced rotation of the headset.
		if _xr:
			where = "lm" if returning else "cm"
		else:
			transform = passage_pose(progress, returning)
	elif inspecting:
		transform = Transform3D(CmCabin.FACE_BASIS, CM_EYE)
		if where == "lm":
			if not _xr and Bus.get_value("dock.transfer.has_samples", false) \
					and Bus.get_value("dock.transfer.samples", 0.0) == 0.0 and not Bus.get_value("dock.transfer.passing", false):
				transform = Transform3D(CmCabin.FACE_BASIS, Vector3(Tunnel.RING_X + 1.61, 0, -0.06))
			else:
				transform = Transform3D(INWARD, SHOULDER).looking_at(Vector3(Tunnel.RING_X + 0.65, 0, 0), Vector3.FORWARD)

	var station := where + ("_hatch" if inspecting else "")
	var cabin: Cabin = _lm if where == "lm" else _cm
	var anchor: Node3D = self if inspecting or where == "transit" else cabin.anchor
	if station != _station or _rig.get_parent() != anchor:
		_station = station
		_menu.cabin = cabin
		_move_to(anchor)


func _move_to(anchor: Node3D) -> void:
	if _rig.get_parent() != anchor:
		_rig.reparent(anchor, false)
		if not _xr:
			_rig.recenter()


## The path passes along the common bore, below the engine-cover
## stowage, before turning forward into the LM commander station.
static func passage_pose(progress: float, returning: bool) -> Transform3D:
	var t := smoothstep(0.0, 1.0, progress)
	var centre := CM_EYE.lerp(LM_EYE, clampf(t / 0.68, 0.0, 1.0))
	var turn := Basis(Docking.LM_IN_CSM)
	var ring := Vector3.RIGHT * Tunnel.RING_X
	var corner := ring + turn * Vector3(-1.68, -0.27, 0.84)
	if t > 0.68:
		centre = LM_EYE.lerp(corner, clampf((t - 0.68) / 0.18, 0.0, 1.0))
	if t > 0.86:
		centre = corner.lerp(ring + turn * LmCabin.EYE_CDR, (t - 0.86) / 0.14)
	var facing := INWARD if returning else CmCabin.FACE_BASIS
	if not returning:
		facing = facing.slerp(turn * LmCabin.FACE_BASIS, smoothstep(0.56, 0.91, t))
	return Transform3D(facing, centre)
