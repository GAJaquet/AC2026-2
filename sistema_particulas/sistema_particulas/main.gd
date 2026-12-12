extends Node2D
## Interface de demonstracao.
##   E        : proximo emissor (pontual, area, anel, mouse)
##   B / Shift+B : proximo / anterior comportamento de evolucao (cada um SOZINHO; o ultimo e o combinado)
##   D        : proximo criterio de morte
##   M        : modo de nascimento (continuo / rajadas / so ao clicar)
##   Clique esq. : solta uma rajada       Espaco: pausa      C: limpa

const Behaviors = preload("res://behaviors.gd")
const Emitters = preload("res://emitters.gd")
const Deaths = preload("res://deaths.gd")

var preset_index := 0
var paused := false

@onready var ps: Node2D = $ParticleSystem
@onready var hud: Label = $HUD/Label


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.07, 0.08, 0.1))
	set_preset(Behaviors.preset_count() - 1) # comeca no combinado
	update_hud()


func set_preset(i: int) -> void:
	var n := Behaviors.preset_count()
	preset_index = ((i % n) + n) % n
	ps.active_behaviors = Behaviors.preset_ids(preset_index)


func cycle_preset(dir: int = 1) -> void:
	set_preset(preset_index + dir)


func cycle_emitter() -> void:
	ps.emitter_type = (ps.emitter_type + 1) % Emitters.NAMES.size()


func cycle_death() -> void:
	ps.death_mode = (ps.death_mode + 1) % Deaths.NAMES.size()


func cycle_timing() -> void:
	ps.set_timing((ps.timing + 1) % ps.TIMING_NAMES.size())


func toggle_pause() -> void:
	paused = not paused


func clear_all() -> void:
	ps.clear_particles()


func _process(delta: float) -> void:
	if not paused:
		ps.step(delta)
	update_hud()


func update_hud() -> void:
	var extra := ""
	var req: Array = Deaths.required_behaviors(ps.death_mode)
	if not req.is_empty():
		extra = "  (liga automaticamente: %s)" % Behaviors.NAMES[req[0]]
	hud.text = "Emissor [E]: %s\nNascimento [M]: %s\nEvolucao [B]: %s\nMorte [D]: %s%s\n" % [
		Emitters.NAMES[ps.emitter_type], ps.TIMING_NAMES[ps.timing],
		Behaviors.preset_name(preset_index), Deaths.NAMES[ps.death_mode], extra
	] + "Vivas: %d   Nasceram: %d   Morreram: %d%s\n" % [
		ps.get_alive_count(), ps.total_born, ps.total_died, "   [PAUSADO]" if paused else ""
	] + "Clique: rajada | Espaco: pausa | C: limpa"


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_E: cycle_emitter()
			KEY_B: cycle_preset(-1 if event.shift_pressed else 1)
			KEY_D: cycle_death()
			KEY_M: cycle_timing()
			KEY_SPACE: toggle_pause()
			KEY_C: clear_all()
	elif event is InputEventMouseMotion:
		ps.ctx["mouse"] = event.position
		ps.ctx["attractor"] = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		ps.ctx["mouse"] = event.position
		ps.ctx["attractor"] = event.position
		ps.emit(ps.burst_count)
