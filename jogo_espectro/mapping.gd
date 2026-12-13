extends RefCounted
## MAPEAMENTO espectro -> parametros de animacao (todas funcoes puras; e = energia 0..1 de uma banda).
##
##  ESPECTRO                      PARAMETRO ANIMADO
##  banda dominante no spawn  ->  TIPO do inimigo (trajetoria + easing + tamanho base + resistencia)
##  energia da banda do inimigo-> velocidade (x1..x2.5), escala (x1..x1.8), transparencia (0.4..1),
##                                brilho da cor, velocidade de giro
##  energia dos medios        ->  amplitude da oscilacao lateral da trajetoria (x1..x2)
##  energia dos agudos        ->  tamanho do rastro (4..24 pontos), fagulhas ambiente (0..80/s)
##  energia do grave + BATIDA ->  spawn extra de inimigos, anel de choque, tremor de tela, cor de fundo
##  nivel geral (media)       ->  intervalo entre spawns (1.2s silencio .. 0.3s musica alta)
##  energia da banda na morte ->  numero (12..52) e velocidade (80..280) das particulas da explosao

const Easing = preload("res://easing.gd")
const Trajectory = preload("res://trajectory.gd")
const Analyzer = preload("res://spectrum_analyzer.gd")

enum Kind { BRUTE, WAVE, DART }
const KIND_NAMES := ["Bruto (grave)", "Onda (medios)", "Dardo (agudos)"]


static func dominant_band(bands: PackedFloat32Array) -> int:
	var best := 0
	for i in range(bands.size()):
		if bands[i] > bands[best] + 1e-6:
			best = i
	return best


static func kind_for_band(b: int) -> int:
	if b <= 1:
		return Kind.BRUTE
	if b <= 4:
		return Kind.WAVE
	return Kind.DART


static func kind_params(kind: int) -> Dictionary:
	match kind:
		Kind.BRUTE:
			return {"hp": 3, "size": 26.0, "duration": 4.5, "easing": Easing.Type.IN_CUBIC, "traj": Trajectory.Type.STRAIGHT, "amp": 0.0}
		Kind.WAVE:
			return {"hp": 2, "size": 18.0, "duration": 3.5, "easing": Easing.Type.IN_OUT_SINE, "traj": Trajectory.Type.SINE, "amp": 70.0}
		_:
			return {"hp": 1, "size": 11.0, "duration": 2.6, "easing": Easing.Type.OUT_BACK, "traj": Trajectory.Type.ZIGZAG, "amp": 45.0}


## Cor do espectro: grave = vermelho ... agudo = violeta
static func hue_for_band(b: int) -> float:
	return lerpf(0.0, 0.78, float(b) / float(Analyzer.BANDS - 1))


static func time_scale(e: float) -> float:
	return 1.0 + 1.5 * e


static func scale_factor(e: float) -> float:
	return 1.0 + 0.8 * e


static func alpha_for(e: float) -> float:
	return 0.4 + 0.6 * e


static func color_for(band: int, e: float) -> Color:
	return Color.from_hsv(hue_for_band(band), 0.85, 0.45 + 0.55 * e, alpha_for(e))


static func spin_speed(e: float) -> float:
	return e * 8.0


static func wave_amp(base: float, mid: float) -> float:
	return base * (1.0 + mid)


static func trail_length(high: float) -> int:
	return 4 + int(round(20.0 * high))


static func sparkle_rate(high: float) -> float:
	return 80.0 * high


static func explosion_count(e: float) -> int:
	return 12 + int(40.0 * e)


static func explosion_speed(e: float) -> float:
	return 80.0 + 200.0 * e


static func spawn_interval(level: float) -> float:
	return lerpf(1.2, 0.3, clampf(level * 2.0, 0.0, 1.0))


static func beat_spawn_count(strength: float) -> int:
	return 1 + int(round(2.0 * strength))


static func shake_amount(bass: float) -> float:
	return 8.0 * bass


static func ring_width(strength: float) -> float:
	return 2.0 + 8.0 * strength


static func background(bass: float, high: float) -> Color:
	return Color(0.04 + 0.16 * bass, 0.04 + 0.02 * bass + 0.05 * high, 0.08 + 0.10 * high)


static func mean_range(bands: PackedFloat32Array, from: int, to: int) -> float:
	var s := 0.0
	for i in range(from, to + 1):
		s += bands[i]
	return s / float(to - from + 1)


static func bass_energy(bands: PackedFloat32Array) -> float:
	return maxf(bands[0], bands[1])


static func mid_energy(bands: PackedFloat32Array) -> float:
	return mean_range(bands, 2, 4)


static func high_energy(bands: PackedFloat32Array) -> float:
	return mean_range(bands, 5, 7)


## Texto explicando, ao vivo, o que cada faixa do espectro esta controlando agora.
static func report(an) -> String:
	var b: PackedFloat32Array = an.bands
	var bass := bass_energy(b)
	var mid := mid_energy(b)
	var high := high_energy(b)
	var dom := dominant_band(b)
	return "GRAVE %.2f -> tremor %.1fpx, cor de fundo | batida: %s\n" % [bass, shake_amount(bass), "SIM" if an.beat else "nao"] \
		+ "MEDIOS %.2f -> amplitude da onda x%.2f\n" % [mid, 1.0 + mid] \
		+ "AGUDOS %.2f -> rastro %d pts, fagulhas %.0f/s\n" % [high, trail_length(high), sparkle_rate(high)] \
		+ "NIVEL %.2f -> novo inimigo a cada %.2fs | banda dominante: %s -> proximo inimigo: %s\n" % [an.level, spawn_interval(an.level), Analyzer.NAMES[dom], KIND_NAMES[kind_for_band(dom)]] \
		+ "Cada inimigo reage a SUA banda: velocidade x1..x2.5, tamanho x1..x1.8, alpha 0.4..1"
