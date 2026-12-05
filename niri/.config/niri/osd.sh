#!/bin/sh
# Usage: osd.sh vol-up|vol-down|vol-mute|bright-up|bright-down

osd() { # tag, percent, label
    notify-send -t 1500 \
	-h "string:x-canonical-private-synchronous:$1" \
	-h "int:value:$2" "$3"
}

show_vol() {
    out=$(wpctl get-volume @DEFAULT_AUDIO_SINK@)
    v=$(echo "$out" | awk '{printf "%d", $2*100+0.5}')
    case "$out" in
	*MUTED*) osd volume 0 "Volume muted" ;;
	*)       osd volume "$v" "Volume ${v}%" ;;
    esac
}

show_bright() {
    b=$(brightnessctl --class=backlight -m | cut -d, -f4 | tr -d %)
    osd brightness "$b" "Brightness ${b}%"
}

case "$1" in
    vol-up)      wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.05+ -l 1.0; show_vol ;;
    vol-down)    wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.05-;        show_vol ;;
    vol-mute)    wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle;         show_vol ;;
    bright-up)   brightnessctl -q --class=backlight set +5%;        show_bright ;;
    bright-down) brightnessctl -q --class=backlight set 5%-;        show_bright ;;
esac
