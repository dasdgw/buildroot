#!/usr/bin/env bash

#
# Chumby One post-image: build the two-Slot SD card image and verify it
# against the partition-table contract before declaring the build done.
#
# Replaces the generic Freescale MXS post-image flow for chumby_defconfig:
# the single-slot genimage template is replaced by the static
# board/chumby/genimage.cfg (two boot Slots + two rootfs Slots sharing one
# u-boot region), and check-image-layout.sh fails the build on any layout
# regression instead of it surfacing on hardware.
#

set -e

BOARD_DIR="$(dirname "$0")"
GENIMAGE_CFG="${BOARD_DIR}/genimage.cfg"
GENIMAGE_TMP="${BUILD_DIR}/genimage.tmp"

rm -rf "${GENIMAGE_TMP}"

genimage \
	--rootpath "${TARGET_DIR}" \
	--tmppath "${GENIMAGE_TMP}" \
	--inputpath "${BINARIES_DIR}" \
	--outputpath "${BINARIES_DIR}" \
	--config "${GENIMAGE_CFG}"

# Stage a valid u-boot environment at CONFIG_ENV_OFFSET (0x40000, matching
# board/chumby/rootfs-overlay/etc/fw_env.config). Without this, a freshly
# flashed card has a bad-CRC env region: the board still boots (the A/B
# bootcmd is compiled into u-boot), but the first fw_setenv — run by
# update-chumby.sh or S42slot-confirm — falls back to the userspace tool's
# generic defaults and saves them over bootcmd, bricking the next boot
# (ticket 23). An empty saved env is sufficient: u-boot merges it over the
# compiled-in defaults, and ab_slot_select initializes the A/B variables on
# first run.
ENV_OFFSET=$((0x40000))
ENV_SIZE=$((0x4000))
ENV_IMG="${BUILD_DIR}/uboot-env.img"
: > "${BUILD_DIR}/uboot-env-empty.txt"
"${HOST_DIR}/bin/mkenvimage" -s "${ENV_SIZE}" -o "${ENV_IMG}" \
	"${BUILD_DIR}/uboot-env-empty.txt"
dd if="${ENV_IMG}" of="${BINARIES_DIR}/sdcard.img" \
	bs=1 seek="${ENV_OFFSET}" conv=notrunc status=none

"${BOARD_DIR}/check-image-layout.sh" "${BINARIES_DIR}/sdcard.img"