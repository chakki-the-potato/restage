#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

ALLOWED='"한국어"'

FOUND="$(
  find Sources -name "*.swift" -not -path "*/Resources/*" -not -path "*/restage-icon/*" -print0 \
    | sort -z \
    | xargs -0 perl -CSD -Mutf8 -ne 'print "$ARGV:$.:$_" if /"[^"]*[\x{AC00}-\x{D7A3}][^"]*"/; close ARGV if eof' \
    | grep -vE ':[0-9]+: *//' \
    | grep -vF "$ALLOWED" \
    || true
)"

if [ -n "$FOUND" ]; then
  echo "Untranslated text found. Move it to L10n.string(key)." >&2
  echo "$FOUND" >&2
  exit 1
fi

echo "No hardcoded text"
