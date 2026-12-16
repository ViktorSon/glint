<div align="center">

<img src="assets/glint.png" width="112" alt="Glint">

# Glint

An unofficial Yandex Music desktop client for Windows, macOS and Linux, written in Rust.

<img src="assets/home.jpg" width="860" alt="The home screen">

</div>

## What it does

- Plays tracks, albums, playlists, charts and My Wave stations with mood and seed tuning.
- Displays line-synced and word-synced lyrics from Yandex Music, LRCLIB and optional lrc.red.
- Downloads tracks for offline playback with embedded ID3 or FLAC metadata and cover art.
- Includes a 10-band equaliser, dark and light themes, custom player backdrops and rebindable shortcuts.
- Integrates with system media controls (Windows SMTC, Linux MPRIS, macOS Now Playing and media keys), the system tray and optional FckCensor clean-track replacement.

## Download

Get a build from the [releases page](https://github.com/orphytype/glint/releases).

- Windows 10 and 11: `setup.exe` (per-user install, no admin rights) or portable `.zip`.
- macOS 11 and newer: `.dmg`. The app is not signed, so right-click it on first launch and choose Open.
- Linux x86_64 and ARM64: AppImage, `.deb`, `.rpm` or `.tar.gz`. Requires a Vulkan driver and glibc 2.31 or newer.

## Sign in

Glint never asks for your Yandex password. It authenticates with an OAuth token from your browser.

1. Click "Open Yandex sign-in" and sign in on Yandex.
2. Copy the URL you land on, or just the `access_token` value.
3. Paste it into Glint and click "Sign in".

On Windows, the token is encrypted with DPAPI in your user data folder. On macOS and Linux, it is written to an owner-only file (`0600`).

## Build from source

Install [rustup](https://rustup.rs); it picks the exact toolchain from `rust-toolchain.toml`.

- Windows: install Visual Studio Build Tools with the "Desktop development with C++" workload.
- macOS: install Xcode Command Line Tools (`xcode-select --install`).
- Debian and Ubuntu:
  ```bash
  sudo apt install build-essential pkg-config libasound2-dev libfontconfig1-dev libwayland-dev libxkbcommon-dev
  ```

Build a release binary:

```bash
git clone https://github.com/orphytype/glint.git
cd glint
cargo build --release --no-default-features
```

The binary lands at `target/release/glint` (`target\release\glint.exe` on Windows). If you want to work on the code, read [CONTRIBUTING.md](CONTRIBUTING.md).

### Android

Use Python 3, Git, the Android SDK and NDK, Kotlin, a JDK and the Rust target for your ABI. For example, to build for arm64 with SDK 36 installed, run the following from the repository root.

```sh
rustup target add aarch64-linux-android
cargo install --locked --git https://github.com/anomalyco/rune --rev ff1cd22d94dcc4efc7e9bbd4af41167fc173825d rune-cli
python3 scripts/build-android.py --abi arm64-v8a --compile-sdk 36
```

On Windows, `scripts/dist-android.ps1` uses the same helper and keeps the existing signing options. The APK lands in `target/android/glint/`.

The helper stages tracked files and a temporary checkout of the pinned Rune revision under `target/`. It applies the patches in `packaging/android/rune/` before invoking `rune android build`. Calling Rune directly skips these patches. Rebase the patches and update the helper when changing the Rune revision.

## License

Licensed under [GPL-3.0-only](LICENSE). Third-party notices and bundled font licences are in [NOTICE.md](NOTICE.md). Glint is not affiliated with Yandex.
