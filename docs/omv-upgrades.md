# OMV upgrades

Before an OMV major upgrade:

1. Complete and verify a backup on each rotation disk.
2. Perform a small restore drill from each disk.
3. Save the generated NAS inventory and current project revision.
4. Disable all module timers.
5. Keep both backup disks disconnected during the OS upgrade.

After the upgrade, reinstall the project, verify the supported Borg version,
review source paths and filesystem UUIDs, and run backup and integrity dry-runs
before re-enabling timers. Do not restore old OMV-generated files wholesale.
Use the captured `config.xml` and inventory as reconstruction references through
the supported OMV interface.
