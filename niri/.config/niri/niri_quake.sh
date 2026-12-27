#!/bin/sh

niri msg action close-window --id $(niri msg -j windows | jq -c '.[]|select( .app_id == "quake-term").id') ||
  niri msg action spawn -- foot -a quake-term -e tmux new-session -A -s quake
