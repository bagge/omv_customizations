#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

assert_file() {
    [[ -f $1 ]] || fail "expected file: $1"
}

assert_not_file() {
    [[ ! -f $1 ]] || fail "unexpected file: $1"
}

assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

test_config_parser() {
    local temporary config output
    temporary=$(mktemp -d)
    config=$temporary/config
    printf '# comment\nVALUE=hello world\nEMPTY=\n' > "$config"

    # shellcheck source=../../lib/shell/common.sh
    . "$PROJECT_ROOT/lib/shell/common.sh"
    config_validate "$config"
    output=$(config_get "$config" VALUE fallback)
    [[ $output == 'hello world' ]] || fail "config parser changed a literal value"
    output=$(config_get "$config" MISSING fallback)
    [[ $output == fallback ]] || fail "config parser default failed"

    printf 'DUPLICATE=one\nDUPLICATE=two\n' > "$config"
    if (config_validate "$config") 2>/dev/null; then
        fail "duplicate configuration key was accepted"
    fi
    rm -rf -- "$temporary"
}

make_mock() {
    local path=$1
    shift
    printf '%s\n' '#!/usr/bin/env bash' 'set -Eeuo pipefail' "$@" > "$path"
    chmod +x "$path"
}

test_backup_with_mock_disk() {
    local temporary config state runtime mocks device source repo_id uuid sysfs scan watcher
    temporary=$(mktemp -d)
    config=$temporary/config
    state=$temporary/state
    runtime=$temporary/run
    mocks=$temporary/mocks
    sysfs=$temporary/sys
    device=$temporary/backup-device
    source=$temporary/source
    repo_id=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
    uuid=11111111-2222-3333-4444-555555555555
    mkdir -p "$config/disks.d" "$config/sources.d" "$config/patterns" \
        "$config/hooks/pre.d" "$config/hooks/post.d" "$mocks" "$source" \
        "$sysfs/devices/pci0000:00/0000:00:12.0/ata2/host9" \
        "$sysfs/class/scsi_host/host9" \
        "$sysfs/class/block/backup-device/device" \
        "$sysfs/class/block/backup-device/holders"
    ln -s "$sysfs/devices/pci0000:00/0000:00:12.0/ata2/host9" \
        "$sysfs/class/scsi_host/host9/device"
    scan=$sysfs/class/scsi_host/host9/scan
    touch "$scan" "$sysfs/class/block/backup-device/device/delete"
    touch "$device"
    printf 'test passphrase\n' > "$temporary/passphrase"
    chmod 600 "$temporary/passphrase"

    sed \
        -e "s|BORG_COMMAND=.*|BORG_COMMAND=$mocks/borg|" \
        -e "s|SOURCE_LIST_DIR=.*|SOURCE_LIST_DIR=$config/sources.d|" \
        -e "s|PATTERN_DIR=.*|PATTERN_DIR=$config/patterns|" \
        -e "s|HOOK_DIR=.*|HOOK_DIR=$config/hooks|" \
        -e 's|INVENTORY_ENABLED=true|INVENTORY_ENABLED=false|' \
        -e 's|HOTPLUG_CONTROLLER_PCI=.*|HOTPLUG_CONTROLLER_PCI=0000:00:12.0|' \
        -e 's|HOTPLUG_ATA_PORT=.*|HOTPLUG_ATA_PORT=ata2|' \
        -e 's|HOTPLUG_SETTLE_SECONDS=.*|HOTPLUG_SETTLE_SECONDS=2|' \
        -e "s|SENDMAIL_PATH=.*|SENDMAIL_PATH=$mocks/sendmail|" \
        "$PROJECT_ROOT/modules/borg-backup/config/backup.conf.example" > "$config/backup.conf"
    printf '%s\n' "$source" > "$config/sources.d/data.list"
    printf '%s\n' \
        'DISK_ID=backup-a' \
        "FS_UUID=$uuid" \
        'FS_TYPE=ext4' \
        "DEVICE_PATH=$device" \
        'REPOSITORY_PATH=borg/repository' \
        "EXPECTED_REPOSITORY_ID=$repo_id" \
        "PASSPHRASE_FILE=$temporary/passphrase" > "$config/disks.d/backup-a.conf"

    make_mock "$mocks/borg" \
        'if [[ ${1:-} == --version ]]; then echo "borg 1.4.5"; exit 0; fi' \
        'printf "%s\\n" "$*" >> "${MOCK_LOG:?}"' \
        'if [[ ${1:-} == config ]]; then printf "%s\\n" "${MOCK_REPO_ID:?}"; fi'
    make_mock "$mocks/blkid" \
        'case "$*" in *"-s UUID"*) printf "%s\\n" "${MOCK_UUID:?}" ;; *"-s TYPE"*) echo ext4 ;; esac'
    make_mock "$mocks/lsblk" \
        'if [[ $* == *"--output PKNAME"* ]]; then exit 0; fi' \
        'last=${!#}; if [[ $last == /dev/source ]]; then echo /dev/source; else printf "%s\\n" "$last"; fi'
    make_mock "$mocks/findmnt" \
        'args="$*"' \
        'if [[ $args == *"--source"* ]]; then exit 0; fi' \
        'if [[ $args == *"--target ${MOCK_MOUNTPOINT:?}"* ]]; then printf "%s\\n" "${MOCK_DEVICE:?}"; else echo /dev/source; fi'
    make_mock "$mocks/mount" \
        'target=${!#}' \
        'mkdir -p "$target/borg/repository"' \
        'printf "DISK_ID=backup-a\\nFS_UUID=%s\\n" "${MOCK_UUID:?}" > "$target/.omv-customizations-backup"'
    make_mock "$mocks/umount" 'exit 0'
    make_mock "$mocks/df" 'printf "Use%%\\n5%%\\n"'
    make_mock "$mocks/sendmail" 'cat >> "${MOCK_MAIL:?}"'
    make_mock "$mocks/blockdev" 'printf "%s\\n" "$*" >> "${MOCK_BLOCKDEV_LOG:?}"'
    make_mock "$mocks/udevadm" 'exit 0'

    export PATH="$mocks:$PATH"
    export OMV_CUSTOMIZATIONS_TESTING=1
    export OMV_BORG_CONFIG_DIR=$config
    export OMV_BORG_STATE_DIR=$state
    export OMV_BORG_RUNTIME_DIR=$runtime
    export OMV_BORG_SYSFS_ROOT=$sysfs
    export MOCK_LOG=$temporary/borg.log
    export MOCK_MAIL=$temporary/mail.log
    export MOCK_REPO_ID=$repo_id
    export MOCK_UUID=$uuid
    export MOCK_DEVICE=$device
    export MOCK_MOUNTPOINT=$runtime/mount
    export MOCK_BLOCKDEV_LOG=$temporary/blockdev.log

    "$PROJECT_ROOT/modules/borg-backup/bin/omv-borg-backup" --dry-run
    assert_contains "$MOCK_LOG" '--dry-run'
    assert_not_file "$state/disks/backup-a/last-success"

    : > "$MOCK_LOG"
    "$PROJECT_ROOT/modules/borg-backup/bin/omv-borg-backup"
    assert_file "$state/disks/backup-a/last-success"
    assert_contains "$MOCK_LOG" 'create'
    assert_not_file "$MOCK_MAIL"

    if "$PROJECT_ROOT/modules/borg-backup/bin/omv-borg-detach" --confirm backup-b; then
        fail "detach accepted the wrong confirmed disk ID"
    fi
    assert_not_file "$MOCK_BLOCKDEV_LOG"

    touch "$sysfs/class/block/backup-device/holders/active-holder"
    if "$PROJECT_ROOT/modules/borg-backup/bin/omv-borg-detach" --confirm backup-a; then
        fail "detach accepted a disk with an active block holder"
    fi
    assert_not_file "$MOCK_BLOCKDEV_LOG"
    rm -f -- "$sysfs/class/block/backup-device/holders/active-holder"

    "$PROJECT_ROOT/modules/borg-backup/bin/omv-borg-detach" --confirm backup-a
    assert_contains "$MOCK_BLOCKDEV_LOG" '--flushbufs'
    assert_contains "$sysfs/class/block/backup-device/device/delete" '1'

    rm -f -- "$device"
    : > "$scan"
    (
        while [[ ! -s $scan ]]; do sleep 0.05; done
        touch "$device"
    ) &
    watcher=$!
    "$PROJECT_ROOT/modules/borg-backup/bin/omv-borg-detect"
    wait "$watcher"
    assert_contains "$scan" '- - -'

    mkdir -p "$sysfs/devices/pci0000:00/0000:00:12.0/ata2/host10" \
        "$sysfs/class/scsi_host/host10"
    ln -s "$sysfs/devices/pci0000:00/0000:00:12.0/ata2/host10" \
        "$sysfs/class/scsi_host/host10/device"
    touch "$sysfs/class/scsi_host/host10/scan"
    if "$PROJECT_ROOT/modules/borg-backup/bin/omv-borg-detect" --dry-run; then
        fail "ambiguous hot-plug SCSI hosts were accepted"
    fi
    rm -rf -- "$sysfs/class/scsi_host/host10" \
        "$sysfs/devices/pci0000:00/0000:00:12.0/ata2/host10"

    cp "$config/disks.d/backup-a.conf" "$config/disks.d/backup-b.conf"
    sed -i 's/DISK_ID=backup-a/DISK_ID=backup-b/' "$config/disks.d/backup-b.conf"
    if "$PROJECT_ROOT/modules/borg-backup/bin/omv-borg-backup" --dry-run; then
        fail "ambiguous connected disks were accepted"
    fi
    assert_contains "$MOCK_MAIL" 'FAILED'
    rm -rf -- "$temporary"
}

