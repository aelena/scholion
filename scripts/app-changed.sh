#!/usr/bin/env bash
# Prints app=false when a pull request changes nothing that the app is built
# from or tested with on a device, and app=true otherwise. CI runs it on the
# merge commit of a pull request, whose first parent is the base branch.
set -euo pipefail

if [ "$1" != pull_request ]; then
  echo app=true
  exit
fi

# Only what is listed here is left out, so anything new counts as the app.
# Without renames, a file moved out of the app counts as well.
files=$(git diff --name-only --no-renames HEAD^1 HEAD)
if [ -n "$files" ] && ! grep -qvE '^(site/|test/site/|docs/design/|docs/decisions/[^/]+\.md$|README\.md$|\.github/workflows/website\.yml$)' <<< "$files"; then
  echo app=false
else
  echo app=true
fi
