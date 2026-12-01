#!/usr/bin/env bash
# Upload Citron iOS simulator build to Appetize.io
# Usage: ./upload_appetize.sh <path-to-app.zip> [appetize-token]
#
# Appetize.io is the iOS equivalent of Emuly:
# - Upload a .app zip (simulator build)
# - Get a shareable URL to run the app in a browser
# - Free tier: 100 minutes/month, public apps only
#
# Get your token at https://appetize.io/dashboard/settings

set -euo pipefail

APP_ZIP="${1:-}"
APPETIZE_TOKEN="${2:-${APPETIZE_TOKEN:-}}"

if [[ -z "$APP_ZIP" ]]; then
    # Find the latest build
    APP_ZIP=$(find . -name "Citron-simulator.app.zip" -type f 2>/dev/null | head -1)
    if [[ -z "$APP_ZIP" ]]; then
        echo "Error: No .app.zip found. Build first, then pass the path."
        echo "Usage: ./upload_appetize.sh /path/to/Citron-simulator.app.zip [token]"
        exit 1
    fi
fi

if [[ -z "$APPETIZE_TOKEN" ]]; then
    echo "Error: Appetize.io token not provided."
    echo "Get one at https://appetize.io/dashboard/settings"
    echo "Usage: ./upload_appetize.sh $APP_ZIP YOUR_TOKEN"
    exit 1
fi

echo "Uploading $APP_ZIP to Appetize.io..."

RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "https://api.appetize.io/v1/apps" \
    -u "$APPETIZE_TOKEN:" \
    -F "file=@$APP_ZIP" \
    -F "platform=ios" \
    -F "device=iphone15" \
    -F "note=Citron iOS test build")

HTTP_CODE=$(echo "$RESPONSE" | tail -1)
BODY=$(echo "$RESPONSE" | sed '$d')

if [[ "$HTTP_CODE" == "200" || "$HTTP_CODE" == "201" ]]; then
    URL=$(echo "$BODY" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('url',''))" 2>/dev/null || echo "")
    if [[ -n "$URL" ]]; then
        echo ""
        echo "✅ Upload successful!"
        echo "   App URL: $URL"
        echo "   Open this in your browser to run Citron iOS in the simulator."
        echo ""
        echo "   Dashboard test: open the app → Login → Dashboard → verify data loads."
    else
        echo "✅ Upload accepted. Response:"
        echo "$BODY"
    fi
else
    echo "❌ Upload failed (HTTP $HTTP_CODE)"
    echo "Response: $BODY"
    exit 1
fi
