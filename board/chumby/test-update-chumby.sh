#!/bin/bash
#
# Test script for update-chumby.sh using PATH shims.
#
# Tests CLI seam: precondition refusals, verify-before-switch ordering,
# and success-signal handling. External behavior only.
#
# Assertion pattern: capture the script's output first, then grep the
# captured text. Never pipe the script into grep directly: under
# `set -euo pipefail` a dying script (exit 1) fails the whole pipeline
# even when grep matched, so every failure-path test would take its
# FAIL branch (ticket 21).

set -euo pipefail

TEST_DIR=$(mktemp -d)
trap "rm -rf $TEST_DIR" EXIT

# Create fake images. Every test passes these paths explicitly to
# update-chumby.sh, so the tests neither depend on the caller's cwd nor
# on a built output/ tree existing (ticket 21).
touch "$TEST_DIR/rootfs.ext2"
touch "$TEST_DIR/zImage"
touch "$TEST_DIR/imx23-chumby.dtb"

# Create shim directory
SHIM_DIR="$TEST_DIR/shims"
mkdir -p "$SHIM_DIR"

# Helper to create a shim that succeeds
create_shim() {
    local name="$1"
    local exit_code="$2"
    cat > "$SHIM_DIR/$name" << EOF
#!/bin/bash
exit $exit_code
EOF
    chmod +x "$SHIM_DIR/$name"
}

# Helper to create a shim that outputs specific text
create_output_shim() {
    local name="$1"
    local output="$2"
    cat > "$SHIM_DIR/$name" << EOF
#!/bin/bash
echo "$output"
EOF
    chmod +x "$SHIM_DIR/$name"
}

# Test 1: Device not reachable
test_device_unreachable() {
    echo "Test 1: Device not reachable"
    create_shim "ssh" 1
    export PATH="$SHIM_DIR:$PATH"
    out=$("$TEST_DIR/update-chumby.sh" \
        "$TEST_DIR/rootfs.ext2" "$TEST_DIR/zImage" "$TEST_DIR/imx23-chumby.dtb" 2>&1 || true)
    if echo "$out" | grep -q "not reachable"; then
        echo "  PASS"
    else
        echo "  FAIL"
        exit 1
    fi
}

# Test 2: Slot identity not readable
test_slot_unreadable() {
    echo "Test 2: Slot identity not readable"
    create_shim "ssh" 0
    # First call succeeds (echo ok), second call (get slot) fails
    cat > "$SHIM_DIR/ssh" << 'EOF'
#!/bin/bash
if [[ "$*" == *"echo ok"* ]]; then
    exit 0
elif [[ "$*" == *"slot="* ]]; then
    exit 1
fi
exit 0
EOF
    chmod +x "$SHIM_DIR/ssh"
    export PATH="$SHIM_DIR:$PATH"
    out=$("$TEST_DIR/update-chumby.sh" \
        "$TEST_DIR/rootfs.ext2" "$TEST_DIR/zImage" "$TEST_DIR/imx23-chumby.dtb" 2>&1 || true)
    if echo "$out" | grep -q "Could not read slot"; then
        echo "  PASS"
    else
        echo "  FAIL"
        exit 1
    fi
}

# Test 3: Lock file exists
test_lock_file_exists() {
    echo "Test 3: Lock file exists"
    create_output_shim "ssh" "A"
    # Make the lock file check fail (file exists)
    cat > "$SHIM_DIR/ssh" << 'EOF'
#!/bin/bash
if [[ "$*" == *"echo ok"* ]]; then
    exit 0
elif [[ "$*" == *"slot="* ]]; then
    echo "A"
elif [[ "$*" == *"test -f"* ]]; then
    exit 0  # lock file exists
fi
exit 0
EOF
    chmod +x "$SHIM_DIR/ssh"
    export PATH="$SHIM_DIR:$PATH"
    out=$("$TEST_DIR/update-chumby.sh" \
        "$TEST_DIR/rootfs.ext2" "$TEST_DIR/zImage" "$TEST_DIR/imx23-chumby.dtb" 2>&1 || true)
    if echo "$out" | grep -q "Lock file exists"; then
        echo "  PASS"
    else
        echo "  FAIL"
        exit 1
    fi
}

