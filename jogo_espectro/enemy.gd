extends RefCounted
## Inimigo / obstaculo "sintonizado" em uma banda do espectro.

var kind := 0
var band := 0            # banda que controla este inimigo
var hp := 1
var start := Vector2.ZERO
var target := Vector2.ZERO
var p := 0.0             # progresso bruto 0..1 (avanca mais rapido com a energia da banda)
var duration := 3.0
var easing := 0
var traj := 0
var base_amp := 0.0
var base_size := 10.0
var pos := Vector2.ZERO
var rot := 0.0
var size := 10.0         # raio atual (pulsa)
var color := Color.WHITE
var trail: Array = []
var alive := true
