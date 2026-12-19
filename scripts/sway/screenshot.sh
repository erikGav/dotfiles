#!/bin/bash
# Usage: screenshot.sh area|full
set -o pipefail
case "$1" in
    area)
        geom=$(slurp) || exit 0
        if grim -g "$geom" - | wl-copy; then
            notify-send -t 1300 "Screenshot" "Area copied to clipboard"
        else
            notify-send -t 1300 "Screenshot" "Area capture failed"
            exit 1
        fi
        ;;
    full)
        dir="$HOME/Pictures/Screenshots"
        mkdir -p "$dir"
        file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"
        if grim "$file"; then
            notify-send -t 1300 "Screenshot" "Saved to $file"
        else
            notify-send -t 1300 "Screenshot" "Capture failed"
            exit 1
        fi
        ;;
    *)
        echo "Usage: $0 area|full" >&2
        exit 1
        ;;
esac
