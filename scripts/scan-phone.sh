#!/bin/bash
PHONE=$1
OUTPUT_DIR="/results/phone_$(echo $PHONE | tr '+' 'p')_$(date +%Y%m%d_%H%M%S)"

[ -z "$PHONE" ] && echo "Usage: $0 <+32470123456>" && exit 1

mkdir -p "$OUTPUT_DIR"
echo "=== Scan téléphone: $PHONE ==="

echo "[1/2] PhoneInfoga..."
phoneinfoga scan -n "$PHONE" > "$OUTPUT_DIR/phoneinfoga.txt" 2>/dev/null

echo "[2/2] Ignorant..."
ignorant "$PHONE" > "$OUTPUT_DIR/ignorant.txt" 2>/dev/null

echo "=== Résultats ==="
cat "$OUTPUT_DIR/phoneinfoga.txt"
cat "$OUTPUT_DIR/ignorant.txt"
