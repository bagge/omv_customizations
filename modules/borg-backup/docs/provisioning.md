# Provisioning

Provision one disk completely and test it before repeating the process for the
other. Keep the other backup disk disconnected. These steps are intentionally
manual because choosing the wrong block device is destructive.

## 1. Install and verify Borg

Use a pinned Borg 1.4.x package or the signed upstream standalone binary. Set
`BORG_COMMAND` in `backup.conf` to its absolute path. Confirm:

    /usr/local/bin/borg-1.4 --version

The result must be at least 1.4 and below 2.0.

## 2. Identify and test the new disk

Use the persistent `/dev/disk/by-id` name, serial number and capacity—not a
transient `/dev/sdX` name:

    lsblk --paths --output NAME,MODEL,SERIAL,SIZE,TYPE,FSTYPE,MOUNTPOINT
    smartctl --all /dev/disk/by-id/REPLACE_WITH_EXACT_DISK_ID
    smartctl --test=long /dev/disk/by-id/REPLACE_WITH_EXACT_DISK_ID

Wait for the long test and inspect its result. Resolve and record the exact
serial number before continuing.

## 3. Create GPT, one partition and ext4

The commands in this section destroy the selected disk. Replace placeholders
only after a second identity check. Never run them against the system SSD,
mdadm array, an array member, or a disk containing data.

    parted /dev/disk/by-id/REPLACE_WITH_EXACT_DISK_ID --script -- \
        mklabel gpt mkpart primary ext4 0% 100%
    mkfs.ext4 -m 0 -L OMV-BACKUP-A \
        /dev/disk/by-id/REPLACE_WITH_EXACT_DISK_ID-part1

Use label `OMV-BACKUP-B` for the second disk. Labels are for humans; automation
uses the filesystem UUID reported by:

    blkid /dev/disk/by-id/REPLACE_WITH_EXACT_DISK_ID-part1

Do not add these disks as OMV shared filesystems or configure desktop-style
automounting.

## 4. Create credentials, marker and repository

Create a different long random passphrase for each repository. Save it in the
password manager first, then place the automation copy in a root-only file:

    install -d -m 0700 /etc/omv-customizations/borg-backup/secrets
    install -m 0600 /dev/null \
        /etc/omv-customizations/borg-backup/secrets/backup-a.passphrase
    editor /etc/omv-customizations/borg-backup/secrets/backup-a.passphrase

Mount the exact new partition temporarily and write its marker, substituting the
real UUID:

    install -d -m 0700 /mnt/omv-backup-provision
    mount -t ext4 -o rw,nodev,nosuid,noexec \
        /dev/disk/by-uuid/REPLACE_WITH_FILESYSTEM_UUID \
        /mnt/omv-backup-provision
    printf 'DISK_ID=backup-a\nFS_UUID=REPLACE_WITH_FILESYSTEM_UUID\n' \
        > /mnt/omv-backup-provision/.omv-customizations-backup
    install -d -m 0700 /mnt/omv-backup-provision/borg/repository

Initialize encryption without putting the passphrase in the process list or
environment:

    exec 9< /etc/omv-customizations/borg-backup/secrets/backup-a.passphrase
    BORG_PASSPHRASE_FD=9 /usr/local/bin/borg-1.4 init \
        --encryption=repokey-blake2 \
        /mnt/omv-backup-provision/borg/repository
    exec 9<&-

Reopen descriptor 9 and obtain the repository ID for the disk configuration:

    exec 9< /etc/omv-customizations/borg-backup/secrets/backup-a.passphrase
    BORG_PASSPHRASE_FD=9 /usr/local/bin/borg-1.4 config \
        /mnt/omv-backup-provision/borg/repository id
    exec 9<&-

## 5. Export recovery keys

Export both a digital key and paper/QR representation to storage that is not
the NAS or either backup disk. The export remains encrypted and still requires
the passphrase.

    exec 9< /etc/omv-customizations/borg-backup/secrets/backup-a.passphrase
    BORG_PASSPHRASE_FD=9 /usr/local/bin/borg-1.4 key export --qr-html \
        /mnt/omv-backup-provision/borg/repository \
        /path/to/separate-safe-storage/backup-a-key.html
    exec 9<&-

Finally unmount and disconnect the disk cleanly:

    sync
    umount /mnt/omv-backup-provision

Repeat with independent identifiers and credentials for `backup-b`.

After the active disk configuration contains the verified filesystem and
repository IDs, use the fail-closed `omv-borg-detach` helper rather than pulling
a SATA disk immediately after `umount`. Configure and test `omv-borg-detect` if
the NAS requires a targeted rescan after insertion. See
[Swapping disks](operations.md#swapping-disks).

