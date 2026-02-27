#!/usr/bin/env bash
# Script: 04-selinux-systemd.sh
# Objective: Prepare httpd systemd unit and SELinux contexts for Pacemaker control.

# 1. Systemd Handling
# In a Pacemaker-managed cluster, the cluster Resource Manager (CRM) is exclusively 
# responsible for the lifecycle of HA services. If systemd starts httpd natively, 
# Pacemaker may detect a false state.
systemctl disable --now httpd
echo "Hello from HA Cluster Node: \$(hostname)" > /var/www/html/index.html

# 2. SELinux Handling for Pacemaker
# RHEL SELinux ships with policies (daemons/pacemaker.pp) governing the context 'pacemaker_t'.
# When pacemaker executes resource agents (like ocf:heartbeat:apache), SELinux permits
# transitions out of pacemaker_t into standard application contexts (like httpd_t).

# SCENARIO: Custom Monitoring Scripts
# If you add an arbitrary script (e.g., /usr/local/bin/my_monitor.sh) to run health checks,
# SELinux WILL block it because it lacks the appropriate file contexts for execution.

# How to fix context for an arbitrary script:
# semanage fcontext -a -t cluster_exec_t "/usr/local/bin/my_monitor.sh"
# restorecon -v /usr/local/bin/my_monitor.sh

echo "Systemd explicitly configured to ignore httpd. Custom SELinux execution notes appended."
