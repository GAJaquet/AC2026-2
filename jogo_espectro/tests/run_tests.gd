extends SceneTree
## godot --headless --path . --script res://tests/run_tests.gd   (saida 0 = tudo certo)

const Easing = preload("res://easing.gd")
const Trajectory = preload("res://trajectory.gd")
const Analyzer = preload("res://spectrum_analyzer.gd")
const Mapping = preload("res://mapping.gd")
const Game = preload("res://game.gd")

var passed := 0
var failed := 0
var _made: Array = []


func check(cond: bool, name: String) -> void:
	if cond:
		passed += 1
		print("  [OK]   ", name)
	else:
		failed += 1
		print("  [FALHA] ", name)


func _initialize() -> void:
	_run()


func _run() -> void:
	print("== Easing ==");        _test_easing()
	print("== Trajetorias ==");   _test_trajectory()
	print("== Analisador de espectro =="); _test_analyzer()
	print("== Mapeamento =="); _test_mapping()
	print("== Jogo: espectro -> animacao =="); _test_game_mapping()
	print("== Jogo: regras e efeitos =="); _test_game_rules()
	print("== Simulacao longa =="); _test_long_run()
	print("== Cena + audio real =="); await _test_scene()
	for n in _made:
		if is_instance_valid(n):
			n.free()
	print("\nResultado: %d ok, %d falhas" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------ helpers
func bands_of(values: Array):
	var a = Analyzer.new()
	a.force(values)
	return a


func flat(v: float) -> Array:
	return [v, v, v, v, v, v, v, v]


func only(band: int, v: float, rest := 0.0) -> Array:
	var a := flat(rest)
	a[band] = v
	return a


func make_game(an):
	var g = Game.new()
	_made.append(g)
	g.rng.seed = 99
	g.an = an
	return g


func run(g, an, seconds: float, dt := 1.0 / 60.0) -> void:
	for i in range(int(round(seconds / dt))):
		g.step(dt, an)


# ------------------------------------------------------------ easing
func _test_easing() -> void:
	var ok_ends := true
	for t in range(Easing.NAMES.size()):
		if absf(Easing.apply(t, 0.0)) > 1e-6 or absf(Easing.apply(t, 1.0) - 1.0) > 1e-6:
			ok_ends = false
	check(ok_ends, "todos os %d easings: f(0)=0 e f(1)=1" % Easing.NAMES.size())
	var mono := true
	for t in [Easing.Type.LINEAR, Easing.Type.IN_QUAD, Easing.Type.OUT_QUAD, Easing.Type.IN_CUBIC, Easing.Type.IN_OUT_SINE]:
		var prev := -1.0
		for k in range(101):
			var v := Easing.apply(t, k / 100.0)
			if v < prev - 1e-9: mono = false
			prev = v
	check(mono, "easings simples sao monotonicos")
	check(Easing.apply(Easing.Type.IN_QUAD, 0.5) == 0.25 and Easing.apply(Easing.Type.OUT_QUAD, 0.5) == 0.75, "in-quad(0.5)=0.25, out-quad(0.5)=0.75")
	check(absf(Easing.apply(Easing.Type.IN_OUT_SINE, 0.5) - 0.5) < 1e-6, "in-out-sine(0.5)=0.5")
	var over := 0.0
	for k in range(101):
		over = maxf(over, Easing.apply(Easing.Type.OUT_BACK, k / 100.0))
	check(over > 1.05, "out-back ultrapassa 1 (overshoot %.3f)" % over)
	var inb := true
	for k in range(101):
		var v := Easing.apply(Easing.Type.OUT_BOUNCE, k / 100.0)
		if v < -1e-9 or v > 1.0 + 1e-9: inb = false
	check(inb, "out-bounce fica em [0,1]")
	check(Easing.apply(Easing.Type.LINEAR, -3.0) == 0.0 and Easing.apply(Easing.Type.LINEAR, 7.0) == 1.0, "entrada fora de [0,1] e limitada")
	var el_osc := false
	for k in range(1, 100):
		if Easing.apply(Easing.Type.OUT_ELASTIC, k / 100.0) > 1.0: el_osc = true
	check(el_osc, "out-elastic oscila acima de 1")


# ------------------------------------------------------------ trajetorias
func _test_trajectory() -> void:
	var a := Vector2(100, 0)
	var b := Vector2(100, 600)
	for t in range(3):
		var s := Trajectory.point(t, a, b, 0.0, 50.0)
		var e := Trajectory.point(t, a, b, 1.0, 50.0)
		check(s.distance_to(a) < 1e-3 and e.distance_to(b) < 1e-3, "%s: comeca no inicio e termina no alvo" % Trajectory.NAMES[t])
	var ok := true
	var crossed := false
	for k in range(201):
		var u := k / 200.0
		var p := Trajectory.point(Trajectory.Type.STRAIGHT, a, b, u, 50.0)
		if absf(p.x - 100.0) > 1e-4: ok = false
	check(ok, "reta: sem desvio lateral")
	var maxdev := 0.0
	var sgn := 0
	for k in range(201):
		var dx := Trajectory.point(Trajectory.Type.SINE, a, b, k / 200.0, 50.0).x - 100.0
		maxdev = maxf(maxdev, absf(dx))
		if signf(dx) != 0.0 and sgn != 0 and signf(dx) != sgn: crossed = true
		if signf(dx) != 0.0: sgn = int(signf(dx))
	check(absf(maxdev - 50.0) < 0.5 and crossed, "senoide: amplitude 50 e cruza o eixo (max %.1f)" % maxdev)
	maxdev = 0.0
	for k in range(301):
		maxdev = maxf(maxdev, absf(Trajectory.point(Trajectory.Type.ZIGZAG, a, b, k / 300.0, 45.0).x - 100.0))
	check(absf(maxdev - 45.0) < 0.5, "zigue-zague: amplitude 45 (max %.1f)" % maxdev)
	check(Trajectory.point(Trajectory.Type.SINE, a, b, 0.4, 0.0).distance_to(a.lerp(b, 0.4)) < 1e-4, "amplitude 0 vira reta")


# ------------------------------------------------------------ analisador
func _test_analyzer() -> void:
	check(Analyzer.EDGES.size() == Analyzer.BANDS + 1 and Analyzer.NAMES.size() == Analyzer.BANDS and Analyzer.TILT_DB.size() == Analyzer.BANDS, "8 bandas com bordas/nomes/tilt coerentes")
	var sorted := true
	for i in range(Analyzer.BANDS):
		if Analyzer.EDGES[i] >= Analyzer.EDGES[i + 1]: sorted = false
	check(sorted, "bordas de frequencia crescentes")
	check(Analyzer.normalize_magnitude(0.0, 0) == 0.0 and Analyzer.normalize_magnitude(10.0, 0) == 1.0, "normalizacao: silencio=0, forte=1")
	var m_lo := Analyzer.normalize_magnitude(0.01, 3)
	var m_hi := Analyzer.normalize_magnitude(0.1, 3)
	check(m_hi > m_lo and m_lo > 0.0 and m_hi < 1.0, "normalizacao monotonica em dB (%.2f < %.2f)" % [m_lo, m_hi])
	check(Analyzer.normalize_magnitude(0.001, 7) > Analyzer.normalize_magnitude(0.001, 0), "tilt: agudos recebem ganho extra")
	# suavizacao
	var an = Analyzer.new()
	var loud := PackedFloat32Array([1, 1, 1, 1, 1, 1, 1, 1])
	var zero := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
	an.feed(loud, 1.0 / 60.0)
	var after_one: float = an.bands[3]
	check(after_one > 0.4 and after_one < 1.0, "attack: sobe rapido mas nao instantaneo (%.2f)" % after_one)
	for i in range(30): an.feed(loud, 1.0 / 60.0)
	check(an.bands[3] > 0.99 and an.level > 0.99, "bandas convergem para a entrada")
	an.feed(zero, 1.0 / 60.0)
	check(an.bands[3] > 0.7, "release: cai devagar (%.2f)" % an.bands[3])
	for i in range(120): an.feed(zero, 1.0 / 60.0)
	check(an.bands[3] < 0.01 and an.level < 0.01, "release: chega a zero")
	# centroide
	an.force(only(0, 1.0)); check(an.centroid == 0.0, "centroide = 0 so com grave")
	an.force(only(7, 1.0)); check(absf(an.centroid - 1.0) < 1e-6, "centroide = 1 so com agudo")
	an.force(flat(0.0)); check(an.centroid == 0.0 and an.level == 0.0, "silencio: centroide e nivel 0")
	# batidas
	an = Analyzer.new()
	var beats := 0
	for i in range(600):
		an.feed(Analyzer.synthetic_raw(i / 60.0), 1.0 / 60.0)
		if an.beat: beats += 1
	check(beats >= 17 and beats <= 22, "musica sintetica 120BPM: ~20 batidas em 10s (%d)" % beats)
	an = Analyzer.new()
	beats = 0
	for i in range(300):
		an.feed(PackedFloat32Array([0.3, 0.3, 0.2, 0.2, 0.1, 0.1, 0.1, 0.1]), 1.0 / 60.0)
		if an.beat: beats += 1
	check(beats <= 1, "energia constante nao gera batidas (%d)" % beats)
	an = Analyzer.new()
	beats = 0
	var gap_ok := true
	var last_t := -1.0
	for i in range(600):
		var v := 0.9 if i % 6 == 0 else 0.05   # picos a cada 0.1s (mais rapido que o intervalo minimo)
		an.feed(PackedFloat32Array([v, v, 0, 0, 0, 0, 0, 0]), 1.0 / 60.0)
		if an.beat:
			beats += 1
			if last_t >= 0.0 and an.time - last_t < 0.19: gap_ok = false
			last_t = an.time
	check(gap_ok and beats > 0, "intervalo minimo de 0.2s entre batidas")
	an = Analyzer.new()
	for i in range(120): an.feed(PackedFloat32Array([0.05, 0.05, 0, 0, 0, 0, 0, 0]), 1.0 / 60.0)
	var strength_weak := 0.0
	an.feed(PackedFloat32Array([0.4, 0.4, 0, 0, 0, 0, 0, 0]), 1.0 / 60.0)
	strength_weak = an.beat_strength
	an = Analyzer.new()
	for i in range(120): an.feed(PackedFloat32Array([0.05, 0.05, 0, 0, 0, 0, 0, 0]), 1.0 / 60.0)
	an.feed(PackedFloat32Array([1.0, 1.0, 0, 0, 0, 0, 0, 0]), 1.0 / 60.0)
	check(an.beat and an.beat_strength > strength_weak, "forca da batida cresce com o pico (%.2f > %.2f)" % [an.beat_strength, strength_weak])
	var syn := Analyzer.synthetic_raw(0.0)
	var syn_ok := syn.size() == 8
	for i in range(50):
		for v in Analyzer.synthetic_raw(i * 0.137):
			if v < 0.0 or v > 1.0: syn_ok = false
	check(syn_ok, "espectro sintetico: 8 valores em [0,1]")


# ------------------------------------------------------------ mapeamento (funcoes puras)
func _test_mapping() -> void:
	check(Mapping.dominant_band(PackedFloat32Array([0.1, 0.9, 0.2, 0, 0, 0, 0, 0])) == 1, "banda dominante = maior energia")
	check(Mapping.dominant_band(PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])) == 0, "silencio: banda dominante = 0")
	var kinds := [Mapping.kind_for_band(0), Mapping.kind_for_band(1), Mapping.kind_for_band(2), Mapping.kind_for_band(4), Mapping.kind_for_band(5), Mapping.kind_for_band(7)]
	check(kinds == [Mapping.Kind.BRUTE, Mapping.Kind.BRUTE, Mapping.Kind.WAVE, Mapping.Kind.WAVE, Mapping.Kind.DART, Mapping.Kind.DART], "bandas 0-1 BRUTO, 2-4 ONDA, 5-7 DARDO")
	var br := Mapping.kind_params(Mapping.Kind.BRUTE)
	var wv := Mapping.kind_params(Mapping.Kind.WAVE)
	var dt := Mapping.kind_params(Mapping.Kind.DART)
	check(br["size"] > wv["size"] and wv["size"] > dt["size"] and br["hp"] > dt["hp"] and br["duration"] > dt["duration"], "bruto: maior, mais forte e mais lento que o dardo")
	check(br["easing"] != wv["easing"] and wv["easing"] != dt["easing"] and br["traj"] != wv["traj"] and wv["traj"] != dt["traj"], "cada tipo usa easing e trajetoria diferentes")
	check(Mapping.time_scale(0.0) == 1.0 and Mapping.time_scale(1.0) == 2.5, "velocidade: x1 .. x2.5")
	check(Mapping.scale_factor(0.0) == 1.0 and absf(Mapping.scale_factor(1.0) - 1.8) < 1e-6, "tamanho: x1 .. x1.8")
	check(Mapping.alpha_for(0.0) == 0.4 and Mapping.alpha_for(1.0) == 1.0, "transparencia: 0.4 .. 1")
	check(Mapping.color_for(2, 1.0).v > Mapping.color_for(2, 0.0).v, "brilho da cor cresce com a energia")
	check(Mapping.hue_for_band(0) == 0.0 and Mapping.hue_for_band(7) > Mapping.hue_for_band(3) and Mapping.hue_for_band(3) > Mapping.hue_for_band(1), "matiz: grave vermelho -> agudo violeta")
	check(Mapping.trail_length(0.0) == 4 and Mapping.trail_length(1.0) == 24, "rastro: 4 .. 24 pontos")
	check(Mapping.sparkle_rate(0.0) == 0.0 and Mapping.sparkle_rate(1.0) == 80.0, "fagulhas: 0 .. 80/s")
	check(Mapping.explosion_count(0.0) == 12 and Mapping.explosion_count(1.0) == 52 and Mapping.explosion_speed(1.0) > Mapping.explosion_speed(0.0), "explosao: 12..52 particulas, mais rapidas com mais energia")
	check(Mapping.spawn_interval(0.0) == 1.2 and absf(Mapping.spawn_interval(1.0) - 0.3) < 1e-6 and Mapping.spawn_interval(0.2) < Mapping.spawn_interval(0.1), "intervalo de spawn: 1.2s -> 0.3s conforme o nivel")
	check(Mapping.beat_spawn_count(0.0) == 1 and Mapping.beat_spawn_count(1.0) == 3, "batida: spawna 1..3 inimigos")
	check(Mapping.wave_amp(70.0, 1.0) == 140.0 and Mapping.wave_amp(70.0, 0.0) == 70.0, "amplitude da onda: x1 .. x2 com os medios")
	check(Mapping.shake_amount(1.0) > Mapping.shake_amount(0.2) and Mapping.ring_width(1.0) > Mapping.ring_width(0.0), "tremor e anel crescem com grave/forca da batida")
	check(Mapping.background(1.0, 0.0).r > Mapping.background(0.0, 0.0).r, "fundo fica mais vermelho com o grave")
	var an = bands_of([0.9, 0.8, 0.5, 0.4, 0.3, 0.2, 0.2, 0.1])
	var rep := Mapping.report(an)
	check(rep.contains("GRAVE") and rep.contains("MEDIOS") and rep.contains("AGUDOS") and rep.contains("NIVEL"), "relatorio ao vivo cita grave/medios/agudos/nivel")


