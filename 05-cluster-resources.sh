#!/usr/bin/env bash
# Script: 05-cluster-resources.sh
# Objective: Generate the Virtual IP (VIP), the Apache HA resource, and constraint logic.
# Run on ONE node (e.g., node1) after the cluster is initialized and stable.

echo "Creating the Virtual IP (VIP) Resource..."
ssh -o StrictHostKeyChecking=no root@192.168.100.11 <<EOF

# 1. Virtual IP (ClusterIP)
# We use the standard OCF (Open Cluster Framework) IPaddr2 resource agent.
# It dynamically binds the IP 192.168.100.50 to the active node's eth0 interface.
# We set an interval of 20 seconds. Pacemaker will ping this interface internally every 20s.
pcs resource create ClusterIP ocf:heartbeat:IPaddr2 \
    ip=192.168.100.50 cidr_netmask=24 op monitor interval=20s

echo "Creating the Apache HTTPD Resource..."
# 2. Apache Web Service (WebSite)
# This replaces systemd. Pacemaker manages the httpd binary directly using the apache resource agent.
# We explicitly define the configfile path. The statusurl is critical: Pacemaker uses this 
# loopback address to parse the Apache server-status page to verify the threads are actually 
# serving content, not just checking if the PID exists.
pcs resource create WebSite ocf:heartbeat:apache \
    configfile=/etc/httpd/conf/httpd.conf \
    statusurl="http://localhost/server-status" \
    op monitor interval=30s

echo "Applying Colocation Constraint..."
# 3. Colocation (Run Together)
# An HA web server serves no purpose if the IP address is hosted on Node 1, but the httpd 
# daemon is running on Node 2. This constraint mathematically binds them together.
# 'INFINITY' is a hard cluster score. It means: "If you cannot run WebSite on the exact 
# same node as ClusterIP, DO NOT run WebSite at all."
pcs constraint colocation add WebSite with ClusterIP INFINITY

echo "Applying Ordering Constraint..."
# 4. Ordering (Start VIP first, then Apache)
# Apache needs a network interface to bind to. We must enforce strict chronological ordering.
# 'ClusterIP then WebSite' guarantees the VIP is fully instantiated and broadcasting gratuitous
# ARPs before the httpd daemon is invoked.
pcs constraint order ClusterIP then WebSite

echo "Phase 2 Resources Configuration Complete!"
echo "Run 'pcs status' to view the active state of ClusterIP and WebSite."
EOF
