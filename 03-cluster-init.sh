#!/usr/bin/env bash
# Script: 03-cluster-init.sh
# Objective: Authenticate nodes, create the cluster, modify quorum defaults.
# Run on ONE node (e.g., node1) after prereqs are complete.

CLUSTER_AUTH_PASS="hacluster123"

echo "Authenticating pcsd..."
ssh -o StrictHostKeyChecking=no root@192.168.100.11 <<EOF

# 'pcs host auth' uses the hacluster accounts over TCP 2224 to exchange keys
# and authenticate the nodes to each other so 'pcs' commands can be run from any node.
pcs host auth node1 node2 -u hacluster -p ${CLUSTER_AUTH_PASS}

echo "Setting up the cluster..."
# This generates corosync.conf globally and starts pacemaker & corosync.
pcs cluster setup ha_cluster node1 node2 --start --enable

# Wait for services to fully initialize
sleep 5
pcs cluster status

# Configure exactly 2-node cluster Quorum handling
# 'wait_for_all' is implicitly enabled for 2 nodes in Corosync 3, ensuring 
# node 1 doesn't form a cluster without having ever seen node 2.
# We set no-quorum-policy=ignore so if one node dies cleanly, the survivor 
# still manages resources without needing >50% votes (which is impossible w/ 2 nodes).
pcs property set no-quorum-policy=ignore

# Set default resource stickiness to prevent resources from aggressively
# dropping back to a recovered node (preventing bouncing and temporary disruption).
pcs resource defaults update resource-stickiness=100

echo "Cluster initialized constraints and properties updated."
EOF
