#!/usr/bin/python3
"""Modular hardware and system telemetry providers for theju-bot.sysmon.

Keeps detection, reading, and explicit per-provider test checks isolated so new
hardware monitors can be added in one place without duplicating shell/sysfs logic.
"""

import glob
import os
import re
import select
import shutil
import subprocess
import time

MAX_FILE_BYTES = 65536
MAX_CMD_BYTES = 65536
CMD_TIMEOUT = 2.0
_SAFE_TEXT_RE = re.compile(r"[^A-Za-z0-9 ._+@:/()-]")


def safe_text(value, limit=48):
    return _SAFE_TEXT_RE.sub("", str(value or "")).strip()[:limit]


def read_text(path):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            return f.read(MAX_FILE_BYTES)
    except OSError:
        return None


def read_int(path):
    raw = read_text(path)
    if raw is None:
        return None
    try:
        return int(raw.strip())
    except ValueError:
        return None


def run_bounded(cmd, timeout=CMD_TIMEOUT, limit=MAX_CMD_BYTES):
    proc = None
    try:
        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        fd = proc.stdout.fileno()
        deadline = time.monotonic() + timeout
        chunks = []
        total = 0
        while total < limit:
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not select.select([fd], [], [], remaining)[0]:
                break
            chunk = os.read(fd, min(16384, limit - total))
            if not chunk:
                break
            chunks.append(chunk)
            total += len(chunk)
        proc.stdout.close()
        try:
            rc = proc.wait(timeout=0.5)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait(timeout=0.5)
            return None
        if rc != 0 or not chunks:
            return None
        return b"".join(chunks).decode("utf-8", "replace")
    except Exception:
        if proc is not None:
            try:
                proc.kill()
            except Exception:
                pass
        return None


def parse_proc_stat(raw):
    if not raw:
        return None
    for line in raw.splitlines():
        if line.startswith("cpu "):
            parts = line.split()
            if len(parts) < 5:
                return None
            nums = []
            for tok in parts[1:11]:
                try:
                    nums.append(int(tok))
                except ValueError:
                    nums.append(0)
            while len(nums) < 8:
                nums.append(0)
            idle = nums[3] + nums[4]
            total = sum(nums[:8])
            return total, idle
    return None


def compute_cpu_pct(prev, curr):
    if not prev or not curr:
        return 0
    dt = curr[0] - prev[0]
    di = curr[1] - prev[1]
    if dt <= 0:
        return 0
    pct = round((1.0 - max(0, di) / dt) * 100.0)
    return max(0, min(100, pct))


def parse_meminfo(raw):
    info = {}
    if not raw:
        return info
    for line in raw.splitlines():
        if ":" not in line:
            continue
        key, rest = line.split(":", 1)
        parts = rest.strip().split()
        if parts:
            try:
                info[key] = int(parts[0])
            except ValueError:
                pass
    return info


def read_memory_and_swap():
    info = parse_meminfo(read_text("/proc/meminfo"))
    mem_total_kb = info.get("MemTotal", 0)
    mem_avail_kb = info.get("MemAvailable", info.get("MemFree", 0))
    mem_used_kb = max(0, mem_total_kb - mem_avail_kb)
    ram_pct = max(0, min(100, round((mem_used_kb / mem_total_kb) * 100.0))) if mem_total_kb > 0 else 0

    swap_total_kb = info.get("SwapTotal", 0)
    swap_free_kb = info.get("SwapFree", 0)
    swap_used_kb = max(0, swap_total_kb - swap_free_kb)
    swap_pct = max(0, min(100, round((swap_used_kb / swap_total_kb) * 100.0))) if swap_total_kb > 0 else 0

    return {
        "ramPct": ram_pct,
        "ramUsedBytes": mem_used_kb * 1024,
        "ramTotalBytes": mem_total_kb * 1024,
        "swapPct": swap_pct,
        "swapUsedBytes": swap_used_kb * 1024,
        "swapTotalBytes": swap_total_kb * 1024,
    }


