#!/usr/bin/env bash
#
# Verify the partition-table contract of a built Chumby SD image.
#
# Run against the image produced by board/chumby/genimage.cfg; invoked by
# post-image.sh after every build so a genimage regression is caught at build
# time, not on hardware. External behavior only: partition table facts and
# per-Slot boot contents — never the internals of the image build.
#
# Checks:
#   - MBR holds exactly the settled layout: u-boot @1M, Slot A boot vfat,
#     Slot A rootfs ext4, extended partition chaining to Slot B boot vfat
#     and Slot B rootfs ext4 (logical p5/p6), at the expected offsets,
#     sizes and types
#   - the u-boot region at offset 1M matches u-boot.sd next to the image
#   - the u-boot env region at 0x40000 is a valid (empty) u-boot env, so the
#     first fw_setenv cannot clobber bootcmd with generic defaults (ticket 23)
#   - each Slot's boot vfat contains zImage and the device tree blob
#
# Dependencies: od, dd, cmp (coreutils), mtools (mdir), mkenvimage
# (uboot-tools). During a buildroot build, both come from output/host/bin.

set -u

IMG="${1:?usage: check-image-layout.sh <sdcard.img>}"

die() {
	echo "check-image-layout: FAIL: $*" >&2
	exit 1
}

[ -f "$IMG" ] || die "image not found: $IMG"

IMG_DIR="$(cd "$(dirname "$IMG")" && pwd)"
UBOOT_SD="$IMG_DIR/u-boot.sd"

# ---------------------------------------------------------------------------
# Expected layout (sectors of 512 bytes). Keep in sync with genimage.cfg.
# ---------------------------------------------------------------------------
UBOOT_LBA=2048;      UBOOT_SIZE=32768     # 16M @ 1M
A_BOOT_LBA=34816;    A_BOOT_SIZE=32768    # 16M
A_ROOT_LBA=67584;    A_ROOT_SIZE=1048576  # 512M
EXT_LBA=1116160;     EXT_SIZE=1081346     # extended, chains to logical p5/p6
B_BOOT_LBA=1116161;  B_BOOT_SIZE=32768    # 16M (logical)
B_ROOT_LBA=1148930;  B_ROOT_SIZE=1048576  # 512M (logical)

# ---------------------------------------------------------------------------
# MBR / EBR parsing (pure bash, no host partition tools required)
# ---------------------------------------------------------------------------

# dump_sector <lba> -> 512 bytes of the image at that LBA as a byte list
dump_sector() {
	od -An -v -tu1 -N 512 -j $(( $1 * 512 )) "$IMG" | tr -s ' ' ' '
}

# parse_entries <byte...> -> prints "status type lba size" per 16-byte entry
# Reads the four partition entries starting at offset 446 (0x1BE).
# Entry layout (see kernel include/linux/msdos_partition.h):
#   [0] boot indicator, [1-3] start CHS, [4] type, [5-7] end CHS,
#   [8-11] start LBA (LE), [12-15] size in sectors (LE)
parse_entries() {
	local bytes=($*)
	local i off status type lba size
	for i in 0 1 2 3; do
		off=$(( 446 + i * 16 ))
		status=${bytes[$off]}
		type=${bytes[$(( off + 4 ))]}
		lba=$(( ${bytes[$(( off + 8 ))]} +
			${bytes[$(( off + 9 ))]} * 256 +
			${bytes[$(( off + 10 ))]} * 65536 +
			${bytes[$(( off + 11 ))]} * 16777216 ))
		size=$(( ${bytes[$(( off + 12 ))]} +
			${bytes[$(( off + 13 ))]} * 256 +
			${bytes[$(( off + 14 ))]} * 65536 +
			${bytes[$(( off + 15 ))]} * 16777216 ))
		echo "$status $type $lba $size"
	done
}

# check_entry <name> <actual-type> <actual-lba> <actual-size>
#            <want-type> <want-lba> <want-size>
check_entry() {
	local name=$1 type=$2 lba=$3 size=$4
	local want_type=$5 want_lba=$6 want_size=$7
	[ $(( type )) -eq $(( want_type )) ] ||
		die "$name: partition type 0x$(printf '%02x' "$type"), expected 0x$(printf '%02x' "$want_type")"
	[ "$lba" = "$want_lba" ] ||
		die "$name: starts at LBA $lba, expected $want_lba"
	[ "$size" = "$want_size" ] ||
		die "$name: size $size sectors, expected $want_size"
}

# --- primary entries --------------------------------------------------------
mapfile -t PRIM < <(parse_entries $(dump_sector 0))
[ "${#PRIM[@]}" -eq 4 ] || die "MBR did not yield 4 partition entries"

read -r P1_STATUS P1_TYPE P1_LBA P1_SIZE <<< "${PRIM[0]}"
read -r P2_STATUS P2_TYPE P2_LBA P2_SIZE <<< "${PRIM[1]}"
read -r P3_STATUS P3_TYPE P3_LBA P3_SIZE <<< "${PRIM[2]}"
read -r P4_STATUS P4_TYPE P4_LBA P4_SIZE <<< "${PRIM[3]}"

check_entry "u-boot" "$P1_TYPE" "$P1_LBA" "$P1_SIZE" \
	0x53 "$UBOOT_LBA" "$UBOOT_SIZE"
[ "$P2_STATUS" = 128 ] ||
	die "slot-a-boot: boot flag not set (status $P2_STATUS, expected 128)"
