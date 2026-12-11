#!/usr/bin/python3
"""Per-process telemetry collector for theju-bot.sysmon popup tabs.

Modes:
  --watch [SEC]   Stream CPU, GPU, Memory, Swap, and Disk process snapshots.
  --once          Emit one snapshot and exit.
"""

import argparse
import json
import os
import shutil
import sys
import time

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import sysmon

TOP_LIMIT = 15


def _read_total_jiffies():
    raw = sysmon.read_text("/proc/stat")
    if not raw:
        return None
    for line in raw.splitlines():
        if line.startswith("cpu "):
            total = 0
            for tok in line.split()[1:9]:
                try:
                    total += int(tok)
                except ValueError:
                    pass
            return total
    return None


def _read_mem_and_swap_totals():
    info = sysmon.parse_meminfo(sysmon.read_text("/proc/meminfo"))
    mem_total = max(0, info.get("MemTotal", 0) * 1024)
    swap_total = max(0, info.get("SwapTotal", 0) * 1024)
    return mem_total, swap_total


def _proc_comm(pid):
    raw = sysmon.read_text(f"/proc/{pid}/comm")
    if raw:
        name = sysmon.safe_text(raw.strip(), 36)
        if name:
            return name
    return None


def parse_proc_status_mem(raw):
    """Extract (rssBytes, swapBytes) from /proc/<pid>/status."""
    rss_bytes = 0
    swap_bytes = 0
    if not raw:
        return rss_bytes, swap_bytes
    for line in raw.splitlines():
        if line.startswith("VmRSS:"):
            parts = line.split(":", 1)[1].strip().split()
            if parts:
                try:
                    rss_bytes = max(0, int(parts[0]) * 1024)
                except ValueError:
                    pass
        elif line.startswith("VmSwap:"):
            parts = line.split(":", 1)[1].strip().split()
            if parts:
                try:
                    swap_bytes = max(0, int(parts[0]) * 1024)
                except ValueError:
                    pass
    return rss_bytes, swap_bytes


def _scan_proc_snapshot():
    """Single /proc pass returning pid -> {name, cpuTicks, memBytes, swapBytes, ioRead, ioWrite}."""
    procs = {}
    io_denied = False
    try:
        entries = os.listdir("/proc")
    except OSError:
        return procs, io_denied

    for entry in entries:
        if not entry.isdigit():
            continue
        pid = int(entry)
        base = f"/proc/{entry}"

        stat_raw = sysmon.read_text(f"{base}/stat")
        if not stat_raw:
            continue
        lp = stat_raw.find("(")
        rp = stat_raw.rfind(")")
        if lp == -1 or rp <= lp:
            continue
        name = sysmon.safe_text(stat_raw[lp + 1:rp], 36) or str(pid)
        rest = stat_raw[rp + 2:].split()
        if len(rest) < 18:
            continue
        try:
            utime = int(rest[11])
            stime = int(rest[12])
            threads = max(1, int(rest[17]))
        except ValueError:
            continue

        mem_bytes, swap_bytes = parse_proc_status_mem(sysmon.read_text(f"{base}/status"))

        io_read = None
        io_write = None
        try:
            with open(f"{base}/io", "r", encoding="utf-8", errors="replace") as f:
                io_raw = f.read(4096)
            for line in io_raw.splitlines():
                if line.startswith("read_bytes:"):
                    io_read = int(line.split(":", 1)[1].strip())
                elif line.startswith("write_bytes:"):
                    io_write = int(line.split(":", 1)[1].strip())
        except PermissionError:
            io_denied = True
        except (OSError, ValueError):
            pass

        procs[pid] = {
            "name": name,
            "cpuTicks": utime + stime,
            "threads": threads,
            "memBytes": mem_bytes,
            "swapBytes": swap_bytes,
            "ioRead": io_read,
            "ioWrite": io_write,
        }

    return procs, io_denied


def _safe_int(text):
    try:
        return int(float(text))
    except (TypeError, ValueError):
        return None


def parse_nvidia_pmon(raw, comm_lookup=None):
    """Parse `nvidia-smi pmon -c 1 -s um` output into per-PID rows."""
    rows = {}
    if not raw:
        return rows
    for line in raw.splitlines():
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        parts = s.split()
        if len(parts) < 12:
            continue
        try:
            pid = int(parts[1])
        except ValueError:
            continue
        if pid <= 0:
            continue
        sm = None if parts[3] == "-" else _safe_int(parts[3])
        fb = None if parts[9] == "-" else _safe_int(parts[9])
        cmd = sysmon.safe_text(" ".join(parts[11:]), 36)
        if comm_lookup is not None:
            cmd = comm_lookup(pid) or cmd
        name = cmd or f"pid {pid}"
        prev = rows.get(pid)
        if prev is None:
            rows[pid] = {"pid": pid, "name": name, "gpuPct": sm, "gpuMemMiB": fb}
        else:
            if sm is not None:
                prev["gpuPct"] = max(prev["gpuPct"] or 0, sm)
            if fb is not None:
                prev["gpuMemMiB"] = (prev["gpuMemMiB"] or 0) + fb
    return rows


