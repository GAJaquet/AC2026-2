extends RefCounted
## Tabela de comprimento de arco: permite andar pela curva com velocidade CONSTANTE
## (o parametro t da curva, sozinho, nao da velocidade constante).

var points := PackedVector2Array()
var cumulative := PackedFloat64Array()
var length := 0.0


func build(polyline: PackedVector2Array) -> void:
	points = polyline
	cumulative = PackedFloat64Array()
	cumulative.resize(points.size())
	length = 0.0
	for i in range(points.size()):
		if i > 0:
			length += points[i].distance_to(points[i - 1])
		cumulative[i] = length


func _segment_index(d: float) -> int:
	var lo := 0
	var hi := points.size() - 2
	while lo < hi:
		var mid := (lo + hi) / 2
		if cumulative[mid + 1] < d:
			lo = mid + 1
		else:
			hi = mid
	return lo


func position_at(d: float) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	if points.size() == 1:
		return points[0]
	d = clampf(d, 0.0, length)
	var i := _segment_index(d)
	var seg := cumulative[i + 1] - cumulative[i]
	if seg <= 1e-9:
		return points[i]
	return points[i].lerp(points[i + 1], (d - cumulative[i]) / seg)


func tangent_at(d: float) -> Vector2:
	if points.size() < 2:
		return Vector2.RIGHT
	d = clampf(d, 0.0, length)
	var i := _segment_index(d)
	var v := points[i + 1] - points[i]
	# pula trechos de comprimento zero (pontos repetidos)
	while v.length_squared() < 1e-12 and i < points.size() - 2:
		i += 1
		v = points[i + 1] - points[i]
	if v.length_squared() < 1e-12:
		return Vector2.RIGHT
	return v.normalized()