# ------------------------------------------------------------ jogo: espectro -> animacao
func _test_game_mapping() -> void:
	# tipo do inimigo vem da banda dominante
	var expected := {1: Mapping.Kind.BRUTE, 3: Mapping.Kind.WAVE, 6: Mapping.Kind.DART}
	for band in expected:
		var an = bands_of(only(band, 0.9, 0.1))
		var g = make_game(an)
		var e = g.spawn_enemy()
		check(e.kind == expected[band] and e.band == band, "banda dominante %d gera %s" % [band, Mapping.KIND_NAMES[e.kind]])
	# velocidade: mesma situacao, energia diferente da banda do inimigo
	var prog := []
	for en in [0.0, 1.0]:
		var an = bands_of(only(3, en))
		var g = make_game(an)
		g._spawn_timer = 999.0
		var e = g.spawn_enemy()
		e.band = 3
		run(g, an, 1.0)
		prog.append(e.p if is_instance_valid(e) else 1.0)
	check(prog[1] > prog[0] * 2.0, "velocidade: energia 1 avanca %.2fx mais rapido que energia 0" % (prog[1] / prog[0]))
	# tamanho / alpha / cor
	var sizes := []
	var alphas := []
	var vals := []
	for en in [0.0, 1.0]:
		var an = bands_of(only(3, en))
		var g = make_game(an)
		g._spawn_timer = 999.0
		var e = g.spawn_enemy()
		e.band = 3; e.base_size = 18.0
		run(g, an, 0.2)
		sizes.append(e.size); alphas.append(e.color.a); vals.append(e.color.v)
	check(sizes[1] > sizes[0] * 1.7, "tamanho pulsa com a energia (%.1f -> %.1f)" % [sizes[0], sizes[1]])
	check(alphas[0] < 0.45 and alphas[1] > 0.95, "transparencia segue a energia (%.2f -> %.2f)" % [alphas[0], alphas[1]])
	check(vals[1] > vals[0], "brilho da cor segue a energia")
	# banda do inimigo e independente das outras
	var an2 = bands_of(only(3, 0.0, 0.0))
	an2.bands[0] = 1.0
	var g2 = make_game(an2)
	g2._spawn_timer = 999.0
	var e2 = g2.spawn_enemy()
	e2.band = 3
	run(g2, an2, 0.2)
	check(absf(e2.size - e2.base_size) < 0.01, "inimigo ignora energia de outras bandas (tamanho base)")
	# rastro cresce com agudos
	var trails := []
	for hi in [0.0, 1.0]:
		var a = bands_of([0, 0, 0, 0.5, 0, hi, hi, hi])
		a.bands[3] = 0.5
		a.bands[5] = hi; a.bands[6] = hi; a.bands[7] = hi
		var g = make_game(a)
		g._spawn_timer = 999.0
		var e = g.spawn_enemy()
		e.band = 3
		run(g, a, 1.0)
		trails.append(e.trail.size())
	check(trails[0] == 4 and trails[1] == 24, "rastro: %d pontos sem agudos, %d com agudos" % [trails[0], trails[1]])
	# amplitude da trajetoria cresce com medios (onda)
	var devs := []
	for mid in [0.0, 1.0]:
		var a = bands_of([0, 0, mid, mid, mid, 0, 0, 0])
		a.bands[3] = mid
		var g = make_game(a)
		g._spawn_timer = 999.0
		g.player_pos = Vector2(576, 560)
		var e = g.spawn_enemy()
		e.band = 3; e.kind = Mapping.Kind.WAVE
		e.traj = Trajectory.Type.SINE; e.base_amp = 70.0
		e.start = Vector2(500, -30); e.target = Vector2(500, 680)
		var dev := 0.0
		for i in range(150):
			g.step(1.0 / 60.0, a)
			if is_instance_valid(e) and g.enemies.has(e):
				dev = maxf(dev, absf(e.pos.x - 500.0))
		devs.append(dev)
	check(devs[1] > devs[0] * 1.6, "amplitude da onda cresce com os medios (%.0f -> %.0f px)" % [devs[0], devs[1]])
	# explosao: mais energia, mais particulas e mais rapidas
	var counts := []
	var speeds := []
	for en in [0.0, 1.0]:
		var a = bands_of(only(1, en))
		var g = make_game(a)
		g.explode(Vector2(100, 100), 1)
		counts.append(g.particles.size())
		var mx := 0.0
		for p in g.particles: mx = maxf(mx, p["vel"].length())
		speeds.append(mx)
	check(counts[0] == 12 and counts[1] == 52 and speeds[1] > speeds[0] * 1.8, "explosao: %d -> %d particulas, vel max %.0f -> %.0f" % [counts[0], counts[1], speeds[0], speeds[1]])
	# fagulhas: so com agudos
	var spark := []
	for hi in [0.0, 1.0]:
		var a = bands_of([0, 0, 0, 0, 0, hi, hi, hi])
		var g = make_game(a)
		g._spawn_timer = 999.0
		g.auto_fire = false
		run(g, a, 1.0)
		spark.append(g.particles.size())
	check(spark[0] == 0 and spark[1] > 50, "fagulhas ambiente: %d sem agudos, %d com agudos" % [spark[0], spark[1]])
	# batida: spawn + anel + tremor
	var a3 = Analyzer.new()
	for i in range(60): a3.feed(PackedFloat32Array([0.05, 0.05, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1]), 1.0 / 60.0)
	var g3 = make_game(a3)
	g3._spawn_timer = 999.0
	g3.auto_fire = false
	a3.feed(PackedFloat32Array([1.0, 1.0, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1]), 1.0 / 60.0)
	check(a3.beat, "pre-condicao: batida detectada")
	g3.step(1.0 / 60.0, a3)
	check(g3.enemies.size() >= 1 and g3.rings.size() == 1 and g3._shake > 0.0, "batida: spawna inimigo(s), cria anel de choque e tremor (%d inimigos)" % g3.enemies.size())
	check(g3.enemies[0].kind == Mapping.Kind.BRUTE, "batida de grave gera inimigo BRUTO")
	# nivel alto gera mais inimigos que silencio
	var spawned := []
	for lv in [0.0, 0.5]:
		var a = bands_of(flat(lv))
		var g = make_game(a)
		g.auto_fire = false
		var n := 0
		for i in range(600):
			var before: int = g.enemies.size()
			g.step(1.0 / 60.0, a)
			n += maxi(0, g.enemies.size() - before)
		spawned.append(n)
	check(spawned[1] > spawned[0] * 2, "musica alta gera mais inimigos que silencio (%d vs %d em 10s)" % [spawned[1], spawned[0]])
	# easing realmente usado: BRUTO (in-cubic) e lento no comeco, rapido no fim
	var an4 = bands_of(only(1, 0.0))
	var g4 = make_game(an4)
	g4._spawn_timer = 999.0
	g4.auto_fire = false
	var eb = g4.spawn_enemy()
	run(g4, an4, 0.5)
	var d_early: float = eb.pos.y - eb.start.y
	run(g4, an4, 3.0)
	check(eb.p > 0.5 and d_early < 0.05 * (eb.target.y - eb.start.y), "easing in-cubic do BRUTO: lento no inicio (%.0f px em 0.5s)" % d_early)


