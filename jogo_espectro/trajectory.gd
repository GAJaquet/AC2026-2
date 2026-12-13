extends RefCounted
## Tipos de trajetoria: posicao a partir do progresso JA com easing (u em [0,1]).
##  STRAIGHT : reta do inicio ao alvo
##  SINE     : reta + oscilacao lateral senoidal (2 ciclos), amplitude `amp`
##  ZIGZAG   : reta + oscilacao lateral triangular (3 ciclos), amplitude `amp`

enum Type { STRAIGHT, SINE, ZIGZAG }
const NAMES := ["reta", "senoide", "zigue-zague"]


static func point(type: int, start: Vector2, target: Vector2, u: float, amp: float) -> Vector2:
	var base := start.lerp(target, u)
	var dir := (target - start).normalized()
	var perp := dir.orthogonal()
	match type:
		Type.SINE:
			return base + perp * amp * sin(u * TAU * 2.0)
		Type.ZIGZAG:
			return base + perp * amp * _triangle(u * 3.0)
		_:
			return base


## Onda triangular: 0 em x inteiro, +1 em x = n+0.25, -1 em x = n+0.75
static func _triangle(x: float) -> float:
	var f: float = x - floorf(x)
	if f < 0.25:
		return f * 4.0
	if f < 0.75:
		return 2.0 - f * 4.0
	return f * 4.0 - 4.0