def read_cpu_temp():
    preferred = ("k10temp", "coretemp", "zenpower", "cpu_thermal", "acpitz")
    best_rank = len(preferred) + 1
    best_temp = None
    for name_path in sorted(glob.glob("/sys/class/hwmon/hwmon*/name")):
        sensor = (read_text(name_path) or "").strip().lower()
        rank = preferred.index(sensor) if sensor in preferred else len(preferred)
        if rank > best_rank:
            continue
        hwdir = os.path.dirname(name_path)
        for tpath in sorted(glob.glob(os.path.join(hwdir, "temp*_input"))):
            val = read_int(tpath)
            if val is not None and 0 < val < 150000:
                best_rank = rank
                best_temp = round(val / 1000.0)
                break
    return best_temp


def read_cpu_freq_mhz():
    khz = read_int("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq")
    if khz is not None and khz > 0:
        return round(khz / 1000.0)
    cpuinfo = read_text("/proc/cpuinfo")
    if cpuinfo:
        for line in cpuinfo.splitlines():
            if line.lower().startswith("cpu mhz"):
                try:
                    return round(float(line.split(":", 1)[1].strip()))
                except ValueError:
                    pass
    return None


def _card_runtime_status(card_info):
    dev_dir = card_info.get("dev", "")
    rpath = os.path.join(dev_dir, "power", "runtime_status") if dev_dir else ""
    if rpath and os.path.exists(rpath):
        live = (read_text(rpath) or "").strip().lower()
        if live:
            return live
    return str(card_info.get("runtime_status") or "").strip().lower()


def _is_amd_apu(dev_dir):
    apu_path = os.path.join(dev_dir, "apu")
    if os.path.exists(apu_path):
        return (read_text(apu_path) or "").strip() != "0"

    # Newer amdgpu kernels (e.g. 7.x) omit `apu`; fall back to APU-specific sysfs signals.
    for lpath in glob.glob(os.path.join(dev_dir, "hwmon", "hwmon*", "in*_label")):
        if (read_text(lpath) or "").strip().lower() == "vddnb":
            return True

    pcie_dpm = os.path.join(dev_dir, "pp_dpm_pcie")
    if os.path.exists(pcie_dpm) and not os.path.exists(os.path.join(dev_dir, "pcie_bw")):
        if (read_text(pcie_dpm) or "").strip() == "":
            return True

    return False


def classify_drm_card(card_path, dev_dir):
    vendor = (read_text(os.path.join(dev_dir, "vendor")) or "").strip().lower()
    status = (read_text(os.path.join(dev_dir, "power", "runtime_status")) or "").strip().lower()
    boot_vga = read_int(os.path.join(dev_dir, "boot_vga")) == 1
    is_apu = vendor == "0x1002" and _is_amd_apu(dev_dir)
    has_lmem = (
        os.path.exists(os.path.join(dev_dir, "mem_info_local_memory_total"))
        or os.path.exists(os.path.join(dev_dir, "lmem_size"))
    )
    if vendor == "0x10de":
        kind = "nvidia"
    elif vendor == "0x1002":
        kind = "amd_igpu" if is_apu else "amd_dgpu"
    elif vendor == "0x8086":
        kind = "intel_dgpu" if has_lmem else "intel_igpu"
    else:
        kind = "other"
    return {
        "card": os.path.basename(card_path),
        "card_path": card_path,
        "dev": dev_dir,
        "pdev": os.path.basename(os.path.realpath(dev_dir)) if os.path.exists(dev_dir) else "",
        "vendor": vendor,
        "kind": kind,
        "runtime_status": status,
        "boot_vga": boot_vga,
        "is_apu": is_apu,
    }


def discover_drm_cards():
    cards = []
    seen_slots = set()
    for card_path in sorted(glob.glob("/sys/class/drm/card[0-9]*")):
        base = os.path.basename(card_path)
        if "-" in base:
            continue
        dev_dir = os.path.join(card_path, "device")
        if not os.path.isdir(dev_dir):
            continue
        real_dev = os.path.realpath(dev_dir)
        if real_dev in seen_slots:
            continue
        seen_slots.add(real_dev)
        cards.append(classify_drm_card(card_path, dev_dir))
    return cards