# ------------------------------------------------------------ jogo: regras
func _test_game_rules() -> void:
	var an = bands_of(flat(0.3))
	var g = make_game(an)
	g._spawn_timer = 999.0
	# tiro mata inimigo e pontua
	var e = g.spawn_enemy()
	e.hp = 1; e.pos = Vector2(300, 300); e.p = 0.3
	e.start = Vector2(300, 300); e.target = Vector2(300, 300)
	g.player_pos = Vector2(300, 540); g.player_target = g.player_pos
	var before: int = g.score
	for i in range(80):
		g.step(1.0 / 60.0, an)
		if not g.enemies.has(e): break
	check(not g.enemies.has(e) and g.score > before, "tiro destroi inimigo e soma pontos")
	check(g.particles.size() > 0, "explosao gera particulas")
	# colisao com jogador
	g = make_game(an); g._spawn_timer = 999.0; g.auto_fire = false
	e = g.spawn_enemy()
	e.start = g.player_pos; e.target = g.player_pos; e.pos = g.player_pos
	g.step(1.0 / 60.0, an)
	check(g.lives == 4 and not g.enemies.has(e), "inimigo que toca a nave tira 1 vida")
	for i in range(4):
		var x = g.spawn_enemy()
		x.start = g.player_pos; x.target = g.player_pos; x.pos = g.player_pos
		g.step(1.0 / 60.0, an)
	check(g.lives == 0 and g.game_over, "0 vidas = game over")
	var n_enemies: int = g.enemies.size()
	g.step(1.0 / 60.0, an)
	check(g.enemies.size() == n_enemies, "game over congela a logica de jogo")
	g.restart()
	check(g.lives == 5 and g.score == 0 and not g.game_over and g.enemies.is_empty(), "restart reinicia o jogo")
	# inimigos somem ao chegar no fim da trajetoria
	g = make_game(an); g._spawn_timer = 999.0; g.auto_fire = false
	g.player_target = Vector2(1100, 330); g.player_pos = g.player_target
	e = g.spawn_enemy()
	e.start = Vector2(50, -30); e.target = Vector2(50, 680)
	run(g, an, 10.0)
	check(not g.enemies.has(e), "inimigo que completa a trajetoria e removido")
	# limites
	g = make_game(an)
	g.auto_fire = false
	for i in range(100): g.spawn_enemy()
	check(g.enemies.size() == Game.MAX_ENEMIES, "limite de inimigos (%d)" % Game.MAX_ENEMIES)
	for i in range(100): g.explode(Vector2(0, 0), 1)
	check(g.particles.size() <= Game.MAX_PARTICLES, "limite de particulas (%d)" % Game.MAX_PARTICLES)
	# jogador limitado a tela
	g = make_game(an)
	g.player_target = Vector2(-500, 9999)
	run(g, an, 1.0)
	check(g.player_pos.x >= 20.0 and g.player_pos.y <= Game.SIZE.y and g.player_pos.y >= 330.0, "nave fica dentro da tela")
	# efeitos expiram
	g = make_game(an); g._spawn_timer = 999.0; g.auto_fire = false
	g.explode(Vector2(100, 100), 1)
	g.rings.append({"r": 10.0, "max_r": 100.0, "speed": 500.0, "width": 2.0, "color": Color.WHITE})
	run(g, bands_of(flat(0.0)), 2.5)
	check(g.particles.is_empty() and g.rings.is_empty(), "particulas e aneis expiram (morte dos efeitos)")


