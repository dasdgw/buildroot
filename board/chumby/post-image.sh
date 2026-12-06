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

# The u-boot environment region is staged by genimage itself (see the
# uboot-env partition in genimage.cfg); nothing to do here but verify the
# finished image against the layout contract.
"${BOARD_DIR}/check-image-layout.sh" "${BINARIES_DIR}/sdcard.img"