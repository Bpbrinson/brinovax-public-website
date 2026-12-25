#!/usr/bin/env bash
# Builds the deployable site into an output folder and checks it.
#
#   scripts/build.sh [source-dir] [output-dir]      (defaults: . and dist)
#
# Environment:
#   BUILD_COMMIT  commit to record in build-info.json (default: git HEAD)
#   LINK_CHECK    "fail" (default) or "warn"; see the link check below
#   SKIP_CHECKS   "1" skips lint, type check and unit tests (rollbacks only)
#
# The site is a React single-page app built with Vite. "Build" means: install
# the exact dependencies in package-lock.json, run lint, the type check and
# the unit tests, compile with Vite, record which commit the result came from,
# and refuse to continue if index.html points at a local file that is not there.
#
# Only Vite's output folder is deployed. Source files, tests and configuration
# never reach the bucket because they are never copied.

set -euo pipefail

SRC="${1:-.}"
OUT="${2:-dist}"
COMMIT="${BUILD_COMMIT:-$(git -C "$SRC" rev-parse HEAD 2>/dev/null || echo unknown)}"

# Absolute output path, so it stays correct after the cd into the source folder
mkdir -p "$OUT"
OUT_ABS="$(cd "$OUT" && pwd)"
rm -rf "$OUT_ABS"

(
  cd "$SRC"
  # npm ci installs exactly what package-lock.json lists and fails if the lock
  # file and package.json disagree.
  npm ci --no-audit --no-fund

  if [ "${SKIP_CHECKS:-0}" = "1" ]; then
    # A rollback restores a version that was already live. Its old lint or
    # test failures must not block an emergency restore.
    echo "::warning::SKIP_CHECKS=1: lint, type check and unit tests were skipped"
  else
    npm run lint
    npm run typecheck
    npm test
  fi

  npx vite build --outDir "$OUT_ABS" --emptyOutDir
)

if [ ! -s "$OUT_ABS/index.html" ]; then
  echo "::error::index.html is missing or empty; refusing to build an empty site"
  exit 1
fi

# Every local file a page references must exist in the output.
# References are read one per line, so a file name with a space in it (or its
# URL form, %20) is checked as one name.
missing=0
for page in "$OUT_ABS"/*.html; do
  refs=$(grep -oE '(href|src)="[^"]+"' "$page" | sed -E 's/^(href|src)="//; s/"$//' \
    | grep -vE '^(https?:|mailto:|tel:|data:|#|//)' | sed -E 's/[?#].*$//; s#^/##; s/%20/ /g' | sort -u || true)
  while IFS= read -r ref; do
    [ -z "$ref" ] && continue
    if [ ! -e "$OUT_ABS/$ref" ]; then
      echo "::error file=$(basename "$page")::$(basename "$page") links to '$ref', which is not in the site"
      missing=1
    fi
  done <<< "$refs"
done
if [ "$missing" -ne 0 ]; then
  # LINK_CHECK=warn is for rollbacks only: the version being restored was
  # already live, so an old broken link must not block an emergency restore.
  if [ "${LINK_CHECK:-fail}" = "warn" ]; then
    echo "::warning::Broken local links found; continuing because LINK_CHECK=warn"
  else
    echo "Build failed: broken local links. Add the missing files or remove the links."
    exit 1
  fi
fi

# The deployed version, readable at /build-info.json and checked by the smoke test.
printf '{"commit":"%s","built_at":"%s"}\n' "$COMMIT" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$OUT_ABS/build-info.json"

echo "Built $COMMIT into $OUT_ABS:"
ls -lhR "$OUT_ABS"
