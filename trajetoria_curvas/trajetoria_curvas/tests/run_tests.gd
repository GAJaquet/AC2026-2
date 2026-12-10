extends SceneTree
## Bateria de testes. Rode com:
##   godot --headless --path . --script res://tests/run_tests.gd
## Sai com codigo 0 se tudo passar.

const Curves = preload("res://curves.gd")
const PathSampler = preload("res://path_sampler.gd")

var passed := 0
var failed := 0


func check(cond: bool, name: String) -> void:
	if cond:
		passed += 1
		print("  [OK]   ", name)
	else:
		failed += 1
		print("  [FALHA] ", name)


func near(a: Vector2, b: Vector2, eps := 1e-3) -> bool:
	return a.distance_to(b) <= eps


func _initialize() -> void:
	_run()


func _run() -> void:
	print("== Curvas ==")
	_test_curves()
	print("== PathSampler ==")
	_test_sampler()
	print("== Cena principal ==")
	await _test_scene()
	print("\nResultado: %d ok, %d falhas" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _pts() -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, 0), Vector2(100, 200), Vector2(200, 0), Vector2(300, 200), Vector2(400, 0)])


func _test_curves() -> void:
	var p := _pts()
	var n := p.size()
	# --- linear
	check(near(Curves.linear_point(p, 0.0), p[0]), "linear: t=0 -> primeiro ponto")
	check(near(Curves.linear_point(p, 1.0), p[n - 1]), "linear: t=1 -> ultimo ponto")
	var all_hit := true
	for i in range(n):
		if not near(Curves.linear_point(p, float(i) / float(n - 1)), p[i]):
			all_hit = false
	check(all_hit, "linear: passa por todos os pontos de controle")
	check(near(Curves.linear_point(p, 0.125), Vector2(50, 100)), "linear: ponto medio do 1o segmento = (50,100)")
	check(near(Curves.linear_point(p, -5.0), p[0]) and near(Curves.linear_point(p, 9.0), p[n - 1]), "linear: t fora de [0,1] e limitado")
	# --- cubica (B-spline)
	check(near(Curves.bspline_point(p, 0.0), p[0]), "cubica: t=0 -> primeiro ponto (clamped)")
	check(near(Curves.bspline_point(p, 1.0), p[n - 1]), "cubica: t=1 -> ultimo ponto (clamped)")
	for u in [0.0, 0.25, 0.5, 0.9, 1.0]:
		var w := Curves.bspline_weights(u)
		check(absf(w[0] + w[1] + w[2] + w[3] - 1.0) < 1e-9, "cubica: pesos somam 1 (u=%.2f)" % u)
	var seg := Curves.bspline_segment(Vector2(0, 0), Vector2(48, 0), Vector2(0, 48), Vector2(48, 48), 0.5)
	# pesos em u=0.5: 1/48, 23/48, 23/48, 1/48
	var expected := Vector2(0, 0) / 48.0 + Vector2(48, 0) * 23.0 / 48.0 + Vector2(0, 48) * 23.0 / 48.0 + Vector2(48, 48) / 48.0
	check(near(seg, expected, 1e-6), "cubica: valor conhecido do segmento em u=0.5")
	# invariancia afim: transladar pontos translada a curva
	var shift := Vector2(37, -11)
	var p2 := PackedVector2Array()
	for q in p:
		p2.append(q + shift)
	var affine_ok := true
	for k in range(21):
		var t := k / 20.0
		if not near(Curves.bspline_point(p, t) + shift, Curves.bspline_point(p2, t), 1e-3):
			affine_ok = false
	check(affine_ok, "cubica: invariante a translacao")
	# fecho convexo (bounding box dos pontos)
	var in_hull := true
	for k in range(101):
		var q := Curves.bspline_point(p, k / 100.0)
		if q.x < -1e-3 or q.x > 400.0 + 1e-3 or q.y < -1e-3 or q.y > 200.0 + 1e-3:
			in_hull = false
	check(in_hull, "cubica: curva fica dentro do fecho convexo dos pontos")
	# continuidade C0 (sem saltos) e C1 (tangente continua nos nos) da cubica; linear tem quina
	var eps := 1e-4
	var segs := Curves.segment_count(n, Curves.Type.CUBIC_BSPLINE)
	var c1_ok := true
	for k in range(1, segs):
		var tk := float(k) / float(segs)
		var left := (Curves.bspline_point(p, tk) - Curves.bspline_point(p, tk - eps)) / eps
		var right := (Curves.bspline_point(p, tk + eps) - Curves.bspline_point(p, tk)) / eps
		if left.distance_to(right) > 5.0: # unidades: px por unidade de t (escala ~ 1e3)
			c1_ok = false
	check(c1_ok, "cubica: tangente continua nos nos (C1/C2)")
	var lin_segs := Curves.segment_count(n, Curves.Type.LINEAR)
	var tk2 := 1.0 / float(lin_segs)
	var l2 := (Curves.linear_point(p, tk2) - Curves.linear_point(p, tk2 - eps)) / eps
	var r2 := (Curves.linear_point(p, tk2 + eps) - Curves.linear_point(p, tk2)) / eps
	check(l2.distance_to(r2) > 100.0, "linear: tem quina (tangente descontinua) no ponto de controle")
	# pontos colineares -> curva colinear
	var col := PackedVector2Array([Vector2(0, 0), Vector2(100, 100), Vector2(200, 200), Vector2(300, 300)])
	var col_ok := true
	for k in range(51):
		var q := Curves.bspline_point(col, k / 50.0)
		if absf(q.x - q.y) > 1e-6:
			col_ok = false
	check(col_ok, "cubica: pontos colineares geram curva colinear")
	# quantidade de segmentos / amostras
	check(Curves.segment_count(5, Curves.Type.LINEAR) == 4, "linear: 5 pontos -> 4 segmentos")
	check(Curves.segment_count(5, Curves.Type.CUBIC_BSPLINE) == 6, "cubica: 5 pontos -> 6 segmentos")
	check(Curves.sample(p, Curves.Type.LINEAR, 10).size() == 4 * 10 + 1, "sample linear: tamanho correto")
	check(Curves.sample(p, Curves.Type.CUBIC_BSPLINE, 10).size() == 6 * 10 + 1, "sample cubica: tamanho correto")
	# diferenca visual entre as duas curvas
	var lin := Curves.sample(p, Curves.Type.LINEAR, 20)
	var cub := Curves.sample(p, Curves.Type.CUBIC_BSPLINE, 20)
	check(not near(lin[lin.size() / 2], cub[cub.size() / 2], 1.0) or lin.size() != cub.size(), "linear e cubica geram trajetorias diferentes")
	# casos de borda
	check(Curves.point_at(PackedVector2Array(), Curves.Type.CUBIC_BSPLINE, 0.5) == Vector2.ZERO, "borda: 0 pontos nao quebra")
	check(Curves.point_at(PackedVector2Array([Vector2(5, 6)]), Curves.Type.LINEAR, 0.7) == Vector2(5, 6), "borda: 1 ponto retorna o proprio ponto")
	var two := PackedVector2Array([Vector2(0, 0), Vector2(100, 0)])
	check(near(Curves.bspline_point(two, 0.0), two[0]) and near(Curves.bspline_point(two, 1.0), two[1]), "borda: 2 pontos cubica vai de A a B")


