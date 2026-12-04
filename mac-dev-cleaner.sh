
#!/bin/bash

# Mac Mobile Automation Safe Cleaner
# Cleans regenerable caches without deleting emulator devices,
# SDKs, runtimes, runner configuration or user-data images.

set -euo pipefail
shopt -s nullglob

DRY_RUN=false
LOG_RETENTION_DAYS=14
RUNNER_DIR="$HOME/actions-runner"

ANDROID_ROOT="$HOME/.android"
ANDROID_AVD="$ANDROID_ROOT/avd"
ANDROID_SDK="$HOME/Library/Android/sdk"

IOS_ROOT="$HOME/Library/Developer/CoreSimulator"
XCODE_ROOT="$HOME/Library/Developer/Xcode"

TARGETS=()
TOTAL_KB=0

case "${1:-}" in
    --dry-run)
        DRY_RUN=true
        ;;
    "")
        ;;
    *)
        echo "Usage: $0 [--dry-run]"
        exit 2
        ;;
esac

# Formatting
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m'

section() {
    printf "\n${GREEN}=== %s ===${NC}\n" "$1"
}

format_size() {
    awk -v kb="$1" 'BEGIN {
        if (kb >= 1048576)
            printf "%.2f GB", kb / 1048576;
        else if (kb >= 1024)
            printf "%.2f MB", kb / 1024;
        else
            printf "%d KB", kb;
    }'
}

# Prevent cleanup through symbolic links.
safe_path() {
    local path="$1"

    [[ "$path" == "$HOME/"* ]] || return 1

    while [[ "$path" != "$HOME" ]]; do
        [[ ! -L "$path" ]] || return 1
        path=$(dirname "$path")
    done

    return 0
}

# Check for active automation processes.
check_processes() {
    local blocked=false

    if pgrep -f '[R]unner.Listener|[R]unner.Worker|[R]unnerService.js' \
        >/dev/null 2>&1; then
        echo "GitHub Actions Runner is running."
        blocked=true
    fi

    if pgrep -f '[q]emu-system|[/]emulator( |$)|[e]mulator -avd|[e]mulator @' \
        >/dev/null 2>&1; then
        echo "Android Emulator is running."
        blocked=true
    fi

    if pgrep -f '[x]codebuild|[X]code.app/Contents/MacOS/Xcode' \
        >/dev/null 2>&1; then
        echo "Xcode or xcodebuild is running."
        blocked=true
    fi

    if pgrep -f '[a]ppium' >/dev/null 2>&1; then
        echo "Appium appears to be running."
        blocked=true
    fi

    if pgrep -f '[G]oogle Chrome.app' >/dev/null 2>&1; then
        echo "Google Chrome is running."
        blocked=true
    fi

    if pgrep -f '[H]omebrew|[b]rew (install|upgrade|cleanup)' \
        >/dev/null 2>&1; then
        echo "Homebrew operation is running."
        blocked=true
    fi

    if command -v xcrun >/dev/null 2>&1; then
        local devices

        if devices=$(xcrun simctl list devices booted 2>/dev/null); then
            if grep -q '(Booted)' <<< "$devices"; then
                echo "iOS Simulator is booted."
                blocked=true
            fi
        else
            echo "Unable to verify iOS Simulator state."
            blocked=true
        fi
    fi

    if [[ "$blocked" == true ]]; then
        printf "${RED}Close active processes before cleanup.${NC}\n"
        return 1
    fi
}

# Register a cleanup candidate.
add_target() {
    local path="$1"
    local size

    [[ -e "$path" ]] || return 0

    if ! safe_path "$path"; then
        printf "${YELLOW}SKIPPED: Unsafe path: %s${NC}\n" "$path"
        return 0
    fi

    if ! size=$(du -sk "$path" 2>/dev/null | awk '{print $1}'); then
        return 0
    fi

    [[ "$size" =~ ^[0-9]+$ ]] || return 0

    TARGETS+=("$path")
    TOTAL_KB=$((TOTAL_KB + size))

    printf "%12s  %s\n" "$(format_size "$size")" "$path"
}

