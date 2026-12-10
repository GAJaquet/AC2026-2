extends Node2D
## Sistema de trajetoria baseado em curvas parametricas.
##
## Pontos de controle: filhos Marker2D do no "ControlPoints".
##   - No EDITOR: duplique/adicione Marker2D dentro de ControlPoints (ordem da arvore = ordem da curva).
##   - Em EXECUCAO: clique esquerdo no vazio = adiciona, arrastar = move, clique direito = remove.
##
## Teclas: 1 = linear | 2 = cubica (B-spline) | 3 = mostrar as duas | ESPACO = pausa | R = reinicia

const Curves = preload("res://curves.gd")
const PathSampler = preload("res://path_sampler.gd")

const SAMPLES_PER_SEGMENT := 48
const PICK_RADIUS := 14.0
const COLOR_LINEAR := Color(1.0, 0.6, 0.15)
const COLOR_CUBIC := Color(0.25, 0.85, 1.0)

@export var speed := 220.0 ## px/s
## Curva que o ratinho segue (Curves.Type): 0 = linear, 1 = cubica
@export var curve_type: int = Curves.Type.CUBIC_BSPLINE
@export var show_both := true

var paused := false
var distance := 0.0
var direction := 1.0

var _sampler = PathSampler.new()
var _polylines := {} # Type -> PackedVector2Array
var _cached_points := PackedVector2Array()
var _drag_index := -1

@onready var control_root: Node2D = $ControlPoints
@onready var mouse_node: Node2D = $Mouse
@onready var hud_label: Label = $HUD/Label


func _ready() -> void:
	rebuild()
	step(0.0)


# ---------------------------------------------------------------- pontos de controle
func get_control_points() -> PackedVector2Array:
	var out := PackedVector2Array()
	for c in control_root.get_children():
		if c is Marker2D:
			out.append(c.position)
	return out


func add_control_point(pos: Vector2) -> Marker2D:
	var m := Marker2D.new()
	m.position = pos
	m.name = "P%d" % control_root.get_child_count()
	control_root.add_child(m)
	rebuild()
	return m


func remove_control_point(index: int) -> bool:
	var markers := _markers()
	if index < 0 or index >= markers.size() or markers.size() <= 2:
		return false
	markers[index].free()
	rebuild()
	return true


func _markers() -> Array:
	return control_root.get_children().filter(func(c): return c is Marker2D)


func _pick(pos: Vector2) -> int:
	var pts := get_control_points()
	var best := -1
	var best_d := PICK_RADIUS
	for i in range(pts.size()):
		var d := pts[i].distance_to(pos)
		if d <= best_d:
			best_d = d
			best = i
	return best


# ---------------------------------------------------------------- curvas / trajetoria
func rebuild() -> void:
	_cached_points = get_control_points()
	_polylines[Curves.Type.LINEAR] = Curves.sample(_cached_points, Curves.Type.LINEAR, SAMPLES_PER_SEGMENT)
	_polylines[Curves.Type.CUBIC_BSPLINE] = Curves.sample(_cached_points, Curves.Type.CUBIC_BSPLINE, SAMPLES_PER_SEGMENT)
	_sampler.build(_polylines[curve_type])
	distance = clampf(distance, 0.0, _sampler.length)
	queue_redraw()


func set_curve_type(type: int) -> void:
	curve_type = type
	rebuild()


func set_mode(key: int) -> void: ## 1, 2 ou 3 (ver cabecalho)
	match key:
		1:
			show_both = false
			set_curve_type(Curves.Type.LINEAR)
		2:
			show_both = false
			set_curve_type(Curves.Type.CUBIC_BSPLINE)
		3:
			show_both = true
			rebuild()


func get_path_length() -> float:
	return _sampler.length


func get_polyline(type: int) -> PackedVector2Array:
	return _polylines[type]


## Avanca a simulacao `delta` segundos (usado por _process e pelos testes).
func step(delta: float) -> void:
	if get_control_points() != _cached_points:
		rebuild() # pontos movidos/adicionados (editor remoto, arraste, etc.)
	if not paused and _sampler.length > 0.0:
		distance += speed * delta * direction
		if distance >= _sampler.length:
			distance = _sampler.length
			direction = -1.0
		elif distance <= 0.0:
			distance = 0.0
			direction = 1.0
	mouse_node.position = _sampler.position_at(distance)
	var ang := _sampler.tangent_at(distance).angle()
	mouse_node.rotation = ang if direction > 0.0 else ang + PI
	_update_hud()


func _process(delta: float) -> void:
	step(delta)
	queue_redraw()


# ---------------------------------------------------------------- entrada
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: set_mode(1)
			KEY_2: set_mode(2)
			KEY_3: set_mode(3)
			KEY_SPACE: paused = not paused
			KEY_R:
				distance = 0.0
				direction = 1.0
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_drag_index = _pick(event.position)
				if _drag_index == -1:
					add_control_point(event.position)
			else:
				_drag_index = -1
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			remove_control_point(_pick(event.position))
	elif event is InputEventMouseMotion and _drag_index != -1:
		var markers := _markers()
		if _drag_index < markers.size():
			markers[_drag_index].position = event.position
			rebuild()


# ---------------------------------------------------------------- desenho
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(1152, 648)), Color(0.12, 0.13, 0.16))
	var pts := get_control_points()
	if pts.size() >= 2:
		draw_polyline(pts, Color(1, 1, 1, 0.15), 1.0) # poligono de controle
	var types := [Curves.Type.LINEAR, Curves.Type.CUBIC_BSPLINE]
	for t in types:
		var shown: bool = show_both or t == curve_type
		if not shown or _polylines[t].size() < 2:
			continue
		var col: Color = COLOR_LINEAR if t == Curves.Type.LINEAR else COLOR_CUBIC
		var width := 3.0 if t == curve_type else 1.5
		draw_polyline(_polylines[t], col, width, true)
	var font := ThemeDB.fallback_font
	for i in range(pts.size()):
		draw_circle(pts[i], 7.0, Color(0.95, 0.95, 0.95))
		draw_circle(pts[i], 5.0, Color(0.85, 0.2, 0.3))
		draw_string(font, pts[i] + Vector2(10, -10), str(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 14)


func _update_hud() -> void:
	hud_label.text = "Ratinho segue: %s   |   pontos: %d   |   comprimento: %.0f px%s\n" % [
		Curves.type_name(curve_type), _cached_points.size(), _sampler.length, "   [PAUSADO]" if paused else ""
	] + "[1] linear (laranja)  [2] cubica B-spline (azul)  [3] mostrar as duas  [ESPACO] pausa  [R] reinicia\n" \
	  + "Clique esq. no vazio: adiciona ponto | arrastar: move | clique dir.: remove"
