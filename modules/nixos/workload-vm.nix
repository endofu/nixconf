{
  config,
  lib,
  pkgs,
  ...
}:

with lib;

let
  cfg = config.modules.workloadVm;

  networkXml = pkgs.writeText "${cfg.vmName}-network.xml" ''
    <network>
      <name>${cfg.networkName}</name>
      <forward mode="nat">
        <nat>
          <port start="1024" end="65535"/>
        </nat>
      </forward>
      <bridge name="${cfg.bridgeName}" stp="on" delay="0"/>
      <ip address="${cfg.gatewayIp}" netmask="255.255.255.0">
        <dhcp>
          <range start="${cfg.subnetPrefix}.100" end="${cfg.subnetPrefix}.200"/>
          <host mac="${cfg.vmMac}" name="${cfg.vmName}" ip="${cfg.vmIp}"/>
        </dhcp>
      </ip>
    </network>
  '';

  firewallApplyScript = pkgs.writeShellScript "sdmnt-workload-firewall-apply" ''
    set -euo pipefail
    IPT="${pkgs.iptables}/bin/iptables"
    IP6T="${pkgs.iptables}/bin/ip6tables"
    BR="${cfg.bridgeName}"

    # --- IPv4 FORWARD isolation (strictly above LIBVIRT_FWO) ---
    $IPT -N SDMNT_WL_FWD 2>/dev/null || true
    $IPT -F SDMNT_WL_FWD
    $IPT -A SDMNT_WL_FWD -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
    # Block VM -> RFC1918 private LANs, CGNAT/Tailscale, link-local, loopback
    $IPT -A SDMNT_WL_FWD -d 10.0.0.0/8 -j DROP
    $IPT -A SDMNT_WL_FWD -d 172.16.0.0/12 -j DROP
    $IPT -A SDMNT_WL_FWD -d 192.168.0.0/16 -j DROP
    $IPT -A SDMNT_WL_FWD -d 100.64.0.0/10 -j DROP
    $IPT -A SDMNT_WL_FWD -d 169.254.0.0/16 -j DROP
    $IPT -A SDMNT_WL_FWD -d 127.0.0.0/8 -j DROP
    # Anything else (public WAN, NetBird outer UDP to Edge) falls through to LIBVIRT_FWO

    while $IPT -D FORWARD -i "$BR" -j SDMNT_WL_FWD 2>/dev/null; do :; done
    $IPT -I FORWARD 1 -i "$BR" -j SDMNT_WL_FWD

    # --- IPv4 INPUT isolation (VM -> host services blocked except DHCP/DNS) ---
    $IPT -N SDMNT_WL_INP 2>/dev/null || true
    $IPT -F SDMNT_WL_INP
    $IPT -A SDMNT_WL_INP -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
    $IPT -A SDMNT_WL_INP -p udp --dport 67 -j ACCEPT
    $IPT -A SDMNT_WL_INP -p udp --dport 53 -j ACCEPT
    $IPT -A SDMNT_WL_INP -p tcp --dport 53 -j ACCEPT
    $IPT -A SDMNT_WL_INP -j DROP

    while $IPT -D INPUT -i "$BR" -j SDMNT_WL_INP 2>/dev/null; do :; done
    $IPT -I INPUT 1 -i "$BR" -j SDMNT_WL_INP

    # --- IPv6 total drop from VM bridge (prevent IPv6 LAN bypass) ---
    while $IP6T -D FORWARD -i "$BR" -j DROP 2>/dev/null; do :; done
    $IP6T -I FORWARD 1 -i "$BR" -j DROP
    while $IP6T -D INPUT -i "$BR" -j DROP 2>/dev/null; do :; done
    $IP6T -I INPUT 1 -i "$BR" -j DROP
  '';

  firewallCleanScript = pkgs.writeShellScript "sdmnt-workload-firewall-clean" ''
    IPT="${pkgs.iptables}/bin/iptables"
    IP6T="${pkgs.iptables}/bin/ip6tables"
    BR="${cfg.bridgeName}"
    while $IPT -D FORWARD -i "$BR" -j SDMNT_WL_FWD 2>/dev/null; do :; done
    while $IPT -D INPUT -i "$BR" -j SDMNT_WL_INP 2>/dev/null; do :; done
    $IPT -F SDMNT_WL_FWD 2>/dev/null || true
    $IPT -X SDMNT_WL_FWD 2>/dev/null || true
    $IPT -F SDMNT_WL_INP 2>/dev/null || true
    $IPT -X SDMNT_WL_INP 2>/dev/null || true
    while $IP6T -D FORWARD -i "$BR" -j DROP 2>/dev/null; do :; done
    while $IP6T -D INPUT -i "$BR" -j DROP 2>/dev/null; do :; done
  '';

  authKeysYaml = concatMapStringsSep "\n" (k: "      - ${k}") cfg.sshAuthorizedKeys;

  initVmScript = pkgs.writeShellScriptBin "sdmnt-workload-vm-init" ''
    set -euo pipefail

    if [ "$(id -u)" -ne 0 ]; then
      echo "Please run as root (e.g. sudo sdmnt-workload-vm-init)" >&2
      exit 1
    fi

    VM_NAME="${cfg.vmName}"
    STORAGE_DIR="${cfg.storageDir}"
    BASE_IMG="$STORAGE_DIR/base/noble-server-cloudimg-amd64.img"
    DISK_IMG="$STORAGE_DIR/$VM_NAME.qcow2"
    SEED_ISO="$STORAGE_DIR/seed.iso"
    NET_NAME="${cfg.networkName}"
    IMAGE_URL="${cfg.cloudImageUrl}"

    if ${pkgs.libvirt}/bin/virsh dominfo "$VM_NAME" >/dev/null 2>&1; then
      echo "VM '$VM_NAME' already exists:"
      ${pkgs.libvirt}/bin/virsh dominfo "$VM_NAME"
      exit 0
    fi

    mkdir -p "$STORAGE_DIR/base" "$STORAGE_DIR/cloud-init"

    if [ ! -f "$BASE_IMG" ]; then
      echo "Downloading Ubuntu 24.04 LTS cloud image..."
      ${pkgs.curl}/bin/curl -fL --retry 3 -o "$BASE_IMG.tmp" "$IMAGE_URL"
      mv "$BASE_IMG.tmp" "$BASE_IMG"
    fi

    if [ ! -f "$DISK_IMG" ]; then
      echo "Creating standalone ${toString cfg.diskSizeGiB}G qcow2 disk at $DISK_IMG..."
      ${pkgs.qemu_kvm}/bin/qemu-img convert -f qcow2 -O qcow2 "$BASE_IMG" "$DISK_IMG"
      ${pkgs.qemu_kvm}/bin/qemu-img resize "$DISK_IMG" "${toString cfg.diskSizeGiB}G"
    fi

    cat > "$STORAGE_DIR/cloud-init/meta-data" <<EOF
    instance-id: $VM_NAME-01
    local-hostname: $VM_NAME
    EOF

    cat > "$STORAGE_DIR/cloud-init/user-data" <<'EOF'
    #cloud-config
    hostname: ${cfg.vmName}
    fqdn: ${cfg.vmName}.internal
    manage_etc_hosts: true
    disable_root: false
    ssh_pwauth: false

    users:
      - name: ${cfg.adminUser}
        groups: [sudo]
        shell: /bin/bash
        sudo: ALL=(ALL) NOPASSWD:ALL
        lock_passwd: true
        ssh_authorized_keys:
    ${authKeysYaml}

    package_update: true
    packages:
      - qemu-guest-agent
      - python3
      - curl
      - ca-certificates

    runcmd:
      - systemctl enable --now qemu-guest-agent
    EOF

    cat > "$STORAGE_DIR/cloud-init/network-config" <<EOF
    version: 2
    ethernets:
      id0:
        match:
          macaddress: "${cfg.vmMac}"
        dhcp4: false
        dhcp6: false
        accept-ra: false
        addresses:
          - ${cfg.vmIp}/24
        routes:
          - to: default
            via: ${cfg.gatewayIp}
        nameservers:
          addresses:
            - 1.1.1.1
            - 9.9.9.9
    EOF

    echo "Generating cloud-init seed ISO..."
    ${pkgs.cloud-utils}/bin/cloud-localds \
      --network-config="$STORAGE_DIR/cloud-init/network-config" \
      "$SEED_ISO" \
      "$STORAGE_DIR/cloud-init/user-data" \
      "$STORAGE_DIR/cloud-init/meta-data"

    # Ensure isolated network is up and firewall rules sit above LIBVIRT_FWO
    systemctl start sdmnt-workload-network.service

    echo "Defining and starting KVM VM '$VM_NAME' (${toString cfg.vcpus} vCPU, ${toString cfg.memoryMiB} MiB RAM, ${toString cfg.diskSizeGiB} GiB disk)..."
    ${pkgs.virt-manager}/bin/virt-install \
      --name "$VM_NAME" \
      --memory "${toString cfg.memoryMiB}" \
      --vcpus "${toString cfg.vcpus}" \
      --cpu host-passthrough \
      --import \
      --disk "path=$DISK_IMG,format=qcow2,bus=virtio,discard=unmap" \
      --disk "path=$SEED_ISO,device=cdrom" \
      --network "network=$NET_NAME,model=virtio,mac=${cfg.vmMac}" \
      --osinfo "detect=on,require=off" \
      --graphics none \
      --console pty,target_type=serial \
      --autostart \
      --noautoconsole

    echo "VM '$VM_NAME' started. Break-glass SSH from host: ssh ${cfg.adminUser}@${cfg.vmIp}"
  '';