def parse_nvidia_compute_apps(raw, rows, comm_lookup=None):
    """Merge `nvidia-smi --query-compute-apps=pid,process_name,used_memory` rows."""
    if not raw:
        return rows
    for line in raw.splitlines():
        parts = [p.strip() for p in line.split(",")]
        if len(parts) < 3:
            continue
        try:
            pid = int(parts[0])
        except ValueError:
            continue
        if pid <= 0:
            continue
        mem_mib = _safe_int(parts[2])
        raw_name = os.path.basename(parts[1]) if parts[1] else ""
        name = (comm_lookup(pid) if comm_lookup else None) or sysmon.safe_text(raw_name, 36) or f"pid {pid}"
        if pid not in rows:
            rows[pid] = {"pid": pid, "name": name, "gpuPct": None, "gpuMemMiB": mem_mib}
        elif rows[pid]["gpuMemMiB"] is None and mem_mib is not None:
            rows[pid]["gpuMemMiB"] = mem_mib
    return rows


def _read_amd_fdinfo_procs():
    """Scan /proc/<pid>/fdinfo for DRM VRAM usage on AMD GPUs."""
    rows = {}
    try:
        entries = os.listdir("/proc")
    except OSError:
        return []
    for entry in entries:
        if not entry.isdigit():
            continue
        fd_dir = f"/proc/{entry}/fdinfo"
        try:
            fds = os.listdir(fd_dir)
        except OSError:
            continue
        seen_clients = set()
        vram_bytes = 0
        for fd in fds[:64]:
            txt = sysmon.read_text(f"{fd_dir}/{fd}")
            if not txt or "drm-memory-vram:" not in txt:
                continue
            cid = None
            mem_val = 0
            for line in txt.splitlines():
                if line.startswith("drm-client-id:"):
                    cid = line.split(":", 1)[1].strip()
                elif line.startswith("drm-memory-vram:"):
                    parts = line.split(":", 1)[1].strip().split()
                    if parts:
                        num = _safe_int(parts[0]) or 0
                        unit = parts[1].lower() if len(parts) > 1 else "b"
                        if unit.startswith("k"):
                            mem_val = num * 1024
                        elif unit.startswith("m"):
                            mem_val = num * 1024 * 1024
                        else:
                            mem_val = num
            if cid and cid in seen_clients:
                continue
            if cid:
                seen_clients.add(cid)
            vram_bytes += mem_val
        if vram_bytes > 0:
            pid = int(entry)
            rows[pid] = {
                "pid": pid,
                "name": _proc_comm(pid) or entry,
                "gpuPct": None,
                "gpuMemMiB": round(vram_bytes / (1024 * 1024)),
            }
    return sorted(rows.values(), key=lambda r: -(r["gpuMemMiB"] or 0))[:TOP_LIMIT]


def _read_gpu_procs(cards, nvidia_smi_path):
    has_active_nv = any(c["vendor"] == "0x10de" and c["runtime_status"] != "suspended" for c in cards)
    has_suspended_nv = any(c["vendor"] == "0x10de" and c["runtime_status"] == "suspended" for c in cards)

    if nvidia_smi_path and (has_active_nv or not cards):
        pmon_out = sysmon.run_bounded([nvidia_smi_path, "pmon", "-c", "1", "-s", "um"])
        apps_out = sysmon.run_bounded([
            nvidia_smi_path,
            "--query-compute-apps=pid,process_name,used_memory",
            "--format=csv,noheader,nounits",
        ])
        rows = parse_nvidia_pmon(pmon_out, comm_lookup=_proc_comm)
        parse_nvidia_compute_apps(apps_out, rows, comm_lookup=_proc_comm)
        ordered = sorted(
            rows.values(),
            key=lambda r: (-(r["gpuPct"] or 0), -(r["gpuMemMiB"] or 0), r["pid"]),
        )[:TOP_LIMIT]
        return "ok", ordered

    for c in cards:
        if c["vendor"] == "0x1002":
            return "ok", _read_amd_fdinfo_procs()

    if has_suspended_nv:
        return "suspended", []

    return "unavailable", []


