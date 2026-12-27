# in4

A fast, zero-bloat native macOS menu bar system monitor built with Swift, AppKit, and SwiftUI.

## What Makes in4 Better

- **Notch-Friendly Menu Bar + Toggleable Standalone Items**:
  - **Unified Pill** (default): compact glass capsule with the 4-bar **in4** emblem, tabular live metrics, mini CPU sparkline, and active alert indicator (with Compact & Detailed layout modes).
  - **Individual Items** or **Both**: toggle standalone items for CPU, RAM, Network, Battery, Disk, and GPU — each opens directly to its tab.
- **Floating Mini HUD (`⌘H`)**: always-on-top draggable micro telemetry bar (`CPU · sparkline · RAM · TEMP/GPU · NET`) that remembers its corner across sessions.
- **Interactive Hover-Scrubbable Charts**: smooth curved area charts with peak/average markers and live mouse-hover crosshairs showing exact historical values and timestamps.
- **Real Process Inspector**: real macOS app icons, inline load bars, live search filter, **Reveal in Finder**, graceful **Quit** (`SIGTERM`), and **Force Quit** (`SIGKILL`) with system-process protection.
- **Deep Apple Silicon Telemetry**:
  - **CPU**: dynamic cluster detection (e.g. `Super` / `Efficiency`), per-core equalizer, load averages.
  - **Memory**: Activity Monitor-aligned breakdown (`App + Wired + Compressed + Cached`), pressure status, swap.
  - **Network**: live ↓/↑ speeds, `CoreWLAN` Wi-Fi signal/SNR/link rate/band, local & public IP lookup, `1.1.1.1` ping latency, `MB/s` ↔ `Mb/s`.
  - **Disk**: live read/write throughput + IOPS (`IOBlockStorageDriver`), mounted volumes.
  - **Power & Bluetooth**: charge gauge, Apple Silicon `PowerTelemetryData` total System Load & Wall Input wattage, battery health bar, and Bluetooth HID peripheral batteries (Magic Mouse/Keyboard/Trackpad).
  - **GPU & Sensors**: `IOAccelerator` utilization & memory, thermal pressure gauge, leak-free `IOHIDEventSystemClient` temperatures, and ABI-safe `AppleSMC` fan RPMs + temperature fallback.
- **Global Hotkey & Keyboard Navigation**: press `⌃⌥I` from anywhere to toggle **in4** (no Accessibility permission required); `⌘1`–`⌘8` switch tabs, `⌘P` pins, `⌘H` toggles the Mini HUD, `⌘R` refreshes, `⌘,` opens Settings, `Esc` dismisses.
- **Smart Alerts & Export**: live 0–100 Health Score, runaway-process and threshold alerts, one-click **Copy System Summary**, and **Export Snapshot JSON**.

## Build & Run

Requires macOS 14+ and Swift Command Line Tools.

```bash
git clone https://github.com/vmdzdv5gzm-collab/in4.git
cd in4
./scripts/build_app.sh release
open dist/in4.app
```

Install to `/Applications`:

```bash
cp -R dist/in4.app /Applications/
open /Applications/in4.app
```
