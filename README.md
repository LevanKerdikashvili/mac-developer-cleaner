# Mac Developer Cleaner

**Interactive disk cleanup for macOS development and mobile test automation environments.**

A lightweight Bash utility designed to reclaim disk space from regenerable Android Emulator, iOS Simulator, Xcode, GitHub Actions self-hosted runner and developer caches without intentionally removing installed tools or virtual devices.

## Why it exists

Mobile automation and CI environments accumulate snapshots, build artifacts, downloaded actions and diagnostic logs. Indiscriminate deletion can break SDKs, Appium drivers or runner runtimes. This tool uses explicitly selected cleanup paths rather than broad filesystem searches.

## Features

- Dry-run preview with per-target and total estimated cleanup sizes.
- Interactive confirmation before deletion (default: No).
- Active process checks before cleanup and again after confirmation.
- Symbolic-link checks on cleanup paths.
- Old diagnostic log retention of 14 days.
- Final report with removed targets, failures and actual available disk-space change.
- Read-only size report for large developer directories.
- No sudo or third-party cleanup utilities required.

## Cleanup targets

| Component | Target | Impact |
| --- | --- | --- |
| Android snapshots | `~/.android/avd/*.avd/snapshots` | Removes saved emulator states; cold boot may be required |
| Android cache images | `cache.img`, `cache.img.qcow2` inside AVD directories | Removes regenerable cache images |
| Android download cache | `~/.android/cache` | Cached downloads may be recreated |
| Android SDK temporary files | `~/Library/Android/sdk/.temp` | Removes temporary files; do not run during SDK updates |
| iOS Simulator cache | `~/Library/Developer/CoreSimulator/Caches` | Shared caches may be rebuilt |
| Simulator logs | `~/Library/Logs/CoreSimulator` | Removes .log files older than the retention period |
| Xcode build cache | `~/Library/Developer/Xcode/DerivedData` | Xcode and WebDriverAgent may need rebuilding |
| Xcode application cache | `~/Library/Caches/com.apple.dt.Xcode` | Cached files may regenerate |
| GitHub Actions runner | `~/actions-runner/_work/_actions`, `_work/_temp` | Actions may be downloaded again; temporary files are removed |
| Runner logs | `~/actions-runner/_diag` | Removes .log files older than the retention period |
| Chrome cache | `~/Library/Caches/Google/Chrome` | Browser cache may regenerate |
| Homebrew downloads | `~/Library/Caches/Homebrew/downloads` | Downloaded packages may need downloading again |
| node-gyp cache | `~/Library/Caches/node-gyp` | Native build caches may regenerate |

Runner cleanup applies only when the expected runner configuration is found. The script assumes the default paths listed above; adjust the path variables for custom installations.

## Requirements

- macOS and Bash.
- Xcode command-line tools for checking iOS Simulator state when available.
- Sufficient permissions to access the selected files as your normal user.

## Installation

```bash
git clone https://github.com/LevanKerdikashvili/mac-developer-cleaner.git
cd mac-developer-cleaner
chmod +x mac-dev-cleaner.sh
```

## Usage

Preview cleanup candidates without deleting files:

```bash
./mac-dev-cleaner.sh --dry-run
```

Before actual cleanup, ensure all CI jobs are finished. Stop any self-hosted runner services, shut down emulators and simulators, and close Appium, Xcode, Chrome and active builds or package-manager operations.

For a runner installed as a service at the default location:

```bash
cd ~/actions-runner
./svc.sh stop
```

Return to the cleaner directory and run:

```bash
./mac-dev-cleaner.sh
```

Review the candidate list and total estimated size. Enter `y` to approve the entire cleanup, or press Enter to cancel. Dry-run mode does not require stopping the runner.

After cleanup, restart any runner service you stopped:

```bash
cd ~/actions-runner
./svc.sh start
./svc.sh status
```

## Protected files and directories

The expanded cleaner does not intentionally target:

- GitHub Actions runner binaries, versioned `bin.*` and `externals.*` directories, credentials, configuration, tool cache, pipeline mappings or update files.
- Android SDK system images, SDK tools, AVD definitions or userdata disk images.
- iOS Simulator devices and installed runtimes.
- Appium drivers and project source code.
- Installed Homebrew tools, Maven repositories or Gradle dependency caches.

Maven and Gradle directories are reported for inspection only; locally installed artifacts and dependency caches are not automatically removed.

## Safety and limitations

**Always run the dry-run first.** Process detection is a safeguard, not a guarantee that every file is unused. Do not run cleanup while SDK installations, builds, CI jobs or other development operations are active.

Android snapshots contain saved device states, which cannot be restored after deletion. Clearing Xcode DerivedData can invalidate existing WebDriverAgent builds. Review all displayed paths before approving cleanup.

Disk usage estimates use `du` and can differ from actual free-space gains due to APFS snapshots, sparse files and shared blocks. Large SDK images and virtual-device disks are not necessarily disposable caches, so cleanup may reclaim only a small portion of their total size.

The script does not automatically stop or restart services. It does not require elevated privileges. No cleanup operation is guaranteed to be harmless for every workflow.

## Author

Levan Kerdikashvili - [GitHub](https://github.com/LevanKerdikashvili)

## License

MIT - see [LICENSE](LICENSE).