def parse_nvidia_csv(raw):
    if not raw:
        return None
    best = None
    for line in raw.splitlines():
        parts = [p.strip() for p in line.split(",")]
        if len(parts) < 5:
            continue
        try:
            load = max(0, min(100, round(float(parts[0]))))
        except ValueError:
            continue
        try:
            vram_used = int(float(parts[1]))
            vram_total = int(float(parts[2]))
        except ValueError:
            vram_used, vram_total = None, None
        try:
            temp = round(float(parts[3]))
        except ValueError:
            temp = None
        name = safe_text(parts[4]) or "NVIDIA GPU"
        row = {
            "gpuPct": load,
            "gpuPresent": True,
            "gpuState": "ok",
            "gpuBackendUsed": "nvidia",
            "gpuName": name,
            "gpuTempC": temp,
            "gpuVramUsedMiB": vram_used,
            "gpuVramTotalMiB": vram_total,
        }
        if best is None or row["gpuPct"] > best["gpuPct"]:
            best = row
    return best


def _read_hwmon_temp_in_dir(dev_dir):
    for tpath in sorted(glob.glob(os.path.join(dev_dir, "hwmon", "hwmon*", "temp*_input"))):
        val = read_int(tpath)
        if val is not None and 0 < val < 150000:
            return round(val / 1000.0)
    return None


def _parse_drm_bytes(num_str, unit_str):
    try:
        val = int(float(num_str))
    except (TypeError, ValueError):
        return 0
    u = (unit_str or "b").strip().lower()
    if u.startswith("g"):
        return val * 1024 * 1024 * 1024
    if u.startswith("m"):
        return val * 1024 * 1024
    if u.startswith("k"):
        return val * 1024
    return val


def read_drm_clients_raw():
    """Single /proc/<pid>/fdinfo pass for DRM engine nanoseconds and VRAM bytes per client."""
    records = []
    try:
        entries = os.listdir("/proc")
    except OSError:
        return records
    for entry in entries:
        if not entry.isdigit():
            continue
        fdir = f"/proc/{entry}/fdinfo"
        try:
            fds = os.listdir(fdir)
        except OSError:
            continue
        pid = int(entry)
        for fd in fds:
            try:
                with open(f"{fdir}/{fd}", "r", encoding="utf-8", errors="replace") as f:
                    raw = f.read(4096)
            except OSError:
                continue
            if "drm-driver:" not in raw:
                continue
            driver = ""
            pdev = ""
            cid = ""
            vram_b = 0
            engine_ns = 0
            for line in raw.splitlines():
                if line.startswith("drm-driver:"):
                    driver = line.split(":", 1)[1].strip().lower()
                elif line.startswith("drm-pdev:"):
                    pdev = line.split(":", 1)[1].strip().lower()
                elif line.startswith("drm-client-id:"):
                    cid = line.split(":", 1)[1].strip()
                elif line.startswith("drm-memory-vram:") or line.startswith("drm-total-vram:"):
                    parts = line.split(":", 1)[1].strip().split()
                    if parts:
                        b = _parse_drm_bytes(parts[0], parts[1] if len(parts) > 1 else "KiB")
                        if line.startswith("drm-memory-vram:") or vram_b == 0:
                            vram_b = max(vram_b, b) if line.startswith("drm-memory-vram:") else b
                elif line.startswith("drm-engine-"):
                    parts = line.split(":", 1)[1].strip().split()
                    if parts and parts[0].isdigit():
                        engine_ns += int(parts[0])
            if driver:
                records.append({
                    "pid": pid,
                    "driver": driver,
                    "pdev": pdev,
                    "client_id": cid or f"fd-{fd}",
                    "engine_ns": engine_ns,
                    "vram_bytes": vram_b,
                })
    return records


def aggregate_drm_engine_ns(records):
    """Deduplicate by (pdev, client_id) and sum cumulative engine nanoseconds per pdev."""
    seen = set()
    totals = {}
    for r in records:
        key = (r["pdev"], r["client_id"])
        if key in seen:
            continue
        seen.add(key)
        pdev = r["pdev"]
        totals[pdev] = totals.get(pdev, 0) + r["engine_ns"]
    return totals


def compute_drm_engine_rates(prev_totals, curr_totals, dt):
    """Return {pdev: pct (0..100)} across interval dt seconds."""
    rates = {}
    if not prev_totals or not curr_totals or dt <= 0:
        return rates
    denom = dt * 1_000_000_000.0
    for pdev, curr_ns in curr_totals.items():
        if pdev in prev_totals and curr_ns >= prev_totals[pdev]:
            pct = max(0, min(100, round(((curr_ns - prev_totals[pdev]) / denom) * 100.0)))
            rates[pdev] = pct
    return rates


