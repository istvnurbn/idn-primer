# nix run .#vm: a local rehearsal machine for nixos-anywhere. QEMU with
# Secure Boot firmware in setup mode (no keys enrolled), a software TPM and
# two disks, booting a NixOS installer that accepts the keys in access.nix.
# Its disks, firmware variables and TPM state live in ./vm-state/ under the
# directory it is started from, so a rehearsal survives a reboot of the
# host. Extra arguments go to QEMU (e.g. -display none).
{nixpkgs}: let
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  inherit (pkgs) OVMFFull;

  installer =
    (nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
        {
          # nixos-anywhere logs in as root
          users.users.root.openssh.authorizedKeys.keys = (import ./access.nix).users.users.steve.openssh.authorizedKeys.keys;
          # The installer's sshd only starts on demand otherwise
          systemd.services.sshd.wantedBy = nixpkgs.lib.mkForce ["multi-user.target"];
        }
      ];
    })
    .config
    .system
    .build
    .isoImage;

  # swtpm and qemu_kvm have several outputs; the binaries are in .out
  qemu = "${pkgs.qemu_kvm.out}/bin";
  swtpm = "${pkgs.swtpm.out}/bin/swtpm";

  script = pkgs.writeShellApplication {
    name = "vm";
    runtimeInputs = [pkgs.coreutils];
    text = ''
      # Nix binaries find their libraries by RPATH. An inherited
      # LD_LIBRARY_PATH makes QEMU load libraries built against another glibc:
      # nixpkgs' claude-code wrapper puts unstable's alsa-lib there for every
      # program Claude Code starts
      unset LD_LIBRARY_PATH
      state="$PWD/vm-state"
      mkdir -p "$state/tpm"
      # Writable variables from OVMFFull's template: setup mode, no keys
      [ -e "$state/OVMF_VARS.fd" ] || install -m 644 ${OVMFFull.variables} "$state/OVMF_VARS.fd"
      [ -e "$state/main.qcow2" ] || ${qemu}/qemu-img create -q -f qcow2 "$state/main.qcow2" 64G
      [ -e "$state/data.qcow2" ] || ${qemu}/qemu-img create -q -f qcow2 "$state/data.qcow2" 32G

      # The first free port from $1 up. Not 2222 or 2223: known_hosts on
      # vermilion still holds understudy's old VM keys there.
      # shortcut: checked, not reserved, so a port taken right after is a QEMU error; rerun then
      free_port() {
        local port=$1
        while (echo >"/dev/tcp/127.0.0.1/$port") 2>/dev/null; do port=$((port + 1)); done
        echo "$port"
      }
      ssh_port=$(free_port 10022)
      initrd_port=$(free_port $((ssh_port + 1)))
      echo "vm: ssh -p $ssh_port root@127.0.0.1 (installer and installed system)"
      echo "vm: ssh -p $initrd_port root@127.0.0.1 (initrd unlock)"
      echo "vm: state in $state"

      ${swtpm} socket --tpm2 --tpmstate dir="$state/tpm" \
        --ctrl type=unixio,path="$state/tpm/sock" --terminate &
      while [ ! -S "$state/tpm/sock" ]; do sleep 0.1; done

      # The disks boot first once installed; until then the firmware falls
      # through to the installer
      exec ${qemu}/qemu-system-x86_64 \
        -enable-kvm -cpu host -smp 4 -m 4096 \
        -machine q35,smm=on \
        -global driver=cfi.pflash01,property=secure,value=on \
        -drive if=pflash,format=raw,unit=0,readonly=on,file=${OVMFFull.firmware} \
        -drive if=pflash,format=raw,unit=1,file="$state/OVMF_VARS.fd" \
        -chardev socket,id=chrtpm,path="$state/tpm/sock" \
        -tpmdev emulator,id=tpm0,chardev=chrtpm -device tpm-tis,tpmdev=tpm0 \
        -drive file="$state/main.qcow2",if=none,id=main,format=qcow2 \
        -device virtio-blk-pci,drive=main,serial=main,bootindex=1 \
        -drive file="$state/data.qcow2",if=none,id=data,format=qcow2 \
        -device virtio-blk-pci,drive=data,serial=data \
        -drive file="$(echo ${installer}/iso/*.iso)",media=cdrom,if=none,id=cd,readonly=on \
        -device ide-cd,drive=cd,bootindex=2 \
        -netdev user,id=net0,hostfwd=tcp:127.0.0.1:"$ssh_port"-:22,hostfwd=tcp:127.0.0.1:"$initrd_port"-:2222 \
        -device virtio-net-pci,netdev=net0 \
        "$@"
    '';
  };
in {
  type = "app";
  program = "${script}/bin/vm";
}
