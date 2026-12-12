extends SceneTree
## godot --headless --path . --script res://tests/run_tests.gd   (codigo de saida 0 = tudo certo)

const Particle = preload("res://particle.gd")
const Emitters = preload("res://emitters.gd")
const Behaviors = preload("res://behaviors.gd")
const Deaths = preload("res://deaths.gd")
const PS = preload("res://particle_system.gd")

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
	print("== Nascimento ==");  _test_birth()
	print("== Emissores ==");   _test_emitters()
	print("== Evolucao ==");    _test_behaviors()
	print("== Atributos (variacoes) =="); _test_attributes()
	print("== Morte ==");       _test_death()
	print("== Matriz de combinacoes =="); _test_matrix()
	print("== Cena / interface =="); await _test_scene()
	for n in _made:
		if is_instance_valid(n):
			n.free()
	print("\nResultado: %d ok, %d falhas" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------ helpers
func make_ps(behaviors: Array = [Behaviors.Id.STRAIGHT]) -> Node2D:
	var ps = PS.new()
	_made.append(ps)
	ps.rng.seed = 12345
	ps.timing = PS.Timing.ON_CLICK
	ps.lifetime_min = 100.0
	ps.lifetime_max = 100.0
	ps.ctx["max_age"] = 1000.0
	ps.active_behaviors = behaviors
	return ps


func run_for(ps, seconds: float, dt := 1.0 / 60.0) -> void:
	var n := int(round(seconds / dt))
	for i in range(n):
		ps.step(dt)


func finite(p) -> bool:
	return is_finite(p.pos.x) and is_finite(p.pos.y) and is_finite(p.vel.x) and is_finite(p.vel.y) and is_finite(p.size) and is_finite(p.alpha)


# ------------------------------------------------------------ 1. nascimento
func _test_birth() -> void:
	var ps = make_ps()
	check(ps.emit(10) == 10 and ps.get_alive_count() == 10 and ps.total_born == 10, "emit(10) cria 10 particulas")
	ps = make_ps()
	ps.max_particles = 100
	check(ps.emit(500) == 100 and ps.get_alive_count() == 100, "limite max_particles respeitado")
	# continuo
	ps = make_ps(); ps.set_timing(PS.Timing.CONTINUOUS); ps.rate = 100.0
	run_for(ps, 1.0)
	check(absi(ps.get_alive_count() - 100) <= 2, "continuo: ~100 particulas em 1s a 100/s (%d)" % ps.get_alive_count())
	# rajadas
	ps = make_ps(); ps.set_timing(PS.Timing.BURST); ps.burst_count = 50; ps.burst_interval = 1.0
	ps.step(0.016)
	check(ps.get_alive_count() == 50, "rajadas: primeira rajada imediata (50)")
	run_for(ps, 0.5)
	check(ps.get_alive_count() == 50, "rajadas: nada nasce entre rajadas")
	run_for(ps, 0.6)
	check(ps.get_alive_count() == 100, "rajadas: segunda rajada apos 1s (100)")
	# so clique
	ps = make_ps(); ps.set_timing(PS.Timing.ON_CLICK)
	run_for(ps, 2.0)
	check(ps.get_alive_count() == 0, "so ao clicar: nada nasce sozinho")
	ps.emit(30)
	check(ps.get_alive_count() == 30, "so ao clicar: emit() cria")
	# atributos iniciais
	ps = make_ps(); ps.lifetime_min = 1.0; ps.lifetime_max = 2.0
	ps.emit(200)
	var ok := true
	for p in ps.particles:
		if p.lifetime < 1.0 or p.lifetime > 2.0 or p.age != 0.0 or p.size < 7.0 or p.size > 11.0:
			ok = false
	check(ok, "atributos iniciais dentro das faixas (tempo de vida 1..2s, tamanho 7..11)")


# ------------------------------------------------------------ emissores
func _test_emitters() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ctx := {"center": Vector2(576, 324), "ring_center": Vector2(500, 300), "ring_radius": 120.0,
		"area": Rect2(326, 560, 500, 20), "mouse": Vector2(111, 222)}
	var ok := true
	var dirs := {}
	for i in range(300):
		var r := Emitters.spawn(Emitters.Type.POINT, rng, ctx)
		if r["pos"] != ctx["center"]: ok = false
		var sp: float = r["vel"].length()
		if sp < 79.9 or sp > 180.1: ok = false
		dirs[snappedf(r["vel"].angle(), 1.0)] = true
	check(ok, "POINT: nasce sempre no centro, velocidade 80..180")
	check(dirs.size() >= 5, "POINT: direcoes variadas (%d setores)" % dirs.size())
	ok = true
	for i in range(300):
		var r := Emitters.spawn(Emitters.Type.AREA, rng, ctx)
		var a: Rect2 = ctx["area"]
		if not a.grow(0.001).has_point(r["pos"]) or r["vel"].y >= 0.0: ok = false
	check(ok, "AREA: posicoes dentro do retangulo e velocidade para cima")
	ok = true
	for i in range(300):
		var r := Emitters.spawn(Emitters.Type.RING, rng, ctx)
		var off: Vector2 = r["pos"] - ctx["ring_center"]
		if absf(off.length() - 120.0) > 0.01 or off.dot(r["vel"]) <= 0.0: ok = false
	check(ok, "RING: nasce a 120px do centro e se afasta dele")
	var r2 := Emitters.spawn(Emitters.Type.MOUSE, rng, ctx)
	check(r2["pos"] == Vector2(111, 222), "MOUSE: nasce na posicao do cursor")
	# integrados ao sistema
	var ps = make_ps()
	ps.emitter_type = Emitters.Type.AREA
	ps.emit(50)
	var inside := true
	for p in ps.particles:
		if not ps.ctx["area"].grow(0.001).has_point(p.origin): inside = false
	check(inside, "sistema usa o emissor selecionado (AREA)")


# ------------------------------------------------------------ comportamentos de trajetoria
func _single(ps, pos: Vector2, vel: Vector2):
	ps.emit(1)
	var p = ps.particles[0]
	p.pos = pos; p.origin = pos; p.vel = vel
	p.base_dir = vel.normalized() if vel != Vector2.ZERO else Vector2.RIGHT
	return p


func _test_behaviors() -> void:
	# STRAIGHT
	var ps = make_ps([Behaviors.Id.STRAIGHT])
	var p = _single(ps, Vector2(100, 100), Vector2(50, -30))
	run_for(ps, 1.0)
	check(p.pos.distance_to(Vector2(150, 70)) < 0.05 and p.vel == Vector2(50, -30), "STRAIGHT: reta com velocidade constante")

	# GRAVITY
	ps = make_ps([Behaviors.Id.GRAVITY])
	p = _single(ps, Vector2(100, 100), Vector2(50, -100))
	run_for(ps, 1.0)
	check(absf(p.vel.y - (-100.0 + Behaviors.GRAVITY)) < 0.01 and p.vel.x == 50.0, "GRAVITY: vel.y cresce g*t, vel.x constante")
	check(absf(p.pos.x - 150.0) < 0.05 and p.pos.y > 100.0 - 100.0 and p.pos.y != 0.0, "GRAVITY: trajetoria parabolica (x linear, y curvo)")

	# SPIRAL
	ps = make_ps([Behaviors.Id.SPIRAL])
	p = _single(ps, Vector2(300, 300), Vector2(100, 0))
	run_for(ps, 1.0)
	check(absf(p.vel.length() - 100.0) < 0.01, "SPIRAL: modulo da velocidade preservado")
	check(absf(angle_difference(0.0, p.vel.angle()) - Behaviors.SPIRAL_RATE) < 0.01, "SPIRAL: direcao girou 2.5 rad em 1s")
	check(p.pos.distance_to(Vector2(300, 300)) < 95.0, "SPIRAL: trajetoria curva (deslocamento < caminho percorrido)")

	# SINE_WAVE
	ps = make_ps([Behaviors.Id.SINE_WAVE])
	p = _single(ps, Vector2(100, 300), Vector2(100, 0))
	p.phase = 0.7
	run_for(ps, 1.0)
	var lateral: float = (p.pos - Vector2(100, 300)).dot(p.base_dir.orthogonal())
	var expected := Behaviors.SINE_AMP * (sin(Behaviors.SINE_FREQ * p.age + 0.7) - sin(0.7))
	check(absf(lateral - expected) < 0.05, "SINE_WAVE: deslocamento lateral = A*(sin(wt+f)-sin(f)) (%.2f vs %.2f)" % [lateral, expected])
	check(absf(p.pos.x - 200.0) < 0.05, "SINE_WAVE: avanco na direcao original inalterado")
	var maxlat := 0.0
	ps = make_ps([Behaviors.Id.SINE_WAVE])
	p = _single(ps, Vector2(100, 300), Vector2(100, 0)); p.phase = 0.0
	for i in range(300):
		ps.step(1.0 / 60.0)
		maxlat = maxf(maxlat, absf(p.pos.y - 300.0))
	check(maxlat <= 2.0 * Behaviors.SINE_AMP + 0.1 and maxlat > 0.95 * Behaviors.SINE_AMP, "SINE_WAVE: oscila com amplitude limitada (max %.1f)" % maxlat)

	# ATTRACTOR
	ps = make_ps([Behaviors.Id.ATTRACTOR])
	ps.ctx["attractor"] = Vector2(500, 100)
	p = _single(ps, Vector2(100, 100), Vector2.ZERO)
	run_for(ps, 0.5)
	check(p.pos.x > 150.0 and absf(p.pos.y - 100.0) < 0.01 and p.vel.x > 0.0, "ATTRACTOR: acelera em direcao ao atrator (x=%.1f)" % p.pos.x)

	# TURBULENCE
	ps = make_ps([Behaviors.Id.TURBULENCE])
	ps.emit(50)
	var v0 := []
	for q in ps.particles: v0.append(q.vel)
	run_for(ps, 0.5)
	var diff := 0.0
	for i in range(ps.particles.size()):
		diff += (ps.particles[i].vel - v0[i]).length()
	diff /= ps.particles.size()
	check(diff > 20.0, "TURBULENCE: velocidades mudam aleatoriamente (media %.1f)" % diff)

	# BOUNCE
	ps = make_ps([Behaviors.Id.BOUNCE])
	p = _single(ps, Vector2(300, 0), Vector2.ZERO)
	var bounced := false
	var below := false
	var peak_after := 600.0
	for i in range(360):
		ps.step(1.0 / 60.0)
		if p.pos.y > 620.001: below = true
		if p.vel.y < 0.0 and p.pos.y >= 600.0: bounced = true
		if bounced: peak_after = minf(peak_after, p.pos.y)
	check(bounced, "BOUNCE: velocidade vertical inverte ao tocar o chao")
	check(not below, "BOUNCE: particula nunca atravessa o chao")
	check(peak_after > 0.0 and peak_after < 620.0, "BOUNCE: sobe de novo apos quicar (pico y=%.0f)" % peak_after)

	# isolamento: um comportamento de trajetoria nao mexe nos atributos
	ps = make_ps([Behaviors.Id.GRAVITY])
	p = _single(ps, Vector2(100, 100), Vector2(10, 0))
	var c0: Color = p.color; var s0: float = p.size; var sh0: int = p.shape
	run_for(ps, 1.0)
	check(p.color == c0 and p.size == s0 and p.shape == sh0 and p.alpha == 1.0 and p.rotation == 0.0, "isolamento: GRAVITY nao altera cor/tamanho/forma/alpha/rotacao")
	# e atributo nao mexe na trajetoria
	for id in [Behaviors.Id.COLOR_GRADIENT, Behaviors.Id.SIZE_CURVE, Behaviors.Id.FADE, Behaviors.Id.SPIN, Behaviors.Id.SHAPE_MORPH]:
		ps = make_ps([id])
		ps.lifetime_min = 5.0; ps.lifetime_max = 5.0
		p = _single(ps, Vector2(100, 100), Vector2(40, 20))
		run_for(ps, 1.0)
		check(p.pos.distance_to(Vector2(140, 120)) < 0.05 and p.vel == Vector2(40, 20), "isolamento: %s nao altera a trajetoria" % Behaviors.NAMES[id])


# ------------------------------------------------------------ atributos
func _at(t: float):
	var p = Particle.new()
	p.lifetime = 1.0
	p.age = t
	p.base_size = 10.0
	p.size = 10.0
	return p


func _test_attributes() -> void:
	var rng := RandomNumberGenerator.new()
	var ctx := {}
	# cor: 4 estagios distintos
	var cols := []
	for t in [0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0]:
		var p = _at(t)
		Behaviors.apply(Behaviors.Id.COLOR_GRADIENT, p, 0.016, ctx, rng)
		cols.append(p.color)
	var stops_ok := true
	for i in range(4):
		if not _col_near(cols[i], Behaviors.GRADIENT[i]): stops_ok = false
	check(stops_ok, "COR: passa pelos 4 estagios (amarelo, laranja, vermelho, cinza)")
	var distinct := true
	for i in range(4):
		for j in range(i + 1, 4):
			if _col_near(cols[i], cols[j]): distinct = false
	check(distinct, "COR: 4 cores diferentes ao longo da vida")
	var pm = _at(0.5)
	Behaviors.apply(Behaviors.Id.COLOR_GRADIENT, pm, 0.016, ctx, rng)
	check(pm.alpha == 1.0, "COR: nao altera a transparencia")
	# tamanho
	var s0 = _at(0.0); Behaviors.apply(Behaviors.Id.SIZE_CURVE, s0, 0.016, ctx, rng)
	var s1 = _at(0.3); Behaviors.apply(Behaviors.Id.SIZE_CURVE, s1, 0.016, ctx, rng)
	var s2 = _at(1.0); Behaviors.apply(Behaviors.Id.SIZE_CURVE, s2, 0.016, ctx, rng)
	check(s1.size > s0.size and s1.size > s2.size and s2.size == 0.0 and absf(s1.size - 16.0) < 0.01, "TAMANHO: cresce (3 -> 16) e depois encolhe ate 0")
	# fade
	var a0 = _at(0.0); Behaviors.apply(Behaviors.Id.FADE, a0, 0.016, ctx, rng)
	var a1 = _at(0.5); Behaviors.apply(Behaviors.Id.FADE, a1, 0.016, ctx, rng)
	var a2 = _at(1.0); Behaviors.apply(Behaviors.Id.FADE, a2, 0.016, ctx, rng)
	check(a0.alpha == 1.0 and absf(a1.alpha - 0.5) < 1e-6 and a2.alpha == 0.0, "FADE: alpha 1 -> 0.5 -> 0")
	var a3 = _at(5.0); Behaviors.apply(Behaviors.Id.FADE, a3, 0.016, ctx, rng)
	check(a3.alpha == 0.0, "FADE: nunca fica negativo (t > 1)")
	# spin
	var sp = _at(0.0); sp.spin = 3.0
	for i in range(60): Behaviors.apply(Behaviors.Id.SPIN, sp, 1.0 / 60.0, ctx, rng)
	check(absf(sp.rotation - 3.0) < 1e-4, "SPIN: rotacao = spin * tempo")
	# forma
	var shapes := []
	for t in [0.1, 0.5, 0.9]:
		var p = _at(t)
		Behaviors.apply(Behaviors.Id.SHAPE_MORPH, p, 0.016, ctx, rng)
		shapes.append(p.shape)
	check(shapes == [Particle.Shape.CIRCLE, Particle.Shape.SQUARE, Particle.Shape.TRIANGLE], "FORMA: circulo -> quadrado -> triangulo")
	# no sistema, os atributos realmente variam durante a vida
	var ps = make_ps([Behaviors.Id.COLOR_GRADIENT, Behaviors.Id.SHAPE_MORPH, Behaviors.Id.SIZE_CURVE, Behaviors.Id.FADE])
	ps.lifetime_min = 3.0; ps.lifetime_max = 3.0
	ps.emit(1)
	var p = ps.particles[0]
	var seen_colors := {}; var seen_shapes := {}; var seen_sizes := {}
	for i in range(170):
		ps.step(1.0 / 60.0)
		if ps.particles.is_empty(): break
		seen_colors[p.color.to_html()] = true
		seen_shapes[p.shape] = true
		seen_sizes[snappedf(p.size, 1.0)] = true
	check(seen_shapes.size() == 3, "sistema: particula usou 3 formas durante a vida")
	check(seen_colors.size() >= 10 and seen_sizes.size() >= 5, "sistema: cor e tamanho variam continuamente")
	var low := Behaviors.preset_count()
	check(low == Behaviors.NAMES.size() + 1 and Behaviors.preset_ids(0) == [0] and Behaviors.preset_ids(low - 1) == Behaviors.COMBINED, "presets: 12 solos + 1 combinado")


func _col_near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.02


# ------------------------------------------------------------ morte
func _test_death() -> void:
	var ctx := {"bounds": Rect2(-60, -60, 1272, 768), "max_age": 20.0}
	var p = _at(0.5)
	check(not Deaths.should_die(Deaths.Mode.LIFETIME, p, ctx), "LIFETIME: vivo antes do fim")
	p.age = 1.0
	check(Deaths.should_die(Deaths.Mode.LIFETIME, p, ctx), "LIFETIME: morre ao fim do tempo de vida")
	p = _at(0.1); p.alpha = 0.0
	check(Deaths.should_die(Deaths.Mode.INVISIBLE, p, ctx) and not Deaths.should_die(Deaths.Mode.LIFETIME, p, ctx), "INVISIBLE: alpha 0 mata (e o tempo de vida nao)")
	p = _at(2.0); p.alpha = 1.0
	check(not Deaths.should_die(Deaths.Mode.INVISIBLE, p, ctx), "INVISIBLE: tempo de vida vencido nao mata")
	p = _at(0.1); p.pos = Vector2(-100, 50)
	check(Deaths.should_die(Deaths.Mode.OFFSCREEN, p, ctx), "OFFSCREEN: fora da tela morre")
	p.pos = Vector2(500, 300)
	check(not Deaths.should_die(Deaths.Mode.OFFSCREEN, p, ctx), "OFFSCREEN: dentro da tela vive")
	p = _at(0.1); p.size = 0.3
	check(Deaths.should_die(Deaths.Mode.TOO_SMALL, p, ctx), "TOO_SMALL: size <= 0.5 morre")
	p.size = 5.0
	check(not Deaths.should_die(Deaths.Mode.TOO_SMALL, p, ctx), "TOO_SMALL: tamanho normal vive")
	p = _at(25.0); p.lifetime = 1000.0
	check(Deaths.should_die(Deaths.Mode.OFFSCREEN, p, ctx), "trava de seguranca max_age")
	check(Deaths.required_behaviors(Deaths.Mode.INVISIBLE) == [Behaviors.Id.FADE] and Deaths.required_behaviors(Deaths.Mode.TOO_SMALL) == [Behaviors.Id.SIZE_CURVE] and Deaths.required_behaviors(Deaths.Mode.LIFETIME).is_empty(), "criterios auto-ligam o comportamento necessario")

	# cenarios no sistema
	var ps = make_ps(); ps.lifetime_min = 1.0; ps.lifetime_max = 1.0
	ps.emit(100)
	run_for(ps, 0.9)
	check(ps.get_alive_count() == 100, "sistema LIFETIME: vivas aos 0.9s")
	run_for(ps, 0.2)
	check(ps.get_alive_count() == 0 and ps.total_died == 100, "sistema LIFETIME: todas mortas apos 1.1s")

	ps = make_ps(); ps.death_mode = Deaths.Mode.INVISIBLE; ps.lifetime_min = 1.0; ps.lifetime_max = 1.0
	ps.emit(100)
	run_for(ps, 0.5)
	var mid_alpha: float = ps.particles[0].alpha
	check(ps.get_alive_count() == 100 and mid_alpha > 0.4 and mid_alpha < 0.6, "sistema INVISIBLE: aos 0.5s vivas com alpha ~0.5 (%.2f)" % mid_alpha)
	run_for(ps, 0.6)
	check(ps.get_alive_count() == 0, "sistema INVISIBLE: somem quando ficam transparentes")

	ps = make_ps(); ps.death_mode = Deaths.Mode.TOO_SMALL; ps.lifetime_min = 2.0; ps.lifetime_max = 2.0
	ps.emit(100)
	run_for(ps, 1.0)
	check(ps.get_alive_count() == 100, "sistema TOO_SMALL: vivas no meio da vida")
	run_for(ps, 1.1)
	check(ps.get_alive_count() == 0, "sistema TOO_SMALL: mortas ao encolher")

	ps = make_ps(); ps.death_mode = Deaths.Mode.OFFSCREEN
	ps.emit(200)
	run_for(ps, 0.5)
	check(ps.get_alive_count() == 200, "sistema OFFSCREEN: dentro da tela continuam vivas (apesar de lifetime=100)")
	run_for(ps, 12.0)
	check(ps.get_alive_count() == 0, "sistema OFFSCREEN: todas morrem ao sair da tela")

	# morta nao evolui nem e renderizada
	ps = make_ps(); ps.lifetime_min = 0.2; ps.lifetime_max = 0.2
	ps.emit(1)
	var dead = ps.particles[0]
	run_for(ps, 0.5)
	var age_dead: float = dead.age; var pos_dead: Vector2 = dead.pos
	run_for(ps, 0.5)
	check(not ps.particles.has(dead) and dead.age == age_dead and dead.pos == pos_dead, "morta: sai da lista (nao desenha) e nao evolui mais")
	check(ps.total_born == ps.total_died + ps.get_alive_count(), "contabilidade: nascidas = mortas + vivas")

	# churn longo: sem vazamento
	ps = make_ps(); ps.set_timing(PS.Timing.CONTINUOUS); ps.rate = 500.0
	ps.lifetime_min = 0.5; ps.lifetime_max = 1.0
	ps.active_behaviors = Behaviors.COMBINED
	run_for(ps, 10.0)
	check(ps.get_alive_count() < 1000 and ps.total_born == ps.total_died + ps.get_alive_count(), "churn 10s a 500/s: contagem estavel (%d vivas, %d nasceram)" % [ps.get_alive_count(), ps.total_born])


# ------------------------------------------------------------ matriz completa
func _test_matrix() -> void:
	var ok := true
	var bad := ""
	var combos := 0
	for e in range(Emitters.NAMES.size()):
		for b in range(Behaviors.preset_count()):
			for d in range(Deaths.NAMES.size()):
				for t in range(3):
					var ps = PS.new()
					ps.rng.seed = combos
					ps.emitter_type = e
					ps.death_mode = d
					ps.active_behaviors = Behaviors.preset_ids(b)
					ps.set_timing(t)
					ps.rate = 150.0
					ps.max_particles = 400
					ps.emit(30)
					for i in range(30):
						ps.step(1.0 / 60.0)
					for p in ps.particles:
						if not finite(p): ok = false; bad = "NaN em e%d b%d d%d t%d" % [e, b, d, t]
					if ps.get_alive_count() > 400 or ps.total_born != ps.total_died + ps.get_alive_count():
						ok = false; bad = "contagem e%d b%d d%d t%d" % [e, b, d, t]
					ps.free()
					combos += 1
	check(ok, "%d combinacoes emissor x evolucao x morte x nascimento sem erro %s" % [combos, bad])


# ------------------------------------------------------------ cena
func _key(code: int, shift := false) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	k.shift_pressed = shift
	return k


func _test_scene() -> void:
	var packed: PackedScene = load("res://main.tscn")
	check(packed != null, "main.tscn carrega")
	var main = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	check(main.ps != null and main.hud != null, "nos ParticleSystem e HUD existem")
	check(main.ps.get_alive_count() > 0, "particulas nascem sozinhas apos alguns frames")
	main.set_process(false)

	# emissores (tecla E)
	var e0: int = main.ps.emitter_type
	var seen := {}
	for i in range(Emitters.NAMES.size()):
		main._unhandled_input(_key(KEY_E))
		seen[main.ps.emitter_type] = true
	check(seen.size() == 4 and main.ps.emitter_type == e0, "tecla E percorre os 4 emissores e volta ao inicial")

	# comportamentos (tecla B), cada um solo
	main.clear_all()
	var n := Behaviors.preset_count()
	var start: int = main.preset_index
	var all_ok := true
	for i in range(n):
		main._unhandled_input(_key(KEY_B))
		main.clear_all()
		main.ps.emit(40)
		for k in range(30):
			main.ps.step(1.0 / 60.0)
		main.update_hud()
		if main.ps.active_behaviors != Behaviors.preset_ids(main.preset_index): all_ok = false
		if not main.hud.text.contains(Behaviors.preset_name(main.preset_index)): all_ok = false
		if main.ps.get_alive_count() == 0: all_ok = false
	check(all_ok and main.preset_index == start, "tecla B: %d presets, cada um ativo, no HUD e funcionando" % n)
	main._unhandled_input(_key(KEY_B, true))
	check(main.preset_index == (start - 1 + n) % n, "Shift+B volta ao comportamento anterior")
	main.set_preset(1)
	check(main.ps.active_behaviors == [Behaviors.Id.GRAVITY], "preset solo ativa so um comportamento")

	# morte (tecla D)
	var d0: int = main.ps.death_mode
	for i in range(4):
		main._unhandled_input(_key(KEY_D))
	check(main.ps.death_mode == d0, "tecla D percorre os 4 criterios e volta")
	main.ps.death_mode = Deaths.Mode.INVISIBLE
	main.update_hud()
	check(main.hud.text.contains("liga automaticamente"), "HUD avisa que INVISIBLE liga o FADE")
	main.ps.death_mode = Deaths.Mode.LIFETIME

	# nascimento (tecla M)
	var m0: int = main.ps.timing
	for i in range(3):
		main._unhandled_input(_key(KEY_M))
	check(main.ps.timing == m0, "tecla M percorre os 3 modos de nascimento")
	main.ps.set_timing(PS.Timing.ON_CLICK)
	main.clear_all()
	for k in range(30):
		main.ps.step(1.0 / 60.0)
	check(main.ps.get_alive_count() == 0, "modo clique: nada nasce sozinho")
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(300, 200)
	main._unhandled_input(ev)
	check(main.ps.get_alive_count() == main.ps.burst_count, "clique esquerdo solta uma rajada")
	var mv := InputEventMouseMotion.new()
	mv.position = Vector2(700, 400)
	main._unhandled_input(mv)
	check(main.ps.ctx["mouse"] == Vector2(700, 400) and main.ps.ctx["attractor"] == Vector2(700, 400), "movimento do mouse atualiza emissor/atrator")
	main.ps.emitter_type = Emitters.Type.MOUSE
	main.clear_all()
	main.ps.emit(10)
	check(main.ps.particles[0].origin == Vector2(700, 400), "emissor MOUSE nasce no cursor")

	# pausa e limpar
	main._unhandled_input(_key(KEY_SPACE))
	check(main.paused, "espaco pausa")
	main.update_hud()
	check(main.hud.text.contains("PAUSADO"), "HUD mostra PAUSADO")
	main._unhandled_input(_key(KEY_SPACE))
	main._unhandled_input(_key(KEY_C))
	check(main.ps.get_alive_count() == 0, "tecla C limpa as particulas")

	# renderizacao real por alguns frames (executa _draw de todas as formas)
	main.set_process(true)
	main.ps.emitter_type = Emitters.Type.POINT
	main.ps.set_timing(PS.Timing.CONTINUOUS)
	main.set_preset(n - 1)
	for i in range(60):
		await process_frame
	check(main.ps.get_alive_count() > 0, "60 frames renderizados sem erro (combinado)")
	main.queue_free()
	await process_frame
