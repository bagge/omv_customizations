# Architecture

This repository separates reusable host mechanics from independently deployable
modules. Modules own their executables, configuration examples, service units,
tests and runbooks. Shared code is intentionally limited to literal
configuration parsing, logging, atomic state writes and email delivery.

Installed code lives below `/usr/local/libexec/omv-customizations`, active
configuration below `/etc/omv-customizations`, persistent state below
`/var/lib/omv-customizations`, and transient mounts below
`/run/omv-customizations`.

## Borg backup flow

1. A systemd timer starts the backup in a private mount namespace.
2. The runner takes an exclusive operation lock.
3. Exactly one configured filesystem UUID must be present.
4. UUID, filesystem type and block-device ancestry are checked.
5. The disk is mounted with `nodev,nosuid,noexec` under `/run`.
6. A disk marker and the Borg repository ID must match configuration.
7. Inventory and consistency hooks prepare stable inputs.
8. Borg creates one archive containing all explicit source roots.
9. State changes only after a successful archive.
10. If enabled, scoped retention and periodic compaction run.
11. Cleanup hooks run and the disk is unmounted before the service exits.

Each 8 TB disk contains an independent encrypted repository. Deduplication and
retention are local to that repository; the histories are usable independently
but are not mirrors of one another.

