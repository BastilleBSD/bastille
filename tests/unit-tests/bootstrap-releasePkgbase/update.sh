#!/bin/sh
# Check the newly bootstrapped pkgbase release before the template destroys it.
set -eu

log=$(mktemp)
trap 'rm -f "$log"' EXIT

result=0
bastille update "${1:?Missing test release}" >"$log" 2>&1 || result=$?
cat "$log"
if grep -q 'Setting ABI requires setting OSVERSION' "$log"; then
    exit 1
fi
exit "$result"
