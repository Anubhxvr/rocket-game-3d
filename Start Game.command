#!/bin/zsh
cd "$(dirname "$0")" || exit 1
if command -v godot >/dev/null 2>&1; then
  exec godot --path "$PWD"
elif [[ -x "$HOME/.local/bin/godot" ]]; then
  exec "$HOME/.local/bin/godot" --path "$PWD"
else
  echo 'Open project.godot in Godot 4.7.2 and press F5.'
  read -r
fi
