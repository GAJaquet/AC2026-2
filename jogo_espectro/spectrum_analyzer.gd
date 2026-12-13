extends RefCounted
## Transforma o espectro de frequencia da musica em 8 bandas normalizadas (0..1) + nivel + deteccao de batida.
## Entrada real: AudioEffectSpectrumAnalyzerInstance (sample_instance). Entrada de teste/fallback: synthetic_raw().

const BANDS := 8
const EDGES := [20.0, 60.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 6000.0, 10000.0] # Hz
const NAMES := ["sub-grave 20-60Hz", "grave 60-250Hz", "medio-grave 250-500Hz", "medio 0.5-1kHz",
	"medio-agudo 1-2kHz", "presenca 2-4kHz", "brilho 4-6kHz", "ar 6-10kHz"]
## Compensa a queda natural de energia nos agudos (dB somados antes de normalizar)
const TILT_DB := [0.0, 0.0, 2.0, 4.0, 6.0, 8.0, 10.0, 12.0]
const MIN_DB := -60.0
const MAX_DB := -12.0
const ATTACK := 40.0   # 1/s: sobe rapido
const RELEASE := 7.0   # 1/s: cai devagar (evita tremedeira)

var raw := PackedFloat32Array()      # normalizado, sem suavizacao
var bands := PackedFloat32Array()    # normalizado, suavizado (attack/release)
var level := 0.0                     # media das bandas
var centroid := 0.0                  # "brilho": posicao media da energia (0 = grave, 1 = agudo)
var beat := false                    # true SO no frame em que uma batida foi detectada
var beat_strength := 0.0             # 0..1
var beat_count := 0
var time := 0.0

var _bass_avg := 0.0
var _prev_bass := 0.0
var _cooldown := 0.0


func _init() -> void:
	raw.resize(BANDS)
	bands.resize(BANDS)


## Le o analisador de espectro do Godot e devolve as bandas normalizadas (0..1).
static func sample_instance(inst) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(BANDS)
	for i in range(BANDS):
		var m: float = inst.get_magnitude_for_frequency_range(EDGES[i], EDGES[i + 1], 1).length() # 1 = MAGNITUDE_MAX
		out[i] = normalize_magnitude(m, i)
	return out


static func normalize_magnitude(m: float, band: int) -> float:
	var db := linear_to_db(maxf(m, 1e-9)) + float(TILT_DB[band])
	return clampf((db - MIN_DB) / (MAX_DB - MIN_DB), 0.0, 1.0)


## Espectro artificial (120 BPM: bumbo, caixa, chimbal, melodia) - fallback sem audio e base dos testes.
static func synthetic_raw(t: float) -> PackedFloat32Array:
	var beat_t := fposmod(t, 0.5)
	var kick := exp(-beat_t * 9.0)
	var snare := exp(-fposmod(t - 0.5, 1.0) * 14.0)
	var hat := exp(-fposmod(t, 0.25) * 40.0)
	var lead := 0.5 + 0.5 * sin(t * TAU * 2.0)
	var out := PackedFloat32Array([
		0.05 + 0.9 * kick,
		0.15 + 0.8 * kick,
		0.10 + 0.4 * snare + 0.2 * kick,
		0.10 + 0.3 * lead + 0.3 * snare,
		0.10 + 0.5 * lead,
		0.05 + 0.4 * snare + 0.3 * lead,
		0.05 + 0.6 * hat,
		0.02 + 0.8 * hat])
	return out


## Injeta bandas ja normalizadas (sem suavizar) - usado em testes e no modo sintetico.
func force(values: Array) -> void:
	for i in range(BANDS):
		raw[i] = clampf(float(values[i]), 0.0, 1.0)
		bands[i] = raw[i]
	_update_summary()


func feed(values: PackedFloat32Array, dt: float) -> void:
	time += dt
	for i in range(BANDS):
		var r := clampf(values[i], 0.0, 1.0)
		raw[i] = r
		var rate := ATTACK if r > bands[i] else RELEASE
		bands[i] = lerpf(bands[i], r, 1.0 - exp(-rate * dt))
	_update_summary()
	_detect_beat(dt)


func _update_summary() -> void:
	var sum := 0.0
	var weighted := 0.0
	for i in range(BANDS):
		sum += bands[i]
		weighted += bands[i] * float(i)
	level = sum / float(BANDS)
	centroid = (weighted / sum) / float(BANDS - 1) if sum > 1e-6 else 0.0


## Batida = energia grave sobe de repente acima da media recente (onset), com intervalo minimo de 0.2s.
func _detect_beat(dt: float) -> void:
	var bass := maxf(raw[0], raw[1])
	beat = false
	_cooldown -= dt
	if bass > _bass_avg * 1.25 + 0.08 and bass > _prev_bass + 0.02 and _cooldown <= 0.0:
		beat = true
		beat_strength = clampf((bass - _bass_avg) / 0.6, 0.0, 1.0)
		beat_count += 1
		_cooldown = 0.2
	_bass_avg += (bass - _bass_avg) * (1.0 - exp(-dt * 1.5))
	_prev_bass = bass
