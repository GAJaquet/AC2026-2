# Suzanne com Shape Keys: Blender → glTF → Godot 4.3+

## O que foi feito
1. **Blender** (`blender/build_suzanne.py`, roda com `blender -b -P` ou com o módulo `bpy`):
   - Suzanne subdividida (2012 vértices) com 3 shape keys além da Basis:
     **Inflar** (infla 0,25 ao longo da normal), **Esticar** (z ×1,5, x/y ×0,8), **Torcer** (giro em Z proporcional à altura).
   - Animação na timeline (quadros 1–96, 24 fps, action `ShapeKeyDemo`) com keyframes no valor de cada shape key.
   - Exporta `models/suzanne.glb` (usado no jogo) e `models/suzanne.fbx`; salva `blender/suzanne.blend`.
2. **Godot**: `models/suzanne.glb` é importado e instanciado em `main.tscn`; `main.gd` faz:
   - **Roda a animação da timeline** do Blender em loop (AnimationPlayer importado).
   - **Altera os pesos** das shape keys por **mouse** (3 sliders, botões) ou **teclado**.

## Controles
| Entrada | Ação |
|---|---|
| Sliders (mouse) | peso de Inflar / Esticar / Torcer (0 a 1) |
| Q / A, W / S, E / D | Inflar, Esticar, Torcer: +0,05 / −0,05 |
| Espaço ou botão | alterna **timeline ↔ manual** (retoma de onde parou) |
| R ou botão "Zerar pesos" | zera os pesos (modo manual) |
| Arrastar o botão esquerdo no vazio | gira o modelo |

Mexer em qualquer peso pausa a timeline (modo MANUAL); com a timeline tocando, os sliders acompanham a animação.

## Observações técnicas
- Sem o `.gdignore` em `blender/`, o Godot tenta importar o `.blend` e a importação trava; por isso a pasta é ignorada.
- O exportador glTF grava o tempo como `quadro/24` (quadro 24 = 1,0 s); o Godot reamostra e a animação dura ~4,0 s.
- Na trilha, as animações se sobrepõem de propósito (ex.: no quadro 56 Esticar = 1 e Torcer já está subindo).

## Testes
    ./run_tests.sh        # (BLENDER_PY e GODOT apontam para seus executáveis)
ou separadamente:

    python tests/test_blender.py                                                   # requer módulo bpy
    godot --headless --path . --import
    godot --headless --path . --script res://tests/run_tests.gd

- `tests/test_blender.py` (45 verificações): shape keys e deslocamentos, keyframes/fcurves, pesos avaliados por quadro,
  malha avaliada deformando, conteúdo binário do `.glb` (morph targets, nomes, canal `weights`, 96 amostras × 3 pesos),
  FBX válido e reimportação do `.glb` no Blender.
- `tests/run_tests.gd` (70 verificações): importação do glb/fbx, geometria das 3 shape keys, trilhas e valores da timeline
  por quadro, loop, API de pesos (limites 0–1), teclado, sliders, clique real do mouse, botões, giro com o mouse,
  alternância timeline↔manual e execução com frames renderizados.
