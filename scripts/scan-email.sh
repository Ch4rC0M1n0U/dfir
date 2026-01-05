#!/bin/bash
EMAIL=$1
OUTPUT_DIR="/results/email_$(echo $EMAIL | tr '@.' '_')_$(date +%Y%m%d_%H%M%S)"

[ -z "$EMAIL" ] && echo "Usage: $0 <email>" && exit 1

mkdir -p "$OUTPUT_DIR"
echo "=== Scan email: $EMAIL ==="

echo "[1/1] Holehe..."
holehe "$EMAIL" --only-used > "$OUTPUT_DIR/holehe.txt" 2>/dev/null

echo "=== Résultats ==="
cat "$OUTPUT_DIR/holehe.txt"
