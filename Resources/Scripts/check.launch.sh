#!/bin/bash
# Starts a packaged Mac app and fails when it does not stay open. Meant for
# CI: on your own Mac it would ask for access to the keychain.
set -euo pipefail

package=${1:?zipped Mac app}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ditto -x -k "$package" "$work"

# Without this the messages stay in a buffer until the app quits.
NSUnbufferedIO=YES "$work/Pineash.app/Contents/MacOS/Pineash" >"$work/output.txt" 2>&1 &
app=$!
sleep 15
if ! kill -0 "$app" 2>/dev/null; then
    echo "the app closed right after it started:" >&2
    tail -n 30 "$work/output.txt" >&2
    exit 1
fi
if ! grep -q 'starting up' "$work/output.txt"; then
    echo "the app is running but never got to its own code:" >&2
    tail -n 30 "$work/output.txt" >&2
    kill "$app"
    exit 1
fi
kill "$app"
wait "$app" 2>/dev/null || true
echo "$(basename "$package"): the app starts and stays open"
