#!/usr/bin/env bash
# Script: 01-kvm-provision.sh
# Objective: Provision two RHEL/Rocky 9 KVM VMs with static IPs on an isolated network.
# Prerequisites: libvirt, virt-install, cloud-image-utils, Rocky 9 GenericCloud image

set -euo pipefail

IMAGE_DIR="/var/lib/libvirt/images"
BASE_IMAGE="${IMAGE_DIR}/Rocky-9-GenericCloud-Base.qcow2"
NETWORK_NAME="ha-isolated"
DOMAIN="ha.lab"

if [ ! -f "$BASE_IMAGE" ]; then
    echo "ERROR: Base image $BASE_IMAGE not found."
    echo "Run: sudo wget https://dl.rockylinux.org/pub/rocky/9/images/x86_64/Rocky-9-GenericCloud.latest.x86_64.qcow2 -O $BASE_IMAGE"
    exit 1
fi

cat <<EOF > /tmp/${NETWORK_NAME}.xml
<network>
  <name>${NETWORK_NAME}</name>
  <forward mode="nat"/>
  <bridge name="virbr-ha" stp="on" delay="0"/>
  <mac address='52:54:00:11:22:33'/>
  <domain name='${DOMAIN}'/>
  <ip address="192.168.100.1" netmask="255.255.255.0">
    <dhcp>
      <range start="192.168.100.100" end="192.168.100.200"/>
    </dhcp>
  </ip>
</network>
EOF

if ! virsh net-info ${NETWORK_NAME} &>/dev/null; then
    virsh net-define /tmp/${NETWORK_NAME}.xml
    virsh net-autostart ${NETWORK_NAME}
    virsh net-start ${NETWORK_NAME}
fi

provision_node() {
    local NODE_NAME=$1
    local IP_ADDR=$2

    echo "Provisioning ${NODE_NAME}..."
    qemu-img create -f qcow2 -F qcow2 -b "${BASE_IMAGE}" "${IMAGE_DIR}/${NODE_NAME}.qcow2" 20G

    cat <<EOF > /tmp/${NODE_NAME}-meta-data
instance-id: ${NODE_NAME}
local-hostname: ${NODE_NAME}.${DOMAIN}
EOF

    cat <<EOF > /tmp/${NODE_NAME}-network-config
network:
  version: 2
  ethernets:
    nic0:
      match:
        name: eth0
      set-name: eth0
      dhcp4: false
      dhcp6: false
      addresses:
        - ${IP_ADDR}/24
      gateway4: 192.168.100.1
      nameservers:
        addresses:
          - 192.168.100.1
EOF

    cat <<EOF > /tmp/${NODE_NAME}-user-data
#cloud-config
disable_root: false
ssh_pwauth: True
chpasswd:
  users:
    - name: root
      password: password
      type: text
  expire: False
runcmd:
  - hostnamectl set-hostname ${NODE_NAME}.${DOMAIN}
  - echo "PermitRootLogin yes" > /etc/ssh/sshd_config.d/01-permitrootlogin.conf
  - sed -i 's/PasswordAuthentication no/PasswordAuthentication yes/g' /etc/ssh/sshd_config.d/*.conf || true
  - systemctl restart sshd
EOF

    cloud-localds --network-config /tmp/${NODE_NAME}-network-config "${IMAGE_DIR}/${NODE_NAME}-seed.iso" /tmp/${NODE_NAME}-user-data /tmp/${NODE_NAME}-meta-data

    virt-install \
        --name="${NODE_NAME}" \
        --vcpus=2 --memory=2048 \
        --os-variant=rhel9.0 \
        --boot uefi \
        --disk path="${IMAGE_DIR}/${NODE_NAME}.qcow2",device=disk,bus=virtio \
        --disk path="${IMAGE_DIR}/${NODE_NAME}-seed.iso",device=cdrom \
        --network network=${NETWORK_NAME},model=virtio \
        --graphics none --noautoconsole --import
}

provision_node "node1" "192.168.100.11"
provision_node "node2" "192.168.100.12"