def read_amd_card(card_info, fdinfo_pct=None):
    dev_dir = card_info["dev"]
    busy = read_int(os.path.join(dev_dir, "gpu_busy_percent"))
    if busy is None and fdinfo_pct is None:
        return None
    base_busy = busy if busy is not None else 0
    combined_busy = max(base_busy, fdinfo_pct) if fdinfo_pct is not None else base_busy
    vram_used = read_int(os.path.join(dev_dir, "mem_info_vram_used"))
    vram_total = read_int(os.path.join(dev_dir, "mem_info_vram_total"))
    is_igpu = card_info.get("kind") == "amd_igpu"
    label = "AMD Integrated GPU" if is_igpu else "AMD Dedicated GPU"
    return {
        "gpuPct": max(0, min(100, combined_busy)),
        "gpuPresent": True,
        "gpuState": "ok",
        "gpuBackendUsed": card_info.get("kind", "amd_dgpu"),
        "gpuName": f"{label} ({card_info.get('card', 'amdgpu')})",
        "gpuTempC": _read_hwmon_temp_in_dir(dev_dir),
        "gpuVramUsedMiB": round(vram_used / (1024 * 1024)) if vram_used is not None else None,
        "gpuVramTotalMiB": round(vram_total / (1024 * 1024)) if vram_total is not None else None,
    }


def read_intel_card(card_info, fdinfo_pct=None):
    card_path = card_info["card_path"]
    dev_dir = card_info["dev"]
    cur_freq = None
    max_freq = None
    for path in (
        os.path.join(card_path, "gt", "gt0", "rps_cur_freq_mhz"),
        os.path.join(card_path, "gt_cur_freq_mhz"),
        os.path.join(dev_dir, "tile0", "gt0", "freq0", "cur_freq"),
    ):
        val = read_int(path)
        if val is not None and val >= 0:
            cur_freq = val
            break
    for path in (
        os.path.join(card_path, "gt", "gt0", "rps_max_freq_mhz"),
        os.path.join(card_path, "gt_max_freq_mhz"),
        os.path.join(dev_dir, "tile0", "gt0", "freq0", "max_freq"),
    ):
        val = read_int(path)
        if val is not None and val > 0:
            max_freq = val
            break

    freq_ok = cur_freq is not None and max_freq is not None and max_freq > 0
    if not freq_ok and fdinfo_pct is None:
        return None
    freq_load = max(0, min(100, round((cur_freq / max_freq) * 100.0))) if freq_ok else 0
    load = max(freq_load, fdinfo_pct) if fdinfo_pct is not None else freq_load
    is_dgpu = card_info.get("kind") == "intel_dgpu"
    label = "Intel Arc GPU" if is_dgpu else "Intel Integrated GPU"
    return {
        "gpuPct": max(0, min(100, load)),
        "gpuPresent": True,
        "gpuState": "ok",
        "gpuBackendUsed": "intel",
        "gpuName": f"{label} ({card_info.get('card', 'intel')})",
        "gpuTempC": _read_hwmon_temp_in_dir(dev_dir),
        "gpuVramUsedMiB": None,
        "gpuVramTotalMiB": None,
    }


def _unavailable_gpu(backend="none", state="unavailable", name=""):
    return {
        "gpuPct": 0,
        "gpuPresent": state == "suspended",
        "gpuState": state,
        "gpuBackendUsed": backend,
        "gpuName": name,
        "gpuTempC": None,
        "gpuVramUsedMiB": None,
        "gpuVramTotalMiB": None,
    }


def _normalize_gpu_pref(name):
    s = str(name or "auto").strip().lower()
    if s in ("gpu", "gpu_auto", "auto"):
        return "auto"
    if s.startswith("gpu_"):
        s = s[4:]
    return s if s in ("nvidia", "amd_dgpu", "amd_igpu", "intel") else "auto"


