#!/bin/sh
# Every target must take the same shared inputs and return the same outputs.
set -eu
cd "$(dirname "$0")/.."

status=0
for target in aws gcp azure; do
  for file in variables.tf outputs.tf; do
    if ! cmp "targets/docker/$file" "targets/$target/$file"; then
      status=1
    fi
  done
done

[ "$status" -eq 0 ] && echo "contract ok: variables.tf and outputs.tf match in every target"
exit "$status"
