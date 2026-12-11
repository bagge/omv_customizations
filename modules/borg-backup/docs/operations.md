# Operations

## Configure the host

Install the project, then copy and rename the examples from
`/usr/local/share/omv-customizations/examples/borg-backup` into
`/etc/omv-customizations/borg-backup`.

Required active files are:

- `backup.conf`
- one `.conf` file for each disk under `disks.d`
- one or more `.list` files under `sources.d`
- desired `.patterns` files under `patterns`

Replace every placeholder. The source lists should contain real storage paths,
not `/export` bind mounts. Include Compose definitions, Docker persistent bind
mounts or named-volume locations, Plex application data, and the generated
inventory. Do not include all of `/var/lib/docker`.

If the backup bay needs an explicit SATA rescan after insertion, configure its
verified hardware identity in `backup.conf`:

    HOTPLUG_CONTROLLER_PCI=REPLACE_WITH_DDDD:BB:SS.F
    HOTPLUG_ATA_PORT=REPLACE_WITH_ataN
    HOTPLUG_SETTLE_SECONDS=30

These are a controller PCI address and kernel ATA port, not a transient SCSI
host number. Keep the site-specific values in the private deployment
configuration. Before using them, verify resolution without scanning:

    sudo /usr/local/libexec/omv-customizations/modules/borg-backup/bin/omv-borg-detect \
        --dry-run

Inventory can be reviewed independently:

    sudo /usr/local/libexec/omv-customizations/modules/borg-backup/bin/omv-borg-inventory \
        --output /var/lib/omv-customizations/borg-backup/inventory

The Docker inspection can contain environment secrets; inventory permissions
and the encrypted repository must remain private.

## Application consistency

Configure supported database dumps in an executable `pre.d` hook. Plex should
keep its scheduled database backups enabled. If desired, briefly stop Plex only
long enough to copy its current SQLite files to a configured staging source;
do not stop it for the full Borg run. Every temporary stop must have a matching
idempotent `post.d` hook.

## First backups

With exactly one configured disk attached:

    sudo systemctl start omv-customizations-borg-backup.service
    sudo journalctl -u omv-customizations-borg-backup.service

Before that first real run, an interactive preflight and Borg create dry-run is
recommended:

    sudo /usr/local/libexec/omv-customizations/modules/borg-backup/bin/omv-borg-backup \
        --dry-run

List archives and perform a restore drill. Repeat the complete process with the
other disk.

## Retention activation

Pruning defaults to disabled. On each disk, preview exactly what the configured
policy would remove:

    sudo /usr/local/libexec/omv-customizations/modules/borg-backup/bin/omv-borg-prune-preview

Only after reviewing both repositories set `PRUNE_ENABLED=true`. Automated
pruning is scoped to `${ARCHIVE_PREFIX}-*`, runs only after a successful backup,
and keeps 14 daily, 8 weekly, 12 monthly and 3 yearly archives by default.
Compaction runs every 30 days after successful pruning.

## Checks

The weekly timer runs a bounded repository-only check, and the optional monthly
timer cryptographically verifies data referenced by the latest archive:

    sudo systemctl start omv-customizations-borg-check.service
    sudo systemctl start omv-customizations-borg-verify-latest.service

Additional manual checks are available:

    sudo /usr/local/libexec/omv-customizations/modules/borg-backup/bin/omv-borg-check \
        --latest-data
    sudo /usr/local/libexec/omv-customizations/modules/borg-backup/bin/omv-borg-check \
        --full

Measure full-check duration before scheduling it. No automated path supplies
`--repair`.

## Enable scheduling

After both disks pass backup, list, check and restore tests:

    sudo systemctl enable --now omv-customizations-borg-backup.timer
    sudo systemctl enable --now omv-customizations-borg-check.timer
    sudo systemctl enable --now omv-customizations-borg-verify-latest.timer
    sudo systemctl enable --now omv-customizations-borg-rotation.timer
    systemctl list-timers 'omv-customizations-borg-*'

Email failures are sent through the configured sendmail-compatible transport.
Rotation begins with the first successful backup after a disk change and is due
after 14 days.

## Swapping disks

The helpers are for fully provisioned repositories with active disk
configuration and available passphrase files. Both take the same exclusive lock
as backup, check, prune-preview and restore operations.

1. Confirm the last backup succeeded in journald.
2. Preview detachment using the logical disk ID from `disks.d`:

       sudo /usr/local/libexec/omv-customizations/modules/borg-backup/bin/omv-borg-detach \
           --confirm backup-a --dry-run

3. Perform the validated unmount, flush and kernel removal:

       sudo /usr/local/libexec/omv-customizations/modules/borg-backup/bin/omv-borg-detach \
           --confirm backup-a

4. Pull the disk only after the helper reports that it is logically detached.
5. Insert the other disk and run the targeted detection helper:

       sudo /usr/local/libexec/omv-customizations/modules/borg-backup/bin/omv-borg-detect

6. Confirm the helper reports the expected logical disk ID and filesystem UUID.
7. Optionally start a backup immediately rather than waiting for the timer.

`omv-borg-detach` fully validates the filesystem UUID, type, marker and Borg
repository ID before it derives the whole-disk device. It then verifies that no
child node is mounted or held, flushes buffers and removes that disk from the
kernel. It requires `--confirm DISK_ID` and never erases disk contents.

`omv-borg-detect` resolves the configured PCI address and ATA port to exactly
one current SCSI host. It refuses an ambiguous mapping, scans only that host,
waits for the configured spin-up interval, then mounts and validates exactly one
configured repository before unmounting it again. It never relies on a changing
`hostN` or `/dev/sdX` name.
