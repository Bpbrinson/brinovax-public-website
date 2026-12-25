#!/usr/bin/env bash
# Checks a deployed site from the outside. Needs only curl.
#
#   scripts/smoke-test.sh https://dev.brinovax.com [expected-commit]
#
# With an expected commit, the test also proves the site is serving that exact
# build, by reading /build-info.json. Exit code 0 when every check passes.

set -u

URL="${1:?usage: smoke-test.sh <https-url> [expected-commit]}"
URL="${URL%/}"
EXPECTED_COMMIT="${2:-}"
HOST="${URL#https://}"
CURL=(curl -sS --max-time 20 --retry 3 --retry-delay 5)
FAIL=0

check() { # check "<name>" "<expected>" "<actual>"
  if [ "$2" = "$3" ]; then echo "PASS  $1"; else echo "FAIL  $1 (expected: $2 | actual: $3)"; FAIL=1; fi
}

echo "Smoke test: $URL"

check "home page returns 200 over HTTPS" "200" "$("${CURL[@]}" -o /dev/null -w '%{http_code}' "$URL/")"
check "plain HTTP redirects to HTTPS" "301 https://$HOST/" "$("${CURL[@]}" -o /dev/null -w '%{http_code} %{redirect_url}' "http://$HOST/")"

body=$("${CURL[@]}" "$URL/")
case "$body" in
  *"<title>"*"</title>"*) echo "PASS  home page has a title" ;;
  *) echo "FAIL  home page has a title"; FAIL=1 ;;
esac

# This is a single-page app: only index.html exists in the bucket, and the
# distribution answers every other path with index.html and a 200 status so
# the app can show the right page. A page address opened directly must work.
# (For the same reason there is no 404 check: a path that does not exist also
# returns 200, and the app shows its own "not found" page.)
for route in pricing contact; do
  check "/$route opened directly returns 200" "200" "$("${CURL[@]}" -o /dev/null -w '%{http_code}' "$URL/$route")"
done

# Every stylesheet and script the home page references must load. The page
# is blank without them.
assets=$(printf '%s' "$body" | grep -oE '(href|src)="[^"#]+\.(css|js)(\?[^"]*)?"' | sed -E 's/^(href|src)="//; s/"$//' | grep -vE '^(https?:)?//' | sort -u)
for asset in $assets; do
  check "asset loads: $asset" "200" "$("${CURL[@]}" -o /dev/null -w '%{http_code}' "$URL/${asset#/}")"
done

if [ -n "$EXPECTED_COMMIT" ]; then
  # A query string that changes every run sidesteps any cached copy
  info=$("${CURL[@]}" "$URL/build-info.json?run=$RANDOM$RANDOM")
  deployed=$(printf '%s' "$info" | sed -nE 's/.*"commit":"([^"]+)".*/\1/p')
  check "site is serving the expected commit" "$EXPECTED_COMMIT" "$deployed"
fi

if [ "$FAIL" -ne 0 ]; then
  echo "Smoke test FAILED for $URL"
  exit 1
fi
echo "Smoke test passed for $URL"
