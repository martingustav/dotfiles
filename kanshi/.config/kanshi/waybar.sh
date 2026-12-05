#!/bin/sh
pkill -x waybar
sleep 0.5
exec waybar -c "$HOME/.config/waybar/$1"
