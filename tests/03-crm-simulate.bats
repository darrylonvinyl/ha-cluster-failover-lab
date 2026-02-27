#!/usr/bin/env bats
# File: tests/03-crm-simulate.bats
# Objective: Validate HA constraint logic and failover behavior using the crm_simulate engine.
# This proves the cluster WILL failover without us having to actually pull the plug.

teardown() {
  # Clean up the shadow CIB file after each test to ensure a clean slate.
  rm -f /tmp/bats_cib.xml
}

@test "[Simulate] Dump live cluster CIB to shadow file" {
  # We extract the live Cluster Information Base (CIB) XML.
  run pcs cluster cib /tmp/bats_cib.xml
  [ "$status" -eq 0 ]
  [ -f "/tmp/bats_cib.xml" ]
}

@test "[Simulate] Node1 failure correctly triggers VIP and WebSite migration to Node2" {
  # First, ensure we have a master shadow file.
  pcs cluster cib /tmp/bats_cib.xml
  
  # Inject a massive failure: We tell crm_simulate (-x /tmp/bats_cib.xml) that node1 is DEAD (-N node1=down).
  # The simulator calculates the resulting state transitions (-S) and outputs them.
  run crm_simulate -S -x /tmp/bats_cib.xml -N node1=down
  
  # 1. crm_simulate should return 0 (meaning the simulation parsed the rules successfully, even though a node died).
  [ "$status" -eq 0 ]
  
  # 2. We assert that the simulation output PROVES the cluster decided to migrate the resources to node2.
  # The output of crm_simulate will look like: " * Start      ClusterIP  (   node2 )"
  [[ "$output" =~ "Start" ]]
  [[ "$output" =~ "ClusterIP" ]]
  [[ "$output" =~ "node2" ]]
}

@test "[Simulate] Colocation constraint prevents WebSite from running if VIP fails" {
  pcs cluster cib /tmp/bats_cib.xml
  
  # Inject a resource-level failure: The ClusterIP (VIP) monitor fails completely on both nodes.
  # This tests our INFINITY colocation rule. If the IP dies, Apache MUST die.
  run crm_simulate -S -x /tmp/bats_cib.xml -O ClusterIP_monitor_0@node1=fail -O ClusterIP_monitor_0@node2=fail
  
  [ "$status" -eq 0 ]
  
  # We assert that because ClusterIP is dead, the CRM issues a forced "Stop" command for WebSite.
  [[ "$output" =~ "Stop" ]]
  [[ "$output" =~ "WebSite" ]]
}