# ------------------------------------------------------------ simulacao longa
func _test_long_run() -> void:
	var an = Analyzer.new()
	var g = make_game(an)
	var ok := true
	var max_en := 0
	var max_pa := 0
	var beats := 0
	for i in range(60 * 60):   # 60 s
		an.feed(Analyzer.synthetic_raw(i / 60.0), 1.0 / 60.0)
		if an.beat: beats += 1
		g.player_target = Vector2(576 + 300.0 * sin(i * 0.02), 500)
		if g.game_over: g.restart()
		g.step(1.0 / 60.0, an)
		max_en = maxi(max_en, g.enemies.size())
		max_pa = maxi(max_pa, g.particles.size())
		for e in g.enemies:
			if not (is_finite(e.pos.x) and is_finite(e.pos.y) and is_finite(e.size) and is_finite(e.color.a)): ok = false
		if not (is_finite(g.position.x) and is_finite(g.position.y)): ok = false
	check(ok, "60s de jogo com espectro sintetico: nenhum valor invalido")
	check(max_en <= Game.MAX_ENEMIES and max_pa <= Game.MAX_PARTICLES, "contagens limitadas (max %d inimigos, %d particulas)" % [max_en, max_pa])
	check(beats > 100, "60s: %d batidas detectadas" % beats)
	# varredura de espectros aleatorios
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	an = Analyzer.new()
	g = make_game(an)
	ok = true
	for i in range(1800):
		var v := PackedFloat32Array()
		for k in range(8): v.append(rng.randf())
		an.feed(v, 1.0 / 60.0)
		if g.game_over: g.restart()
		g.step(1.0 / 60.0, an)
		if not is_finite(g.position.x): ok = false
	check(ok, "30s de espectro aleatorio sem erro")


