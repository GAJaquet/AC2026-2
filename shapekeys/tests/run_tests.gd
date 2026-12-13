extends SceneTree
## godot --headless --path . --script res://tests/run_tests.gd    (saida 0 = tudo certo)
## (rode `godot --headless --path . --import` uma vez antes, para importar o .glb)

const FPS := 24.0
const NAMES := ["Inflar", "Esticar", "Torcer"]

var passed := 0
var failed := 0


func check(cond: bool, name: String) -> void:
	if cond:
		passed += 1
		print("  [OK]   ", name)
	else:
		failed += 1
		print("  [FALHA] ", name)


func near(a: float, b: float, eps := 0.03) -> bool:
	return absf(a - b) <= eps


func _initialize() -> void:
	_run()


func _run() -> void:
	print("== Modelo importado (glb) ==");        _test_import()
	print("== FBX importado ==");                  _test_fbx()
	print("== Animacao da timeline ==");           await _test_timeline()
	print("== Controle manual (API) ==");          await _test_manual()
	print("== Teclado ==");                        await _test_keyboard()
	print("== Mouse / sliders / botoes ==");       await _test_mouse()
	print("== Alternancia timeline <-> manual =="); await _test_modes()
	print("== Execucao com renderizacao ==");      await _test_frames()
	print("\nResultado: %d ok, %d falhas" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------ helpers
func new_main():
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	return main


func free_main(main) -> void:
	main.queue_free()
	await process_frame


func key(code: int) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	return k


func weights(main) -> Array:
	return [main.get_weight(0), main.get_weight(1), main.get_weight(2)]


func seek_frame(main, frame: float) -> void:
	main.anim.seek(frame / FPS, true)


# ------------------------------------------------------------ importacao
func _test_import() -> void:
	var packed: PackedScene = load("res://models/suzanne.glb")
	check(packed != null, "models/suzanne.glb importado como cena")
	var inst: Node = packed.instantiate()
	var mi := _first_mesh(inst)
	check(mi != null, "contem MeshInstance3D")
	var m: ArrayMesh = mi.mesh
	check(m.get_blend_shape_count() == 3, "3 blend shapes (shape keys)")
	var names: Array = []
	for i in range(3):
		names.append(String(m.get_blend_shape_name(i)))
	check(names == NAMES, "nomes: %s" % str(names))
	# geometria lida direto do .glb (o renderizador "dummy" do modo headless nao devolve vertices)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path("res://models/suzanne.glb"), st)
	check(err == OK and st.get_meshes().size() == 1, "GLTFDocument le o .glb (1 malha)")
	var im: ImporterMesh = st.get_meshes()[0].mesh
	check(im.get_blend_shape_count() == 3, "ImporterMesh: 3 blend shapes")
	var verts: PackedVector3Array = im.get_surface_arrays(0)[Mesh.ARRAY_VERTEX]
	check(verts.size() > 1500, "malha com %d vertices" % verts.size())
	var rel: bool = im.get_blend_shape_mode() == Mesh.BLEND_SHAPE_MODE_RELATIVE
	var maxd := []
	var tg := []
	for k in range(3):
		var arr: PackedVector3Array = im.get_surface_blend_shape_arrays(0, k)[Mesh.ARRAY_VERTEX]
		tg.append(arr)
		var md := 0.0
		for i in range(arr.size()):
			var d: float = arr[i].length() if rel else (arr[i] - verts[i]).length()
			md = maxf(md, d)
		maxd.append(md)
	check(near(maxd[0], 0.25, 0.02), "Inflar: deslocamento max %.3f (esperado 0.25)" % maxd[0])
	check(maxd[1] > 0.2 and maxd[2] > 0.1, "Esticar (%.2f) e Torcer (%.2f) deformam a malha" % [maxd[1], maxd[2]])
	var diff01 := 0.0
	var diff12 := 0.0
	for i in range(tg[0].size()):
		diff01 += (tg[0][i] - tg[1][i]).length()
		diff12 += (tg[1][i] - tg[2][i]).length()
	check(diff01 / tg[0].size() > 0.01 and diff12 / tg[0].size() > 0.01, "as 3 shape keys sao diferentes entre si")
	var ap := _first_anim(inst)
	check(ap != null and ap.has_animation("ShapeKeyDemo"), "AnimationPlayer com 'ShapeKeyDemo'")
	inst.free()


func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _first_mesh(c)
		if r != null:
			return r
	return null


func _first_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _first_anim(c)
		if r != null:
			return r
	return null


func _test_fbx() -> void:
	var packed: PackedScene = load("res://models/suzanne.fbx")
	check(packed != null, "models/suzanne.fbx importado")
	var inst: Node = packed.instantiate()
	var mi := _first_mesh(inst)
	check(mi != null and mi.mesh.get_blend_shape_count() == 3, "FBX tambem traz as 3 shape keys")
	inst.free()


# ------------------------------------------------------------ timeline
func _test_timeline() -> void:
	var main = await new_main()
	check(main.mesh != null and main.anim != null, "controlador achou a malha e o AnimationPlayer")
	check(main.shape_names == NAMES, "controlador le os nomes das shape keys")
	check(main.anim_name == "ShapeKeyDemo" and main.anim.is_playing(), "animacao da timeline toca ao iniciar")
	check(main.anim.get_animation("ShapeKeyDemo").loop_mode == Animation.LOOP_LINEAR, "animacao em loop")
	var a: Animation = main.anim.get_animation("ShapeKeyDemo")
	check(near(a.length, 4.0, 0.1), "duracao %.2fs (timeline de 96 quadros a 24 fps)" % a.length)
	check(a.get_track_count() == 3, "3 trilhas (uma por shape key)")
	var paths := []
	for t in range(a.get_track_count()):
		paths.append(String(a.track_get_path(t)))
	var all_named := true
	for n in NAMES:
		var found := false
		for p in paths:
			if p.ends_with(n): found = true
		if not found: all_named = false
	check(all_named, "trilhas apontam para Inflar/Esticar/Torcer %s" % str(paths))
	main.anim.pause()
	# quadros-chave definidos no Blender: (quadro, [inflar, esticar, torcer-aprox])
	seek_frame(main, 1);  var w := weights(main)
	check(near(w[0], 0) and near(w[1], 0) and near(w[2], 0), "quadro 1: pesos 0,0,0")
	seek_frame(main, 24); w = weights(main)
	check(near(w[0], 1.0) and near(w[1], 0) and near(w[2], 0), "quadro 24: Inflar = 1 (%.2f)" % w[0])
	seek_frame(main, 48); w = weights(main)
	check(near(w[0], 0) and near(w[2], 0) and w[1] > 0.3 and w[1] < 1.0, "quadro 48: Inflar=0, Torcer=0, Esticar subindo (%.2f)" % w[1])
	seek_frame(main, 56); w = weights(main)
	check(near(w[1], 1.0) and near(w[0], 0), "quadro 56: Esticar = 1 (%.2f)" % w[1])
	seek_frame(main, 72); w = weights(main)
	check(near(w[2], 1.0) and near(w[0], 0), "quadro 72: Torcer = 1 (%.2f)" % w[2])
	seek_frame(main, 96); w = weights(main)
	check(near(w[0], 0) and near(w[1], 0) and near(w[2], 0), "quadro 96: tudo 0 (fecha o loop)")
	# subida suave do Inflar (quadros 1 -> 24)
	var prev := -1.0
	var mono := true
	for f in range(1, 25):
		seek_frame(main, f)
		var v: float = main.get_weight(0)
		if v < prev - 0.01: mono = false
		prev = v
	check(mono, "Inflar sobe de forma continua do quadro 1 ao 24")
	# valores sempre em [0,1]
	var inrange := true
	for f in range(1, 97):
		seek_frame(main, f)
		for v in weights(main):
			if v < -0.01 or v > 1.01: inrange = false
	check(inrange, "pesos da timeline sempre em [0,1]")
	# reproducao real + loop
	main.play_timeline()
	main.anim.seek(0.0, true)
	main.anim.advance(1.0)
	check(near(main.get_weight(0), 1.0, 0.05), "reproducao: apos 1s Inflar ~1 (%.2f)" % main.get_weight(0))
	main.anim.advance(3.5)
	check(main.anim.is_playing() and main.anim.current_animation_position < 4.0, "loop: passou do fim e continua tocando (pos %.2f)" % main.anim.current_animation_position)
	await free_main(main)


# ------------------------------------------------------------ manual (API)
func _test_manual() -> void:
	var main = await new_main()
	check(not main.manual, "inicia em modo TIMELINE")
	main.set_weight(1, 0.6)
	check(main.manual and not main.anim.is_playing(), "mexer num peso entra em MANUAL e pausa a timeline")
	check(near(main.get_weight(1), 0.6, 1e-4), "set_weight(1, 0.6) aplicado na malha")
	check(near(main.sliders[1].value, 0.6, 0.005) and main.value_labels[1].text == "0.60", "slider e rotulo refletem o peso")
	main.set_weight(0, 5.0)
	check(main.get_weight(0) == 1.0, "peso limitado a 1")
	main.set_weight(0, -2.0)
	check(main.get_weight(0) == 0.0, "peso limitado a 0")
	main.set_weight(2, 0.35)
	var before := weights(main)
	for i in range(10): await process_frame
	check(weights(main) == before, "em MANUAL a animacao nao sobrescreve os pesos")
	main.set_weight(0, 0.2); main.set_weight(1, 0.4); main.set_weight(2, 0.9)
	check(near(main.get_weight(0), 0.2, 1e-4) and near(main.get_weight(1), 0.4, 1e-4) and near(main.get_weight(2), 0.9, 1e-4), "3 shape keys independentes")
	main.reset_weights()
	check(weights(main) == [0.0, 0.0, 0.0] and main.manual, "reset_weights zera tudo (modo manual)")
	await free_main(main)


# ------------------------------------------------------------ teclado
func _test_keyboard() -> void:
	var main = await new_main()
	main.reset_weights()
	for i in range(3):
		main._unhandled_input(key(main.KEYS_UP[i]))
		var exp := []
		for j in range(3):
			exp.append(0.05 if j <= i else 0.0)
		var got := weights(main)
		var ok := true
		for j in range(3):
			if not near(got[j], exp[j], 1e-4): ok = false
		check(ok, "tecla %s: so o peso de %s sobe 0.05 (%s)" % [char(main.KEYS_UP[i]), NAMES[i], str(got)])
	for i in range(3):
		main._unhandled_input(key(main.KEYS_DOWN[i]))
		check(near(main.get_weight(i), 0.0, 1e-4), "tecla %s: peso de %s -0.05" % [char(main.KEYS_DOWN[i]), NAMES[i]])
	for n in range(30):
		main._unhandled_input(key(KEY_Q))
	check(main.get_weight(0) == 1.0, "30 toques em Q: limitado a 1")
	for n in range(30):
		main._unhandled_input(key(KEY_A))
	check(main.get_weight(0) == 0.0, "30 toques em A: limitado a 0")
	for n in range(10):
		main._unhandled_input(key(KEY_W))
	check(near(main.get_weight(1), 0.5, 1e-3) and near(main.sliders[1].value, 0.5, 0.006), "10 toques em W = 0.50 (slider acompanha)")
	var r := InputEventKey.new()
	r.keycode = KEY_Q; r.pressed = true; r.echo = true
	var w0: float = main.get_weight(0)
	main._unhandled_input(r)
	check(main.get_weight(0) == w0, "eventos 'echo' sao ignorados")
	main._unhandled_input(key(KEY_R))
	check(weights(main) == [0.0, 0.0, 0.0], "tecla R zera os pesos")
	await free_main(main)


# ------------------------------------------------------------ mouse
func _test_mouse() -> void:
	var main = await new_main()
	check(main.sliders.size() == 3 and main.play_button != null and main.reset_button != null, "UI: 3 sliders + botoes")
	var ranges_ok := true
	for s in main.sliders:
		if s.min_value != 0.0 or s.max_value != 1.0: ranges_ok = false
	check(ranges_ok, "sliders de 0 a 1")
	main.sliders[2].value = 0.75    # equivale a arrastar o slider com o mouse
	check(main.manual and near(main.get_weight(2), 0.75, 1e-4), "slider Torcer = 0.75 -> malha, modo MANUAL")
	main.sliders[0].value = 0.3
	main.sliders[1].value = 0.9
	check(near(main.get_weight(0), 0.3, 1e-4) and near(main.get_weight(1), 0.9, 1e-4) and near(main.get_weight(2), 0.75, 1e-4), "sliders independentes")
	main.reset_button.pressed.emit()
	check(weights(main) == [0.0, 0.0, 0.0] and near(main.sliders[2].value, 0.0, 1e-4), "botao 'Zerar pesos'")
	# arrastar com botao esquerdo gira o modelo
	var r0: float = main.model.rotation.y
	var mv := InputEventMouseMotion.new()
	mv.relative = Vector2(50, 0)
	mv.button_mask = MOUSE_BUTTON_MASK_LEFT
	main._unhandled_input(mv)
	check(not near(main.model.rotation.y, r0, 1e-4), "arrastar o mouse gira o modelo (%.2f rad)" % (main.model.rotation.y - r0))
	var r1: float = main.model.rotation.y
	mv = InputEventMouseMotion.new()
	mv.relative = Vector2(50, 0)
	main._unhandled_input(mv)
	check(near(main.model.rotation.y, r1, 1e-6), "mover o mouse sem botao nao gira")
	# slider real: simula clique/arraste do mouse na area do slider
	await process_frame
	var s: HSlider = main.sliders[0]
	var rect := s.get_global_rect()
	var pos := Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.5)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = pos
	press.global_position = pos
	root.push_input(press)
	var after: float = main.get_weight(0)
	var rel_ev := press.duplicate()
	rel_ev.pressed = false
	root.push_input(rel_ev)
	check(after > 0.2 and after < 0.8 and main.manual, "clique do mouse no meio do slider -> peso ~0.5 (%.2f)" % after)
	await free_main(main)


