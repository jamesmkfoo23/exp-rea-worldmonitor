#!/bin/bash
# Passive REA analysis of https://www.worldmonitor.app/ (phases 1-6 of the
# loop in docs/rea-walkthrough). Read-only: it loads the public page in a local
# Chromium, observes it, and reads the JavaScript any visitor downloads.
# It does not log in, replay APIs or send bulk requests.
#
# Usage: REA=/path/to/rea ./run.sh
#   CHROME   Chromium binary (default: Playwright's bundled Chromium)
#   ORIGINS  extra API origins to put in scope, space separated (from phase 3)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
EV="$HERE/evidence"
REA="${REA:-rea}"
CHROME="${CHROME:-/opt/pw-browsers/chromium-1243/chrome-linux64/chrome}"
URL="https://www.worldmonitor.app/"
CDP="http://127.0.0.1:9223"
PROFILE="${TMPDIR:-/tmp}/rea-worldmonitor-profile"
mkdir -p "$EV"

# Reachability first: fail clearly if the network policy blocks the host.
if ! curl -sS -o /dev/null --max-time 20 "$URL"; then
  echo "Cannot reach $URL from this machine (network policy?). Nothing was analyzed." >&2
  exit 2
fi

pkill -f "remote-debugging-port=9223" || true
rm -rf "$PROFILE"
"$CHROME" --headless=new --no-sandbox --remote-debugging-port=9223 \
  --user-data-dir="$PROFILE" --window-size=1400,900 "$URL" >/dev/null 2>&1 &
sleep 8   # let the dashboard load its data

SCOPE=(--allowed-origins https://www.worldmonitor.app)
for o in ${ORIGINS:-}; do SCOPE+=(--allowed-origins "$o"); done

# 1 Discover
"$REA" list-browser-targets "$CDP" --json > "$EV/01-targets.json"
TARGET=$(python3 -c "import json,sys;t=json.load(open(sys.argv[1]))['normalized_result']['targets'];print(next(x['target_id'] for x in t if 'worldmonitor' in x['url']))" "$EV/01-targets.json")
echo "target $TARGET"

# 2 Observe (10 s passive window: DOM, scripts, storage keys, network, JSON shapes)
"$REA" inspect-web-page "$CDP" "$TARGET" "${SCOPE[@]}" --include-script-sources \
  --include-storage-keys --include-json-body-shapes --include-websocket-shapes \
  --observation-ms 10000 --json > "$EV/02-inspect.json"

# 3 Static (bundle: chunks, routes, endpoints; source maps if published)
"$REA" analyze-web-bundle "$CDP" "$TARGET" "${SCOPE[@]}" --fetch-source-maps \
  --json > "$EV/03-bundle.json"

# 3b Page-declared agent tools, if any (never invoked)
"$REA" discover-webmcp-tools "$CDP" "$TARGET" --json > "$EV/03b-webmcp.json" || true

# 4 Act (normal-use scenario; edit scenarios/browse.json to add clicks)
python3 - "$TARGET" "$CDP" "$HERE/scenarios/browse.json" "$EV/04-scenario.input.json" <<'EOF'
import json, sys
target, cdp, src, dst = sys.argv[1:]
sc = json.load(open(src))
sc["browser"] = {"mode": "connect", "cdp_endpoint": cdp, "target_id": target}
json.dump(sc, open(dst, "w"), indent=2)
EOF
"$REA" validate-browser-scenario "$EV/04-scenario.input.json" --json
REA_BROWSER_NO_SANDBOX=true "$REA" capture-browser-scenario "$EV/04-scenario.input.json" \
  --json > "$EV/04-scenario.json"

# 5 Pinpoint (handlers on the main map/canvas container; adjust the selector)
"$REA" inspect-web-event-listeners "$CDP" "$TARGET" "${SELECTOR:-canvas}" "${SCOPE[@]}" \
  --json > "$EV/05-listeners.json" || true

# 6 Deepen (export captured scripts, build the application graph)
rm -rf "$EV/scripts"
"$REA" export-web-scripts "$EV/02-inspect.json" "$EV/scripts" --json > "$EV/06a-export.json"
"$REA" analyze-javascript-application "$EV/scripts" --json > "$EV/06b-jsapp.json" 2>/dev/null

pkill -f "remote-debugging-port=9223" || true
echo "Evidence written to $EV"
