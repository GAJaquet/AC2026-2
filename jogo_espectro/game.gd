extends Node2D
## Logica + desenho do jogo. step(dt, analyzer) e deterministico dado o analisador (testavel sem audio).

const Mapping = preload("res://mapping.gd")
const Easing = preload("res://easing.gd")
const Trajectory = preload("res://trajectory.gd")
const Analyzer = preload("res://spectrum_analyzer.gd")
const Enemy = preload("res://enemy.gd")

const SIZE := Vector2(1152, 648)
const MAX_ENEMIES := 40
const MAX_PARTICLES := 1500
const FIRE_INTERVAL := 0.14
const BULLET_SPEED := 650.0

var enemies: Array = []
var bullets: Array = []     # {pos}
var particles: Array = []   # {pos, vel, life, max, color, size}
var rings: Array = []       # {r, max_r, speed, width, color}
var player_pos := Vector2(576, 560)
var player_target := Vector2(576, 560)
var lives := 5
var score := 0
var game_over := false
var auto_fire := true
var rng := RandomNumberGenerator.new()
var an = null               # ultimo analisador usado

var _spawn_timer := 0.5
var _fire_timer := 0.0
var _sparkle_accum := 0.0
var _shake := 0.0


func _init() -> void:
	rng.randomize()


func restart() -> void:
	enemies.clear(); bullets.clear(); particles.clear(); rings.clear()
	lives = 5
	score = 0
	game_over = false
	player_pos = Vector2(576, 560)
	player_target = player_pos
	_shake = 0.0
	position = Vector2.ZERO


func step(dt: float, analyzer) -> void:
	an = analyzer
	if not game_over:
		_update_player(dt)
		_spawn(dt)
		_update_enemies(dt)
		_update_bullets(dt)
		_collisions()
	_update_effects(dt)
	queue_redraw()


# ----------------------------------------------------------------- jogador
func _update_player(dt: float) -> void:
	player_target = Vector2(clampf(player_target.x, 20.0, SIZE.x - 20.0), clampf(player_target.y, 330.0, SIZE.y - 24.0))
	player_pos = player_pos.lerp(player_target, 1.0 - exp(-14.0 * dt))
	if auto_fire:
		_fire_timer -= dt
		if _fire_timer <= 0.0:
			_fire_timer = FIRE_INTERVAL
			bullets.append({"pos": player_pos + Vector2(0, -18)})


# ----------------------------------------------------------------- nascimento dos inimigos (espectro -> tipo)
func _spawn(dt: float) -> void:
	_spawn_timer -= dt
	if _spawn_timer <= 0.0:
		_spawn_timer = Mapping.spawn_interval(an.level)
		spawn_enemy()
	if an.beat:
		var n := Mapping.beat_spawn_count(an.beat_strength)
		for i in range(n):
			spawn_enemy()
		var bass := Mapping.bass_energy(an.bands)
		rings.append({"r": 10.0, "max_r": 420.0, "speed": 500.0, "width": Mapping.ring_width(an.beat_strength),
			"color": Color.from_hsv(Mapping.hue_for_band(1), 0.6, 1.0, 0.6)})
		_shake = maxf(_shake, Mapping.shake_amount(bass))


func spawn_enemy() -> Enemy:
	if enemies.size() >= MAX_ENEMIES:
		return null
	var band := Mapping.dominant_band(an.bands)
	var kind := Mapping.kind_for_band(band)
	var prm := Mapping.kind_params(kind)
	var e := Enemy.new()
	e.kind = kind
	e.band = band
	e.hp = prm["hp"]
	e.base_size = prm["size"]
	e.size = e.base_size
	e.duration = prm["duration"]
	e.easing = prm["easing"]
	e.traj = prm["traj"]
	e.base_amp = prm["amp"]
	e.start = Vector2(rng.randf_range(60.0, SIZE.x - 60.0), -30.0)
	e.target = Vector2(clampf(player_pos.x + rng.randf_range(-150.0, 150.0), 40.0, SIZE.x - 40.0), SIZE.y + 40.0)
	e.pos = e.start
	e.color = Mapping.color_for(band, an.bands[band])
	enemies.append(e)
	return e


# ----------------------------------------------------------------- evolucao dos inimigos (espectro -> animacao)
func _update_enemies(dt: float) -> void:
	var mid := Mapping.mid_energy(an.bands)
	var trail_max := Mapping.trail_length(Mapping.high_energy(an.bands))
	var i := enemies.size() - 1
	while i >= 0:
		var e = enemies[i]
		var en: float = an.bands[e.band]
		e.p += dt * Mapping.time_scale(en) / e.duration                       # velocidade
		var u := Easing.apply(e.easing, e.p)                                    # easing
		e.pos = Trajectory.point(e.traj, e.start, e.target, u, Mapping.wave_amp(e.base_amp, mid))  # trajetoria
		e.size = e.base_size * Mapping.scale_factor(en)                         # tamanho
		e.color = Mapping.color_for(e.band, en)                                 # cor + transparencia
		e.rot += Mapping.spin_speed(en) * dt
		e.trail.push_front(e.pos)                                               # rastro
		while e.trail.size() > trail_max:
			e.trail.pop_back()
		if e.p >= 1.0:
			enemies.remove_at(i)
		i -= 1


func _update_bullets(dt: float) -> void:
	var i := bullets.size() - 1
	while i >= 0:
		bullets[i]["pos"].y -= BULLET_SPEED * dt
		if bullets[i]["pos"].y < -20.0:
			bullets.remove_at(i)
		i -= 1