def read_gpu_backends(cards, nvidia_smi_path, requested=None, fdinfo_rates=None):
    """Query one or more GPU backends independently in a single pass with shared caching."""
    nv_cards = [c for c in cards if c.get("vendor") == "0x10de" or c.get("kind") == "nvidia"]
    amd_dgpus = [c for c in cards if c.get("kind") == "amd_dgpu"]
    amd_igpus = [c for c in cards if c.get("kind") == "amd_igpu"]
    intel_cards = [c for c in cards if c.get("vendor") == "0x8086" or c.get("kind") == "intel"]

    has_active_nv = any(_card_runtime_status(c) != "suspended" for c in nv_cards)
    has_suspended_nv = bool(nv_cards) and not has_active_nv
    rates = fdinfo_rates or {}
    cache = {}

    def get_physical(kind):
        if kind in cache:
            return cache[kind]
        res = None
        if kind == "nvidia":
            if nv_cards and has_suspended_nv:
                res = _unavailable_gpu("nvidia", "suspended", "NVIDIA GPU")
            elif nvidia_smi_path:
                out = run_bounded([
                    nvidia_smi_path,
                    "--query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu,name",
                    "--format=csv,noheader,nounits",
                ])
                res = parse_nvidia_csv(out)
            if res is None:
                res = _unavailable_gpu("nvidia", "unavailable", "NVIDIA GPU")
        elif kind == "amd_dgpu":
            for c in amd_dgpus:
                res = read_amd_card(c, fdinfo_pct=rates.get(c.get("pdev", "")))
                if res is not None:
                    break
            if res is None:
                res = _unavailable_gpu("amd_dgpu", "unavailable", "AMD Dedicated GPU")
        elif kind == "amd_igpu":
            for c in amd_igpus:
                res = read_amd_card(c, fdinfo_pct=rates.get(c.get("pdev", "")))
                if res is not None:
                    break
            if res is None:
                res = _unavailable_gpu("amd_igpu", "unavailable", "AMD Integrated GPU")
        elif kind == "intel":
            for c in intel_cards:
                res = read_intel_card(c, fdinfo_pct=rates.get(c.get("pdev", "")))
                if res is not None:
                    break
            if res is None:
                res = _unavailable_gpu("intel", "unavailable", "Intel GPU")
        else:
            res = _unavailable_gpu()
        cache[kind] = res
        return res

    def resolve_auto():
        if nvidia_smi_path and (has_active_nv or not cards):
            nv = get_physical("nvidia")
            if nv.get("gpuState") == "ok":
                return nv
        for kind in ("amd_dgpu", "amd_igpu", "intel"):
            cand = get_physical(kind)
            if cand.get("gpuState") == "ok":
                return cand
        if has_suspended_nv:
            return _unavailable_gpu("nvidia", "suspended", "NVIDIA GPU")
        return _unavailable_gpu()

    reqs = list(requested) if requested else ["auto"]
    by_backend = {}
    for r in reqs:
        pref = _normalize_gpu_pref(r)
        if pref == "auto":
            by_backend["gpu"] = resolve_auto()
        else:
            by_backend[f"gpu_{pref}"] = get_physical(pref)

    primary = by_backend.get("gpu")
    if primary is None:
        first_pref = _normalize_gpu_pref(reqs[0])
        primary = by_backend.get(f"gpu_{first_pref}") or resolve_auto()
    return primary, by_backend


def read_gpu(cards, nvidia_smi_path, preferred="auto", fdinfo_rates=None):
    pref = _normalize_gpu_pref(preferred)
    key = "gpu" if pref == "auto" else f"gpu_{pref}"
    primary, by_backend = read_gpu_backends(cards, nvidia_smi_path, [key], fdinfo_rates=fdinfo_rates)
    return by_backend.get(key, primary)


def read_disk_usage(mount="/"):
    try:
        st = os.statvfs(mount)
        total = st.f_blocks * st.f_frsize
        avail = st.f_bavail * st.f_frsize
        used = max(0, total - st.f_bfree * st.f_frsize)
        pct = max(0, min(100, round((used / total) * 100.0))) if total > 0 else 0
        return {
            "diskPresent": total > 0,
            "diskPct": pct,
            "diskUsedBytes": used,
            "diskAvailBytes": avail,
            "diskTotalBytes": total,
        }
    except OSError:
        return {
            "diskPresent": False,
            "diskPct": 0,
            "diskUsedBytes": 0,
            "diskAvailBytes": 0,
            "diskTotalBytes": 0,
        }


