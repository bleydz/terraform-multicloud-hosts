#!/usr/bin/env bash
# Builds the Docker target for real, checks it, and always destroys it again.
set -euo pipefail
cd "$(dirname "$0")/.."

# Always the Docker target, even if the shell is set up for a cloud.
unset MAKEFLAGS
export TARGET=docker

command -v ansible-inventory >/dev/null || { echo "ansible-core is needed for this test" >&2; exit 1; }
trap 'make down >/dev/null' EXIT

make up

echo "==> a second plan must find nothing to change"
terraform -chdir=targets/docker plan -detailed-exitcode >/dev/null

echo "==> the inventory must parse and carry the agreed groups"
ansible-inventory -i build/inventory.yml --graph | tee build/graph.txt
grep -q '@web:' build/graph.txt
grep -q '@lb:' build/graph.txt

for host in web1 web2 lb1; do
  echo "==> $host: SSH login, sudo and systemd"
  name=$(make -s ssh HOST=$host CMD='sudo hostname')
  [ "$name" = "$host" ]
  make -s ssh HOST=$host CMD='systemctl is-system-running --wait'
done

echo "==> hosts must reach each other on private_address"
lb_ip=$(terraform -chdir=targets/docker console <<<'local.hosts["lb1"].private_address' | tr -d '"')
make -s ssh HOST=web1 CMD="timeout 5 bash -c '</dev/tcp/$lb_ip/22'"

echo "PASS"