# Test 4: Target rootfs mounted
test_target_mounted() {
    echo "Test 4: Target rootfs mounted"
    create_output_shim "ssh" "A"
    cat > "$SHIM_DIR/ssh" << 'EOF'
#!/bin/bash
if [[ "$*" == *"echo ok"* ]]; then
    exit 0
elif [[ "$*" == *"slot="* ]]; then
    echo "A"
elif [[ "$*" == *"test -f"* ]]; then
    exit 1  # no lock file
elif [[ "$*" == *"mount | grep"* ]]; then
    exit 0  # partition is mounted
fi
exit 0
EOF
    chmod +x "$SHIM_DIR/ssh"
    export PATH="$SHIM_DIR:$PATH"
    out=$("$TEST_DIR/update-chumby.sh" \
        "$TEST_DIR/rootfs.ext2" "$TEST_DIR/zImage" "$TEST_DIR/imx23-chumby.dtb" 2>&1 || true)
    if echo "$out" | grep -q "is mounted"; then
        echo "  PASS"
    else
        echo "  FAIL"
        exit 1
    fi
}

# Test 5: Verify-before-switch ordering (full success path)
test_verify_before_switch() {
    echo "Test 5: Verify-before-switch ordering"
    # The remote-hash shim must return the real sha256 of the image the
    # script hashes locally, or verification legitimately fails; pass the
    # image paths explicitly and compute the expected hash here.
    local expected_sha
    expected_sha=$(sha256sum "$TEST_DIR/rootfs.ext2" | cut -d' ' -f1)

    # State the shim tracks (via env, so the heredoc stays quoted):
    #   SHIM_MARKER_DIR/verified  — set when the remote hash is returned,
    #                               so fw_setenv refuses to run before it
    #   SHIM_MARKER_DIR/rebooted  — set by the reboot call; after that the
    #                               device's bootargs report the new slot B
    cat > "$SHIM_DIR/ssh" << 'EOF'
#!/bin/bash
if [[ "$*" == *"echo ok"* ]]; then
    exit 0
elif [[ "$*" == *"boot-check"* ]]; then
    exit 0  # boot contents live on the mounted slot rootfs; present
elif [[ "$*" == *"slot="* ]]; then
    if [[ -f "$SHIM_MARKER_DIR/rebooted" ]]; then
        echo "B"  # came back up on the new slot
    else
        echo "A"
    fi
elif [[ "$*" == *"test -f"* ]]; then
    exit 1  # no lock file
elif [[ "$*" == *"mount | grep"* ]]; then
    exit 1  # not mounted
elif [[ "$*" == *"touch"* ]]; then
    exit 0  # create lock file
elif [[ "$*" == *"dd of="* ]]; then
    exit 0  # stream rootfs
elif [[ "$*" == *"cat >"* ]]; then
    exit 0  # copy boot files
elif [[ "$*" == *"sha256sum"* ]]; then
    # the real local hash, bare: the on-device `cut -d' ' -f1` that
    # normally strips the "hash  -" suffix runs inside the ssh command,
    # which the shim replaces wholesale
    echo "$EXPECTED_SHA"
    touch "$SHIM_MARKER_DIR/verified"
elif [[ "$*" == *"fw_setenv"* ]]; then
    # This should only be called AFTER verification
    if [[ -f "$SHIM_MARKER_DIR/verified" ]]; then
        exit 0
    else
        echo "ERROR: fw_setenv called before verification!" >&2
        exit 1
    fi
elif [[ "$*" == *"reboot"* ]]; then
    touch "$SHIM_MARKER_DIR/rebooted"
    exit 0
fi
exit 0
EOF
    chmod +x "$SHIM_DIR/ssh"
    rm -f "$TEST_DIR/verified" "$TEST_DIR/rebooted"
    export PATH="$SHIM_DIR:$PATH"
    export SHIM_MARKER_DIR="$TEST_DIR" EXPECTED_SHA="$expected_sha"
    out=$("$TEST_DIR/update-chumby.sh" \
        "$TEST_DIR/rootfs.ext2" "$TEST_DIR/zImage" "$TEST_DIR/imx23-chumby.dtb" 2>&1 || true)
    if echo "$out" | grep -q "Update complete"; then
        echo "  PASS"
    else
        echo "  FAIL"
        echo "$out" | tail -5 | sed 's/^/    /'
        exit 1
    fi
}

# Copy the update script to test directory
cp "$(dirname "$0")/update-chumby.sh" "$TEST_DIR/update-chumby.sh"
chmod +x "$TEST_DIR/update-chumby.sh"

# Run tests
echo "Running update-chumby.sh tests..."
test_device_unreachable
test_slot_unreadable
test_lock_file_exists
test_target_mounted
test_verify_before_switch
echo "All tests passed!"