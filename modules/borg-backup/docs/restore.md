# Restore

Restore into staging, validate the result, and only then copy selected data into
its final location. Never extract directly over a live shared folder, Docker
volume or Plex data directory.

With exactly one configured disk connected, list archives:

    sudo /usr/local/libexec/omv-customizations/modules/borg-backup/bin/omv-borg-restore list

Inspect an archive:

    sudo /usr/local/libexec/omv-customizations/modules/borg-backup/bin/omv-borg-restore \
        contents --archive nas-YYYY-MM-DDTHH:MM:SS

Create an empty staging directory on a filesystem with enough space and preview
an extraction. Borg archive paths normally omit the leading slash:

    install -d -m 0700 /srv/restore-staging
    sudo /usr/local/libexec/omv-customizations/modules/borg-backup/bin/omv-borg-restore \
        extract --archive nas-YYYY-MM-DDTHH:MM:SS \
        --destination /srv/restore-staging --dry-run \
        srv/dev-disk-by-uuid-SOURCE-UUID/shared-folder/path/to/item

Repeat without `--dry-run` after reviewing the selection. The destination must
exist, be an actual directory, be empty, and not be `/`.

For Docker or Plex recovery, stop the affected container, retain a copy of its
current data, restore into staging, check ownership and IDs, then replace only
the required persistent data. Start the service and validate it before deleting
the retained copy.

