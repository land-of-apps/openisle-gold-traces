#!/usr/bin/env bash
# Rebuilds the appmap-base and appmap-head branches for this case in ./repo and runs
# the gold trace comparison. With RECORD=1 it also re-records and blesses.
set -euo pipefail
cd "$(dirname "$0")"

UPSTREAM="https://github.com/nagisa77/OpenIsle"
BASE="6a83a5c351bf63a96d78a0e300dc58a44c456884"
HEAD="d540c995a941f1342a98aec9825ef449828a383f"
GOLD_DIR="gold_traces"           # relative to the repository root

SKILLS="${SKILLS:-$PWD/../../skills}"
if [ ! -d "$SKILLS/appmap-review" ]; then
  git clone --depth 1 https://github.com/getappmap/skills "$SKILLS"
fi
APPMAP="${APPMAP:-$HOME/.appmap/bin/appmap}"
if ! command -v "$APPMAP" >/dev/null 2>&1 && ! command -v appmap >/dev/null 2>&1; then
  echo "AppMap CLI not found. Install the AppMap IDE extension (it installs ~/.appmap/bin/appmap)" >&2
  echo "or put 'appmap' on PATH, then run again." >&2
  exit 1
fi

if [ ! -d repo/.git ]; then
  git clone --filter=blob:none "$UPSTREAM" repo
fi
cd repo

apply() {  # branch  upstream-sha  files-subdir
  git checkout -q -B "$1" "$2"
  cp -R "../files/$3/." .
  chmod +x mvnw
  git add -A
  git -c user.name=goldtrace -c user.email=goldtrace@example.invalid commit -q -m "appmap: recording config, tests and gold traces on $3"
}
apply appmap-base "$BASE" base
apply appmap-head "$HEAD" head

if [ "${RECORD:-0}" = "1" ]; then
  # The manifest's record command is ./mvnw test with the appmap-maven-plugin attached.
  # Two tests fail on HEAD and one on BASE by design (see README); the manifest passes
  # -Dmaven.test.failure.ignore=true so their recordings are still produced.
  for b in appmap-base appmap-head; do
    git checkout -q "$b"
    node "$SKILLS/appmap-gold-traces/assets/manage.mjs" check  --dir "$GOLD_DIR" --record
    node "$SKILLS/appmap-gold-traces/assets/manage.mjs" update --dir "$GOLD_DIR" --record
    git add -A
    git -c user.name=goldtrace -c user.email=goldtrace@example.invalid commit -q -m "appmap: re-recorded gold traces on $b" || true
  done
fi

git checkout -q appmap-head
node "$SKILLS/appmap-review/assets/review.mjs" compare --base appmap-base --head appmap-head --dir "$GOLD_DIR"
echo
echo "Interpret the compare output with skills/appmap-review/SKILL.md. The review that was written from it is ../REVIEW.md."
