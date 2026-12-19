import json
import math
from pathlib import Path
import struct
import unittest

CELL_METRES = 1.47
SAG_METRES = 0.36
RADIUS_METRES = 0.032
CABLE = Path(__file__).resolve().parents[1] / "assets/models/buildings/power_cable.glb"


def cable_vertices():
    data = CABLE.read_bytes()
    # GLB v2 stores a 12-byte header followed by an 8-byte JSON chunk header.
    json_length = struct.unpack_from("<I", data, 12)[0]
    gltf = json.loads(data[20:20 + json_length])
    # The binary chunk header follows the padded JSON chunk and precedes its data.
    binary_start = 20 + json_length + 8
    primitive = gltf["meshes"][0]["primitives"][0]
    accessor = gltf["accessors"][primitive["attributes"]["POSITION"]]
    view = gltf["bufferViews"][accessor["bufferView"]]
    # This exported asset uses uncompressed, float32 VEC3 positions in buffer 0.
    assert accessor["componentType"] == 5126 and accessor["type"] == "VEC3"
    assert view["buffer"] == 0 and "sparse" not in accessor
    offset = binary_start + view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    stride = view.get("byteStride", 12)
    return [struct.unpack_from("<3f", data, offset + i * stride) for i in range(accessor["count"])]


class CableSpanTest(unittest.TestCase):
    def test_spans_keep_sag_and_radius(self):
        vertices = cable_vertices()
        for cells in (2, 4, 6):
            with self.subTest(cells=cells):
                length = cells * CELL_METRES
                scaled = [(x, y, z * length) for x, y, z in vertices]
                midpoint = [(x, y) for x, y, z in scaled if math.isclose(z, length / 2, abs_tol=1e-5)]
                self.assertEqual(len(midpoint), 6)
                center_y = sum(y for _, y in midpoint) / len(midpoint)
                self.assertAlmostEqual(center_y, -SAG_METRES, places=5)
                for x, y in midpoint:
                    self.assertAlmostEqual(math.hypot(x, y - center_y), RADIUS_METRES, places=5)
                self.assertAlmostEqual(min(z for _, _, z in scaled), 0.0, places=5)
                self.assertAlmostEqual(max(z for _, _, z in scaled), length, places=5)


if __name__ == "__main__":
    unittest.main(verbosity=2)
