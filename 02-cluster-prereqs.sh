#!/usr/bin/env bash
# Script: 02-cluster-prereqs.sh
# Objective: Configure /etc/hosts, passwordless SSH, required packages, and firewalld.

NODES=("192.168.100.11" "192.168.100.12")
SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
CLUSTER_AUTH_PASS="hacluster123"

[ ! -f ~/.ssh/id_rsa ] && ssh-keygen -t rsa -N "" -f ~/.ssh/id_rsa

for IP in "${NODES[@]}"; do
    echo "Configuring prerequisites on $IP..."
    sshpass -p 'password' ssh-copy-id $SSH_OPTS root@$IP
    ssh $SSH_OPTS root@$IP <<EOF
        echo -e "192.168.100.11\tnode1.ha.lab\tnode1" >> /etc/hosts
        echo -e "192.168.100.12\tnode2.ha.lab\tnode2" >> /etc/hosts

        dnf install -y 'dnf-command(config-manager)'
        dnf config-manager --set-enabled highavailability
        dnf install -y pacemaker pcs corosync fence-agents-all httpd wget firewalld sshpass
        
        systemctl enable --now firewalld
        firewall-cmd --permanent --add-service=high-availability
        firewall-cmd --permanent --add-service=http
        firewall-cmd --reload

        echo "${CLUSTER_AUTH_PASS}" | passwd --stdin hacluster 2>/dev/null || echo "hacluster:${CLUSTER_AUTH_PASS}" | chpasswd
        systemctl enable --now pcsd
EOF
done

# Passwordless SSH between the nodes themselves
ssh $SSH_OPTS root@192.168.100.11 "ssh-keygen -t rsa -N \"\" -f ~/.ssh/id_rsa && sshpass -p 'password' ssh-copy-id $SSH_OPTS root@192.168.100.12"
ssh $SSH_OPTS root@192.168.100.12 "ssh-keygen -t rsa -N \"\" -f ~/.ssh/id_rsa && sshpass -p 'password' ssh-copy-id $SSH_OPTS root@192.168.100.11"
