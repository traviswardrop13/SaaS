#!/bin/bash
# draw.sh <python with bpy> <book.py> <out folder> [pictures]: four at a time.
P=$1; B=$2; O=$3; shift 3; printf '%s\n' "$@" | xargs -P 4 -I{} timeout ${LIMIT:-100} "$P" "$B" "$O" {} 2>&1 | grep -vE "render  |Saved|^$"
