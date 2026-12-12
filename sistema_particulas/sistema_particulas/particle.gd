extends RefCounted
## Dados de UMA particula (so atributos; a logica fica em behaviors.gd / particle_system.gd).

enum Shape { CIRCLE, SQUARE, TRIANGLE }

var pos := Vector2.ZERO
var vel := Vector2.ZERO
var origin := Vector2.ZERO       # onde nasceu
var base_dir := Vector2.RIGHT    # direcao inicial
var age := 0.0
var lifetime := 2.0
var color := Color(0.4, 0.8, 1.0)  # RGB (alpha fica separado)
var alpha := 1.0
var size := 8.0
var base_size := 8.0
var rotation := 0.0
var spin := 0.0                  # velocidade angular (rad/s)
var phase := 0.0                 # fase aleatoria (usada pela onda senoidal)
var shape: int = Shape.CIRCLE


## Fracao de vida decorrida, limitada a [0, 1].
func life_t() -> float:
	if lifetime <= 0.0:
		return 1.0
	return clampf(age / lifetime, 0.0, 1.0)
