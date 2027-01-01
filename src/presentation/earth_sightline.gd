## Inspect the actual rendered Earth through Eagle's overhead docking
## window. Intersect the centreline from Earth through the opening with
## the CDR's eye-height plane. Reject an unreachable lean instead of
## changing the spacecraft's attitude, moving Earth or clipping the hull.
extends RefCounted

const MAX_LEAN_M := 0.5


static func eye(earth_body: Vector3) -> Vector3:
	var angles: Vector2 = LmCabin.OVERHEAD.theta_deg
	var limits: Vector2 = LmCabin.OVERHEAD.z
	var opening := LmCabin._on_wall((angles.x + angles.y) / 2.0, (limits.x + limits.y) / 2.0)
	var toward := earth_body - opening
	if toward.x <= 0:
		return Vector3.INF
	var at := opening - toward * ((opening.x - LmCabin.EYE_CDR.x) / toward.x)
	if at.z > LmCabin.FRONT_Z - 0.1 or at.distance_to(LmCabin.EYE_CDR) > MAX_LEAN_M:
		return Vector3.INF
	return at
