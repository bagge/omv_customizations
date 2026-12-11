#!/usr/bin/env bash

CONFIG_DIR=${OMV_BORG_CONFIG_DIR:-/etc/omv-customizations/borg-backup}
STATE_DIR=${OMV_BORG_STATE_DIR:-/var/lib/omv-customizations/borg-backup}
RUNTIME_DIR=${OMV_BORG_RUNTIME_DIR:-/run/omv-customizations/borg-backup}
MAIN_CONFIG=${OMV_BORG_MAIN_CONFIG:-$CONFIG_DIR/backup.conf}
SYSFS_ROOT=${OMV_BORG_SYSFS_ROOT:-/sys}
MOUNTPOINT=$RUNTIME_DIR/mount
MOUNTED_BY_US=false
SELECTED_DISK_CONFIG=
DISK_ID=
FS_UUID=
FS_TYPE=
DEVICE_PATH=
REPOSITORY_PATH=
EXPECTED_REPOSITORY_ID=
PASSPHRASE_FILE=

load_main_config() {
    config_validate "$MAIN_CONFIG"

    BORG_COMMAND=$(config_get "$MAIN_CONFIG" BORG_COMMAND /usr/bin/borg)
    ARCHIVE_PREFIX=$(config_get "$MAIN_CONFIG" ARCHIVE_PREFIX nas)
    COMPRESSION=$(config_get "$MAIN_CONFIG" COMPRESSION lz4)
    SOURCE_LIST_DIR=$(config_get "$MAIN_CONFIG" SOURCE_LIST_DIR "$CONFIG_DIR/sources.d")
    PATTERN_DIR=$(config_get "$MAIN_CONFIG" PATTERN_DIR "$CONFIG_DIR/patterns")
    HOOK_DIR=$(config_get "$MAIN_CONFIG" HOOK_DIR "$CONFIG_DIR/hooks")
    INVENTORY_ENABLED=$(config_get "$MAIN_CONFIG" INVENTORY_ENABLED true)
    INVENTORY_DIR=$(config_get "$MAIN_CONFIG" INVENTORY_DIR "$STATE_DIR/inventory")
    PRUNE_ENABLED=$(config_get "$MAIN_CONFIG" PRUNE_ENABLED false)
    KEEP_DAILY=$(config_get "$MAIN_CONFIG" KEEP_DAILY 14)
    KEEP_WEEKLY=$(config_get "$MAIN_CONFIG" KEEP_WEEKLY 8)
    KEEP_MONTHLY=$(config_get "$MAIN_CONFIG" KEEP_MONTHLY 12)
    KEEP_YEARLY=$(config_get "$MAIN_CONFIG" KEEP_YEARLY 3)
    COMPACT_INTERVAL_DAYS=$(config_get "$MAIN_CONFIG" COMPACT_INTERVAL_DAYS 30)
    MIN_FREE_PERCENT=$(config_get "$MAIN_CONFIG" MIN_FREE_PERCENT 10)
    ROTATION_DAYS=$(config_get "$MAIN_CONFIG" ROTATION_DAYS 14)
    REMINDER_REPEAT_DAYS=$(config_get "$MAIN_CONFIG" REMINDER_REPEAT_DAYS 1)
    CHECK_MAX_DURATION=$(config_get "$MAIN_CONFIG" CHECK_MAX_DURATION 1800)
    HOTPLUG_CONTROLLER_PCI=$(config_get "$MAIN_CONFIG" HOTPLUG_CONTROLLER_PCI '')
    HOTPLUG_ATA_PORT=$(config_get "$MAIN_CONFIG" HOTPLUG_ATA_PORT '')
    HOTPLUG_SETTLE_SECONDS=$(config_get "$MAIN_CONFIG" HOTPLUG_SETTLE_SECONDS 30)
    MAIL_TO=$(config_get "$MAIN_CONFIG" MAIL_TO '')
    MAIL_FROM=$(config_get "$MAIN_CONFIG" MAIL_FROM '')
    MAIL_ON_SUCCESS=$(config_get "$MAIN_CONFIG" MAIL_ON_SUCCESS false)
    SENDMAIL_PATH=$(config_get "$MAIN_CONFIG" SENDMAIL_PATH /usr/sbin/sendmail)

    require_safe_id ARCHIVE_PREFIX "$ARCHIVE_PREFIX"
    require_bool INVENTORY_ENABLED "$INVENTORY_ENABLED"
    require_bool PRUNE_ENABLED "$PRUNE_ENABLED"
    require_bool MAIL_ON_SUCCESS "$MAIL_ON_SUCCESS"
    local numeric
    for numeric in KEEP_DAILY KEEP_WEEKLY KEEP_MONTHLY KEEP_YEARLY \
        COMPACT_INTERVAL_DAYS MIN_FREE_PERCENT ROTATION_DAYS REMINDER_REPEAT_DAYS \
        CHECK_MAX_DURATION HOTPLUG_SETTLE_SECONDS; do
        require_uint "$numeric" "${!numeric}"
    done
    (( MIN_FREE_PERCENT < 100 )) || fatal "MIN_FREE_PERCENT must be below 100"
    (( HOTPLUG_SETTLE_SECONDS > 0 && HOTPLUG_SETTLE_SECONDS <= 300 )) || \
        fatal "HOTPLUG_SETTLE_SECONDS must be between 1 and 300"
    if [[ -n $HOTPLUG_CONTROLLER_PCI || -n $HOTPLUG_ATA_PORT ]]; then
        [[ $HOTPLUG_CONTROLLER_PCI =~ ^[[:xdigit:]]{4}:[[:xdigit:]]{2}:[[:xdigit:]]{2}\.[0-7]$ ]] || \
            fatal "HOTPLUG_CONTROLLER_PCI must use DDDD:BB:SS.F notation"
        [[ $HOTPLUG_ATA_PORT =~ ^ata[0-9]+$ ]] || \
            fatal "HOTPLUG_ATA_PORT must look like ata2"
        HOTPLUG_CONTROLLER_PCI=${HOTPLUG_CONTROLLER_PCI,,}
    fi
    [[ $BORG_COMMAND == /* ]] || fatal "BORG_COMMAND must be an absolute path"
}

disk_config_load() {
    local file=$1
    config_validate "$file"
    DISK_ID=$(config_get "$file" DISK_ID '')
    FS_UUID=$(config_get "$file" FS_UUID '')
    FS_TYPE=$(config_get "$file" FS_TYPE ext4)
    DEVICE_PATH=$(config_get "$file" DEVICE_PATH "/dev/disk/by-uuid/$FS_UUID")
    REPOSITORY_PATH=$(config_get "$file" REPOSITORY_PATH borg/repository)
    EXPECTED_REPOSITORY_ID=$(config_get "$file" EXPECTED_REPOSITORY_ID '')
    PASSPHRASE_FILE=$(config_get "$file" PASSPHRASE_FILE '')

    require_safe_id DISK_ID "$DISK_ID"
    [[ $FS_UUID =~ ^[A-Fa-f0-9-]+$ ]] || fatal "Invalid FS_UUID in $file"
    [[ $FS_TYPE == ext4 ]] || fatal "Unsupported filesystem type in $file: $FS_TYPE"
    [[ $DEVICE_PATH == /* ]] || fatal "DEVICE_PATH must be absolute in $file"
    [[ $REPOSITORY_PATH != /* && $REPOSITORY_PATH != *..* ]] || \
        fatal "REPOSITORY_PATH must be a safe relative path in $file"
    [[ $EXPECTED_REPOSITORY_ID =~ ^[A-Fa-f0-9]{64}$ ]] || \
        fatal "EXPECTED_REPOSITORY_ID must be a 64-character Borg repository ID in $file"
    [[ $PASSPHRASE_FILE == /* ]] || fatal "PASSPHRASE_FILE must be absolute in $file"
}

device_is_available() {
    local path=$1
    if [[ ${OMV_CUSTOMIZATIONS_TESTING:-0} == 1 ]]; then
        [[ -e $path ]]
    else
        [[ -b $path ]]
    fi
}

select_connected_disk() {
    local disk_dir=$CONFIG_DIR/disks.d file count=0 selected=
    [[ -d $disk_dir ]] || fatal "Disk configuration directory not found: $disk_dir"

    shopt -s nullglob
    local files=("$disk_dir"/*.conf)
    shopt -u nullglob
    ((${#files[@]} > 0)) || fatal "No active disk configurations found in $disk_dir"

    for file in "${files[@]}"; do
        disk_config_load "$file"
        if device_is_available "$DEVICE_PATH"; then
            ((count += 1))
            selected=$file
        fi
    done
    ((count == 1)) || fatal "Expected exactly one configured backup disk; found $count"
    SELECTED_DISK_CONFIG=$selected
    disk_config_load "$SELECTED_DISK_CONFIG"
    log INFO "Selected configured backup disk: $DISK_ID ($FS_UUID)"
}

verify_passphrase_file() {
    [[ -f $PASSPHRASE_FILE && ! -L $PASSPHRASE_FILE ]] || \
        fatal "Passphrase file is missing or unsafe: $PASSPHRASE_FILE"
    if [[ ${OMV_CUSTOMIZATIONS_TESTING:-0} != 1 ]]; then
        [[ $(stat -c %u "$PASSPHRASE_FILE") == 0 ]] || fatal "Passphrase file must be owned by root"
        case $(stat -c %a "$PASSPHRASE_FILE") in
            400|600) ;;
            *) fatal "Passphrase file permissions must be 0400 or 0600" ;;
        esac
    fi
}

require_runtime_dependencies() {
    local command_name
    for command_name in blkid df findmnt flock grep lsblk mount stat umount; do
        require_command "$command_name"
    done
    [[ -x $BORG_COMMAND ]] || fatal "Borg executable not found: $BORG_COMMAND"
}

configured_disk_count() {
    local disk_dir=$CONFIG_DIR/disks.d file count=0
    [[ -d $disk_dir ]] || fatal "Disk configuration directory not found: $disk_dir"
    shopt -s nullglob
    local files=("$disk_dir"/*.conf)
    shopt -u nullglob
    ((${#files[@]} > 0)) || fatal "No active disk configurations found in $disk_dir"
    for file in "${files[@]}"; do
        disk_config_load "$file"
        device_is_available "$DEVICE_PATH" && ((count += 1))
    done
    printf '%s' "$count"
}

resolve_hotplug_scan_path() {
    [[ -n $HOTPLUG_CONTROLLER_PCI && -n $HOTPLUG_ATA_PORT ]] || \
        fatal "Hot-plug controller and ATA port are not configured"
    local host resolved count=0 selected=
    shopt -s nullglob
    local hosts=("$SYSFS_ROOT"/class/scsi_host/host*)
    shopt -u nullglob
    for host in "${hosts[@]}"; do
        [[ -e $host/device && -e $host/scan ]] || continue
        resolved=$(readlink -f -- "$host/device")
        if [[ ${resolved,,} == *"/$HOTPLUG_CONTROLLER_PCI/$HOTPLUG_ATA_PORT/"* ]]; then
            ((count += 1))
            selected=$host/scan
        fi
    done
    ((count == 1)) || fatal \
        "Expected one SCSI host for $HOTPLUG_CONTROLLER_PCI/$HOTPLUG_ATA_PORT; found $count"
    printf '%s' "$selected"
}

resolve_whole_disk() {
    local device_real parent whole
    device_real=$(readlink -f -- "$DEVICE_PATH")
    [[ -n $device_real ]] || fatal "Could not resolve configured device: $DEVICE_PATH"
    parent=$(lsblk --nodeps --noheadings --raw --output PKNAME "$device_real")
    parent=$(trim "$parent")
    if [[ -n $parent ]]; then
        [[ $parent == /* ]] && whole=$parent || whole=/dev/$parent
        whole=$(readlink -f -- "$whole")
    else
        whole=$device_real
    fi
    [[ $whole == /dev/* || ${OMV_CUSTOMIZATIONS_TESTING:-0} == 1 ]] || \
        fatal "Resolved whole-disk path is unsafe: $whole"
    printf '%s' "$whole"
}

verify_whole_disk_unused() {
    local whole=$1 node node_name
    while IFS= read -r node; do
        [[ -n $node ]] || continue
        if findmnt --noheadings --raw --source "$node" | grep -q .; then
            fatal "Backup disk node is still mounted: $node"
        fi
        node_name=$(basename -- "$node")
        if [[ -d $SYSFS_ROOT/class/block/$node_name/holders ]]; then
            shopt -s nullglob
            local holders=("$SYSFS_ROOT/class/block/$node_name/holders"/*)
            shopt -u nullglob
            ((${#holders[@]} == 0)) || fatal "Backup disk node has active holders: $node"
        fi
    done < <(lsblk --noheadings --raw --paths --output NAME "$whole")
    return 0
}

verify_borg_version() {
    local output version major minor
    output=$($BORG_COMMAND --version)
    [[ $output =~ ([0-9]+)\.([0-9]+)(\.[0-9]+)? ]] || fatal "Could not parse Borg version: $output"
    major=${BASH_REMATCH[1]}
    minor=${BASH_REMATCH[2]}
    version=${BASH_REMATCH[0]}
    if ((major != 1 || minor < 4)); then
        fatal "Unsupported Borg version $version; require >=1.4 and <2.0"
    fi
    log INFO "Using Borg $version"
}

borg_run() {
    local result
    exec 9< "$PASSPHRASE_FILE"
    BORG_PASSPHRASE_FD=9 BORG_EXIT_CODES=modern \
        BORG_CACHE_DIR="$STATE_DIR/cache/$DISK_ID" \
        BORG_SECURITY_DIR="$STATE_DIR/security" \
        "$BORG_COMMAND" "$@" || result=$?
    exec 9<&-
    return "${result:-0}"
}

verify_block_identity() {
    local actual_uuid actual_type
    actual_uuid=$(blkid -s UUID -o value "$DEVICE_PATH")
    actual_type=$(blkid -s TYPE -o value "$DEVICE_PATH")
    [[ $actual_uuid == "$FS_UUID" ]] || fatal "Filesystem UUID mismatch for $DISK_ID"
    [[ $actual_type == "$FS_TYPE" ]] || fatal "Filesystem type mismatch for $DISK_ID"
}

verify_not_source_device() {
    local source source_device candidate_devices source_devices candidate
    candidate_devices=$(lsblk --inverse --paths --noheadings --raw --output NAME "$DEVICE_PATH")

    load_sources false
    for source in "${SOURCES[@]}"; do
        [[ -e $source ]] || continue
        source_device=$(findmnt --noheadings --raw --output SOURCE --target "$source")
        [[ $source_device == /dev/* ]] || continue
        source_devices=$(lsblk --inverse --paths --noheadings --raw --output NAME "$source_device")
        while IFS= read -r candidate; do
            [[ -z $candidate ]] && continue
            if grep -Fqx -- "$candidate" <<< "$source_devices"; then
                fatal "Backup disk $DISK_ID shares a block-device ancestry with source $source"
            fi
        done <<< "$candidate_devices"
    done
}

mount_backup_disk() {
    local mounted_source mounted_uuid
    if findmnt --noheadings --raw --output UUID | grep -Fqx -- "$FS_UUID"; then
        fatal "Backup device is already mounted; refusing to take ownership: $DEVICE_PATH"
    fi
    mkdir -p -- "$MOUNTPOINT"
    mount -t "$FS_TYPE" -o rw,nodev,nosuid,noexec -- "$DEVICE_PATH" "$MOUNTPOINT"
    MOUNTED_BY_US=true

    mounted_source=$(findmnt --noheadings --raw --output SOURCE --target "$MOUNTPOINT")
    [[ -n $mounted_source ]] || fatal "Could not verify mounted source for $MOUNTPOINT"
    mounted_uuid=$(blkid -s UUID -o value "$mounted_source")
    [[ $mounted_uuid == "$FS_UUID" ]] || fatal "Mounted filesystem UUID does not match $DISK_ID"
}

unmount_backup_disk() {
    if [[ $MOUNTED_BY_US == true ]]; then
        log INFO "Unmounting backup disk $DISK_ID"
        if umount -- "$MOUNTPOINT"; then
            MOUNTED_BY_US=false
        else
            log ERROR "Failed to unmount $MOUNTPOINT"
            return 1
        fi
    fi
}

verify_disk_marker() {
    local marker=$MOUNTPOINT/.omv-customizations-backup marker_id marker_uuid
    config_validate "$marker"
    marker_id=$(config_get "$marker" DISK_ID '')
    marker_uuid=$(config_get "$marker" FS_UUID '')
    [[ $marker_id == "$DISK_ID" ]] || fatal "Backup disk marker ID mismatch"
    [[ $marker_uuid == "$FS_UUID" ]] || fatal "Backup disk marker UUID mismatch"
}

verify_repository() {
    local repository_id
    BORG_REPOSITORY=$MOUNTPOINT/$REPOSITORY_PATH
    [[ -d $BORG_REPOSITORY && ! -L $BORG_REPOSITORY ]] || \
        fatal "Expected Borg repository not found: $BORG_REPOSITORY"
    verify_passphrase_file
    mkdir -p -- "$STATE_DIR/cache/$DISK_ID" "$STATE_DIR/security"
    repository_id=$(borg_run config "$BORG_REPOSITORY" id)
    [[ $repository_id == "$EXPECTED_REPOSITORY_ID" ]] || fatal "Borg repository ID mismatch for $DISK_ID"
}

check_free_space() {
    local used_percent
    used_percent=$(df --output=pcent "$MOUNTPOINT" | tail -n 1 | tr -dc '0-9')
    [[ $used_percent =~ ^[0-9]+$ ]] || fatal "Could not determine backup disk free space"
    if (( 100 - used_percent < MIN_FREE_PERCENT )); then
        fatal "Backup disk $DISK_ID has less than $MIN_FREE_PERCENT percent free"
    fi
}

load_sources() {
    local require_present=${1:-true} list line source
    SOURCES=()
    [[ -d $SOURCE_LIST_DIR ]] || fatal "Source-list directory not found: $SOURCE_LIST_DIR"
    shopt -s nullglob
    local lists=("$SOURCE_LIST_DIR"/*.list)
    shopt -u nullglob
    ((${#lists[@]} > 0)) || fatal "No source lists found in $SOURCE_LIST_DIR"

    for list in "${lists[@]}"; do
        [[ -f $list && ! -L $list ]] || fatal "Unsafe source list: $list"
        while IFS= read -r line || [[ -n $line ]]; do
            source=$(trim "$line")
            [[ -z $source || $source == \#* ]] && continue
            [[ $source == /* ]] || fatal "Source must be absolute: $source"
            [[ $source != "$MOUNTPOINT"* ]] || fatal "Backup repository cannot be a backup source"
            if [[ $require_present == true && ! -e $source ]]; then
                fatal "Configured backup source is missing: $source"
            fi
            SOURCES+=("$source")
        done < "$list"
    done
    ((${#SOURCES[@]} > 0)) || fatal "No backup sources configured"
}

load_pattern_arguments() {
    PATTERN_ARGS=()
    [[ -d $PATTERN_DIR ]] || return 0
    shopt -s nullglob
    local patterns=("$PATTERN_DIR"/*.patterns) file
    shopt -u nullglob
    for file in "${patterns[@]}"; do
        [[ -f $file && ! -L $file ]] || fatal "Unsafe pattern file: $file"
        PATTERN_ARGS+=(--patterns-from "$file")
    done
}

prepare_repository() {
    local enforce_free_space=${1:-false}
    require_runtime_dependencies
    verify_borg_version
    select_connected_disk
    verify_block_identity
    verify_not_source_device
    mount_backup_disk
    verify_disk_marker
    verify_repository
    [[ $enforce_free_space == true ]] && check_free_space
    return 0
}

record_backup_success() {
    local now previous=
    now=${OMV_BORG_NOW_EPOCH:-$(date +%s)}
    atomic_write "$STATE_DIR/disks/$DISK_ID/last-success" "$now"
    atomic_write "$STATE_DIR/disks/$DISK_ID/last-success-iso" "$(date --date="@$now" --iso-8601=seconds)"
    [[ -f $STATE_DIR/rotation/current-disk ]] && IFS= read -r previous < "$STATE_DIR/rotation/current-disk"
    if [[ $previous != "$DISK_ID" ]]; then
        atomic_write "$STATE_DIR/rotation/current-disk" "$DISK_ID"
        atomic_write "$STATE_DIR/rotation/active-since" "$now"
        rm -f -- "$STATE_DIR/rotation/last-reminder" "$STATE_DIR/rotation/last-reminder-disk"
        log INFO "Started a new rotation interval for $DISK_ID"
    fi
}

run_inventory_capture() {
    [[ $INVENTORY_ENABLED == true ]] || return 0
    local inventory_command=${OMV_BORG_INVENTORY_COMMAND:-$SCRIPT_DIR/omv-borg-inventory}
    [[ -x $inventory_command ]] || fatal "Inventory command is not executable: $inventory_command"
    "$inventory_command" --output "$INVENTORY_DIR"
}