def build_snapshot(prev_procs, prev_jiffies, prev_time, cards, nvidia_smi_path):
    now = time.monotonic()
    dt = max(0.05, now - prev_time)
    curr_jiffies = _read_total_jiffies()
    curr_procs, io_denied = _scan_proc_snapshot()
    total_mem, total_swap = _read_mem_and_swap_totals()

    dj = (curr_jiffies - prev_jiffies) if (curr_jiffies is not None and prev_jiffies is not None) else 0

    cpu_rows = []
    mem_rows = []
    swap_rows = []
    disk_rows = []

    for pid, p in curr_procs.items():
        prev = prev_procs.get(pid)
        if prev is not None and dj > 0:
            d_ticks = max(0, p["cpuTicks"] - prev["cpuTicks"])
            cpu_pct = min(100.0, round((d_ticks / dj) * 100.0, 1))
            if cpu_pct > 0.0:
                cpu_rows.append({"pid": pid, "name": p["name"], "cpuPct": cpu_pct, "threads": p["threads"]})

        if p["memBytes"] > 0:
            mem_pct = round((p["memBytes"] / total_mem) * 100.0, 1) if total_mem > 0 else 0.0
            mem_rows.append({
                "pid": pid,
                "name": p["name"],
                "memBytes": p["memBytes"],
                "memPct": mem_pct,
                "threads": p["threads"],
            })

        if p["swapBytes"] > 0:
            swap_pct = round((p["swapBytes"] / total_swap) * 100.0, 1) if total_swap > 0 else 0.0
            swap_rows.append({
                "pid": pid,
                "name": p["name"],
                "swapBytes": p["swapBytes"],
                "swapPct": swap_pct,
                "threads": p["threads"],
            })

        if prev is not None and p["ioRead"] is not None and prev["ioRead"] is not None:
            r_bps = max(0, round((p["ioRead"] - prev["ioRead"]) / dt))
            w_bps = max(0, round((p["ioWrite"] - prev["ioWrite"]) / dt))
            if r_bps + w_bps > 0:
                disk_rows.append({
                    "pid": pid,
                    "name": p["name"],
                    "readBps": r_bps,
                    "writeBps": w_bps,
                    "threads": p["threads"],
                })

    cpu_rows.sort(key=lambda r: (-r["cpuPct"], r["pid"]))
    mem_rows.sort(key=lambda r: (-r["memBytes"], r["pid"]))
    swap_rows.sort(key=lambda r: (-r["swapBytes"], r["pid"]))
    disk_rows.sort(key=lambda r: (-(r["readBps"] + r["writeBps"]), r["pid"]))

    gpu_state, gpu_rows = _read_gpu_procs(cards, nvidia_smi_path)
    for gr in gpu_rows:
        pinfo = curr_procs.get(gr["pid"])
        gr["threads"] = pinfo["threads"] if pinfo else 1

    payload = {
        "totalProcs": len(curr_procs),
        "cpu": cpu_rows[:TOP_LIMIT],
        "memory": mem_rows[:TOP_LIMIT],
        "swap": swap_rows[:TOP_LIMIT],
        "disk": disk_rows[:TOP_LIMIT],
        "diskLimited": io_denied,
        "gpuState": gpu_state,
        "gpu": gpu_rows[:TOP_LIMIT],
    }
    return payload, curr_procs, curr_jiffies, now


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--once", action="store_true")
    parser.add_argument("--watch", type=float, default=1.5)
    args = parser.parse_args()

    cards = sysmon.discover_drm_cards()
    nvidia_smi_path = shutil.which("nvidia-smi")

    prev_jiffies = _read_total_jiffies()
    prev_procs, _ = _scan_proc_snapshot()
    prev_time = time.monotonic()
    time.sleep(0.25)

    payload, prev_procs, prev_jiffies, prev_time = build_snapshot(
        prev_procs, prev_jiffies, prev_time, cards, nvidia_smi_path
    )
    sys.stdout.write(json.dumps(payload, separators=(",", ":")) + "\n")
    sys.stdout.flush()

    if args.once:
        return

    interval = max(0.5, min(15.0, args.watch))
    while True:
        time.sleep(interval)
        payload, prev_procs, prev_jiffies, prev_time = build_snapshot(
            prev_procs, prev_jiffies, prev_time, cards, nvidia_smi_path
        )
        sys.stdout.write(json.dumps(payload, separators=(",", ":")) + "\n")
        sys.stdout.flush()


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        pass