test_rotation_reminder() {
    local temporary config state mocks now
    temporary=$(mktemp -d)
    config=$temporary/config
    state=$temporary/state
    mocks=$temporary/mocks
    mkdir -p "$config" "$state/rotation" "$mocks"
    sed \
        -e 's|BORG_COMMAND=.*|BORG_COMMAND=/bin/true|' \
        -e "s|SOURCE_LIST_DIR=.*|SOURCE_LIST_DIR=$temporary/sources|" \
        -e "s|PATTERN_DIR=.*|PATTERN_DIR=$temporary/patterns|" \
        -e "s|HOOK_DIR=.*|HOOK_DIR=$temporary/hooks|" \
        -e "s|SENDMAIL_PATH=.*|SENDMAIL_PATH=$mocks/sendmail|" \
        "$PROJECT_ROOT/modules/borg-backup/config/backup.conf.example" > "$config/backup.conf"
    make_mock "$mocks/sendmail" 'cat >> "${MOCK_MAIL:?}"'
    printf 'backup-a\n' > "$state/rotation/current-disk"
    printf '1000\n' > "$state/rotation/active-since"
    now=$((1000 + 15 * 86400))

    OMV_CUSTOMIZATIONS_TESTING=1 \
    OMV_BORG_CONFIG_DIR=$config \
    OMV_BORG_STATE_DIR=$state \
    OMV_BORG_NOW_EPOCH=$now \
    MOCK_MAIL=$temporary/mail \
        "$PROJECT_ROOT/modules/borg-backup/bin/omv-borg-rotation"
    assert_contains "$temporary/mail" 'rotate disk backup-a'
    assert_file "$state/rotation/last-reminder"
    rm -rf -- "$temporary"
}

test_config_parser
test_backup_with_mock_disk
test_rotation_reminder
printf '%s\n' 'All shell tests passed.'

