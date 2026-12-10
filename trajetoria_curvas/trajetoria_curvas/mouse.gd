extends Node2D
## O "ratinho": desenhado so com formas basicas. Olha para +X (a rotacao e feita pelo main).

func _draw() -> void:
	var body := Color(0.75, 0.75, 0.8)
	var pink := Color(0.95, 0.6, 0.7)
	# cauda
	draw_polyline(PackedVector2Array([Vector2(-16, 0), Vector2(-24, 6), Vector2(-32, -4), Vector2(-40, 4)]), pink, 2.0)
	# corpo (elipse = circulo escalado)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.4, 1.0))
	draw_circle(Vector2.ZERO, 12.0, body)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# orelhas
	draw_circle(Vector2(6, -11), 6.0, pink)
	draw_circle(Vector2(6, 11), 6.0, pink)
	# focinho, olhos
	draw_circle(Vector2(18, 0), 3.0, Color(0.15, 0.15, 0.15))
	draw_circle(Vector2(10, -4), 1.8, Color.BLACK)
	draw_circle(Vector2(10, 4), 1.8, Color.BLACK)
