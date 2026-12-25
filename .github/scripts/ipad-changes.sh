#!/usr/bin/env bash
set -euo pipefail

paths=$(mktemp)
trap 'rm -f "$paths"' EXIT
ipad=true

if { [ "$EVENT" = pull_request ] || [ "$EVENT" = push ]; } \
  && git cat-file -e "${BASE:-}^{commit}" 2>/dev/null \
  && git diff --no-renames --name-only -z "$BASE" HEAD -- > "$paths"; then
  ipad=false
  # Only known non-native owners may skip. Unknown inputs widen coverage.
  # --no-renames keeps both paths of a move; NUL delimiters preserve filenames.
  while IFS= read -r -d '' path; do
    case "$path" in
      apps/ipad/*|services/api/src/briefLimits.json|.github/*) ipad=true ;;
      services/api/*|apps/website/*|evals/*|docs/*|README.md|LICENSE|AGENTS.md|package.json|package-lock.json) ;;
      *) ipad=true ;;
    esac
  done < "$paths"
else
  echo 'Full native coverage: scheduled/manual run or unavailable diff.'
fi

echo "ipad=$ipad" >> "$GITHUB_OUTPUT"
