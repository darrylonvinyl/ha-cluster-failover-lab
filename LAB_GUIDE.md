# HA Cluster Failover Lab Guide

This lab provides an educational deep-dive into setting up, modifying, and understanding High-Availability (HA) technologies on Linux. The lab uses the **Pacemaker** and **Corosync** stack alongside **Libvirt/KVM** to simulate a physical multinode cluster on your local workstation.

## Core Concepts

In an enterprise HA cluster, you expect to have two or more separate, physical servers (nodes) that are all capable of running the exact same workload (such as an Apache webserver, PostgreSQL database, or an SAP instance).

### What makes it highly available?
1. **The Floating "Virtual IP" (VIP):** Your workload does not bind to the physical IP address of `eth0` on Node 1 or Node 2. Instead, you configure Pacemaker to take an entirely separate IP address (e.g. `192.168.100.50`) and dynamically mount it to whichever node is "Active". Clients only connect to the VIP, meaning they don't even know which underlying node is actually serving their HTTP request.
2. **Corosync (Messaging & Quorum):** Corosync is the background messenger daemon. Every node constantly broadcasts "heartbeats" over the network. If Corosync on Node 2 stops receiving heartbeats from Node 1, it determines that Node 1 is dead. Corosync is also responsible for "Quorum" voting (the mathematics of determining if the cluster has enough surviving nodes to safely continue operating).
3. **Pacemaker (Resource Manager):** Once Corosync determines the nodes are alive and well (or died), Pacemaker makes the decisions on what to do. If Node 1 dies, Pacemaker unmounts the Virtual IP natively from Node 1, mounts it onto Node 2's network interface, and calls `systemctl start httpd` on Node 2.
4. **STONITH / Fencing (Shoot The Other Node In The Head):** This is the ultimate split-brain protection. Imagine the network cable connecting Node 1 and Node 2 is unplugged, but both nodes are perfectly healthy. Node 1 thinks Node 2 is dead, and Node 2 thinks Node 1 is dead. They will both start Apache and try to mount the Virtual IP (creating an IP conflict) or they will both try to mount shared storage (causing catastrophic filesystem corruption). To prevent this, when a node stops communicating, the surviving node issues a "Shoot" command. In the physical realm, this sends an ILO/iDRAC/IPMI hardware command to physically cut the power supply to the rogue server. In this virtual lab, it uses `fence_virt` via Multicast to tell the host hypervisor to execute `virsh destroy <node>`.

## Step-by-Step Script Walkthrough

### 1. `01-kvm-provision.sh`
**Purpose:** Create the virtual machine environments identically.
**Context:** We use Cloud-Init and `virt-install` to rapidly spawn Rocky Linux 9 machines. A massive advantage here is the use of `qemu-img create -b` which makes "Copy On Write" (COW) clones. We don't have to install Rocky Linux twice; we simply tell KVM to treat the Base Image as read-only, and any modifications the VMs make are stored in lightweight differential layers. The script also creates the `ha-isolated` Libvirt network which supports NAT routing so the VMs can download DNF packages.

### 2. `02-cluster-prereqs.sh`
**Purpose:** Install dependencies and handle SSH authentication.
**Context:** HA clustering relies on Passwordless SSH between the nodes. The script injects the `hacluster` user (which `pcsd` relies on) and installs `pacemaker, corosync, pcs, and fence-agents-all`. Because RHEL 9 disables the HA DNF repository by default, we use `dnf config-manager --set-enabled highavailability` to surface the packages.

### 3. `03-cluster-init.sh`
**Purpose:** Build the Corosync ring.
**Context:** The script executes `pcs host auth` to validate credentials, then runs `pcs cluster setup`. This process generates `/etc/corosync/corosync.conf` dynamically. We set two critical properties here:
- `no-quorum-policy=ignore`: By default, in a 2-node cluster, if 1 node dies, the cluster loses "quorum" (majority vote, since 1 out of 2 is only 50%). If a cluster loses quorum, it freezes all resources. Since this is only a 2-node lab, we explicitly tell Pacemaker to ignore quorum math so the surviving node can keep running.
- `resource-stickiness=100`: This prevents the workload from infinitely bouncing between nodes ("flapping"). If Node 1 comes back online after a failure, we want the workload to "stick" to Node 2 rather than forcefully migrating back.

### 4. `04-selinux-systemd.sh`
**Purpose:** Disable systemd and prep contexts.
**Context:** `httpd` must be disabled from starting on boot. Pacemaker governs the runtime state of Apache completely. If Systemd fought Pacemaker to try to start or stop Apache, the cluster would break.

### 5. `05-cluster-resources.sh`
**Purpose:** Create the IP and Apache Primitives.
**Context:** We create an `ocf:heartbeat:IPaddr2` resource for our Virtual IP. We also create an `ocf:heartbeat:apache` resource. Crucially, we create two Pacemaker rules:
- **Colocation Constraint (INFINITY):** "Apache must always run exactly where the Virtual IP is running." If the VIP fails over, Apache must be forcefully stopped on the dead node and dragged over to the new node with it.
- **Order Constraint:** "You cannot start Apache until the VIP successfully binds."

### 6. `06-stonith-fencing.sh`
**Purpose:** Bridge the physical to virtual trust boundary.
**Context:** The host laptop acts as the "power switch". It runs the `fence_virtd` daemon. When Node 2 decides it needs to execute Node 1, it broadcasts a UDP Multicast packet to `225.0.0.12:1229`. The host laptop receives it, validates the cryptography using the shared `/etc/cluster/fence_xvm.key`, and executes `virsh destroy node1` natively. The script dynamically handles Ubuntu's backend `x86_64-linux-gnu` multi-arch plugin layout, as well as complex `iptables` and locally trusted `firewalld` rich-rules to ensure the Multicast ping-pong handshake is able to survive NAT routing safely!

## Validating Output

At the end of the day, running `pcs status` should give you output similar to the following:

```
Cluster name: ha_cluster
Node List:
  * Online: [ node1 node2 ]

Full List of Resources:
  * ClusterIP   (ocf:heartbeat:IPaddr2):         Started node1
  * WebSite     (ocf:heartbeat:apache):          Started node1
  * my-xvm-fence        (stonith:fence_xvm):     Started node2
```

*(Note that the STONITH agent itself usually runs on the opposing node, keeping a "gun pointed" across the network boundary).*