func _collisions() -> void:
	# tiros x inimigos
	var bi := bullets.size() - 1
	while bi >= 0:
		var hit = null
		for e in enemies:
			if bullets[bi]["pos"].distance_to(e.pos) < e.size + 4.0:
				hit = e
				break
		if hit != null:
			bullets.remove_at(bi)
			hit.hp -= 1
			if hit.hp <= 0:
				kill_enemy(hit, true)
		bi -= 1
	# inimigos x jogador
	for e in enemies.duplicate():
		if e.pos.distance_to(player_pos) < e.size + 14.0:
			kill_enemy(e, false)
			lives -= 1
			_shake = maxf(_shake, 12.0)
			if lives <= 0:
				game_over = true
				break


func kill_enemy(e, scored: bool) -> void:
	enemies.erase(e)
	if scored:
		score += (e.kind + 1) * 10
	explode(e.pos, e.band)


## Explosao: quantidade/velocidade das particulas dependem da energia ATUAL da banda do inimigo.
func explode(at: Vector2, band: int) -> void:
	var en: float = an.bands[band]
	var n := Mapping.explosion_count(en)
	var spd := Mapping.explosion_speed(en)
	for k in range(n):
		if particles.size() >= MAX_PARTICLES:
			break
		var dir := Vector2.from_angle(rng.randf() * TAU)
		var c := Mapping.color_for(band, en)
		c.a = 1.0
		particles.append({"pos": at, "vel": dir * spd * rng.randf_range(0.3, 1.0), "life": rng.randf_range(0.5, 1.0),
			"max": 1.0, "color": c, "size": rng.randf_range(2.0, 4.0)})


# ----------------------------------------------------------------- efeitos
func _update_effects(dt: float) -> void:
	# fagulhas ambiente: taxa = energia dos agudos
	_sparkle_accum += Mapping.sparkle_rate(Mapping.high_energy(an.bands)) * dt
	var n := int(_sparkle_accum)
	_sparkle_accum -= float(n)
	for k in range(n):
		if particles.size() >= MAX_PARTICLES:
			break
		particles.append({"pos": Vector2(rng.randf() * SIZE.x, SIZE.y), "vel": Vector2(0, -rng.randf_range(60.0, 160.0)),
			"life": rng.randf_range(1.0, 2.0), "max": 2.0, "color": Color.from_hsv(0.6 + 0.2 * rng.randf(), 0.5, 1.0), "size": 2.0})
	var i := particles.size() - 1
	while i >= 0:
		var p = particles[i]
		p["pos"] += p["vel"] * dt
		p["vel"] *= maxf(0.0, 1.0 - 2.0 * dt)
		p["life"] -= dt
		if p["life"] <= 0.0:
			particles.remove_at(i)
		i -= 1
	i = rings.size() - 1
	while i >= 0:
		rings[i]["r"] += rings[i]["speed"] * dt
		if rings[i]["r"] >= rings[i]["max_r"]:
			rings.remove_at(i)
		i -= 1
	_shake = maxf(0.0, _shake - 30.0 * dt)
	position = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * _shake


# ----------------------------------------------------------------- desenho
func _draw() -> void:
	if an == null:
		return
	var bass := Mapping.bass_energy(an.bands)
	var high := Mapping.high_energy(an.bands)
	draw_rect(Rect2(-20, -20, SIZE.x + 40, SIZE.y + 40), Mapping.background(bass, high))
	var bw := SIZE.x / float(Analyzer.BANDS)
	for i in range(Analyzer.BANDS):                                   # barras do espectro
		var h: float = an.bands[i] * 220.0
		var c := Color.from_hsv(Mapping.hue_for_band(i), 0.7, 0.9, 0.25)
		draw_rect(Rect2(i * bw + 4, SIZE.y - h, bw - 8, h), c)
	for r in rings:
		var c: Color = r["color"]
		c.a *= 1.0 - r["r"] / r["max_r"]
		draw_arc(Vector2(576, 560), r["r"], 0.0, TAU, 64, c, r["width"])
	for p in particles:
		var c: Color = p["color"]
		c.a = clampf(p["life"] / p["max"], 0.0, 1.0)
		draw_circle(p["pos"], p["size"], c)
	for e in enemies:
		_draw_enemy(e)
	for b in bullets:
		draw_rect(Rect2(b["pos"] - Vector2(2, 8), Vector2(4, 12)), Color(1, 1, 0.6))
	# jogador
	draw_colored_polygon(PackedVector2Array([player_pos + Vector2(0, -18), player_pos + Vector2(14, 14), player_pos + Vector2(-14, 14)]), Color(0.9, 0.95, 1.0))


func _draw_enemy(e) -> void:
	for k in range(1, e.trail.size()):
		var c: Color = e.color
		c.a *= 1.0 - float(k) / float(e.trail.size())
		draw_line(e.trail[k - 1], e.trail[k], c, maxf(1.0, e.size * 0.35 * (1.0 - float(k) / float(e.trail.size()))))
	draw_set_transform(e.pos, e.rot, Vector2.ONE)
	match e.kind:
		Mapping.Kind.BRUTE:
			draw_rect(Rect2(-e.size, -e.size, e.size * 2.0, e.size * 2.0), e.color)
		Mapping.Kind.WAVE:
			draw_circle(Vector2.ZERO, e.size, e.color)
		_:
			draw_colored_polygon(PackedVector2Array([Vector2(e.size * 1.3, 0), Vector2(-e.size * 0.8, e.size), Vector2(-e.size * 0.8, -e.size)]), e.color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
