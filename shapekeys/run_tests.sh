#!/usr/bin/env bash
# Roda as duas baterias: Blender (reconstroi e valida os arquivos) e Godot (importa e testa o programa).
# Uso: BLENDER_PY=/caminho/python-com-bpy GODOT=/caminho/godot ./run_tests.sh
set -e
BLENDER_PY=${BLENDER_PY:-python3}
GODOT=${GODOT:-godot}
cd "$(dirname "$0")"
echo "### Testes Blender"; "$BLENDER_PY" tests/test_blender.py
echo "### Importando no Godot"; "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
echo "### Testes Godot"; "$GODOT" --headless --path . --script res://tests/run_tests.gd