# ------------------------------------------------------------ modos
func _test_modes() -> void:
	var main = await new_main()
	main.anim.seek(1.0, true)
	for i in range(3): await process_frame
	var running_pos: float = main.anim.current_animation_position
	check(main.anim.is_playing() and not main.manual, "partida: timeline tocando")
	# sliders acompanham a animacao
	main.anim.pause()
	seek_frame(main, 24)
	main.play_timeline()
	main.anim.pause()
	seek_frame(main, 24)
	main.manual = false
	main._refresh_ui()
	check(near(main.sliders[0].value, 1.0, 0.04), "sliders acompanham a timeline (Inflar %.2f no quadro 24)" % main.sliders[0].value)
	check(main.status_label.text.contains("TIMELINE") and main.status_label.text.contains("quadro 24"), "HUD mostra TIMELINE e o quadro")
	# alternar com ESPACO
	main.play_timeline()
	main._unhandled_input(key(KEY_SPACE))
	check(main.manual and not main.anim.is_playing(), "ESPACO: timeline -> manual (pausa)")
	check(main.status_label.text.contains("MANUAL"), "HUD mostra MANUAL")
	var paused_pos: float = main.anim.current_animation_position
	main.set_weight(1, 0.5)
	main._unhandled_input(key(KEY_SPACE))
	check(not main.manual and main.anim.is_playing(), "ESPACO: manual -> timeline (retoma)")
	check(main.anim.current_animation_position >= paused_pos - 0.001, "retoma de onde parou (%.2f -> %.2f)" % [paused_pos, main.anim.current_animation_position])
	main.play_button.pressed.emit()
	check(main.manual, "botao alterna para manual")
	main.play_button.pressed.emit()
	check(not main.manual and main.anim.is_playing(), "botao volta para timeline")
	# apos manual, a timeline volta a controlar os pesos
	main.anim.seek(1.0, true)
	await process_frame
	check(near(main.get_weight(0), 1.0, 0.05), "timeline reassume o controle dos pesos")
	await free_main(main)


# ------------------------------------------------------------ frames reais
func _test_frames() -> void:
	var main = await new_main()
	var maxw := [0.0, 0.0, 0.0]
	main.anim.seek(0.0, true)
	for i in range(120):
		main.anim.advance(1.0 / 30.0)
		await process_frame
		for k in range(3):
			maxw[k] = maxf(maxw[k], main.get_weight(k))
	check(maxw[0] > 0.9 and maxw[1] > 0.9 and maxw[2] > 0.9, "4s de timeline: as 3 shape keys chegam a ~1 (%.2f %.2f %.2f)" % [maxw[0], maxw[1], maxw[2]])
	main.set_weight(0, 0.5)
	for i in range(60): await process_frame
	check(near(main.get_weight(0), 0.5, 1e-4), "60 frames renderizados em manual sem alterar pesos")
	await free_main(main)