def read_battery():
    bats = sorted(glob.glob("/sys/class/power_supply/BAT*"))
    for bat in bats:
        cap = read_int(os.path.join(bat, "capacity"))
        if cap is None:
            continue
        status = safe_text(read_text(os.path.join(bat, "status")) or "", 24) or "Unknown"
        power_uw = read_int(os.path.join(bat, "power_now"))
        power_w = round(power_uw / 1_000_000.0, 1) if power_uw is not None and power_uw > 0 else None
        return {
            "batteryPresent": True,
            "batteryPct": max(0, min(100, cap)),
            "batteryStatus": status,
            "batteryPowerW": power_w,
            "batteryName": os.path.basename(bat),
        }
    return {
        "batteryPresent": False,
        "batteryPct": 0,
        "batteryStatus": "",
        "batteryPowerW": None,
        "batteryName": "",
    }


def read_thermals():
    sensors = []
    for name_path in sorted(glob.glob("/sys/class/hwmon/hwmon*/name")):
        sensor = safe_text((read_text(name_path) or "").strip(), 24)
        hwdir = os.path.dirname(name_path)
        for tpath in sorted(glob.glob(os.path.join(hwdir, "temp*_input"))):
            val = read_int(tpath)
            if val is not None and 0 < val < 150000:
                sensors.append({"name": sensor or "hwmon", "tempC": round(val / 1000.0, 1)})
                break
    cpu_temp = read_cpu_temp()
    headline = cpu_temp if cpu_temp is not None else (round(max(s["tempC"] for s in sensors)) if sensors else None)
    return {
        "tempPresent": headline is not None,
        "tempC": headline,
        "tempPct": max(0, min(100, headline)) if headline is not None else 0,
        "tempSensors": sensors[:6],
    }


def read_fans():
    fans = []
    max_pct = 0
    for fpath in sorted(glob.glob("/sys/class/hwmon/hwmon*/fan*_input")):
        rpm = read_int(fpath)
        if rpm is None or rpm < 0:
            continue
        hwdir = os.path.dirname(fpath)
        name = safe_text((read_text(os.path.join(hwdir, "name")) or "").strip(), 20) or "fan"
        base = os.path.basename(fpath).replace("_input", "")
        label = safe_text((read_text(os.path.join(hwdir, f"{base}_label")) or "").strip(), 24) or base
        pct = min(100, round((rpm / 6000.0) * 100.0))
        fans.append({"name": name, "label": label, "rpm": rpm, "pct": pct})
        max_pct = max(max_pct, pct)
    if not fans:
        return {"fanPresent": False, "fanPct": 0, "fanRpm": 0, "fanCount": 0, "fanList": []}
    top_rpm = max(f["rpm"] for f in fans)
    return {
        "fanPresent": True,
        "fanPct": max_pct,
        "fanRpm": top_rpm,
        "fanCount": len(fans),
        "fanList": fans[:8],
    }


def probe_capabilities(cards=None, nvidia_smi_path=None):
    """Return lightweight availability map for UI hardware status badges."""
    if cards is None:
        cards = discover_drm_cards()
    if nvidia_smi_path is None:
        nvidia_smi_path = shutil.which("nvidia-smi")

    nv_cards = [c for c in cards if c.get("vendor") == "0x10de" or c.get("kind") == "nvidia"]
    amd_dgpus = [c for c in cards if c.get("kind") == "amd_dgpu"]
    amd_igpus = [c for c in cards if c.get("kind") == "amd_igpu"]
    intel_cards = [c for c in cards if c.get("vendor") == "0x8086" or c.get("kind") == "intel"]

    nv_status = "unavailable"
    if nv_cards and not nvidia_smi_path:
        nv_status = "missing_dep"
    elif nvidia_smi_path and (any(_card_runtime_status(c) != "suspended" for c in nv_cards) or not cards):
        nv_status = "ok"
    elif nv_cards:
        nv_status = "suspended"

    amd_dgpu_st = "ok" if any(read_amd_card(c) is not None for c in amd_dgpus) else "unavailable"
    amd_igpu_st = "ok" if any(read_amd_card(c) is not None for c in amd_igpus) else "unavailable"
    intel_st = "ok" if any(read_intel_card(c) is not None for c in intel_cards) else ("missing_dep" if intel_cards and not shutil.which("intel_gpu_top") else "unavailable")

    if "ok" in (nv_status, amd_dgpu_st, amd_igpu_st, intel_st):
        auto_gpu_st = "ok"
    elif nv_status == "suspended":
        auto_gpu_st = "suspended"
    elif "missing_dep" in (nv_status, intel_st):
        auto_gpu_st = "missing_dep"
    else:
        auto_gpu_st = "unavailable"

    return {
        "ram": "ok" if read_text("/proc/meminfo") else "unavailable",
        "cpu": "ok" if read_text("/proc/stat") else "unavailable",
        "swap": "ok" if read_memory_and_swap()["swapTotalBytes"] > 0 else "disabled",
        "gpu": auto_gpu_st,
        "gpu_nvidia": nv_status,
        "nvidia": nv_status,
        "gpu_amd_dgpu": amd_dgpu_st,
        "amd_dgpu": amd_dgpu_st,
        "gpu_amd_igpu": amd_igpu_st,
        "amd_igpu": amd_igpu_st,
        "gpu_intel": intel_st,
        "intel": intel_st,
        "disk": "ok" if read_disk_usage()["diskPresent"] else "unavailable",
        "battery": "ok" if read_battery()["batteryPresent"] else "unavailable",
        "temp": "ok" if read_thermals()["tempPresent"] else "unavailable",
        "fan": "ok" if read_fans()["fanPresent"] else "unavailable",
    }


