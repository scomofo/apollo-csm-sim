#!/usr/bin/env python3
"""Reproduce Columbia scan measurements. See docs/CM107_CALIBRATION.md."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import sys
import urllib.request

API = "https://3d-api.si.edu/content/document/3d_package:"
EXTERIOR = API + "d8c6457e-4ebc-11ea-b77f-2e728ce88125/"
INTERIOR = API + "d8c63e8a-4ebc-11ea-b77f-2e728ce88125/"
FILES = {
    "apollo-columbia": (EXTERIOR + "multi-mesh2-100k-2048_std_draco.glb",
                        "dfae1afabd40fe3456222a12039b4399ec6fc60970794f808c5d9de66f815ce8"),
    "hull": (INTERIOR + "x3d-cm-interior-hull-uvs-150k-4096-high.glb",
             "b482508557c25f97e8b7db8bc32986af2396efa050e6bf32aae52a8c9ea6ca8d"),
    "panel": (INTERIOR + "x3d-cm-interior-panel-uvs-150k-4096-high.glb",
              "265d4801baca265083090fbcf21cd2efbf47cd0a33403de8f5c2e0de4e9ab92c"),
    "seats": (INTERIOR + "x3d-cm-interior-seats-uvs-150k-4096-high.glb",
              "7ae6aa2ff7c2f34bdb5ac2cd582fc92af86b91077533576d257d5e8bd7010b72"),
}
BASE_CM = 391.2  # web/cm107/src/parameters.js, cm.baseDiameter
SECTORS = {"LeftSide": (138, 159), "LeftRendezvous": (114, 134), "Hatch": (68, 112),
           "RightRendezvous": (46, 66), "RightSide": (21, 42)}


def verified_data(directory, name, download):
    """Never replace a local file. Check both newly fetched and cached bytes."""
    path = directory / (name + ".glb")
    url, digest = FILES[name]
    fetch = not path.exists()
    if fetch:
        if not download:
            raise ValueError(f"{path} missing, pass --download to fetch the four GLBs")
        with urllib.request.urlopen(url, timeout=60) as response:
            data = response.read()
    else:
        data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError(f"{path} does not match the pinned Smithsonian SHA-256")
    if fetch:
        directory.mkdir(parents=True, exist_ok=True)
        with path.open("xb") as stream:
            stream.write(data)
    return data


def draco_payload(data):
    """Extract the single compressed mesh in the four verified glTF 2.0 files."""
    magic, version, length, size, kind = struct.unpack_from("<4sIII4s", data)
    if (magic, version, length, kind) != (b"glTF", 2, len(data), b"JSON"):
        raise ValueError("expected a binary glTF 2.0 file")
    model = json.loads(data[20:20 + size])
    primitive = model["meshes"][0]["primitives"][0]
    index = primitive["extensions"]["KHR_draco_mesh_compression"]["bufferView"]
    view = model["bufferViews"][index]
    length, kind = struct.unpack_from("<I4s", data, 20 + size)
    start = view.get("byteOffset", 0)
    end = start + view["byteLength"]
    if kind != b"BIN\0" or end > length or 28 + size + length > len(data):
        raise ValueError("invalid Draco buffer view")
    return data[28 + size + start:28 + size + end]


def radial_distances(triangles, cosines, sines, station):
    """Intersect one axial slice, retaining the outermost positive hit per ray."""
    import numpy as np

    # Each straddling triangle contributes two crossings in edge order.
    start, end = triangles, np.roll(triangles, 1, axis=1)
    crosses = (start[:, :, 2] < station) != (end[:, :, 2] < station)
    start, end = start[crosses], end[crosses]
    t = (station - start[:, 2]) / (end[:, 2] - start[:, 2])
    xy = start[:, :2] + t[:, None] * (end[:, :2] - start[:, :2])
    x, y = xy[::2].T[:, :, None]
    dx, dy = (xy[1::2] - xy[::2]).T[:, :, None]
    # x + u*dx = radius*cos(angle), y + u*dy = radius*sin(angle).
    det = cosines * dy - sines * dx
    with np.errstate(divide="ignore", invalid="ignore"):
        radius = (x * dy - y * dx) / det
        u = (x * sines - y * cosines) / det
    return np.where((det != 0) & (u >= 0) & (u <= 1), radius, 0).max(axis=0, initial=0)


def exterior(mesh):
    import numpy as np

    # Exterior accessor +Z points aft. Use its original XY axis and the
    # same uniform base-diameter scale as web/cm107/src/scene.js.
    points = mesh.points.astype(float)
    spans = np.ptp(points, axis=0)
    scale = BASE_CM / max(spans[:2])
    points[:, 2] = points[:, 2].max() - points[:, 2]
    triangles = points[mesh.faces] * scale
    z_min = triangles[:, :, 2].min(axis=1)
    z_max = triangles[:, :, 2].max(axis=1)
    angles = np.arange(15, 166, 0.5)
    stations = np.arange(110, 201)
    cosines = np.cos(np.radians(angles))
    sines = np.sin(np.radians(angles))
    rows = []
    for station in stations:
        section = triangles[(z_min < station) & (z_max >= station)]
        rows.append(radial_distances(section, cosines, sines, station))
    radii = np.array(rows)
    flank = np.median(radii[:, (angles < 21) | (angles > 159)], axis=1)
    result = {"web_scaled_span_cm": (spans * scale).round(2).tolist(), "recesses": {}}
    # The hatch sector measures the opening in the shell, not its window.
    for name, (low, high) in SECTORS.items():
        i, j = np.where((radii < flank[:, None] - 2) & (angles >= low) & (angles <= high))
        axial, phi = stations[i], -angles[j]
        result["recesses"][name] = dict(
            mean_cm=round(float(axial.mean()), 1), mean_deg=round(float(phi.mean()), 1),
            range_cm=[int(axial.min()), int(axial.max())], range_deg=[float(phi.min()), float(phi.max())])
    return result


def fit(independent, dependent, centres):
    """Fit a line to equal-weight medians in 2 cm bins, excluding boundary ties."""
    import numpy as np

    samples = [np.median(dependent[abs(independent - value) < 1]) for value in centres]
    slope, intercept = np.polyfit(centres, samples, 1)
    residual = samples - (intercept + slope * np.asarray(centres))
    return dict(slope=round(float(slope), 5), intercept_cm=round(float(intercept), 2),
                rms_cm=round(math.sqrt(np.mean(residual ** 2)), 2),
                angle_deg=round(math.degrees(math.atan(slope)), 2))


def interior(vertices):
    import numpy as np

    x, y, z = vertices("panel")
    mask = (abs(x) < 85) & (y > 190) & (y < 230)
    result = {"main_y_from_z": fit(z[mask], y[mask], range(22, 80, 2))}
    for side, sign in (("left", -1), ("right", 1)):
        mask = (sign*x > 98) & (z > 25) & (z < 47)
        wing = fit(y[mask], sign*x[mask], range(162, 203, 2))
        wing["yaw_magnitude_deg"] = round(90 + wing["angle_deg"], 2)
        result[side + "_wing_abs_x_from_y"] = wing

    x, y, z = vertices("seats")
    pans = []
    for centre in (-65, 0, 65):
        mask = (abs(x - centre) < 25) & (y > 154) & (y < 199) & (z > -45) & (z < -28)
        pans.append(np.percentile(x[mask], [5, 50, 95]).round(2).tolist())
    result["foot_pan_x_cm_p05_p50_p95"] = pans

    x, y, z = vertices("hull")
    radius = np.hypot(x, z)
    result["tunnel_radius_cm_p05_p50_p95"] = np.percentile(
        radius[(y > 261) & (y < 277)], [5, 50, 95]).round(2).tolist()
    optics = []
    for centre in (-9, 14):
        mask = (abs(x - centre) < 10) & (y > 205) & (y < 227) & (z > -72) & (z < -10)
        optics.append([round(float(np.median(axis[mask])), 2) for axis in (x, y, z)])
    result["eyepiece_xyz_medians_cm"] = optics
    return result


def measure(directory, download=False):
    import DracoPy
    import numpy as np

    def decode(name):
        return DracoPy.decode(draco_payload(verified_data(directory, name, download)))

    # UV seams can split a position into several vertices. Count it once.
    def vertices(name):
        return np.unique(decode(name).points, axis=0).astype(float).T

    return {"exterior": exterior(decode("apollo-columbia")), "interior": interior(vertices)}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="local scratch directory outside the repository")
    parser.add_argument("--download", action="store_true", help="fetch missing Smithsonian files")
    args = parser.parse_args(argv)
    try:
        print(json.dumps(measure(args.directory, args.download), indent=2, allow_nan=False))
    except ImportError:
        print("Install DracoPy and NumPy as described in docs/CM107_CALIBRATION.md", file=sys.stderr)
        return 2
    except (OSError, ValueError) as exc:
        print(exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
