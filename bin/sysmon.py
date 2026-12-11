#!/usr/bin/python3
"""Lightweight system telemetry reader for theju-bot.sysmon.

Reads RAM, CPU, GPU, and Swap usage using Linux procfs/sysfs and nvidia-smi
(without waking runtime-suspended NVIDIA dGPUs).
"""

import argparse
import glob
import json
import os
import re
import select
import shutil
import subprocess
import sys
import time

MAX_FILE_BYTES = 65536
MAX_CMD_BYTES = 65536
CMD_TIMEOUT = 2.0
_SAFE_TEXT_RE = re.compile(r"[^A-Za-z0-9 ._+@:/()-]")


def safe_text(value, limit=48):
    cleaned = _SAFE_TEXT_RE.sub("", str(value or "")).strip()[:limit]
    return cleaned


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
            idle = nums[3] + nums[4]  # idle + iowait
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
    return None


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
        vendor = (read_text(os.path.join(dev_dir, "vendor")) or "").strip().lower()
        status = (read_text(os.path.join(dev_dir, "power", "runtime_status")) or "").strip().lower()
        cards.append({"dev": dev_dir, "vendor": vendor, "runtime_status": status})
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
            "gpuName": name,
            "gpuTempC": temp,
            "gpuVramUsedMiB": vram_used,
            "gpuVramTotalMiB": vram_total,
        }
        if best is None or row["gpuPct"] > best["gpuPct"]:
            best = row
    return best


def read_amd_gpu(dev_dir):
    busy = read_int(os.path.join(dev_dir, "gpu_busy_percent"))
    if busy is None:
        return None
    vram_used = read_int(os.path.join(dev_dir, "mem_info_vram_used"))
    vram_total = read_int(os.path.join(dev_dir, "mem_info_vram_total"))
    temp = None
    for tpath in sorted(glob.glob(os.path.join(dev_dir, "hwmon", "hwmon*", "temp1_input"))):
        val = read_int(tpath)
        if val is not None and 0 < val < 150000:
            temp = round(val / 1000.0)
            break
    return {
        "gpuPct": max(0, min(100, busy)),
        "gpuPresent": True,
        "gpuState": "ok",
        "gpuName": "AMD GPU",
        "gpuTempC": temp,
        "gpuVramUsedMiB": round(vram_used / (1024 * 1024)) if vram_used is not None else None,
        "gpuVramTotalMiB": round(vram_total / (1024 * 1024)) if vram_total is not None else None,
    }


def read_gpu(cards, nvidia_smi_path):
    has_active_nv = any(c["vendor"] == "0x10de" and c["runtime_status"] != "suspended" for c in cards)
    has_suspended_nv = any(c["vendor"] == "0x10de" and c["runtime_status"] == "suspended" for c in cards)

    if nvidia_smi_path and (has_active_nv or not cards):
        out = run_bounded([
            nvidia_smi_path,
            "--query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu,name",
            "--format=csv,noheader,nounits",
        ])
        nv = parse_nvidia_csv(out)
        if nv is not None:
            return nv

    for c in cards:
        if c["vendor"] == "0x1002":
            amd = read_amd_gpu(c["dev"])
            if amd is not None:
                return amd

    if has_suspended_nv:
        return {
            "gpuPct": 0,
            "gpuPresent": True,
            "gpuState": "suspended",
            "gpuName": "NVIDIA GPU",
            "gpuTempC": None,
            "gpuVramUsedMiB": None,
            "gpuVramTotalMiB": None,
        }

    return {
        "gpuPct": 0,
        "gpuPresent": False,
        "gpuState": "unavailable",
        "gpuName": "",
        "gpuTempC": None,
        "gpuVramUsedMiB": None,
        "gpuVramTotalMiB": None,
    }


def sample(prev_stat, cards, nvidia_smi_path):
    curr_stat = parse_proc_stat(read_text("/proc/stat"))
    cpu_pct = compute_cpu_pct(prev_stat, curr_stat)
    mem = read_memory_and_swap()
    gpu = read_gpu(cards, nvidia_smi_path)
    payload = {
        "cpuPct": cpu_pct,
        "cpuTempC": read_cpu_temp(),
        "cpuFreqMhz": read_cpu_freq_mhz(),
    }
    payload.update(mem)
    payload.update(gpu)
    return payload, curr_stat


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--once", action="store_true")
    parser.add_argument("--watch", type=float, default=2.0)
    args = parser.parse_args()

    cards = discover_drm_cards()
    nvidia_smi_path = shutil.which("nvidia-smi")

    prev_stat = parse_proc_stat(read_text("/proc/stat"))
    time.sleep(0.15)
    payload, prev_stat = sample(prev_stat, cards, nvidia_smi_path)
    sys.stdout.write(json.dumps(payload, separators=(",", ":")) + "\n")
    sys.stdout.flush()

    if args.once:
        return

    interval = max(0.5, min(30.0, args.watch))
    while True:
        time.sleep(interval)
        payload, prev_stat = sample(prev_stat, cards, nvidia_smi_path)
        sys.stdout.write(json.dumps(payload, separators=(",", ":")) + "\n")
        sys.stdout.flush()


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        pass
