"""Cria a Suzanne com 3 shape keys, anima os pesos na timeline e exporta para glTF (.glb) e FBX.

Rodar (qualquer uma):
    blender -b -P blender/build_suzanne.py
    python blender/build_suzanne.py        (com o modulo `bpy` instalado)
"""
import math
import os
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT_GLB = os.path.join(ROOT, "models", "suzanne.glb")
OUT_FBX = os.path.join(ROOT, "models", "suzanne.fbx")
OUT_BLEND = os.path.join(HERE, "suzanne.blend")

FPS = 24
FRAME_START, FRAME_END = 1, 96
ACTION_NAME = "ShapeKeyDemo"

# Keyframes da timeline: {shape key: [(frame, valor), ...]}
KEYFRAMES = {
    "Inflar":  [(1, 0.0), (24, 1.0), (48, 0.0), (96, 0.0)],
    "Esticar": [(1, 0.0), (32, 0.0), (56, 1.0), (80, 0.0), (96, 0.0)],
    "Torcer":  [(1, 0.0), (48, 0.0), (72, 1.0), (96, 0.0)],
}

INFLAR_DIST = 0.25
ESTICAR_Z, ESTICAR_XY = 1.5, 0.8
TORCER_RAD_POR_UNIDADE = 0.9


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start, scene.frame_end = FRAME_START, FRAME_END

    # --- modelagem: Suzanne subdividida (mais vertices = deformacao mais suave)
    bpy.ops.mesh.primitive_monkey_add(size=2.0)
    obj = bpy.context.active_object
    obj.name = "Suzanne"
    obj.data.name = "SuzanneMesh"
    mod = obj.modifiers.new("Subsurf", "SUBSURF")
    mod.levels = 1
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.object.shade_smooth()

    # --- 3 shape keys (alem da Basis)
    obj.shape_key_add(name="Basis", from_mix=False)
    base = [v.co.copy() for v in obj.data.vertices]
    normals = [v.normal.copy() for v in obj.data.vertices]

    inflar = obj.shape_key_add(name="Inflar", from_mix=False)
    for i, co in enumerate(base):
        inflar.data[i].co = co + normals[i] * INFLAR_DIST

    esticar = obj.shape_key_add(name="Esticar", from_mix=False)
    for i, co in enumerate(base):
        esticar.data[i].co = (co.x * ESTICAR_XY, co.y * ESTICAR_XY, co.z * ESTICAR_Z)

    torcer = obj.shape_key_add(name="Torcer", from_mix=False)
    for i, co in enumerate(base):
        a = co.z * TORCER_RAD_POR_UNIDADE
        c, s = math.cos(a), math.sin(a)
        torcer.data[i].co = (co.x * c - co.y * s, co.x * s + co.y * c, co.z)

    # --- animacao na timeline: keyframes no valor de cada shape key
    keys = obj.data.shape_keys
    keys.name = "SuzanneKeys"
    for name, kfs in KEYFRAMES.items():
        kb = keys.key_blocks[name]
        for frame, value in kfs:
            kb.value = value
            kb.keyframe_insert("value", frame=frame)
    keys.animation_data.action.name = ACTION_NAME
    for name in KEYFRAMES:
        keys.key_blocks[name].value = 0.0
    scene.frame_set(FRAME_START)

    # --- exportacao
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB, export_format="GLB", use_selection=True,
        export_morph=True, export_morph_normal=True, export_animations=True,
        export_animation_mode="ACTIONS", export_force_sampling=True, export_yup=True)
    bpy.ops.export_scene.fbx(
        filepath=OUT_FBX, use_selection=True, bake_anim=True, bake_anim_use_all_actions=False,
        bake_anim_step=1.0, add_leaf_bones=False, object_types={"MESH"})
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    print("OK:", OUT_GLB, OUT_FBX, OUT_BLEND)


if __name__ == "__main__":
    build()
