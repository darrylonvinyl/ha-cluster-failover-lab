#!/usr/bin/env bats
# File: tests/02-cluster-status.bats
# Objective: Validate the live Corosync ring and Pacemaker CRM state.

@test "[Cluster] Corosync Quorum is established" {
  # corosync-quorumtool is the lowest-level check for the membership ring.
  # If the ring is broken, or a node is missing, the "Quorum:" line might not read "Activity blocked" 
  # but it won't be fully formed. We look for 'Votes' to equal 2.
  run corosync-quorumtool -s
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Total votes:              2" ]]
}

@test "[Cluster] Pacemaker DC (Designated Controller) is elected" {
  # crm_mon is the core CLI for Pacemaker state. -1 runs it once instead of interactively.
  # The DC is the node currently making the decisions for the cluster.
  run crm_mon -1
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Current DC:" ]]
}

@test "[Cluster] STONITH is globally enabled" {
  # pcs property shows cluster-wide attributes. If STONITH is disabled, life is bad.
  run pcs property show stonith-enabled
  [ "$status" -eq 0 ]
  [[ "$output" =~ "stonith-enabled: true" ]]
}

@test "[Cluster] No-Quorum-Policy is set to ignore" {
  # Essential for a two-node cluster to survive a single node failure.
  run pcs property show no-quorum-policy
  [ "$status" -eq 0 ]
  [[ "$output" =~ "no-quorum-policy: ignore" ]]
}