check_entry "slot-a-boot" "$P2_TYPE" "$P2_LBA" "$P2_SIZE" \
	0x0C "$A_BOOT_LBA" "$A_BOOT_SIZE"
check_entry "slot-a-rootfs" "$P3_TYPE" "$P3_LBA" "$P3_SIZE" \
	0x83 "$A_ROOT_LBA" "$A_ROOT_SIZE"
check_entry "extended" "$P4_TYPE" "$P4_LBA" "$P4_SIZE" \
	0x0F "$EXT_LBA" "$EXT_SIZE"

# --- logical entries (EBR chain) --------------------------------------------
# Mirror the kernel's parser (block/partitions/msdos.c): the MBR extended
# entry points at the first EBR sector; each EBR lists logical partitions
# with LBAs relative to that EBR sector, and a link entry (type
# 0x05/0x85/0x0F) whose start is relative to the FIRST EBR sector points at
# the next one. Collect logical partitions until the chain ends; expect
# exactly two.
total_sectors=$(( $(stat -c %s "$IMG") / 512 ))
logical=()
first_ebr=$P4_LBA
ebr=$first_ebr
guard=0
while [ "$ebr" -lt "$total_sectors" ]; do
	guard=$((guard + 1))
	# A malformed chain whose link entries point backward would otherwise
	# spin forever; the real layout needs at most a couple of EBRs.
	[ "$guard" -le 64 ] ||
		die "EBR chain does not terminate (malformed extended partition?)"
	mapfile -t EBR < <(parse_entries $(dump_sector "$ebr"))
	next=""
	for ent in "${EBR[@]}"; do
		read -r _st ty lb sz <<< "$ent"
		case "$ty" in
		5|133|15)
			[ -z "$next" ] && next=$(( first_ebr + lb ))
			continue
			;;
		esac
		[ "$sz" -gt 0 ] && logical+=("$ty $ebr $lb $sz")
	done
	[ -n "$next" ] || break
	ebr=$next
done

[ "${#logical[@]}" -eq 2 ] ||
	die "extended partition chains to ${#logical[@]} logical partitions, expected 2"

read -r L1_TYPE E1_EBR E1_LBA E1_SIZE <<< "${logical[0]}"
read -r L2_TYPE E2_EBR E2_LBA E2_SIZE <<< "${logical[1]}"

check_entry "slot-b-boot" "$L1_TYPE" $(( E1_EBR + E1_LBA )) "$E1_SIZE" \
	0x0C "$B_BOOT_LBA" "$B_BOOT_SIZE"
check_entry "slot-b-rootfs" "$L2_TYPE" $(( E2_EBR + E2_LBA )) "$E2_SIZE" \
	0x83 "$B_ROOT_LBA" "$B_ROOT_SIZE"

# --- u-boot region ----------------------------------------------------------
# genimage places u-boot.sd at offset 1M and zero-pads the rest of the
# partition, so compare the region against u-boot.sd padded to a whole
# number of sectors.
[ -f "$UBOOT_SD" ] || die "u-boot.sd not found next to the image: $UBOOT_SD"
uboot_sectors=$(( ( $(stat -c %s "$UBOOT_SD") + 511 ) / 512 ))
dd if="$IMG" bs=512 skip=$(( UBOOT_LBA )) \
	count="$uboot_sectors" status=none |
	cmp -s - <(dd if="$UBOOT_SD" bs=512 conv=sync status=none) ||
	die "u-boot region at offset 1M does not match u-boot.sd"

# --- per-Slot boot contents -------------------------------------------------
command -v mdir >/dev/null 2>&1 ||
	die "mdir (mtools) not found in PATH; run this from a buildroot build or install mtools"

check_boot_vfat() {
	local name=$1 lba=$2 listing
	listing="$(mdir -i "$IMG@@${lba}s" :: 2>/dev/null)" ||
		die "$name: cannot read boot vfat at LBA $lba"
	echo "$listing" | grep -qi 'zimage' ||
		die "$name: zImage missing from boot vfat"
	echo "$listing" | grep -qi 'imx23-chumby\.dtb' ||
		die "$name: imx23-chumby.dtb missing from boot vfat"
}

check_boot_vfat "slot-a-boot" "$A_BOOT_LBA"
check_boot_vfat "slot-b-boot" "$B_BOOT_LBA"

# --- u-boot environment region ----------------------------------------------
# post-image.sh stages a valid empty env at CONFIG_ENV_OFFSET (0x40000,
# CONFIG_ENV_SIZE 0x4000 — keep in sync with fw_env.config and the u-boot
# build). mkenvimage output for empty input is deterministic, so comparing
# against a freshly generated image verifies both presence and CRC validity.
ENV_OFFSET=$((0x40000))
ENV_SIZE=$((0x4000))

command -v mkenvimage >/dev/null 2>&1 ||
	die "mkenvimage (uboot-tools) not found in PATH; run this from a buildroot build or install uboot-tools"

env_expected=$(mktemp)
env_input=$(mktemp)
dd if="$IMG" bs=1 skip="$ENV_OFFSET" count="$ENV_SIZE" status=none > "$env_expected.actual"
mkenvimage -s "$ENV_SIZE" -o "$env_expected" "$env_input"
cmp -s "$env_expected.actual" "$env_expected" ||
	die "u-boot env region at 0x$(printf '%x' "$ENV_OFFSET") is not a valid empty env (ticket 23: first fw_setenv would brick boot)"
rm -f "$env_expected" "$env_expected.actual" "$env_input"

echo "check-image-layout: OK: $IMG matches the two-Slot contract"
exit 0