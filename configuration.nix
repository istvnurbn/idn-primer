{
  config,
  lib,
  pkgs,
  ...
}: {
  imports = [
    ./disk-config.nix
    ./access.nix
  ];

  boot.loader = {
    # Use the systemd-boot EFI boot loader.
    systemd-boot.enable = true;
    efi.canTouchEfiVariables = true;
  };

  # Each host sets its name in flake.nix. A throw here would also fail
  # `nix flake check`, which evaluates every configuration, so the default
  # is a placeholder whose system fails to build: nixos-anywhere stops there.
  networking.hostName = lib.mkDefault "unset";
  system.checks = lib.optional (config.networking.hostName == "unset") (pkgs.runCommandLocal "hostname-unset" {} ''
    echo "set networking.hostName for this host in flake.nix" >&2
    exit 1
  '');

  # Hungarian keyboard on the console and the initrd's passphrase prompt.
  # Keep equal to iDN's (modules/dendritic.nix).
  console.keyMap = "hu";

  nix.settings = {
    # Enable the Flakes feature and the accompanying new nix command-line tool
    experimental-features = [
      "nix-command"
      "flakes"
    ];
  };

  environment.systemPackages = with pkgs; [
    curl
    gitMinimal
    msedit
  ];

  # Keep equal to iDN's (modules/dendritic.nix) or the host's own override there
  system.stateVersion = "26.05";
}
