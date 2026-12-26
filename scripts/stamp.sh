#!/usr/bin/env bash
# Writes the number and date of the next build to version.lua, which the settings show. Run it
# right before a commit and add version.lua to that commit: the number is then how many commits
# there are up to it, so `git rev-list --count <commit>` finds it again.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
build=$(( $(git rev-list --count HEAD) + 1 ))
printf 'return { build = %d, date = "%s" }\n' "$build" "$(date +%Y-%m-%d)" > version.lua
echo "build $build"