func _test_sampler() -> void:
	var s = PathSampler.new()
	var line := PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(100, 100)])
	s.build(line)
	check(absf(s.length - 200.0) < 1e-6, "sampler: comprimento total = 200")
	check(near(s.position_at(0.0), Vector2(0, 0)), "sampler: d=0 no inicio")
	check(near(s.position_at(50.0), Vector2(50, 0)), "sampler: d=50 no meio do 1o trecho")
	check(near(s.position_at(150.0), Vector2(100, 50)), "sampler: d=150 no 2o trecho")
	check(near(s.position_at(999.0), Vector2(100, 100)), "sampler: d alem do fim e limitado")
	check(near(s.tangent_at(10.0), Vector2.RIGHT) and near(s.tangent_at(150.0), Vector2.DOWN), "sampler: tangentes corretas")
	# velocidade constante sobre a cubica
	var cub := Curves.sample(_pts(), Curves.Type.CUBIC_BSPLINE, 48)
	s.build(cub)
	var step: float = s.length / 200.0
	var worst_err := 0.0
	for k in range(200):
		var d: float = s.position_at(k * step).distance_to(s.position_at((k + 1) * step))
		worst_err = maxf(worst_err, absf(d - step) / step)
	check(worst_err < 0.02, "sampler: passos iguais em comprimento de arco na cubica (erro %.4f)" % worst_err)
	s.build(PackedVector2Array())
	check(s.position_at(3.0) == Vector2.ZERO and s.length == 0.0, "sampler: vazio nao quebra")
	s.build(PackedVector2Array([Vector2(1, 1), Vector2(1, 1), Vector2(5, 1)]))
	check(near(s.tangent_at(0.0), Vector2.RIGHT), "sampler: pontos duplicados nao geram tangente invalida")


