# Disaster recovery

This procedure assumes the original NAS system disk is unusable. Do not modify
the surviving data array or backup disk while diagnosing hardware.

1. Install a supported OMV release on a separate system disk.
2. Install a compatible Borg 1.4 client and this tagged project revision.
3. Recreate root-only passphrase files from the password manager.
4. Configure only one backup disk using its recorded filesystem UUID and Borg
   repository ID.
5. Connect that disk and list archives before attempting any extraction.
6. Run a normal read-only check. Never start with `borg check --repair`.
7. Restore the generated inventory and `openmediavault-config.xml` to staging.
8. Recreate storage, shared folders, users, services and permissions through
   OMV's supported interface, using the old configuration only as a reference.
9. Restore shared data to prepared target filesystems.
10. Recreate Docker services from Compose definitions, restore persistent data
    and database dumps, then validate one service at a time.
11. Restore Plex application data with Plex stopped, correct ownership, and
    media mounted at the expected paths.
12. Perform checksums, permission checks and application tests before enabling
    clients or scheduled backups.

If the repository's embedded repokey is damaged, use the separately exported
key plus its passphrase. If Borg reports corruption, preserve the original disk
and obtain a second copy before considering repair. Borg repair can discard
additional data and is outside this automation.

