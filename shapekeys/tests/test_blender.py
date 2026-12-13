"""Testes do lado Blender + arquivos exportados.
Rodar:  python tests/test_blender.py     (precisa do modulo `bpy`)  -> reconstroi tudo e valida.
"""
import json
import math
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, "blender"))

import bpy  # noqa: E402
import build_suzanne as B  # noqa: E402

passed = failed = 0


def check(cond, name):
    global passed, failed
    if cond:
        passed += 1
        print("  [OK]    " + name)
    else:
        failed += 1
        print("  [FALHA] " + name)


def near(a, b, eps=1e-3):
    return abs(a - b) <= eps


def read_glb(path):
    b = open(path, "rb").read()
    assert b[:4] == b"glTF", "cabecalho glTF invalido"
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    off = 20 + jl
    bl = struct.unpack("<I", b[off:off + 4])[0]
    binchunk = b[off + 8:off + 8 + bl]
    return j, binchunk


def accessor_floats(j, binchunk, idx):
    a = j["accessors"][idx]
    bv = j["bufferViews"][a["bufferView"]]
    comps = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[a["type"]]
    n = a["count"] * comps
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    return struct.unpack("<%df" % n, binchunk[start:start + 4 * n]), comps


print("== Reconstruindo (blender/build_suzanne.py) ==")
B.build()

print("== Cena Blender ==")
obj = bpy.data.objects["Suzanne"]
keys = obj.data.shape_keys
names = [k.name for k in keys.key_blocks]
check(names == ["Basis", "Inflar", "Esticar", "Torcer"], "Basis + 3 shape keys: %s" % names)
check(len(obj.data.vertices) > 1500, "malha subdividida (%d vertices)" % len(obj.data.vertices))
check(all(len(k.data) == len(obj.data.vertices) for k in keys.key_blocks), "todas as shape keys tem 1 ponto por vertice")

basis = keys.key_blocks["Basis"].data
normals = [v.normal for v in obj.data.vertices]
disp = {}
for n in ("Inflar", "Esticar", "Torcer"):
    d = keys.key_blocks[n].data
    disp[n] = max((d[i].co - basis[i].co).length for i in range(len(basis)))
check(near(disp["Inflar"], B.INFLAR_DIST, 1e-3), "Inflar: deslocamento = %.3f ao longo da normal" % disp["Inflar"])
inf = keys.key_blocks["Inflar"].data
along = all(((inf[i].co - basis[i].co).normalized().dot(normals[i]) > 0.999) for i in range(0, len(basis), 25) if (inf[i].co - basis[i].co).length > 1e-6)
check(along, "Inflar: desloca na direcao da normal")
est = keys.key_blocks["Esticar"].data
check(all(near(est[i].co.z, basis[i].co.z * B.ESTICAR_Z, 1e-4) and near(est[i].co.x, basis[i].co.x * B.ESTICAR_XY, 1e-4) for i in range(len(basis))), "Esticar: z x1.5 e x/y x0.8")
tor = keys.key_blocks["Torcer"].data
ok = True
for i in range(0, len(basis), 7):
    b0, t0 = basis[i].co, tor[i].co
    ok &= near(t0.z, b0.z, 1e-5) and near(math.hypot(t0.x, t0.y), math.hypot(b0.x, b0.y), 1e-4)
check(ok, "Torcer: rotacao em torno de Z (preserva raio e altura)")
check(disp["Esticar"] > 0.2 and disp["Torcer"] > 0.1, "deformacoes visiveis (esticar %.2f, torcer %.2f)" % (disp["Esticar"], disp["Torcer"]))

print("== Timeline / keyframes ==")
sc = bpy.context.scene
check(sc.frame_start == 1 and sc.frame_end == 96 and sc.render.fps == 24, "timeline 1..96 a 24 fps")
act = keys.animation_data.action
check(act is not None and act.name == B.ACTION_NAME, "action '%s' nas shape keys" % B.ACTION_NAME)


def fcurves_of(action):
    # Blender 5: actions com slots/layers/strips; versoes antigas: action.fcurves
    if hasattr(action, "fcurves"):
        return list(action.fcurves)
    out = []
    for layer in action.layers:
        for strip in layer.strips:
            for cb in strip.channelbags:
                out.extend(cb.fcurves)
    return out


fcs = {fc.data_path: fc for fc in fcurves_of(act)}
check(len(fcs) == 3, "3 fcurves (uma por shape key)")
for n, kfs in B.KEYFRAMES.items():
    fc = fcs.get('key_blocks["%s"].value' % n)
    pts = [(int(round(p.co[0])), p.co[1]) for p in fc.keyframe_points] if fc else []
    check(pts == [(f, v) for f, v in kfs], "keyframes de %s: %s" % (n, pts))
