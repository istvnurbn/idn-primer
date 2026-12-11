# A placeholder: a `generic` install overwrites it with the generated one.
# Like the hostname in configuration.nix, it fails the build, not the
# evaluation, so `nix flake check` can evaluate `generic`.
{
  lib,
  pkgs,
  ...
}: {
  # The generated file sets the target's platform; this one only lets it evaluate
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  system.checks = [
    (pkgs.runCommandLocal "hardware-configuration-placeholder" {} ''
      echo "Have you forgotten to run nixos-anywhere with --generate-hardware-config nixos-generate-config ./hardware-configuration.nix?" >&2
      exit 1
    '')
  ];
}
