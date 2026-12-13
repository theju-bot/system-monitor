# System Monitor for Omarchy

Compact bar widget and interactive process-monitor popup for the Omarchy shell. Displays **RAM**, **CPU**, **GPU**, and **Swap** usage as circular progress rings in the bar, with a themed tabbed process breakdown on click.

![Bar Widget Preview](preview.png)

## Features

- **Status Bar Ring Gauges**:
  - Displays **RAM**, **CPU**, **GPU**, and **Swap** percentages in order with circular `QtQuick.Shapes` progress rings, uniform outline vector icons, and fixed-width tabular numbers so indicators never shift when digits change.
  - Per-metric hover tooltips with GiB used/total, CPU frequency & temperature, GPU VRAM & temperature (or `Suspended`), and Swap totals.
  - **Left-click** toggles the System Monitor popup; **middle-click** launches `btop`.
- **Tabbed Process Monitor Popup**:
  - Tabs match the bar order (`RAM`, `CPU`, `GPU`, `Swap`, `Disk`) and poll live process data only while the popup is open.
  - **RAM**: Top memory-consuming processes (`PID`, `%`, `SIZE`).
  - **CPU**: Top CPU-consuming processes (`PID`, `%`, `THREADS`).
  - **GPU**: Active GPU processes via `nvidia-smi` (without waking runtime-suspended NVIDIA dGPUs in `D3cold`) or AMD `drm-memory-vram` fdinfo (`PID`, `%`, `VRAM`).
  - **Swap**: Processes using swap (`PID`, `%`, `SIZE`).
  - **Disk**: Active process read/write throughput via `/proc/<pid>/io` (`PID`, `READ`, `WRITE`).
- **Settings & Hardware Diagnostics** (gear button in top-right corner):
  - **Independent Bar & Tab Controls**: Independently toggle **Show in Bar** and **Show in Tabs** for every monitor (`RAM`, `CPU`, `Auto GPU`, `NVIDIA GPU`, `AMD Dedicated GPU`, `AMD Integrated GPU`, `Intel GPU`, `Swap`, `Disk`, `Battery`, `Thermal`, `Fans`) and reorder items (`↑` / `↓`). Settings and last test results save to `~/.local/state/omarchy/theju-bot.sysmon-settings.json` only when changed.
  - **Simultaneous Multi-GPU & Sensor Support**: Enable any combination of `Auto GPU`, NVIDIA (`nvidia-smi`), AMD dGPU/iGPU (`amdgpu` sysfs + `fdinfo`), and Intel (`i915`/`xe`) backends concurrently alongside battery, hwmon thermal sensors, and fan speeds.
  - **Manual Test & Re-scan**: **Test** buttons and **Re-scan** run hardware/utility verification only when explicitly triggered by the user, caching the last result until the next manual check.
- **Native Theme & i18n**:
  - Uses Omarchy `Style`, `Color`, `BorderSurface`, `PopupCard`, and `Translations` (`i18n/en.json`).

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
python3 tests/test_sysmon.py
```

## License

MIT — see [LICENSE](LICENSE).
