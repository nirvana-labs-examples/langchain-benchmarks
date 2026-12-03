#!/bin/bash
# Main-grid workload on Nirvana ABS in us-wdc-1 (platform nirvana-abs-wdc1):
# the same 3 scenarios x 3 runs as the main grid, on one n1-standard-4 VM.
# Provision first:  terraform -chdir=terraform/us-wdc-1 apply
#   NIRVANA_WDC1_IP_OVERRIDE   use a host that is not in terraform state
set -e
cd "$(dirname "$0")/.."

P=nirvana-abs-wdc1
IP=${NIRVANA_WDC1_IP_OVERRIDE:-$(terraform -chdir=terraform/us-wdc-1 output -raw nirvana_wdc1_ip 2>/dev/null || true)}
[[ $IP =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || { echo "no terraform output found — apply the stack first"; exit 1; }

mkdir -p ansible/inventory ansible/logs ansible/results
cat > ansible/inventory/hosts-us-wdc-1.yml <<INV
all:
  children:
    nirvana:
      hosts:
        $P:
          ansible_host: $IP
          ansible_user: ubuntu
          platform_name: $P
INV
echo "inventory: $P=$IP"

# Ready = first-boot cloud-init has finished and no reboot is pending. The
# platform image upgrades packages on first boot and reboots when needed, so
# "SSH answers" alone can be a VM that is about to restart.
for _ in $(seq 1 60); do
  ssh -o ConnectTimeout=5 -o StrictHostKeyChecking=no -o BatchMode=yes "ubuntu@$IP" \
    'cloud-init status --wait >/dev/null 2>&1; test -f /var/lib/cloud/instance/boot-finished && test ! -f /var/run/reboot-required' \
    2>/dev/null && ready=1 && break
  sleep 10
done
[ -n "$ready" ] || { echo "SSH/readiness FAILED for $IP"; exit 1; }
echo "host ready"

cd ansible
run() {
  local dir=$1 agents=$2 tasks=$3 r=$4
  echo "[$(date '+%H:%M:%S')] START $dir $r (${agents}x${tasks})"
  ansible-playbook -i inventory/hosts-us-wdc-1.yml playbook.yml \
    -e num_agents=$agents -e tasks_per_agent=$tasks \
    > logs/run-wdc1-$dir-$r.log 2>&1 || { echo "FAILED $dir $r — see ansible/logs/run-wdc1-$dir-$r.log"; exit 1; }
  mkdir -p results/$dir
  mv results/$P-benchmark.json results/$dir/$P-benchmark-$r.json
  mv results/$P-iostat.log results/$dir/$P-iostat-$r.log
  echo "[$(date '+%H:%M:%S')] DONE $dir $r"
}

run 100X10  100  10  r1   # includes 5M-vector preload on first run
run 100X10  100  10  r2
run 100X10  100  10  r3
run 500X20  500  20  r1
run 500X20  500  20  r2
run 500X20  500  20  r3
run 1000X10 1000 10  r1
run 1000X10 1000 10  r2
run 1000X10 1000 100 r3  # scenario-3 r3 is 1000x100, matching the main grid

echo "ALL RUNS COMPLETE"
