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

echo "To utilize fence_xvm, you must bridge the trust gap between the VMs and your Host Hypervisor."
echo ""
echo "--- HYPERVISOR SETUP (Run these manually on your physical Linux Host) ---"
echo "1. Install the fencing daemon on your laptop/host:"
echo "   sudo dnf install -y fence-virt fence-virsh"
echo ""
echo "2. Generate the cryptographic shared key for multicast auth:"
echo "   sudo mkdir -p /etc/cluster"
echo "   sudo dd if=/dev/urandom of=/etc/cluster/fence_xvm.key bs=4k count=1"
echo ""
echo "3. Configure the daemon to listen on the 'virbr-ha' bridge:"
echo "   sudo fence_virtd -c"
echo "   (Accept defaults, but ensure you select your lab bridge interface!)"
echo ""
echo "4. Start the listener on your Host:"
echo "   sudo systemctl enable --now fence_virtd"
echo ""
echo "5. Push the key to both of your cluster VMs:"
echo "   sudo scp /etc/cluster/fence_xvm.key root@192.168.100.11:/etc/cluster/"
echo "   sudo scp /etc/cluster/fence_xvm.key root@192.168.100.12:/etc/cluster/"
echo "-------------------------------------------------------------------------"

echo ""
echo "Once the above is complete, you can safely run the Pacemaker config below."
echo "Press CTRL+C to abort if the Host setup is not done, or ENTER to apply pcs config."
read -p ""

# -------------------------------------------------------------------------
# STONITH PACEMAKER CONFIGURATION (Executed on the VM Cluster)
# -------------------------------------------------------------------------
echo "Configuring the fence_xvm STONITH resource in Pacemaker..."

# In fence_xvm, unlike physical IPMI/iLO where each node gets its own fence device,
# a single xvm fence agent can manage all nodes dynamically, provided the pcmk_host_list 
# names map exactly to the KVM domain names established in Script 01.
pcs stonith create my-xvm-fence fence_xvm \
    pcmk_host_list="node1 node2" \
    key_file="/etc/cluster/fence_xvm.key" \
    action="reboot" \
    op monitor interval=60s

# By default, STONITH is enabled, but if you disabled it for testing earlier,
# this guarantees it is strictly enforced (which is mandatory for RHCSA/RHCE grading).
pcs property set stonith-enabled=true

echo "Fencing configured. If a node loses network communication, the surviving node"
echo "will broadcast a multicast kill command. Your Host will instantly destroy the VM."
