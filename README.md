# System Monitor for Omarchy

Compact bar widget and interactive resource-monitor popup for the Omarchy shell. Displays live circular progress rings in the status bar with threshold coloring, independent bar and tab visibility controls, simultaneous multi-GPU telemetry, and manual hardware diagnostics.

![System Monitor Preview](preview.jpg)

## Screenshots

### Status Bar

![Status Bar Preview](assets/bar-preview.png)

### Process & GPU Tabs

| RAM | CPU | GPU |
| :---: | :---: | :---: |
| ![RAM Tab](assets/tab-ram.png) | ![CPU Tab](assets/tab-cpu.png) | ![GPU Tab](assets/tab-gpu.png) |

| Swap | Disk |
| :---: | :---: |
| ![Swap Tab](assets/tab-swap.png) | ![Disk Tab](assets/tab-disk.png) |

### Sensor Tabs & Settings

| Thermal Sensors | Cooling Fans | Settings & Diagnostics |
| :---: | :---: | :---: |
| ![Thermal Tab](assets/tab-temp.png) | ![Fans Tab](assets/tab-fan.png) | ![Settings Panel](assets/settings.png) |

## Features

- **Status Bar Ring Gauges**:
  - Circular `QtQuick.Shapes` progress rings with uniform outline vector icons and fixed-width tabular figures (`tnum`) so neighboring indicators stay stationary as values change.
  - **Threshold Ring Colors**: Uses bar foreground up to `75%`, softened theme yellow above `75%`, and softened theme red above `89%`.
  - **Unavailable State Distinction**: Suspended (`D3cold`), disabled, or unsupported metrics render `--` dimmed with no fill arc rather than `0%`.
  - **Hover Tooltips & Quick Actions**: Shows detailed GiB used/total, CPU frequency & temperature, GPU VRAM & temperature, disk capacity, battery draw, thermals, and fan RPM. **Left-click** toggles the popup; **middle-click** launches `btop`.
- **Tabbed Process & Sensor Monitor**:
  - **RAM**: Top memory-consuming processes (`PID`, `%`, `SIZE`).
  - **CPU**: Top CPU-consuming processes (`PID`, `%`, `THREADS`).
  - **GPU** (`Auto GPU`, `NVIDIA`, `AMD dGPU`, `AMD iGPU`, `Intel`): Live utilization via `nvidia-smi` (without waking `D3cold` NVIDIA dGPUs), `amdgpu` sysfs + DRM `fdinfo` deltas, and `i915`/`xe` sysfs (`PID`, `GPU %`, `VRAM`).
  - **Swap**: Processes using swap (`PID`, `%`, `SIZE`).
  - **Disk**: Active process read/write throughput via `/proc/<pid>/io` (`PID`, `READ`, `WRITE`) and root filesystem usage.
  - **Battery / Thermal / Fans**: Optional sensor tabs displaying battery charge & power draw, per-sensor `hwmon` temperatures, and cooling fan speeds (`RPM`).
- **Settings & Hardware Diagnostics** (gear button in top-right corner):
  - **Independent Bar & Tab Controls**: Toggle **Bar** and **Tab** visibility independently for every item (`RAM`, `CPU`, `Auto GPU`, `NVIDIA GPU`, `AMD Dedicated GPU`, `AMD Integrated GPU`, `Intel GPU`, `Swap`, `Disk`, `Battery`, `Thermal`, `Fans`) and reorder items (`↑` / `↓`).
  - **Simultaneous Multi-GPU Monitoring**: Enable multiple GPU backends and system monitors side by side without mutual-exclusion limits.
  - **Manual Test & Re-scan**: Clicking **Test** or **Re-scan** runs explicit hardware and utility checks (`nvidia-smi`, `amdgpu` sysfs, `i915`/`xe`, `statvfs`, `power_supply`, `hwmon`); status badges stay cached while inline test messages automatically clear after 8 seconds.
  - **State Persistence**: Preferences and cached test outputs save cleanly to `~/.local/state/omarchy/theju-bot.sysmon-settings.json` only when changed.
- **Native Theme & i18n**:
  - Built on Omarchy `Style`, `Color`, `BorderSurface`, `PopupCard`, and `Translations` (`i18n/en.json`).

## Requirements

- `python3` (standard library only)
- Optional: `nvidia-smi` for NVIDIA GPU metrics, `intel_gpu_top` (`intel-gpu-tools`) for enhanced Intel GPU monitoring, and `btop` for the quick-launch action

## Installation

Install using the Omarchy plugin CLI:

```bash
omarchy plugin add https://github.com/theju-bot/system-monitor.git --enable
```

Or install and place explicitly:

```bash
omarchy plugin add https://github.com/theju-bot/system-monitor.git
omarchy plugin enable theju-bot.sysmon left
```

### IPC

```bash
omarchy-shell shell toggle theju-bot.sysmon
```

## Removal

Disable and remove the plugin using the Omarchy plugin CLI:

```bash
omarchy plugin disable theju-bot.sysmon
omarchy plugin remove theju-bot.sysmon
```

## Development & Validation

```bash
omarchy plugin validate .
qmllint -I "$OMARCHY_PATH/shell" *.qml
python3 tests/test_sysmon.py
```

## License

MIT — see [LICENSE](LICENSE).
