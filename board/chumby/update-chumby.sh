#!/bin/bash
#
# Desk-side update script for Chumby A/B update mechanism.
#
# Pushes a build to the inactive Slot over SSH and reboots into it.
# Enforces preconditions, verifies integrity before any switch, and
# waits for an explicit success signal from the device.
#
# Usage: ./update-chumby.sh [rootfs-image] [boot-image] [dtb-image]
#
# Defaults point at the Buildroot output directory.

set -euo pipefail

# Configuration
DEVICE="root@chumby.local"
SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3"
LOCK_FILE="/tmp/chumby-update.lock"
MAX_REBOOT_WAIT=120  # seconds to wait for device to come back

# Image paths (defaults to Buildroot output)
ROOTFS_IMAGE="${1:-output/images/rootfs.ext2}"
BOOT_IMAGE="${2:-output/images/zImage}"
DTB_IMAGE="${3:-output/images/imx23-chumby.dtb}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${GREEN}[INFO]${NC} $*" >&2
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $*" >&2
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $*" >&2
}

die() {
    log_error "$@"
    exit 1
}

# Check that images exist
check_images() {
    log_info "Checking images..."
    [[ -f "$ROOTFS_IMAGE" ]] || die "Rootfs image not found: $ROOTFS_IMAGE"
    [[ -f "$BOOT_IMAGE" ]] || die "Boot image not found: $BOOT_IMAGE"
    [[ -f "$DTB_IMAGE" ]] || die "DTB image not found: $DTB_IMAGE"
    log_info "All images found."
}

# Check device reachability
check_device_reachable() {
    log_info "Checking device reachability..."
    if ! ssh $SSH_OPTS "$DEVICE" "echo ok" >/dev/null 2>&1; then
        die "Device not reachable: $DEVICE"
    fi
    log_info "Device is reachable."
}

# Get current slot from bootargs
get_current_slot() {
    log_info "Reading current slot from bootargs..."
    local slot
    slot=$(ssh $SSH_OPTS "$DEVICE" "grep -o 'slot=[AB]' /proc/cmdline | cut -d= -f2" 2>/dev/null) || true
    if [[ -z "$slot" ]]; then
        die "Could not read slot identity from bootargs"
    fi
    log_info "Current slot: $slot"
    echo "$slot"
}

# Determine inactive slot
get_inactive_slot() {
    local current_slot="$1"
    if [[ "$current_slot" == "A" ]]; then
        echo "B"
    else
        echo "A"
    fi
}

# Check for lock file on device
check_lock_file() {
    log_info "Checking for lock file on device..."
    if ssh $SSH_OPTS "$DEVICE" "test -f $LOCK_FILE" 2>/dev/null; then
        die "Lock file exists on device: $LOCK_FILE (another update in progress?)"
    fi
    log_info "No lock file found."
}

# Check that target rootfs partition is not mounted
check_target_not_mounted() {
    local inactive_slot="$1"
    log_info "Checking that target rootfs partition is not mounted..."
    # Partition 3 = Slot A rootfs, Partition 6 = Slot B rootfs
    # (Partition 4 is the extended-partition container, not a filesystem)
    local target_part
    if [[ "$inactive_slot" == "A" ]]; then
        target_part="/dev/mmcblk0p3"
    else
        target_part="/dev/mmcblk0p6"
    fi
    if ssh $SSH_OPTS "$DEVICE" "mount | grep -q '$target_part'" 2>/dev/null; then
        die "Target rootfs partition is mounted: $target_part"
    fi
    log_info "Target rootfs partition is not mounted."
}

# Create lock file on device
create_lock_file() {
    log_info "Creating lock file on device..."
    ssh $SSH_OPTS "$DEVICE" "touch $LOCK_FILE"
    log_info "Lock file created."
}

# Remove lock file on device
remove_lock_file() {
    log_info "Removing lock file on device..."
    ssh $SSH_OPTS "$DEVICE" "rm -f $LOCK_FILE" 2>/dev/null || true
    log_info "Lock file removed."
}

# Stream rootfs image to inactive slot
stream_rootfs() {
    local inactive_slot="$1"
    log_info "Streaming rootfs image to Slot $inactive_slot..."
    # Partition 3 = Slot A rootfs, Partition 6 = Slot B rootfs
    local target_dev
    if [[ "$inactive_slot" == "A" ]]; then
        target_dev="/dev/mmcblk0p3"
    else
        target_dev="/dev/mmcblk0p6"
    fi
    # Stream via SSH, no staging file. No error hiding: a silent dd
    # failure here once produced a "streamed" message over a broken
    # transfer (ticket 18).
    cat "$ROOTFS_IMAGE" | ssh $SSH_OPTS "$DEVICE" "dd of=$target_dev bs=1M conv=fsync" \
        || die "Rootfs stream failed (ssh/dd error)"
    log_info "Rootfs image streamed."
}

