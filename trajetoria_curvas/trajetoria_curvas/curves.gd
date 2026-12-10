extends RefCounted
## Curvas parametricas (funcoes puras, sem estado).
##
## Todas recebem os pontos de controle e um parametro global t em [0, 1]:
##  - LINEAR        : interpolacao linear por partes (passa por TODOS os pontos, continuidade C0).
##  - CUBIC_BSPLINE : B-spline cubica uniforme "clamped" (continuidade C2, aproxima os pontos:
##                    comeca no primeiro, termina no ultimo e e "puxada" pelos intermediarios).
## (Catmull-Rom nao e usada de proposito.)

enum Type { LINEAR, CUBIC_BSPLINE }

## Numero de segmentos (trechos polinomiais) da curva para n pontos de controle.
static func segment_count(n: int, type: int) -> int:
	if n < 2:
		return 0
	if type == Type.LINEAR:
		return n - 1
	return n + 1 # B-spline clamped: pontos de ponta repetidos 2x extras


## Pesos da base B-spline cubica uniforme em u in [0,1] (somam sempre 1).
static func bspline_weights(u: float) -> PackedFloat64Array:
	var u2 := u * u
	var u3 := u2 * u
	var w := PackedFloat64Array()
	w.resize(4)
	w[0] = (1.0 - u) * (1.0 - u) * (1.0 - u) / 6.0
	w[1] = (3.0 * u3 - 6.0 * u2 + 4.0) / 6.0
	w[2] = (-3.0 * u3 + 3.0 * u2 + 3.0 * u + 1.0) / 6.0
	w[3] = u3 / 6.0
	return w


## Um segmento da B-spline cubica uniforme definido por 4 pontos de controle consecutivos.
static func bspline_segment(a: Vector2, b: Vector2, c: Vector2, d: Vector2, u: float) -> Vector2:
	var w := bspline_weights(u)
	return a * w[0] + b * w[1] + c * w[2] + d * w[3]


static func linear_point(pts: PackedVector2Array, t: float) -> Vector2:
	var n := pts.size()
	if n == 0:
		return Vector2.ZERO
	if n == 1:
		return pts[0]
	var s := clampf(t, 0.0, 1.0) * float(n - 1)
	var i := mini(int(floor(s)), n - 2)
	return pts[i].lerp(pts[i + 1], s - float(i))


static func bspline_point(pts: PackedVector2Array, t: float) -> Vector2:
	var n := pts.size()
	if n == 0:
		return Vector2.ZERO
	if n == 1:
		return pts[0]
	var segs := n + 1
	var s := clampf(t, 0.0, 1.0) * float(segs)
	var i := mini(int(floor(s)), segs - 1)
	var u := s - float(i)
	# "clamped": indices fora do intervalo repetem o ponto da ponta
	var a := pts[clampi(i - 2, 0, n - 1)]
	var b := pts[clampi(i - 1, 0, n - 1)]
	var c := pts[clampi(i, 0, n - 1)]
	var d := pts[clampi(i + 1, 0, n - 1)]
	return bspline_segment(a, b, c, d, u)


static func point_at(pts: PackedVector2Array, type: int, t: float) -> Vector2:
	if type == Type.LINEAR:
		return linear_point(pts, t)
	return bspline_point(pts, t)


## Gera a polilinha (pontos da trajetoria) com `per_segment` amostras por trecho.
static func sample(pts: PackedVector2Array, type: int, per_segment: int = 32) -> PackedVector2Array:
	var out := PackedVector2Array()
	var segs := segment_count(pts.size(), type)
	if segs == 0:
		if pts.size() == 1:
			out.append(pts[0])
		return out
	var total := segs * per_segment
	for k in range(total + 1):
		out.append(point_at(pts, type, float(k) / float(total)))
	return out


static func type_name(type: int) -> String:
	return "Linear" if type == Type.LINEAR else "Cubica (B-spline)"
