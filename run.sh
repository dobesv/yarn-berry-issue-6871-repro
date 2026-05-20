#!/usr/bin/env bash
# Reproduces yarnpkg/berry#6871: `node --watch` does not detect changes in
# workspaces that have peer dependencies under Yarn PnP.
#
# For each variant (esm, cjs) this script:
#   1. Installs the workspace with `yarn install`.
#   2. Starts `packages/server` under `node --watch`.
#   3. Edits `packages/lib/index.js`.
#   4. Reports whether the running server restarted within a few seconds.
#
# Exit status: 0 if BOTH variants restart (no bug), 1 otherwise.
set -u

here="$(cd "$(dirname "$0")" && pwd)"
results=()

run_variant() {
  local variant=$1
  local dir="$here/$variant"
  local log
  log=$(mktemp)
  local original
  original=$(cat "$dir/packages/lib/index.js")

  echo
  echo "================================================================"
  echo "  Variant: $variant"
  echo "  Workspace: $dir"
  echo "================================================================"

  (cd "$dir" && yarn install) >/dev/null 2>&1

  echo "Resolved path for 'lib' inside the server workspace:"
  (cd "$dir" && yarn workspace server node -e "console.log('  ' + require.resolve('lib'))" 2>/dev/null)

  (cd "$dir" && yarn workspace server node --watch ./server.js) >"$log" 2>&1 &
  local pid=$!
  # Make sure we clean up no matter what.
  trap 'kill "$pid" 2>/dev/null; printf %s "$original" > "$dir/packages/lib/index.js"' RETURN

  # Wait for the server to print its startup line.
  for _ in $(seq 1 100); do
    grep -q '^\[server\] started' "$log" && break
    sleep 0.1
  done

  if ! grep -q '^\[server\] started' "$log"; then
    echo "ERROR: server never started"
    cat "$log"
    kill "$pid" 2>/dev/null
    rm -f "$log"
    results+=("$variant: ERROR (server never started)")
    return
  fi

  # Edit lib/index.js with syntax appropriate for the variant.
  if [ "$variant" = "esm" ]; then
    echo "export const greeting = \`hello world v2 ($(date +%s))\`;" > "$dir/packages/lib/index.js"
  else
    echo "module.exports.greeting = \`hello world v2 ($(date +%s))\`;" > "$dir/packages/lib/index.js"
  fi

  # node --watch debounces around 100ms; give it a few seconds to react.
  sleep 3

  local restarts
  restarts=$(grep -c '^\[server\] started' "$log")

  echo
  echo "node --watch output:"
  sed 's/^/  /' "$log"
  echo
  echo "Server startup count: $restarts"

  kill "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
  printf %s "$original" > "$dir/packages/lib/index.js"
  rm -f "$log"

  if [ "$restarts" -ge 2 ]; then
    results+=("$variant: PASS (node --watch detected the change)")
  else
    results+=("$variant: FAIL (node --watch did NOT detect the change)")
  fi
}

run_variant esm
run_variant cjs

echo
echo "================================================================"
echo "  Summary"
echo "================================================================"
for line in "${results[@]}"; do
  echo "  $line"
done

# Exit non-zero if any variant failed.
for line in "${results[@]}"; do
  case "$line" in
    *FAIL*|*ERROR*) exit 1 ;;
  esac
done
exit 0
