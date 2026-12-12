extends RefCounted
## FASE 2 - EVOLUCAO: comportamentos aplicados a cada particula a cada frame.
## Cada um funciona sozinho (modo "solo") ou combinado.
##  Trajetoria: GRAVITY, SPIRAL, SINE_WAVE, ATTRACTOR, TURBULENCE, BOUNCE
##  Atributos : COLOR_GRADIENT (4 cores), SIZE_CURVE (cresce e encolhe), FADE (transparencia),
##              SPIN (rotacao), SHAPE_MORPH (circulo -> quadrado -> triangulo)

enum Id { STRAIGHT, GRAVITY, SPIRAL, SINE_WAVE, ATTRACTOR, TURBULENCE, BOUNCE,
	COLOR_GRADIENT, SIZE_CURVE, FADE, SPIN, SHAPE_MORPH }

const NAMES := ["Retilinea (sem forcas)", "Gravidade (parabola)", "Espiral (velocidade gira)",
	"Onda senoidal", "Atrator (mouse)", "Turbulencia (ruido)", "Quique no chao",
	"Cor: amarelo>laranja>vermelho>cinza", "Tamanho: cresce e encolhe", "Transparencia (fade)",
	"Rotacao (spin)", "Forma: circulo>quadrado>triangulo"]

const COMBINED := [Id.GRAVITY, Id.TURBULENCE, Id.COLOR_GRADIENT, Id.SIZE_CURVE, Id.FADE, Id.SPIN, Id.SHAPE_MORPH]

const GRAVITY := 350.0
const SPIRAL_RATE := 2.5      # rad/s
const SINE_AMP := 30.0        # px
const SINE_FREQ := 6.0        # rad/s
const ATTRACT_ACCEL := 500.0  # px/s^2
const TURBULENCE_ACCEL := 600.0
const BOUNCE_GRAVITY := 500.0
const RESTITUTION := 0.7

const GRADIENT := [Color(1.0, 0.95, 0.3), Color(1.0, 0.5, 0.1), Color(0.8, 0.1, 0.1), Color(0.3, 0.3, 0.3)]


## Presets de demonstracao: 0..11 = cada comportamento sozinho, 12 = combinado.
static func preset_count() -> int:
	return NAMES.size() + 1


static func preset_name(i: int) -> String:
	return "Combinado (gravidade+turb.+cor+tamanho+fade+spin+forma)" if i >= NAMES.size() else NAMES[i]


static func preset_ids(i: int) -> Array:
	return COMBINED.duplicate() if i >= NAMES.size() else [i]


static func gradient_color(t: float) -> Color:
	var s := clampf(t, 0.0, 1.0) * float(GRADIENT.size() - 1)
	var i := mini(int(floor(s)), GRADIENT.size() - 2)
	return GRADIENT[i].lerp(GRADIENT[i + 1], s - float(i))


static func size_factor(t: float) -> float:
	if t < 0.3:
		return lerpf(0.3, 1.6, t / 0.3)
	return lerpf(1.6, 0.0, (t - 0.3) / 0.7)


static func shape_at(t: float) -> int:
	if t < 1.0 / 3.0:
		return 0 # CIRCLE
	if t < 2.0 / 3.0:
		return 1 # SQUARE
	return 2     # TRIANGLE


## Aplica UM comportamento. Chamado depois que p.age ja foi incrementado e antes da integracao pos += vel*dt.
static func apply(id: int, p, dt: float, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var t: float = p.life_t()
	match id:
		Id.GRAVITY:
			p.vel.y += float(ctx.get("gravity", GRAVITY)) * dt
		Id.SPIRAL:
			p.vel = p.vel.rotated(SPIRAL_RATE * dt)
		Id.SINE_WAVE:
			# deslocamento lateral exato: amp*(sin(w*age+fase) - sin(w*(age-dt)+fase))
			var perp: Vector2 = p.base_dir.orthogonal()
			var d := SINE_AMP * (sin(SINE_FREQ * p.age + p.phase) - sin(SINE_FREQ * (p.age - dt) + p.phase))
			p.pos += perp * d
		Id.ATTRACTOR:
			var to: Vector2 = ctx.get("attractor", Vector2.ZERO) - p.pos
			var dist := maxf(to.length(), 30.0)
			p.vel += to / dist * ATTRACT_ACCEL * dt
		Id.TURBULENCE:
			p.vel += Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * TURBULENCE_ACCEL * dt
		Id.BOUNCE:
			p.vel.y += BOUNCE_GRAVITY * dt
			var floor_y: float = ctx.get("floor_y", 620.0)
			if p.vel.y > 0.0 and p.pos.y + p.vel.y * dt > floor_y:
				p.pos.y = floor_y
				p.vel.y = -p.vel.y * RESTITUTION
		Id.COLOR_GRADIENT:
			p.color = gradient_color(t)
		Id.SIZE_CURVE:
			p.size = p.base_size * size_factor(t)
		Id.FADE:
			p.alpha = 1.0 - t
		Id.SPIN:
			p.rotation += p.spin * dt
		Id.SHAPE_MORPH:
			p.shape = shape_at(t)
		_:
			pass # STRAIGHT: nada
