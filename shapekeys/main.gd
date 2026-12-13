extends Node3D
## Suzanne com 3 shape keys (importada do Blender).
##  1) Roda a animacao feita na timeline do Blender ("ShapeKeyDemo") em loop.
##  2) Permite alterar o peso de cada shape key com o MOUSE (sliders) ou o TECLADO.
##
## Teclas:  Q/A = Inflar +/-   W/S = Esticar +/-   E/D = Torcer +/-
##          ESPACO = alterna timeline <-> manual     R = zera os pesos (modo manual)
## Mouse :  arrastar um slider (ou clicar nos botoes) | arrastar com o botao esquerdo no vazio gira o modelo
## Mexer num peso pausa a timeline (modo MANUAL); ESPACO / botao retoma a animacao de onde parou.

const KEY_STEP := 0.05
const KEYS_UP := [KEY_Q, KEY_W, KEY_E]
const KEYS_DOWN := [KEY_A, KEY_S, KEY_D]

var mesh: MeshInstance3D
var anim: AnimationPlayer
var anim_name := ""
var manual := false
var shape_names: Array[String] = []
var sliders: Array[HSlider] = []
var value_labels: Array[Label] = []
var play_button: Button
var reset_button: Button
var status_label: Label

@onready var model: Node3D = $Model


func _ready() -> void:
	mesh = _find_mesh(model)
	anim = _find_anim(model)
	if mesh != null:
		for i in range(mesh.mesh.get_blend_shape_count()):
			shape_names.append(String(mesh.mesh.get_blend_shape_name(i)))
	_build_ui()
	if anim != null:
		for n in anim.get_animation_list():
			if n != "RESET":
				anim_name = n
				break
		if anim_name != "":
			anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
			anim.play(anim_name)
	_refresh_ui()


# ----------------------------------------------------------------- busca de nos no modelo importado
func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and n.mesh != null and n.mesh.get_blend_shape_count() > 0:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_anim(c)
		if r != null:
			return r
	return null


# ----------------------------------------------------------------- API (usada por UI, teclado e testes)
func get_weight(i: int) -> float:
	return mesh.get_blend_shape_value(i)


## Define o peso (0..1) de uma shape key. Entra em modo MANUAL (pausa a timeline).
func set_weight(i: int, v: float) -> void:
	enter_manual()
	mesh.set_blend_shape_value(i, clampf(v, 0.0, 1.0))
	_refresh_ui()


func add_weight(i: int, delta: float) -> void:
	set_weight(i, get_weight(i) + delta)


func enter_manual() -> void:
	if anim != null and anim.is_playing():
		anim.pause()
	manual = true


func play_timeline() -> void:
	manual = false
	if anim != null and anim_name != "":
		anim.play(anim_name) # se estava pausada nesta animacao, continua de onde parou
	_refresh_ui()


func toggle_mode() -> void:
	if manual:
		play_timeline()
	else:
		enter_manual()
		_refresh_ui()


func reset_weights() -> void:
	enter_manual()
	for i in range(shape_names.size()):
		mesh.set_blend_shape_value(i, 0.0)
	_refresh_ui()


# ----------------------------------------------------------------- UI
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Shape keys da Suzanne"
	box.add_child(title)
	for i in range(shape_names.size()):
		var row := HBoxContainer.new()
		box.add_child(row)
		var lbl := Label.new()
		lbl.text = "%s  [%s/%s]" % [shape_names[i], char(KEYS_UP[i]), char(KEYS_DOWN[i])]
		lbl.custom_minimum_size = Vector2(150, 0)
		row.add_child(lbl)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.01
		s.custom_minimum_size = Vector2(240, 24)
		s.value_changed.connect(_on_slider_changed.bind(i))
		row.add_child(s)
		sliders.append(s)
		var vl := Label.new()
		vl.custom_minimum_size = Vector2(44, 0)
		row.add_child(vl)
		value_labels.append(vl)
	var brow := HBoxContainer.new()
	box.add_child(brow)
	play_button = Button.new()
	play_button.pressed.connect(toggle_mode)
	brow.add_child(play_button)
	reset_button = Button.new()
	reset_button.text = "Zerar pesos"
	reset_button.pressed.connect(reset_weights)
	brow.add_child(reset_button)
	status_label = Label.new()
	box.add_child(status_label)
	var help := Label.new()
	help.text = "ESPACO: timeline/manual   R: zera   arrastar no vazio: gira"
	help.modulate = Color(1, 1, 1, 0.6)
	box.add_child(help)


func _on_slider_changed(v: float, i: int) -> void:
	# so dispara por acao do usuario (a sincronizacao usa set_value_no_signal)
	set_weight(i, v)


func _refresh_ui() -> void:
	if mesh == null or sliders.is_empty():
		return
	for i in range(sliders.size()):
		var w := mesh.get_blend_shape_value(i)
		sliders[i].set_value_no_signal(w)
		value_labels[i].text = "%.2f" % w
	play_button.text = "Reproduzir timeline" if manual else "Pausar (modo manual)"
	var pos := anim.current_animation_position if anim != null else 0.0
	status_label.text = "Modo: %s   |   timeline: %.2fs  (quadro %d)" % [
		"MANUAL" if manual else "TIMELINE (%s)" % anim_name, pos, int(round(pos * 24.0))]


func _process(_delta: float) -> void:
	if not manual:
		_refresh_ui() # sliders acompanham a animacao


# ----------------------------------------------------------------- entrada
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if k == KEY_SPACE:
			toggle_mode()
		elif k == KEY_R:
			reset_weights()
		else:
			for i in range(shape_names.size()):
				if k == KEYS_UP[i]:
					add_weight(i, KEY_STEP)
				elif k == KEYS_DOWN[i]:
					add_weight(i, -KEY_STEP)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		model.rotate_y(event.relative.x * 0.01)
