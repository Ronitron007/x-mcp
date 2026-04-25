#!/usr/bin/env bash
# Setup script for x-mcp.
# Installs xurl, verifies Bearer auth, adds the marketplace, installs both plugins.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

echo "==> Installing xurl (X API CLI)"
if ! command -v xurl >/dev/null 2>&1; then
  npm install -g @xdevplatform/xurl
else
  echo "    xurl already installed: $(xurl version)"
fi

echo "==> Bearer token check"
if ! xurl auth status 2>&1 | grep -q "bearer: ✓"; then
  cat <<'EOF'

  Bearer token NOT configured. Run this manually with your token:

      xurl auth app --bearer-token YOUR_BEARER_TOKEN_HERE

  Get a token at https://developer.x.com → Project → App → Keys & tokens.
  Then re-run this script.

EOF
  exit 1
fi
echo "    Bearer token OK"

echo "==> Smoke test (search recent)"
if xurl --auth app "/2/tweets/search/recent?query=hello%20lang:en&max_results=10" >/dev/null 2>&1; then
  echo "    Search works"
else
  echo "    ERROR: search smoke test failed. Check 'xurl auth status' and your token."
  exit 1
fi

echo "==> Sync marketplace skill from skills/ source-of-truth"
rm -rf "$ROOT/marketplace/plugins/x-research/skills/x-research"
cp -r "$ROOT/skills/x-research" "$ROOT/marketplace/plugins/x-research/skills/"

echo "==> Adding marketplace + installing plugins"
if claude plugin marketplace list 2>&1 | grep -q "x-research-mcp"; then
  echo "    Marketplace already added"
else
  claude plugin marketplace add "$ROOT/marketplace"
fi

claude plugin install x-twitter@x-research-mcp 2>&1 | tail -1
claude plugin install x-research@x-research-mcp 2>&1 | tail -1

echo
echo "Done. Verify:"
echo "  claude plugin list | grep -E 'x-(twitter|research)'"
echo "  claude mcp list    | grep x-twitter"
echo
echo "Then ask the agent something like:"
echo "  'What's trending on X about AI right now?'"
echo "  'Find recent posts about \$TOPIC and gauge sentiment.'"