in
{
  options.modules.workloadVm = {
    enable = mkEnableOption "Hardware-isolated Ubuntu KVM Workload node VM (ADR 0004)";

    vmName = mkOption {
      type = types.str;
      default = "sdmnt-workload";
      description = "libvirt domain name and guest hostname";
    };

    vcpus = mkOption {
      type = types.int;
      default = 6;
      description = "Number of vCPUs allocated to the Workload node VM";
    };

    memoryMiB = mkOption {
      type = types.int;
      default = 12288;
      description = "RAM in MiB allocated to the Workload node VM";
    };

    diskSizeGiB = mkOption {
      type = types.int;
      default = 120;
      description = "Thin-provisioned qcow2 disk ceiling in GiB";
    };

    adminUser = mkOption {
      type = types.str;
      default = "sdmnt";
      description = "Non-root sudo admin user created via cloud-init";
    };

    sshAuthorizedKeys = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "SSH public keys authorized for adminUser inside the VM";
    };

    networkName = mkOption {
      type = types.str;
      default = "sdmnt-workload";
      description = "libvirt virtual network name";
    };

    bridgeName = mkOption {
      type = types.str;
      default = "virbr-wl";
      description = "Linux bridge name for the isolated Workload node VM network";
    };

    subnetPrefix = mkOption {
      type = types.str;
      default = "10.30.0";
      description = "First three octets of the isolated /24 subnet";
    };

    gatewayIp = mkOption {
      type = types.str;
      default = "10.30.0.1";
      description = "Host gateway IP on the isolated bridge";
    };

    vmIp = mkOption {
      type = types.str;
      default = "10.30.0.10";
      description = "Static IPv4 address assigned to the Workload node VM";
    };

    vmMac = mkOption {
      type = types.str;
      default = "52:54:00:30:00:10";
      description = "Deterministic MAC address for the Workload node VM NIC";
    };

    storageDir = mkOption {
      type = types.str;
      default = "/var/lib/libvirt/images/sdmnt-workload";
      description = "Host directory storing the VM disk image and cloud-init seed";
    };

    cloudImageUrl = mkOption {
      type = types.str;
      default = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img";
      description = "Official Ubuntu 24.04 LTS x86_64 cloud image URL";
    };
  };

  config = mkIf (cfg.enable && pkgs.stdenv.hostPlatform.isLinux) {
    virtualisation.libvirtd = {
      enable = true;
      onBoot = "start";
      onShutdown = "shutdown";
      qemu = {
        package = pkgs.qemu_kvm;
        runAsRoot = true;
      };
    };

    boot.kernel.sysctl."net.ipv4.ip_forward" = mkDefault 1;

    environment.systemPackages = with pkgs; [
      libvirt
      virt-manager
      cloud-utils
      qemu_kvm
      initVmScript
    ];

    networking.firewall = {
      extraCommands = "${firewallApplyScript}";
      extraStopCommands = "${firewallCleanScript}";
    };

    # Declaratively ensure the isolated libvirt network exists, autostarts, and
    # re-inserts our isolation chains above LIBVIRT_FWO / LIBVIRT_INP.
    systemd.services.sdmnt-workload-network = {
      description = "Ensure isolated libvirt network and firewall for ${cfg.vmName}";
      after = [
        "libvirtd.service"
        "firewall.service"
        "network-online.target"
      ];
      requires = [ "libvirtd.service" ];
      wants = [ "network-online.target" ];
      wantedBy = [
        "multi-user.target"
        "libvirtd.service"
      ];
      partOf = [
        "libvirtd.service"
        "firewall.service"
      ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "sdmnt-workload-network-up" ''
          set -euo pipefail
          VIRSH="${pkgs.libvirt}/bin/virsh"

          # Wait briefly for libvirtd socket
          for _ in $(seq 1 15); do
            if $VIRSH net-list --all >/dev/null 2>&1; then
              break
            fi
            sleep 1
          done

          if ! $VIRSH net-info "${cfg.networkName}" >/dev/null 2>&1; then
            $VIRSH net-define "${networkXml}"
          fi
          $VIRSH net-autostart "${cfg.networkName}"
          if ! $VIRSH net-info "${cfg.networkName}" | grep -q "Active:.*yes"; then
            $VIRSH net-start "${cfg.networkName}"
          fi

          # Always re-apply firewall isolation strictly above libvirt's chains
          ${firewallApplyScript}
        '';
      };
    };
  };
}
