# Encrypted rotating Borg backups

This module backs up an OMV NAS to one of two independently usable 8 TB ext4
disks. Only one disk is expected to be connected. A successful backup on the
other disk starts a new 14-day rotation interval.

## Properties

- Borg 1.4.x with `repokey-blake2` encryption and LZ4 compression.
- Exact filesystem UUID, ext4 type, disk marker and Borg repository-ID checks.
- Refusal when zero or multiple configured disks are connected.
- Private systemd mount namespace and `nodev,nosuid,noexec` mount options.
- Explicit source lists for shared folders, Docker persistent data, Plex data
  and a generated NAS reconstruction inventory.
- Pre/post consistency hooks without a dependency on a larger framework.
- Retention disabled until its preview is reviewed on both repositories.
- Journald logs, failure email, rotation reminders and atomic local state.
- Safe restore commands that extract only to an existing empty directory.
- Fail-closed helpers for validating and logically detaching a backup disk, and
  for rescanning exactly one configured PCI/ATA bay after insertion.
- Managed `/usr/local/sbin` links for the detach, detect, restore and
  prune-preview operator commands.
- Mock-based tests that require neither Borg nor real block devices.

The module does not format disks, initialize repositories, repair corruption,
install Borg, edit OMV's configuration database, or enable its own timers.

The hot-plug helpers require deployment-specific PCI and ATA port values in the
active host configuration. The shipped example deliberately leaves them blank.

## Supported Borg version

The runner accepts Borg `>=1.4,<2.0`. Borg 2 uses a different repository format
and is deliberately rejected. Pin and verify the chosen Borg 1.4 artifact; do
not install Borg through `pip` into OMV's system Python.

## Runbooks

1. [Provision disks and repositories](docs/provisioning.md)
2. [Configure and operate backups](docs/operations.md)
3. [Restore data safely](docs/restore.md)
4. [Recover a replacement NAS](docs/disaster-recovery.md)

Upstream references: [Borg stable documentation](https://borgbackup.readthedocs.io/en/stable/),
[Borg encryption](https://borgbackup.readthedocs.io/en/stable/usage/init.html), and
[Borg key export](https://borgbackup.readthedocs.io/en/stable/usage/key.html).

