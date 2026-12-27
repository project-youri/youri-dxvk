#!/bin/sh
# Fetch the newest patches DroidDeck (GPL-3.0) keeps for one component and apply every one that fits.
#   droiddeck.sh --hash <dir in DroidDeck>                      identifies the current set of patches
#   droiddeck.sh <source tree> <dir in DroidDeck> <name glob> <skip list> <report file>
# A patch that no longer fits is left out and named in the report, so a new upstream does not stop the build.
# Skip list: one shell pattern per line for patches this build must not take.
set -e
REPO=${DROIDDECK_REPO:-https://github.com/Droid-Deck/DroidDeck}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
git clone -q --depth=1 --filter=blob:none --no-checkout "$REPO" "$TMP/dd"

if [ "$1" = "--hash" ]; then
  git -C "$TMP/dd" rev-parse "HEAD:$2"
  exit 0
fi

SRC=$1 DIR=$2 GLOB=$3 SKIP=$4 REPORT=$5
git -C "$TMP/dd" sparse-checkout set "$DIR"
git -C "$TMP/dd" checkout -q
[ -d "$TMP/dd/$DIR" ] || { echo "DroidDeck has no $DIR any more" >&2; exit 1; }
echo "DroidDeck $(git -C "$TMP/dd" rev-parse --short HEAD), $DIR" > "$REPORT"

skipped() {
  [ -f "$SKIP" ] || return 1
  while IFS= read -r pat; do
    case "$pat" in ''|'#'*) continue ;; esac
    case "$1" in $pat) return 0 ;; esac
  done < "$SKIP"
  return 1
}

for p in "$TMP/dd/$DIR"/$GLOB; do
  [ -f "$p" ] || continue
  n=${p##*/}
  if skipped "$n"; then
    continue
  elif git -C "$SRC" apply --reverse --check --whitespace=nowarn "$p" 2>/dev/null; then
    echo "already upstream: $n" >> "$REPORT"
  elif git -C "$SRC" apply --whitespace=nowarn "$p" 2>/dev/null; then
    echo "applied: $n" >> "$REPORT"
  else
    echo "did not fit: $n" >> "$REPORT"
  fi
done
cat "$REPORT"