def test_monitor(monitor_id, cards=None, nvidia_smi_path=None):
    """Run an explicit hardware/utility verification for one monitoring option."""
    if cards is None:
        cards = discover_drm_cards()
    if nvidia_smi_path is None:
        nvidia_smi_path = shutil.which("nvidia-smi")
    raw_id = str(monitor_id or "").strip().lower()
    mid = raw_id[4:] if raw_id.startswith("gpu_") else raw_id

    def res(ok, status, message):
        return {"id": raw_id, "ok": ok, "status": status, "message": message}

    if raw_id in ("gpu", "gpu_auto", "auto"):
        g = read_gpu(cards, nvidia_smi_path, preferred="auto")
        if g.get("gpuState") == "ok":
            return res(True, "ok", f"Auto selected {g['gpuName']} · {g['gpuPct']}%")
        if g.get("gpuState") == "suspended":
            return res(True, "suspended", "NVIDIA dGPU suspended (D3cold) and no active secondary GPU found")
        return res(False, "unsupported", "No supported GPU telemetry source detected")

    if mid == "ram":
        m = read_memory_and_swap()
        if m["ramTotalBytes"] > 0:
            used_g = round(m["ramUsedBytes"] / (1024 ** 3), 1)
            tot_g = round(m["ramTotalBytes"] / (1024 ** 3), 1)
            return res(True, "ok", f"/proc/meminfo readable · {m['ramPct']}% ({used_g}/{tot_g} GiB)")
        return res(False, "error", "Failed to read /proc/meminfo")

    if mid == "swap":
        m = read_memory_and_swap()
        if m["swapTotalBytes"] > 0:
            used_g = round(m["swapUsedBytes"] / (1024 ** 3), 1)
            tot_g = round(m["swapTotalBytes"] / (1024 ** 3), 1)
            return res(True, "ok", f"Swap active · {m['swapPct']}% ({used_g}/{tot_g} GiB)")
        return res(False, "disabled", "Swap is disabled (SwapTotal is 0 in /proc/meminfo)")

    if mid == "cpu":
        s1 = parse_proc_stat(read_text("/proc/stat"))
        time.sleep(0.12)
        s2 = parse_proc_stat(read_text("/proc/stat"))
        if s1 and s2:
            pct = compute_cpu_pct(s1, s2)
            freq = read_cpu_freq_mhz()
            temp = read_cpu_temp()
            extra = []
            if freq is not None:
                extra.append(f"{round(freq / 1000.0, 2)} GHz")
            if temp is not None:
                extra.append(f"{temp}°C")
            suffix = (" · " + " · ".join(extra)) if extra else ""
            return res(True, "ok", f"/proc/stat readable · {pct}% load{suffix}")
        return res(False, "error", "Failed to read /proc/stat")

    if mid == "nvidia":
        nv_cards = [c for c in cards if c.get("vendor") == "0x10de" or c.get("kind") == "nvidia"]
        if not nvidia_smi_path:
            if nv_cards:
                return res(False, "missing_dep", "NVIDIA GPU detected, but nvidia-smi is missing (install nvidia-utils)")
            return res(False, "unsupported", "No NVIDIA GPU detected and nvidia-smi is not installed")
        if nv_cards and all(_card_runtime_status(c) == "suspended" for c in nv_cards):
            return res(True, "suspended", "NVIDIA GPU & nvidia-smi present (currently suspended in D3cold)")
        out = run_bounded([
            nvidia_smi_path,
            "--query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu,name",
            "--format=csv,noheader,nounits",
        ])
        parsed = parse_nvidia_csv(out)
        if parsed:
            return res(True, "ok", f"{parsed['gpuName']} · {parsed['gpuPct']}% load · {parsed['gpuVramUsedMiB']}/{parsed['gpuVramTotalMiB']} MiB")
        return res(False, "error", "nvidia-smi failed or returned no GPU")

    if mid == "amd_dgpu":
        amd_dgpus = [c for c in cards if c.get("kind") == "amd_dgpu"]
        if not amd_dgpus:
            return res(False, "unsupported", "No AMD dedicated GPU detected under /sys/class/drm")
        amd_res = read_amd_card(amd_dgpus[0])
        if amd_res:
            temp = f" · {amd_res['gpuTempC']}°C" if amd_res["gpuTempC"] is not None else ""
            return res(True, "ok", f"{amd_res['gpuName']} · {amd_res['gpuPct']}% busy{temp}")
        return res(False, "error", "AMD dedicated GPU found, but gpu_busy_percent is unavailable")

    if mid == "amd_igpu":
        amd_igpus = [c for c in cards if c.get("kind") == "amd_igpu"]
        if not amd_igpus:
            return res(False, "unsupported", "No AMD integrated GPU (APU) detected under /sys/class/drm")
        amd_res = read_amd_card(amd_igpus[0])
        if amd_res:
            vram = f" · {amd_res['gpuVramUsedMiB']}/{amd_res['gpuVramTotalMiB']} MiB" if amd_res["gpuVramTotalMiB"] is not None else ""
            temp = f" · {amd_res['gpuTempC']}°C" if amd_res["gpuTempC"] is not None else ""
            return res(True, "ok", f"{amd_res['gpuName']} · {amd_res['gpuPct']}% busy{vram}{temp}")
        return res(False, "error", "AMD iGPU found, but gpu_busy_percent is unreadable")

    if mid == "intel":
        intel_cards = [c for c in cards if c.get("vendor") == "0x8086" or c.get("kind") == "intel"]
        if not intel_cards:
            return res(False, "unsupported", "No Intel GPU (0x8086) detected under /sys/class/drm")
        intel_res = read_intel_card(intel_cards[0])
        if intel_res:
            return res(True, "ok", f"{intel_res['gpuName']} · {intel_res['gpuPct']}% freq scale")
        if not shutil.which("intel_gpu_top"):
            return res(False, "missing_dep", "Intel GPU found, but sysfs freq unreadable and intel_gpu_top (intel-gpu-tools) is missing")
        return res(False, "error", "Intel GPU detected, but telemetry interface returned no data")

    if mid == "disk":
        d = read_disk_usage("/")
        if d["diskPresent"]:
            used_g = round(d["diskUsedBytes"] / (1024 ** 3), 1)
            tot_g = round(d["diskTotalBytes"] / (1024 ** 3), 1)
            return res(True, "ok", f"Root filesystem / · {d['diskPct']}% used ({used_g}/{tot_g} GiB)")
        return res(False, "error", "Unable to statvfs('/')")

    if mid == "battery":
        b = read_battery()
        if b["batteryPresent"]:
            return res(True, "ok", f"{b['batteryName']} · {b['batteryPct']}% ({b['batteryStatus']})")
        return res(False, "unsupported", "No battery detected under /sys/class/power_supply/BAT*")

    if mid == "temp":
        t = read_thermals()
        if t["tempPresent"]:
            return res(True, "ok", f"hwmon readable · {t['tempC']}°C ({len(t['tempSensors'])} sensors)")
        return res(False, "unsupported", "No readable thermal sensors under /sys/class/hwmon")

    if mid == "fan":
        f = read_fans()
        if f["fanPresent"]:
            return res(True, "ok", f"hwmon fans readable · {f['fanRpm']} RPM ({f['fanCount']} fan(s))")
        return res(False, "unsupported", "No fan sensors (fan*_input) detected under /sys/class/hwmon")

    return res(False, "error", f"Unknown monitor '{raw_id}'")
