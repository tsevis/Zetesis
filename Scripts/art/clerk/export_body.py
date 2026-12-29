"""Writes her body at rest, its bones and their weights for trace.py: a MakeHuman body made by MPFB.

blender -b --python-exit-code 1 -P export_body.py -- OUT.npz
It needs the MPFB 2.0.18 add-on installed and enabled in Blender's preferences, so --factory-startup, which
starts Blender without add-ons, cannot be used.
"""

import sys
import tempfile
from pathlib import Path

import bpy
import numpy as np
from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService

SHAPE = {
    "gender": 0.0,
    "age": 0.5,
    "muscle": 0.5,
    "weight": 0.42,
    "proportions": 0.75,
    "height": 0.62,
    "cupsize": 0.45,
    "firmness": 0.6,
}
RACE = {"asian": 0.0, "caucasian": 1.0, "african": 0.0}
GROUPS = {"body": "body"}


def make_human(blend):
    """A new scene with only her and her rig, saved and opened again."""
    for thing in list(bpy.data.objects):
        bpy.data.objects.remove(thing)
    macros = TargetService.get_default_macro_info_dict()
    macros.update(SHAPE)
    macros["race"] = dict(RACE)
    human = HumanService.create_human(
        macro_detail_dict=macros, feet_on_ground=True, scale=0.1
    )
    HumanService.add_builtin_rig(human, "game_engine")
    bpy.ops.wm.save_as_mainfile(filepath=str(blend))
    bpy.ops.wm.open_mainfile(filepath=str(blend))
    return bpy.data.objects["Human"], bpy.data.objects["Human.rig"]


def weights_and_groups(human, mesh, bones):
    """Each point's weight for each bone, and which points are of which group."""
    column = {bone: i for i, bone in enumerate(bones)}
    group_name = {group.index: group.name for group in human.vertex_groups}
    count = len(mesh.vertices)
    weights = np.zeros((count, len(bones)), np.float32)
    members = {name: np.zeros(count, bool) for name in GROUPS}
    for vertex in human.data.vertices:
        for entry in vertex.groups:
            name = group_name[entry.group]
            if name in column:
                weights[vertex.index, column[name]] = entry.weight
            if name in members:
                members[name][vertex.index] = True
    weights /= np.maximum(weights.sum(1, keepdims=True), 1e-6)
    return weights, members


def export(human, rig, out):
    for modifier in list(human.modifiers):
        human.modifiers.remove(modifier)
    graph = bpy.context.evaluated_depsgraph_get()
    mesh = human.evaluated_get(graph).to_mesh()
    rig_bones = rig.data.bones
    bones = [bone.name for bone in rig_bones]
    column = {bone: i for i, bone in enumerate(bones)}
    weights, members = weights_and_groups(human, mesh, bones)
    faces = np.array(
        [
            list(face.vertices)
            if len(face.vertices) == 4
            else list(face.vertices) + [face.vertices[-1]]
            for face in mesh.polygons
        ]
    )
    np.savez(
        out,
        co=np.array([vertex.co for vertex in mesh.vertices]),
        W=weights,
        F=faces,
        bones=np.array(bones),
        parent=np.array([column[b.parent.name] if b.parent else -1 for b in rig_bones]),
        rest=np.array([np.array(b.matrix_local) for b in rig_bones]),
        tail=np.array([b.tail_local for b in rig_bones]),
        **{key: members[name] for name, key in GROUPS.items()},
    )


def main():
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(args) != 1 or not args[0].endswith(".npz"):
        raise SystemExit(
            "Usage: blender -b --python-exit-code 1 -P export_body.py -- OUT.npz"
        )
    out = Path(args[0]).resolve()
    if not out.parent.is_dir():
        raise SystemExit(f"No such folder for the output: {out.parent}")
    with tempfile.TemporaryDirectory() as folder:
        human, rig = make_human(Path(folder) / "base.blend")
        export(human, rig, out)


if __name__ == "__main__":
    main()
