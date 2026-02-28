# HA Cluster Failover Lab

A fully automated laboratory environment for building, configuring, and testing a 2-node High-Availability (HA) cluster using **Pacemaker**, **Corosync**, and **KVM/Libvirt**.

This project provisions two Rocky Linux 9 virtual machines on a local Ubuntu hypervisor, installs the necessary HA cluster stack, configures an Active/Passive Apache web server architecture with a floating Virtual IP (VIP), and establishes functional STONITH (`fence_xvm`) to gracefully handle split-brain and node failure scenarios.

## Architecture
* **OS:** Rocky Linux 9 (Virtual Machines)
* **Hypervisor:** Ubuntu Linux (KVM/Libvirt)
* **Cluster Manager:** Pacemaker & PCS
* **Messaging Layer:** Corosync
* **Fencing (STONITH):** `fence_xvm` (Multicast KVM Fencing)
* **Workload:** Apache HTTPD (`httpd`)

## Repository Structure

The provisioning and configuration of the cluster is broken down into sequential, automated bash scripts:

### Provisioning & Prerequisites
* `01-kvm-provision.sh` - Uses `virt-install` and `cloud-init` to rapidly deploy two Rocky Linux 9 clones using COW (Copy-On-Write) disks. Injects a static IP network configuration on a dedicated `ha-isolated` bridged libvirt network.
* `02-cluster-prereqs.sh` - Enables the RHEL 9 `HighAvailability` repository, installs cluster daemons (pacemaker, pcs, corosync), provisions Firewalld exception rules, and syncs the `hacluster` authentication keys between nodes.

### Cluster Configuration
* `03-cluster-init.sh` - Authenticates Corosync across the nodes, creates the `ha_cluster` quorum ring, and modifies default resource stickiness properties.
* `04-selinux-systemd.sh` - Prepares the SELinux execution contexts and disables `httpd` from systemd so it can be natively governed by Pacemaker OCF resource agents.
* `05-cluster-resources.sh` - Creates the cluster primitives: The `192.168.100.50` Virtual IP address (`IPaddr2`) and the Apache webserver (`apache`). Modifies colocation constraints (INFINITY binding) and chronologinal ordering constraints.
* `06-stonith-fencing.sh` - Automates the configuration of the Multicast `fence_virtd` daemon on the Host Hypervisor, establishes Trust keys, configures `iptables` and `firewalld` UDP-1229 routing rules, and registers the `fence_xvm` STONITH agent in the `pcs` Configuration Information Base (CIB).

### Testing & Validation
* `run-tests.sh` - A wrapper script that securely copies the BATS test payloads over SCP and executes them dynamically inside the VM node environment.
* `tests/01-prereqs.bats` - Validates HA packages, `pcsd` daemon states, and firewall definitions.
* `tests/02-cluster-status.bats` - Validates the Corosync ring quorum, Elected Designated Controller (DC), and global STONITH properties.
* `tests/03-crm-simulate.bats` - Leverages the Pacemaker `crm_simulate` CLI to inject hypothetical physical node and application-level monitoring failures into a shadow CIB file, mathematically asserting that the VIP and Apache workloads seamlessly migrate over.

## Usage

**1. Build the VMs:**
Execute the provisioning script on your Host Linux Hypervisor:
```bash
sudo ./01-kvm-provision.sh
```

**2. Configure the Cluster:**
Once the VMs are reachable, run the prerequisite and startup scripts. These will utilize `sshpass` to remotely execute the cluster configurations directly on `node1`.
```bash
./02-cluster-prereqs.sh
./03-cluster-init.sh
./04-selinux-systemd.sh
./05-cluster-resources.sh
./06-stonith-fencing.sh
```

**3. Test the Failover:**
Validate the cluster constraint logic using the BATS simulate suite:
```bash
./run-tests.sh tests/03-crm-simulate.bats
```

To view the live Active website mapped to the floating VIP, run:
```bash
curl http://192.168.100.50
```

To explicitly test a hard node crash and watch STONITH handle the destruction and recovery, physically kill `node1` from the Host hypervisor:
```bash
sudo virsh shutdown node1
```

The WebSite and VIP resources will instantly migrate to `node2`.