# Verify boot contents
verify_boot_contents() {
    local inactive_slot="$1"
    log_info "Verifying boot contents..."
    # The kernel and dtb live in /boot/ on the Slot's own ext4 rootfs:
    # u-boot loads them with ext4load from the rootfs partition (the
    # loadzimage/loadfdt env), and the rootfs image carries them, so this
    # only checks that the streamed image really contains them. (The old
    # vfat boot partitions p2/p5 are not in the boot path at all —
    # ticket 16.)
    local root_part
    if [[ "$inactive_slot" == "A" ]]; then
        root_part="/dev/mmcblk0p3"
    else
        root_part="/dev/mmcblk0p6"
    fi
    ssh $SSH_OPTS "$DEVICE" "
        mkdir -p /tmp/boot-check
        mount $root_part /tmp/boot-check
        test -f /tmp/boot-check/boot/zImage || exit 1
        test -f /tmp/boot-check/boot/imx23-chumby.dtb || exit 1
        umount /tmp/boot-check
        rmdir /tmp/boot-check
    " 2>/dev/null || die "Boot contents verification failed"
}

# Verify rootfs image integrity
verify_rootfs() {
    local inactive_slot="$1"
    log_info "Verifying rootfs image integrity..."
    # Calculate sha256 of local image
    local local_sha
    local_sha=$(sha256sum "$ROOTFS_IMAGE" | cut -d' ' -f1)
    # Calculate sha256 of transferred image
    # (plain if/else — the previous $((...==...? : )) form is a bash
    # syntax error: single quotes are not valid inside arithmetic
    # expansion, so the substitution always failed and verification
    # always died with an empty remote hash)
    local remote_sha target_part_num img_mb
    if [[ "$inactive_slot" == "A" ]]; then
        target_part_num=3
    else
        target_part_num=6
    fi
    # Hash exactly as many bytes as the image is big: the partition is
    # 512 MB but the image is 200 MB, so hashing the whole partition
    # could never match the local file (ticket 18). EXT2_SIZE is
    # 1 MiB-aligned, so integer division is exact.
    img_mb=$(( $(stat -c %s "$ROOTFS_IMAGE") / 1048576 ))
    remote_sha=$(ssh $SSH_OPTS "$DEVICE" "dd if=/dev/mmcblk0p${target_part_num} bs=1M count=${img_mb} 2>/dev/null | sha256sum | cut -d' ' -f1") || true
    if [[ "$local_sha" != "$remote_sha" ]]; then
        die "Rootfs image verification failed: local=$local_sha remote=$remote_sha"
    fi
    log_info "Rootfs image verified."
}

# Set boot target and unconfirmed marker
set_boot_target() {
    local inactive_slot="$1"
    log_info "Setting boot target to Slot $inactive_slot..."
    ssh $SSH_OPTS "$DEVICE" "
        fw_setenv ab_boot_target $inactive_slot
        fw_setenv ab_unconfirmed 1
        fw_setenv ab_boot_attempts 0
    "
    log_info "Boot target set."
}

# Trigger reboot
trigger_reboot() {
    log_info "Triggering reboot..."
    ssh $SSH_OPTS "$DEVICE" "reboot" 2>/dev/null || true
    log_info "Reboot triggered."
}

# Wait for device to come back
wait_for_device() {
    log_info "Waiting for device to come back..."
    local elapsed=0
    while [[ $elapsed -lt $MAX_REBOOT_WAIT ]]; do
        if ssh $SSH_OPTS "$DEVICE" "echo ok" >/dev/null 2>&1; then
            log_info "Device is back online."
            return 0
        fi
        sleep 2
        elapsed=$((elapsed + 2))
    done
    die "Device did not come back within ${MAX_REBOOT_WAIT} seconds"
}

# Verify new slot in bootargs
verify_new_slot() {
    local expected_slot="$1"
    log_info "Verifying new slot in bootargs..."
    local current_slot
    current_slot=$(ssh $SSH_OPTS "$DEVICE" "grep -o 'slot=[AB]' /proc/cmdline | cut -d= -f2" 2>/dev/null) || true
    if [[ "$current_slot" != "$expected_slot" ]]; then
        die "Bootargs show slot=$current_slot, expected slot=$expected_slot"
    fi
    log_info "New slot confirmed: $current_slot"
}

# Main update flow
main() {
    log_info "Starting Chumby A/B update..."
    log_info "Device: $DEVICE"
    log_info "Rootfs image: $ROOTFS_IMAGE"
    log_info "Boot image: $BOOT_IMAGE"
    log_info "DTB image: $DTB_IMAGE"
    echo

    check_images
    check_device_reachable
    local current_slot=$(get_current_slot)
    local inactive_slot=$(get_inactive_slot "$current_slot")
    if [[ "$inactive_slot" == "$current_slot" ]]; then
        die "Slot selection produced target == current slot ($current_slot); refusing to overwrite the running system"
    fi
    log_info "Target slot: $inactive_slot"
    check_lock_file
    check_target_not_mounted "$inactive_slot"
    create_lock_file
    stream_rootfs "$inactive_slot"
    verify_rootfs "$inactive_slot"
    verify_boot_contents "$inactive_slot"
    set_boot_target "$inactive_slot"
    remove_lock_file
    trigger_reboot
    wait_for_device
    verify_new_slot "$inactive_slot"
    log_info "Update complete!"
}

main "$@"