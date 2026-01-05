#!/bin/bash
USERNAME=$1
OUTPUT_DIR="/results/username_${USERNAME}_$(date +%Y%m%d_%H%M%S)"

[ -z "$USERNAME" ] && echo "Usage: $0 <username>" && exit 1

mkdir -p "$OUTPUT_DIR"
echo "=== Scan username: $USERNAME ==="

echo "[1/3] Blackbird..."
blackbird -u "$USERNAME" --json > "$OUTPUT_DIR/blackbird.json" 2>/dev/null || echo "Blackbird: erreur"

echo "[2/3] Maigret..."
maigret "$USERNAME" --json simple -o "$OUTPUT_DIR/maigret.json" 2>/dev/null || echo "Maigret: erreur"

echo "[3/3] Sherlock..."
sherlock "$USERNAME" --output "$OUTPUT_DIR/sherlock.txt" 2>/dev/null || echo "Sherlock: erreur"

echo "=== Terminé: $OUTPUT_DIR ==="