# Register directory contents, preserving the parent directory.
add_contents() {
    local dir="$1"

    [[ -d "$dir" ]] || return 0
    safe_path "$dir" || return 0

    local item

    for item in "$dir"/* "$dir"/.[!.]* "$dir"/..?*; do
        add_target "$item"
    done
}

# Register old log files only.
add_old_logs() {
    local dir="$1"

    [[ -d "$dir" ]] || return 0
    safe_path "$dir" || return 0

    while IFS= read -r -d '' file; do
        add_target "$file"
    done < <(
        find "$dir" \
            -type f \
            -name "*.log" \
            -mtime +"$LOG_RETENTION_DAYS" \
            -print0
    )
}

disk_available() {
    df -k "$HOME" | awk 'END {print $4}'
}

echo "=========================================="
echo "   MAC MOBILE AUTOMATION SAFE CLEANER"
echo "=========================================="

if [[ "$DRY_RUN" == true ]]; then
    echo "Mode: DRY RUN - nothing will be deleted"
else
    echo "Mode: SAFE CLEANUP"
    check_processes
fi

# Android emulator caches.
section "Android Emulator Cache"

for avd in "$ANDROID_AVD"/*.avd; do
    [[ -d "$avd" ]] || continue
    safe_path "$avd" || continue

    add_target "$avd/snapshots"
    add_target "$avd/cache.img"
    add_target "$avd/cache.img.qcow2"
done

# Android download and temporary caches.
section "Android SDK Download Cache"

add_contents "$ANDROID_ROOT/cache"
add_contents "$ANDROID_SDK/.temp"

# Apple simulator caches.
section "iOS Simulator Cache"

add_contents "$IOS_ROOT/Caches"

# Old simulator logs.
section "iOS Simulator Logs"

add_old_logs "$HOME/Library/Logs/CoreSimulator"

# Xcode build caches.
section "Xcode Build Cache"

add_contents "$XCODE_ROOT/DerivedData"
add_contents "$HOME/Library/Caches/com.apple.dt.Xcode"

# GitHub Actions caches.
section "GitHub Actions Runner Cache"

if [[ -f "$RUNNER_DIR/.runner" ]]; then
    if safe_path "$RUNNER_DIR"; then
        add_contents "$RUNNER_DIR/_work/_actions"
        add_contents "$RUNNER_DIR/_work/_temp"

        section "GitHub Runner Old Logs"

        add_old_logs "$RUNNER_DIR/_diag"
    fi
else
    echo "Runner configuration not found. Skipping."
fi

# Browser caches.
section "Google Chrome Cache"

add_contents "$HOME/Library/Caches/Google/Chrome"

# Homebrew download cache only.
# Do not remove installed formulae or old tool versions.
section "Homebrew Download Cache"

add_contents "$HOME/Library/Caches/Homebrew/downloads"

# Node native build cache.
section "Node-gyp Cache"

add_contents "$HOME/Library/Caches/node-gyp"

# General storage report.
section "Large Directories - Information Only"

for dir in \
    "$ANDROID_ROOT" \
    "$ANDROID_SDK/system-images" \
    "$IOS_ROOT/Devices" \
    "$XCODE_ROOT" \
    "$RUNNER_DIR" \
    "$HOME/.m2/repository" \
    "$HOME/.gradle" \
    "$HOME/.appium" \
    "$HOME/Downloads" \
    "$HOME/.Trash"
do
    if [[ -d "$dir" ]]; then
        du -sh "$dir" 2>/dev/null || true
    fi
done

# Summary.
section "Cleanup Summary"

echo "Cleanup candidates: ${#TARGETS[@]}"
echo "Estimated cleanup size: $(format_size "$TOTAL_KB")"
echo "Available disk space: $(format_size "$(disk_available)")"

if [[ "$DRY_RUN" == true ]]; then
    echo ""
    echo "Dry run completed. Nothing was deleted."
    exit 0
fi

if [[ ${#TARGETS[@]} -eq 0 ]]; then
    echo "Nothing to clean."
    exit 0
fi

echo ""
echo "IMPORTANT:"
echo "- Android saved snapshots will be removed."
echo "- Android may require a full cold boot."
echo "- Xcode/WDA may need to rebuild."
echo "- GitHub Actions will be downloaded again."
echo "- Emulator devices and user-data images are preserved."
echo ""

read -r -p "Proceed with cleanup? [y/N]: " CONFIRM

if [[ "$CONFIRM" != "y" && "$CONFIRM" != "Y" ]]; then
    echo "Cleanup cancelled."
    exit 0
fi

# Recheck processes before deleting anything.
check_processes

BEFORE_KB=$(disk_available)
REMOVED=0
FAILED=0

section "Cleaning"

for path in "${TARGETS[@]}"; do
    [[ -e "$path" ]] || continue

    if ! safe_path "$path"; then
        echo "SKIPPED: Unsafe path: $path"
        continue
    fi

    if rm -rf -- "$path"; then
        echo "Removed: $path"
        REMOVED=$((REMOVED + 1))
    else
        echo "FAILED: $path"
        FAILED=$((FAILED + 1))
    fi
done

AFTER_KB=$(disk_available)
FREED_KB=$((AFTER_KB - BEFORE_KB))

section "Final Report"

echo "Removed targets: $REMOVED"
echo "Failed targets: $FAILED"
echo "Estimated cleanup: $(format_size "$TOTAL_KB")"
echo "Actual available space change: $(format_size "$FREED_KB")"
echo "Available space: $(format_size "$AFTER_KB")"

echo ""
df -h "$HOME"

echo ""
if [[ "$FAILED" -gt 0 ]]; then
    printf "${YELLOW}Cleanup completed with errors.${NC}\n"
    exit 1
fi

printf "${GREEN}Cleanup completed successfully.${NC}\n"
