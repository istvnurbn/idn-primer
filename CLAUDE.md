# idn-primer (iDN Primer)

nixos-anywhere templates that install a minimal NixOS onto a new machine; [iDN](https://github.com/istvnurbn/idn) then takes it over.

## Files

| File | What |
| --- | --- |
| `flake.nix` | the three configurations, `nix fmt`, the formatting check, `apps.x86_64-linux.vm` |
| `configuration.nix` | the minimal system: systemd-boot, the Hungarian keymap (also at the passphrase prompt), flakes, curl, git, msedit. The hostname defaults to `unset`, whose system fails to build |
| `disk-config.nix` | the disko layout, its switches `impermanence`, `luks`, `data`, and `swapSize`. The disko script throws until a disk is set |
| `access.nix` | the only personal file: steve with the vermilion and hexley SSH keys, passwordless sudo for wheel; root SSH and passwords off. The work laptop's key is left out on purpose |
| `hardware-configuration.nix` | a placeholder that evaluates as x86_64 but fails the build; a `generic` install overwrites it |
| `vm.nix` | `nix run .#vm`: a QEMU target with Secure Boot in setup mode, a TPM and two disks, booting an installer that takes `access.nix`'s keys. Its state stays in `./vm-state/` |

## Configurations

- `hetzner-cloud` and `hetzner-cloud-aarch64`: one `hetzner` function, the disk is always `/dev/sda`, with the qemu-guest profile. IPv6 needs the per-machine networkd line.
- `generic`: any other UEFI machine, x86_64 or aarch64. The install generates its `hardware-configuration.nix`; redistributable firmware is on.
- UEFI only, with Secure Boot off during the install.

## The layout it installs (must match iDN)

- GPT, a 1G ESP at `/boot`, and a btrfs root labelled `nixos` (zstd) with subvolumes `/root` (mounted at `/`), `/nix`, `/swap` (the swapfile) and, with `impermanence`, `/persist`.
- `luks`: LUKS2 around the root, opened as `/dev/mapper/crypted`, partlabel `disk-main-root`.
- `data`: a second disk with one btrfs partition labelled `data`, in LUKS2 with the same passphrase (partlabel `disk-data-data`), unmounted until iDN takes over.
- Each switch must match the iDN host: `impermanence` ↔ `impermanence`, `luks` ↔ `luks`, `data` ↔ `disko-btrfs-data`. iDN's `disko-btrfs-impermanence-main` and `disko-btrfs-data` mount the same layout, so change both repos together.

## Per-machine values

Set them in `flake.nix` and `disk-config.nix` before an install. Afterwards: `git restore flake.nix disk-config.nix hardware-configuration.nix`.

| Host | Configuration | Disks | Switches | `swapSize` | Also |
| --- | --- | --- | --- | --- | --- |
| vermilion (NC-01) | `generic` | `nvme-CT1000T710SSD8_2536530B906D`, data `nvme-CT2000T710SSD8_2532525EB150` | impermanence, luks, data | `48G` | the Nyx cache line (its kernel is only in Nyx's cache); keep its SSH host keys through `extra/` |
| semaphore | `hetzner-cloud` | `/dev/sda` | impermanence, luks | `4G` | the IPv6 line, `2a01:4f8:1c1e:96aa::1/64` |
| parallax (MIGRATION.md 0.3) | `generic` | `nvme-KINGSTON_OM8PGP4512Q-A0_50026B73828A0217`, data `ata-Samsung_SSD_870_EVO_4TB_S758NX0Y105147W` | impermanence, luks, data | `8G` | `--generate-hardware-config`; keep `igc` for the initrd's SSH |

## The install, as README.md lays it out

1. Prepare this repo: `access.nix`, the per-machine lines, the switches.
2. Root SSH on the target: kexec from a running Linux, or the NixOS minimal ISO (`sudo loadkeys hu`, `sudo passwd root`), then `ssh-copy-id`.
3. Install with nixos-anywhere: `--flake .#<configuration>`, plus `--generate-hardware-config nixos-generate-config ./hardware-configuration.nix` on `generic`, and `--disk-encryption-keys /tmp/secret.key <file>` with `luks`. `--copy-host-keys` keeps the target's old host keys.
4. First boot: the passphrase on the console (the Hetzner Cloud Console for semaphore).
5. Hand over to iDN: make the host a sops recipient and push before the clone; then on the target: (1) the initrd host key, (2) the data disk's keyfile, (3) clone iDN and `nixos-rebuild boot --flake ~/idn#<host> --sudo`, (4) copy what iDN keeps into `/persist`, (5) reboot.
6. Secure Boot and the TPM: enroll the staged keys, seal the disk key to PCR 7 and an empty PCR 15 with `systemd-cryptenroll`, keep a recovery key off the machine.

## Working here

- `nix fmt` (treefmt with alejandra); a Claude Code hook runs it after every Edit and Write. Dependabot updates the inputs. nixpkgs follows `nixos-26.11`, iDN's stable.
- `nix flake check` evaluates the three configurations as committed and builds the formatting check, so it fails only on a real error. The per-machine guards stay out of its way: a missing hostname or hardware configuration fails the system's build, a missing disk the disko script's evaluation, and the check does neither. Building on the target (from hexley, which can't build x86_64-linux), nixos-anywhere formats before it builds the system, so those two stop the install after formatting; the disk stops it before.
- Work in `~/Projects/idn-primer`. The clone in `~/Projects/move_to_idn/idn-primer` is a read-only reference for the migration docs.

## Fleet

The fleet's facts (machines, network, services, secrets, repos, plans and the working rules) live in the private idn-fleet repo, cloned at `~/Projects/idn-fleet`:

@~/Projects/idn-fleet/FLEET.md
