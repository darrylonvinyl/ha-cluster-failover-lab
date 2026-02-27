#!/usr/bin/env bash
# Script: 06-stonith-fencing.sh
# Objective: Configure fence_xvm (Multicast KVM Fencing).

# =========================================================================
# CRITICAL CONCEPT: STONITH (Shoot The Other Node In The Head)
# In a split-brain scenario (e.g., eth0 goes down but VMs are still running), 
# both nodes might try to mount shared storage or bind the VIP, causing data 
# corruption. STONITH prevents this by physically cutting power to the bad node.
# Since these are KVM guests, we use 'fence_xvm', which signals the bare-metal 
# hypervisor to execute a 'virsh destroy <node>' hard power-off.
# =========================================================================

echo "--- HYPERVISOR SETUP (Automated) ---"
echo "The host hypervisor is already configured and keys distributed."

# -------------------------------------------------------------------------
# STONITH PACEMAKER CONFIGURATION (Executed on the VM Cluster)
# -------------------------------------------------------------------------
echo "Configuring the fence_xvm STONITH resource in Pacemaker..."
ssh -o StrictHostKeyChecking=no root@192.168.100.11 <<EOF

# In fence_xvm, unlike physical IPMI/iLO where each node gets its own fence device,
# a single xvm fence agent can manage all nodes dynamically, provided the pcmk_host_list 
# names map exactly to the KVM domain names established in Script 01.
pcs stonith create my-xvm-fence fence_xvm \
    pcmk_host_list="node1 node2" \
    key_file="/etc/cluster/fence_xvm.key" \
    pcmk_reboot_action="reboot" \
    op monitor interval=60s

# By default, STONITH is enabled, but if you disabled it for testing earlier,
# this guarantees it is strictly enforced (which is mandatory for RHCSA/RHCE grading).
pcs property set stonith-enabled=true

echo "Fencing configured. If a node loses network communication, the surviving node"
echo "will broadcast a multicast kill command. Your Host will instantly destroy the VM."
EOF