# ------------------------------------------------------------ cena com audio real
func _key(code: int) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	return k


func _test_scene() -> void:
	var packed: PackedScene = load("res://main.tscn")
	check(packed != null, "main.tscn carrega")
	var main = packed.instantiate()
	root.add_child(main)
	await process_frame
	check(ResourceLoader.exists("res://music/demo.wav"), "music/demo.wav existe")
	check(main.player.stream != null and main.player.playing, "musica carregada e tocando")
	check(main._inst != null, "analisador de espectro do Godot disponivel no barramento Music")
	var max_bass := 0.0
	var max_mid := 0.0
	var beats := 0
	var drawn := 0
	for i in range(150):
		await process_frame
		max_bass = maxf(max_bass, Mapping.bass_energy(main.analyzer.bands))
		max_mid = maxf(max_mid, Mapping.mid_energy(main.analyzer.bands))
	beats = main.analyzer.beat_count
	check(max_bass > 0.3, "espectro REAL: grave detectado (max %.2f)" % max_bass)
	check(beats >= 1, "espectro REAL: batidas detectadas (%d)" % beats)
	check(main.game.enemies.size() > 0 or main.game.score > 0 or main.game.lives < 5, "jogo reage a musica real (inimigos aparecem)")
	check(main.hud.text.contains("REAL") and main.hud.text.contains("GRAVE"), "HUD mostra espectro real e o mapeamento")
	# trecho final da musica: melodia + chimbal -> medios e agudos tambem respondem
	main.player.seek(15.0)
	var max_high := 0.0
	var max_mid2 := 0.0
	var kinds := {}
	for i in range(200):
		await process_frame
		max_high = maxf(max_high, Mapping.high_energy(main.analyzer.bands))
		max_mid2 = maxf(max_mid2, Mapping.mid_energy(main.analyzer.bands))
		for e in main.game.enemies: kinds[e.kind] = true
	check(max_mid2 > 0.3 and max_high > 0.2, "espectro REAL aos 15s: medios %.2f e agudos %.2f respondem" % [max_mid2, max_high])
	check(kinds.size() >= 2, "musica real gera mais de um tipo de inimigo (%d tipos)" % kinds.size())
	main._unhandled_input(_key(KEY_S))
	check(main.use_synthetic, "tecla S alterna para espectro sintetico")
	for i in range(30): await process_frame
	check(main.hud.text.contains("SINTETICO"), "HUD mostra SINTETICO")
	main._unhandled_input(_key(KEY_S))
	main._unhandled_input(_key(KEY_F1))
	main.update_hud()
	check(not main.show_report and main.hud.text.contains("F1"), "F1 esconde o painel de mapeamento")
	main._unhandled_input(_key(KEY_F1))
	var mv := InputEventMouseMotion.new()
	mv.position = Vector2(700, 500)
	main._unhandled_input(mv)
	check(main.game.player_target == Vector2(700, 500), "mouse move a nave")
	main.game.lives = 1
	main.game.game_over = true
	main._unhandled_input(_key(KEY_R))
	check(main.game.lives == 5 and not main.game.game_over, "tecla R reinicia")
	for i in range(60): await process_frame
	check(main.game.lives > 0 and is_finite(main.game.position.x), "60 frames renderizados sem erro")
	main.queue_free()
	await process_frame
