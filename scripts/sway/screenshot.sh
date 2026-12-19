#!/bin/bash
# Usage: screenshot.sh area|full
case "$1" in
    area)
        geom=$(slurp) || exit 0
        grim -g "$geom" - | wl-copy
        notify-send -t 1300 "Screenshot" "Area copied to clipboard"
        ;;
    full)
        dir="$HOME/Pictures/Screenshots"
        mkdir -p "$dir"
        file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"
        grim "$file"
        notify-send -t 1300 "Screenshot" "Saved to $file"
        ;;
    *)
        echo "Usage: $0 area|full" >&2
        exit 1
        ;;
esac
