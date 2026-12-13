extends RefCounted
## Funcoes de easing: t em [0,1] -> progresso "suavizado". Escolhidas por tipo de inimigo.

enum Type { LINEAR, IN_QUAD, OUT_QUAD, IN_CUBIC, IN_OUT_SINE, OUT_BACK, OUT_BOUNCE, OUT_ELASTIC }
const NAMES := ["linear", "in-quad", "out-quad", "in-cubic", "in-out-sine", "out-back", "out-bounce", "out-elastic"]


static func apply(type: int, t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	match type:
		Type.IN_QUAD:
			return t * t
		Type.OUT_QUAD:
			return 1.0 - (1.0 - t) * (1.0 - t)
		Type.IN_CUBIC:
			return t * t * t
		Type.IN_OUT_SINE:
			return -(cos(PI * t) - 1.0) / 2.0
		Type.OUT_BACK:
			var c1 := 1.70158
			var c3 := c1 + 1.0
			return 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)
		Type.OUT_BOUNCE:
			return _bounce(t)
		Type.OUT_ELASTIC:
			if t == 0.0 or t == 1.0:
				return t
			return pow(2.0, -10.0 * t) * sin((t * 10.0 - 0.75) * (TAU / 3.0)) + 1.0
		_:
			return t


static func _bounce(t: float) -> float:
	var n1 := 7.5625
	var d1 := 2.75
	if t < 1.0 / d1:
		return n1 * t * t
	elif t < 2.0 / d1:
		t -= 1.5 / d1
		return n1 * t * t + 0.75
	elif t < 2.5 / d1:
		t -= 2.25 / d1
		return n1 * t * t + 0.9375
	t -= 2.625 / d1
	return n1 * t * t + 0.984375
