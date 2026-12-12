extends RefCounted
## FASE 3 - MORTE: criterios. Particula morta nao evolui nem e desenhada (sai da lista).
##  LIFETIME  : acabou o tempo de vida
##  INVISIBLE : ficou totalmente transparente (liga o comportamento FADE automaticamente)
##  OFFSCREEN : saiu da area visivel
##  TOO_SMALL : encolheu ate sumir (liga SIZE_CURVE automaticamente)
## Nos 3 ultimos o tempo de vida NAO mata; so existe uma trava de seguranca (max_age) contra vazamento.

const Behaviors = preload("res://behaviors.gd")

enum Mode { LIFETIME, INVISIBLE, OFFSCREEN, TOO_SMALL }
const NAMES := ["Fim do tempo de vida", "Totalmente transparente", "Saiu da tela", "Encolheu ate sumir"]


static func should_die(mode: int, p, ctx: Dictionary) -> bool:
	if p.age >= float(ctx.get("max_age", 20.0)):
		return true # trava de seguranca
	match mode:
		Mode.LIFETIME:
			return p.age >= p.lifetime
		Mode.INVISIBLE:
			return p.alpha <= 0.01
		Mode.OFFSCREEN:
			var b: Rect2 = ctx["bounds"]
			return not b.has_point(p.pos)
		Mode.TOO_SMALL:
			return p.size <= 0.5
	return false


static func required_behaviors(mode: int) -> Array:
	match mode:
		Mode.INVISIBLE:
			return [Behaviors.Id.FADE]
		Mode.TOO_SMALL:
			return [Behaviors.Id.SIZE_CURVE]
	return []
