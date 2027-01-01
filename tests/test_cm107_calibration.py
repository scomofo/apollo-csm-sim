"""Unit tests need no museum assets. Set CM107_SCAN_DIR for a pinned scan regression."""
import json
import os
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch

from tools import cm107_calibration as scan

try:
    import numpy as np
except ImportError:
    np = None


class CalibrationInputs(unittest.TestCase):
    def test_offline_reader_fails_closed_and_preserves_unrecognized_file(self):
        with tempfile.TemporaryDirectory() as folder, patch("urllib.request.urlopen") as network:
            root = Path(folder)
            with self.assertRaisesRegex(ValueError, "missing"):
                scan.verified_data(root, "panel", False)
            path = root / "panel.glb"
            path.write_bytes(b"unknown")
            with self.assertRaisesRegex(ValueError, "SHA-256"):
                scan.verified_data(root, "panel", True)
            self.assertEqual(path.read_bytes(), b"unknown")
            network.assert_not_called()

    def test_mesh_offset_uses_binary_chunk_start(self):
        primitive = {"extensions": {"KHR_draco_mesh_compression": {"bufferView": 1}}}
        header = json.dumps({"meshes": [{"primitives": [primitive]}],
                             "bufferViews": [{}, {"byteOffset": 4, "byteLength": 4}]}).encode()
        header += b" " * (-len(header) % 4)
        binary = struct.pack("<I4s", 12, b"BIN\0") + b"....meshjpeg"
        glb = struct.pack("<4sIII4s", b"glTF", 2, 20 + len(header) + len(binary), len(header), b"JSON")
        self.assertEqual(scan.draco_payload(glb + header + binary), b"mesh")
        with self.assertRaises(ValueError):
            scan.draco_payload(glb + header + binary[:-1])


@unittest.skipIf(np is None, "optional NumPy analysis dependencies unavailable")
class CalibrationGeometry(unittest.TestCase):
    def test_outer_hit_wins_and_backward_rays_miss(self):
        # Triangles cut station 0 at x = 1, 3, 5. The third misses y = 0.
        faces = np.array([[[x, y-2, -1], [x, y+2, -1], [x, y, 1]]
                          for x, y in ((1, 0), (3, 0), (5, 4))], dtype=float)
        hits = scan.radial_distances(faces, np.array([1., -1., 0.]), np.array([0., 0., 1.]), 0)
        np.testing.assert_allclose(hits, [3, 0, 0])

    def test_fit_uses_medians_before_least_squares(self):
        # One protruding instrument should not change the plane.
        row = scan.fit(np.array([0, 0, 0, 2, 4]), np.array([1, 1, -9, 2, 3]), [0, 2, 4])
        self.assertEqual(row, dict(intercept_cm=1, slope=0.5, rms_cm=0, angle_deg=26.57))


@unittest.skipUnless(os.environ.get("CM107_SCAN_DIR"), "set CM107_SCAN_DIR for the real scan regression")
class SmithsonianCalibration(unittest.TestCase):
    def test_reference_measurements(self):
        report = scan.measure(Path(os.environ["CM107_SCAN_DIR"]))
        windows = report["exterior"]["recesses"]
        self.assertEqual([r["mean_deg"] for r in windows.values()], [-150.4, -122.8, -90, -57.2, -29.8])
        cabin = report["interior"]
        self.assertEqual(cabin["main_y_from_z"]["angle_deg"], 16.72)
        self.assertEqual(cabin["left_wing_abs_x_from_y"]["yaw_magnitude_deg"], 60.67)
        self.assertEqual(cabin["right_wing_abs_x_from_y"]["yaw_magnitude_deg"], 60.86)
        self.assertEqual(cabin["tunnel_radius_cm_p05_p50_p95"][1], 37.92)
        self.assertEqual([p[1] for p in cabin["foot_pan_x_cm_p05_p50_p95"]], [-62.41, 0.06, 62.4])
        self.assertEqual([p[0] for p in cabin["eyepiece_xyz_medians_cm"]], [-8.12, 15.5])


if __name__ == "__main__":
    unittest.main()
