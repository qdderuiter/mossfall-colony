"""Check the cinematic handoff and self-contained pod resources without pinning art detail."""

import filecmp
import json
import struct
import unittest
from pathlib import Path

MODELS = Path(__file__).resolve().parents[1] / "assets/models"
STATES = ("pod_pristine", "pod_reentry", "pod_crashed")
HOOKS = {"anim_hatch", "anim_thruster_ring", "anim_chute", "lamp_nav", "lamp_warn"}
CLIPS = {"open_hatch", "deploy_ring", "release_chute", "blink"}


def pod(state):
    return MODELS / "cinematic" / f"{state}.glb"


def manifest(state):
    with pod(state).open("rb") as stream:
        # GLB starts with a 12-byte file header, then the length and type of its JSON chunk.
        stream.seek(12)
        length, chunk_type = struct.unpack("<I4s", stream.read(8))
        if chunk_type != b"JSON":
            raise ValueError(f"{state} has no glTF manifest")
        return json.loads(stream.read(length))


class PodTests(unittest.TestCase):
    def test_pod_states_and_gameplay_handoff(self):
        for state in STATES:
            with self.subTest(state=state):
                model = manifest(state)
                nodes = {node["name"]: node for node in model["nodes"]}
                self.assertTrue(HOOKS <= nodes.keys())
                self.assertTrue(CLIPS <= {clip["name"] for clip in model["animations"]})
                # glTF omits identity transforms, so a closed door can have no rotation field.
                rotation = nodes["anim_hatch"].get("rotation", [0, 0, 0, 1])
                self.assertEqual(rotation != [0, 0, 0, 1], state == "pod_crashed")
        gameplay = MODELS / "buildings/crash_pod.glb"
        self.assertTrue(filecmp.cmp(pod("pod_crashed"), gameplay, shallow=False))

    def test_pod_materials_and_embedded_heat_mask(self):
        for state in STATES:
            with self.subTest(state=state):
                model = manifest(state)
                for mesh in model["meshes"]:
                    for surface in mesh["primitives"]:
                        self.assertLess(surface["material"], len(model["materials"]))
                for image in model.get("images", []):
                    self.assertGreater(model["bufferViews"][image["bufferView"]]["byteLength"], 0)
                if state == "pod_reentry":
                    heat = next(m for m in model["materials"] if m["name"] == "emit_heat")
                    texture = model["textures"][heat["emissiveTexture"]["index"]]
                    self.assertLess(texture["source"], len(model["images"]))
                    self.assertIn("heat_ramp", {clip["name"] for clip in model["animations"]})
