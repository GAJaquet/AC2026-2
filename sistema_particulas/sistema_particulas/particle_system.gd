extends Node2D
## Sistema de particulas: nascimento -> evolucao -> morte. Logica em step(dt) (testavel sem renderizar).

const Particle = preload("res://particle.gd")
const Emitters = preload("res://emitters.gd")
const Behaviors = preload("res://behaviors.gd")
const Deaths = preload("res://deaths.gd")

## Quando nascem
enum Timing { CONTINUOUS, BURST, ON_CLICK }
const TIMING_NAMES := ["Continuo (taxa/s)", "Rajadas periodicas", "So ao clicar"]

var emitter_type: int = Emitters.Type.POINT
var timing: int = Timing.CONTINUOUS
var death_mode: int = Deaths.Mode.LIFETIME
var active_behaviors: Array = [Behaviors.Id.STRAIGHT]

var rate := 120.0            # particulas/s (CONTINUOUS)
var burst_count := 80        # particulas por rajada (BURST / clique)
var burst_interval := 1.0    # s entre rajadas (BURST)
var max_particles := 3000
var lifetime_min := 1.5
var lifetime_max := 3.0

var rng := RandomNumberGenerator.new()
var particles: Array = []
var total_born := 0
var total_died := 0

var ctx := {
	"center": Vector2(576, 324),
	"ring_center": Vector2(576, 324),
	"ring_radius": 120.0,
	"area": Rect2(326, 560, 500, 20),
	"mouse": Vector2(576, 324),
	"attractor": Vector2(576, 324),
	"gravity": Behaviors.GRAVITY,
	"floor_y": 620.0,
	"bounds": Rect2(-60, -60, 1272, 768),
	"max_age": 20.0,
}

var _accum := 0.0
var _burst_timer := 0.0


func _init() -> void:
	rng.randomize()
	_burst_timer = burst_interval # primeira rajada imediata


func get_alive_count() -> int:
	return particles.size()


func clear_particles() -> void:
	particles.clear()


func set_timing(t: int) -> void:
	timing = t
	_accum = 0.0
	_burst_timer = burst_interval


# ------------------------------------------------------------------ passo
func step(dt: float) -> void:
	_birth(dt)
	_evolve(dt)
	queue_redraw()


# ------------------------------------------------------------------ 1. nascimento
func _birth(dt: float) -> void:
	match timing:
		Timing.CONTINUOUS:
			_accum += rate * dt
			var n := int(_accum)
			_accum -= float(n)
			emit(n)
		Timing.BURST:
			_burst_timer += dt
			if _burst_timer >= burst_interval:
				_burst_timer -= burst_interval
				emit(burst_count)
		_:
			pass # ON_CLICK: so via emit()


## Cria ate n particulas (respeitando max_particles). Retorna quantas nasceram.
func emit(n: int) -> int:
	var made := 0
	for i in range(n):
		if particles.size() >= max_particles:
			break
		_spawn_one()
		made += 1
	return made


func _spawn_one() -> void:
	var r: Dictionary = Emitters.spawn(emitter_type, rng, ctx)
	var p = Particle.new()
	p.pos = r["pos"]
	p.origin = r["pos"]
	p.vel = r["vel"]
	p.base_dir = p.vel.normalized() if p.vel.length_squared() > 0.0 else Vector2.RIGHT
	p.lifetime = rng.randf_range(lifetime_min, lifetime_max)
	p.base_size = rng.randf_range(7.0, 11.0)
	p.size = p.base_size
	p.phase = rng.randf() * TAU
	p.spin = rng.randf_range(-6.0, 6.0)
	particles.append(p)
	total_born += 1


# ------------------------------------------------------------------ 2. evolucao + 3. morte
func effective_behaviors() -> Array:
	return active_behaviors + Deaths.required_behaviors(death_mode)


func _evolve(dt: float) -> void:
	var ids := effective_behaviors()
	var i := particles.size() - 1
	while i >= 0:
		var p = particles[i]
		p.age += dt
		for id in ids:
			Behaviors.apply(id, p, dt, ctx, rng)
		p.pos += p.vel * dt
		if Deaths.should_die(death_mode, p, ctx):
			particles[i] = particles[particles.size() - 1] # remove (swap-pop)
			particles.pop_back()
			total_died += 1
		i -= 1


# ------------------------------------------------------------------ desenho
func _draw() -> void:
	_draw_emitter_gizmo()
	for p in particles:
		if p.size <= 0.0:
			continue
		var c := Color(p.color.r, p.color.g, p.color.b, clampf(p.alpha, 0.0, 1.0))
		draw_set_transform(p.pos, p.rotation, Vector2.ONE)
		var s: float = p.size
		match p.shape:
			Particle.Shape.SQUARE:
				draw_rect(Rect2(-s * 0.8, -s * 0.8, s * 1.6, s * 1.6), c)
			Particle.Shape.TRIANGLE:
				draw_colored_polygon(PackedVector2Array([Vector2(s * 1.2, 0), Vector2(-s * 0.6, s), Vector2(-s * 0.6, -s)]), c)
			_:
				draw_circle(Vector2.ZERO, s, c)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_emitter_gizmo() -> void:
	var col := Color(1, 1, 1, 0.25)
	match emitter_type:
		Emitters.Type.AREA:
			draw_rect(ctx["area"], col, false, 1.0)
		Emitters.Type.RING:
			draw_arc(ctx["ring_center"], ctx["ring_radius"], 0.0, TAU, 48, col, 1.0)
		Emitters.Type.MOUSE:
			draw_arc(ctx["mouse"], 8.0, 0.0, TAU, 16, col, 1.0)
		_:
			var c: Vector2 = ctx["center"]
			draw_line(c + Vector2(-8, 0), c + Vector2(8, 0), col, 1.0)
			draw_line(c + Vector2(0, -8), c + Vector2(0, 8), col, 1.0)
