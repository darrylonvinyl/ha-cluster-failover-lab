#!/usr/bin/env bats
# File: tests/01-prereqs.bats
# Objective: Validate the state of the system post-execution of 02-cluster-prereqs.sh
# Run this on node1 or node2 (requires BATS to be installed).

@test "[Prereqs] Native HA Packages are installed" {
  # BATS 'run' executes the command and stores the exit code in $status and output in $output.
  # We test the core HA stack. If any of these are missing, dnf returns non-zero.
  run dnf list installed pacemaker pcs corosync fence-agents-all
  [ "$status" -eq 0 ]
}

@test "[Prereqs] pcsd daemon is active and enabled" {
  # systemctl is-active returns 0 if running. is-enabled returns 0 if set to start on boot.
  run systemctl is-active pcsd
  [ "$status" -eq 0 ]
  
  run systemctl is-enabled pcsd
  [ "$status" -eq 0 ]
}

@test "[Prereqs] Firewalld HA services are permanently open" {
  # We check the active firewall rules to ensure the required XML profiles are bound.
  run firewall-cmd --list-services
  [[ "$output" =~ "high-availability" ]]
  [[ "$output" =~ "http" ]]
}

@test "[Prereqs] Local DNS resolution (/etc/hosts) is configured" {
  # Ping the opposite node by its shortname to guarantee Corosync can resolve it locally.
  # If we are on node1, ping node2. If on node2, ping node1.
  local target="node2"
  if [ "$(hostname -s)" = "node2" ]; then
    target="node1"
  fi
  run ping -c 1 -W 1 $target
  [ "$status" -eq 0 ]
}