func _dist_to_polyline(p: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in range(poly.size() - 1):
		var c := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[i + 1])
		best = minf(best, c.distance_to(p))
	return best


func _test_scene() -> void:
	var packed: PackedScene = load("res://main.tscn")
	check(packed != null, "cena: main.tscn carrega")
	var main = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var cps: PackedVector2Array = main.get_control_points()
	check(cps.size() == 6, "cena: 6 pontos de controle definidos no editor (Marker2D)")
	check(main.get_path_length() > 0.0, "cena: trajetoria gerada com comprimento > 0")
	check(main.get_node("Mouse").position.distance_to(cps[0]) < 40.0, "cena: ratinho comeca perto do 1o ponto")

	# modo linear
	main.set_mode(1)
	check(main.curve_type == Curves.Type.LINEAR and not main.show_both, "modo 1: somente linear")
	var lin_len: float = main.get_path_length()
	var expected_lin := 0.0
	for i in range(cps.size() - 1):
		expected_lin += cps[i].distance_to(cps[i + 1])
	check(absf(lin_len - expected_lin) < 0.5, "modo 1: comprimento = soma das distancias entre pontos (%.1f)" % lin_len)
	main.distance = 0.0
	main.direction = 1.0
	var on_curve := true
	for k in range(120):
		main.step(1.0 / 60.0)
		if _dist_to_polyline(main.get_node("Mouse").position, main.get_polyline(Curves.Type.LINEAR)) > 0.01:
			on_curve = false
	check(on_curve, "modo 1: ratinho permanece sobre a trajetoria linear")
	check(main.distance > 0.0, "modo 1: ratinho andou (dist=%.1f)" % main.distance)
	var expected_dist: float = main.speed * 2.0
	check(absf(main.distance - expected_dist) < 0.5, "modo 1: velocidade constante (%.1f px em 2s, esperado %.1f)" % [main.distance, expected_dist])

	# modo cubica
	main.set_mode(2)
	check(main.curve_type == Curves.Type.CUBIC_BSPLINE and not main.show_both, "modo 2: somente cubica")
	var cub_len: float = main.get_path_length()
	check(cub_len > 0.0 and absf(cub_len - lin_len) > 1.0, "modo 2: comprimento difere do linear (%.1f vs %.1f)" % [cub_len, lin_len])
	main.distance = 0.0
	main.direction = 1.0
	on_curve = true
	for k in range(120):
		main.step(1.0 / 60.0)
		if _dist_to_polyline(main.get_node("Mouse").position, main.get_polyline(Curves.Type.CUBIC_BSPLINE)) > 0.01:
			on_curve = false
	check(on_curve, "modo 2: ratinho permanece sobre a trajetoria cubica")

	# modo ambas
	main.set_mode(3)
	check(main.show_both, "modo 3: visualiza as duas curvas")

	# extremos: ping-pong
	main.set_mode(2)
	main.distance = main.get_path_length() - 1.0
	main.direction = 1.0
	main.step(0.5)
	check(main.direction == -1.0 and main.distance <= main.get_path_length(), "fim da trajetoria: ratinho inverte o sentido")
	main.distance = 1.0
	main.step(0.5)
	check(main.direction == 1.0 and main.distance >= 0.0, "inicio da trajetoria: ratinho inverte o sentido")

	# pausa
	main.paused = true
	var before: float = main.distance
	main.step(1.0)
	check(main.distance == before, "pausa: ratinho nao anda")
	main.paused = false

	# adicionar ponto em execucao
	var n_before: int = main.get_control_points().size()
	var len_before: float = main.get_path_length()
	main.add_control_point(Vector2(1100, 600))
	check(main.get_control_points().size() == n_before + 1, "adicionar ponto: 7 pontos")
	check(main.get_path_length() != len_before, "adicionar ponto: trajetoria recalculada")
	check(main.get_polyline(Curves.Type.CUBIC_BSPLINE).size() == Curves.segment_count(7, Curves.Type.CUBIC_BSPLINE) * 48 + 1, "adicionar ponto: polilinha cubica com tamanho esperado")

	# adicionar ponto via evento de mouse (clique no vazio)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(600, 600)
	main._unhandled_input(ev)
	ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = false
	main._unhandled_input(ev)
	check(main.get_control_points().size() == 8, "clique esquerdo no vazio adiciona ponto")

	# arrastar ponto
	ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = cps[2] + Vector2(3, 3)
	main._unhandled_input(ev)
	var mv := InputEventMouseMotion.new()
	mv.position = Vector2(500, 300)
	main._unhandled_input(mv)
	ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = false
	main._unhandled_input(ev)
	check(main.get_control_points()[2] == Vector2(500, 300) and main.get_control_points().size() == 8, "arrastar move o ponto sem criar outro")

	# remover ponto
	ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	ev.position = Vector2(600, 600)
	main._unhandled_input(ev)
	check(main.get_control_points().size() == 7, "clique direito remove ponto")

	# nao deixa ficar com menos de 2 pontos
	while main.get_control_points().size() > 2:
		main.remove_control_point(0)
	check(main.get_control_points().size() == 2, "remocao para em 2 pontos")
	check(not main.remove_control_point(0), "remover com 2 pontos e recusado")
	main.set_mode(2)
	for k in range(30):
		main.step(1.0 / 60.0)
	check(main.get_path_length() > 0.0, "2 pontos: trajetoria ainda funciona")

	# teclas
	var key := InputEventKey.new()
	key.keycode = KEY_1
	key.pressed = true
	main._unhandled_input(key)
	check(main.curve_type == Curves.Type.LINEAR, "tecla 1 seleciona linear")
	key = InputEventKey.new()
	key.keycode = KEY_2
	key.pressed = true
	main._unhandled_input(key)
	check(main.curve_type == Curves.Type.CUBIC_BSPLINE, "tecla 2 seleciona cubica")
	key = InputEventKey.new()
	key.keycode = KEY_3
	key.pressed = true
	main._unhandled_input(key)
	check(main.show_both, "tecla 3 mostra as duas")
	key = InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	main._unhandled_input(key)
	check(main.paused, "tecla ESPACO pausa")

	# desenho/HUD sem erros e alguns frames reais
	main.paused = false
	for i in range(10):
		await process_frame
	check(main.hud_label.text.contains("Ratinho segue"), "HUD atualizado")
	main.queue_free()
	await process_frame
