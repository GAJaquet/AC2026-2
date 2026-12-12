extends RefCounted
## FASE 1 - NASCIMENTO (onde): emissores. Cada um devolve posicao e velocidade inicial.
##  POINT : emissor pontual no centro, direcoes aleatorias (explosao)
##  AREA  : retangulo na base da tela, particulas sobem
##  RING  : anel (circunferencia), particulas saem para fora
##  MOUSE : emissor pontual que segue o cursor

enum Type { POINT, AREA, RING, MOUSE }
const NAMES := ["Pontual (centro)", "Area (retangulo)", "Anel (circulo)", "Seguindo o mouse"]


static func spawn(type: int, rng: RandomNumberGenerator, ctx: Dictionary) -> Dictionary:
	match type:
		Type.AREA:
			var r: Rect2 = ctx["area"]
			var pos := Vector2(r.position.x + rng.randf() * r.size.x, r.position.y + rng.randf() * r.size.y)
			return {"pos": pos, "vel": Vector2(rng.randf_range(-20.0, 20.0), -rng.randf_range(80.0, 160.0))}
		Type.RING:
			var dir := Vector2.from_angle(rng.randf() * TAU)
			var c: Vector2 = ctx["ring_center"]
			return {"pos": c + dir * float(ctx["ring_radius"]), "vel": dir * rng.randf_range(40.0, 100.0)}
		Type.MOUSE:
			return {"pos": ctx["mouse"], "vel": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(60.0, 140.0)}
		_:
			return {"pos": ctx["center"], "vel": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(80.0, 180.0)}
