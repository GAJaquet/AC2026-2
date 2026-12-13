extends Node2D
## Liga musica -> analisador de espectro -> jogo.
##   Mouse / setas : mover a nave (tiro automatico)     R: reiniciar
##   F1: painel "o que o espectro esta controlando"     S: alternar espectro REAL / SINTETICO
## Para usar sua musica: coloque music/track.ogg (ou .mp3/.wav) na pasta; ela tem prioridade sobre demo.wav.

const Analyzer = preload("res://spectrum_analyzer.gd")
const Mapping = preload("res://mapping.gd")
const TRACKS := ["res://music/track.ogg", "res://music/track.mp3", "res://music/track.wav", "res://music/demo.wav"]
const BUS := "Music"

var analyzer = Analyzer.new()
var use_synthetic := false
var show_report := true
var _inst = null
var _clock := 0.0

@onready var game: Node2D = $Game
@onready var player: AudioStreamPlayer = $Music
@onready var hud: Label = $HUD/Label


func _ready() -> void:
	_setup_audio()
	update_hud()


func _setup_audio() -> void:
	var idx := AudioServer.get_bus_index(BUS)
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, BUS)
		var fx := AudioEffectSpectrumAnalyzer.new()
		fx.buffer_length = 0.1
		fx.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_2048
		AudioServer.add_bus_effect(idx, fx)
	_inst = AudioServer.get_bus_effect_instance(idx, 0)
	for path in TRACKS:
		if ResourceLoader.exists(path):
			player.stream = load(path)
			break
	player.bus = BUS
	if player.stream != null:
		player.finished.connect(player.play) # repete a musica
		player.play()
	else:
		use_synthetic = true


func current_raw(dt: float) -> PackedFloat32Array:
	_clock += dt
	if use_synthetic or _inst == null:
		return Analyzer.synthetic_raw(_clock)
	return Analyzer.sample_instance(_inst)


func _process(delta: float) -> void:
	analyzer.feed(current_raw(delta), delta)
	game.step(delta, analyzer)
	var d := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	if d != Vector2.ZERO:
		game.player_target += d * 500.0 * delta
	update_hud()


func update_hud() -> void:
	var t := "Pontos: %d    Vidas: %d    Espectro: %s%s\n" % [game.score, game.lives, "SINTETICO" if use_synthetic else "REAL (musica)", "    GAME OVER - R reinicia" if game.game_over else ""]
	if show_report:
		t += Mapping.report(analyzer)
	else:
		t += "F1: mostrar mapeamento"
	hud.text = t


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		game.player_target = event.position
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_R: game.restart()
			KEY_F1: show_report = not show_report
			KEY_S: use_synthetic = not use_synthetic
