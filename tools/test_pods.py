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


def _clip(model, name):
    return next(clip for clip in model["animations"] if clip["name"] == name)


def _targets(model, name):
    targets = [channel["target"] for channel in _clip(model, name)["channels"]]
    return {model["nodes"][target["node"]]["name"] for target in targets if "node" in target}


class PodTests(unittest.TestCase):
    def test_blink_targets_both_lamps(self):
        for state in STATES:
            with self.subTest(state=state):
                self.assertEqual(_targets(manifest(state), "blink"), {"lamp_nav", "lamp_warn"})

    def test_heat_ramp_animates_mask_emission(self):
        model = manifest("pod_reentry")
        heat = next(i for i, material in enumerate(model["materials"]) if material["name"] == "emit_heat")
        ramp = _clip(model, "heat_ramp")
        # glTF uses a material pointer for emission, separate from any moving mesh.
        pointers = {
            channel["target"]["extensions"]["KHR_animation_pointer"]["pointer"]: channel["sampler"]
            for channel in ramp["channels"] if channel["target"]["path"] == "pointer"
        }
        strength = f"/materials/{heat}/extensions/KHR_materials_emissive_strength/emissiveStrength"
        self.assertIn(strength, pointers)
        sampler = ramp["samplers"][pointers[strength]]
        self.assertGreater(model["accessors"][sampler["output"]]["count"], 1)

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


if __name__ == "__main__":
    unittest.main()