PEAKS = {24: ("Inflar", 1.0), 56: ("Esticar", 1.0), 72: ("Torcer", 1.0)}
NAMES3 = ("Inflar", "Esticar", "Torcer")
FRAMES = [1, 12, 24, 40, 56, 72, 96]
# pesos esperados = avaliacao das proprias fcurves do Blender (as animacoes se sobrepoem no tempo)
expected = {fr: tuple(fcs['key_blocks["%s"].value' % n].evaluate(fr) for n in NAMES3) for fr in FRAMES}
for frame, exp in expected.items():
    sc.frame_set(frame)
    v = [keys.key_blocks[n].value for n in NAMES3]
    check(all(near(a, b) for a, b in zip(v, exp)), "frame %d: pesos avaliados = %s" % (frame, [round(x, 3) for x in v]))
for frame, (n, val) in PEAKS.items():
    check(near(expected[frame][NAMES3.index(n)], val), "pico: %s = %.1f no frame %d" % (n, val, frame))
# a malha avaliada realmente deforma ao longo da timeline
dg = bpy.context.evaluated_depsgraph_get()


def eval_coords(frame):
    sc.frame_set(frame)
    dg.update()
    m = obj.evaluated_get(dg).to_mesh()
    c = [tuple(v.co) for v in m.vertices]
    obj.evaluated_get(dg).to_mesh_clear()
    return c


c1, c24, c72 = eval_coords(1), eval_coords(24), eval_coords(72)
dmax = lambda a, b: max(math.dist(x, y) for x, y in zip(a, b))
check(dmax(c1, c24) > 0.2 and dmax(c1, c72) > 0.1 and dmax(c24, c72) > 0.2, "malha avaliada difere entre frames 1, 24 e 72 (%.2f, %.2f)" % (dmax(c1, c24), dmax(c1, c72)))
check(dmax(c1, eval_coords(96)) < 1e-4, "frame 96 volta a forma original (loop)")

print("== Arquivo glTF (.glb) ==")
j, binc = read_glb(B.OUT_GLB)
mesh = j["meshes"][0]
check(len(mesh["primitives"][0].get("targets", [])) == 3, "3 morph targets na malha")
check(mesh.get("extras", {}).get("targetNames") == ["Inflar", "Esticar", "Torcer"], "targetNames = Inflar, Esticar, Torcer")
check("POSITION" in mesh["primitives"][0]["targets"][0], "morph targets com POSITION")
check(len(j["animations"]) == 1 and j["animations"][0]["name"] == B.ACTION_NAME, "1 animacao glTF '%s'" % B.ACTION_NAME)
ch = j["animations"][0]["channels"]
check(len(ch) == 1 and ch[0]["target"]["path"] == "weights", "canal de animacao aponta para 'weights'")
smp = j["animations"][0]["samplers"][ch[0]["sampler"]]
times, _ = accessor_floats(j, binc, smp["input"])
vals, _ = accessor_floats(j, binc, smp["output"])
check(len(times) == 96 and len(vals) == 96 * 3, "96 amostras x 3 pesos (%d, %d)" % (len(times), len(vals)))
check(near(times[0], 1 / 24.0, 1e-4) and near(times[-1], 96 / 24.0, 1e-4) and all(near(times[i + 1] - times[i], 1 / 24.0, 1e-4) for i in range(95)), "tempo = quadro/24: de %.3fs a %.3fs, passo 1/24" % (times[0], times[-1]))
for frame, exp in expected.items():
    got = vals[(frame - 1) * 3:(frame - 1) * 3 + 3]  # amostra do quadro `frame` fica no indice frame-1
    check(all(near(g, e, 1e-3) for g, e in zip(got, exp)), "glb frame %d: pesos %s" % (frame, [round(x, 3) for x in got]))
# deltas do morph target Inflar (POSITION relativo)
pos, _ = accessor_floats(j, binc, mesh["primitives"][0]["targets"][0]["POSITION"])
mx = max(math.sqrt(pos[i] ** 2 + pos[i + 1] ** 2 + pos[i + 2] ** 2) for i in range(0, len(pos), 3))
check(near(mx, B.INFLAR_DIST, 2e-3), "glb: delta maximo do alvo Inflar = %.3f" % mx)

print("== FBX ==")
check(os.path.getsize(B.OUT_FBX) > 10000 and open(B.OUT_FBX, "rb").read(20).startswith(b"Kaydara FBX Binary"), "suzanne.fbx binario valido")

print("== Reimportando o .glb no Blender ==")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=B.OUT_GLB)
objs = [o for o in bpy.data.objects if o.type == "MESH"]
check(len(objs) == 1, "1 malha reimportada")
rk = [k.name for k in objs[0].data.shape_keys.key_blocks]
check(rk[-3:] == ["Inflar", "Esticar", "Torcer"], "shape keys reimportadas: %s" % rk)
check(any(a.name.startswith(B.ACTION_NAME) for a in bpy.data.actions), "animacao reimportada: %s" % [a.name for a in bpy.data.actions])

print("\nResultado: %d ok, %d falhas" % (passed, failed))
sys.exit(1 if failed else 0)
