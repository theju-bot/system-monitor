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


def _drm_procs_for_pdevs(drm_records, prev_drm_map, dt, target_pdevs=None, pid_names=None):
    """Aggregate DRM VRAM and GPU engine utilization per PID using shared fdinfo records."""
    seen = set()
    by_pid = {}
    curr_drm_map = {}
    denom = max(0.05, dt) * 1_000_000_000.0
    pdevs = set(target_pdevs) if target_pdevs else None

    for r in drm_records:
        pdev = r["pdev"]
        if pdevs is not None and pdev and pdev not in pdevs:
            continue
        key = (r["pid"], pdev, r["client_id"])
        if key in seen:
            continue
        seen.add(key)
        curr_drm_map[key] = r["engine_ns"]

        pid = r["pid"]
        cur = by_pid.get(pid)
        if cur is None:
            name = (pid_names.get(pid) if pid_names else None) or _proc_comm(pid) or str(pid)
            cur = {"pid": pid, "name": name, "vram_bytes": 0, "delta_ns": 0, "has_rate": False}
            by_pid[pid] = cur
        cur["vram_bytes"] += r["vram_bytes"]
        if prev_drm_map and key in prev_drm_map and r["engine_ns"] >= prev_drm_map[key]:
            cur["delta_ns"] += (r["engine_ns"] - prev_drm_map[key])
            cur["has_rate"] = True

    out = []
    for pid, info in by_pid.items():
        vram_mib = round(info["vram_bytes"] / (1024 * 1024)) if info["vram_bytes"] > 0 else 0
        gpu_pct = None
        if info["has_rate"]:
            gpu_pct = min(100.0, round((info["delta_ns"] / denom) * 100.0, 1))
        if vram_mib > 0 or (gpu_pct is not None and gpu_pct > 0):
            out.append({
                "pid": pid,
                "name": info["name"],
                "gpuPct": gpu_pct,
                "gpuMemMiB": vram_mib,
            })
    out.sort(key=lambda r: (-(r["gpuPct"] or 0.0), -(r["gpuMemMiB"] or 0), r["pid"]))
    return out[:TOP_LIMIT], curr_drm_map


def _read_gpu_procs(cards, nvidia_smi_path, requested=None, drm_records=None, prev_drm_map=None, dt=1.5, pid_names=None):
    hw = sysmon.hw_monitors
    nv_cards = [c for c in cards if c.get("vendor") == "0x10de" or c.get("kind") == "nvidia"]
    amd_dgpus = [c for c in cards if c.get("kind") == "amd_dgpu"]
    amd_igpus = [c for c in cards if c.get("kind") == "amd_igpu"]
    intel_cards = [c for c in cards if c.get("vendor") == "0x8086" or c.get("kind") == "intel"]

    has_active_nv = any(hw._card_runtime_status(c) != "suspended" for c in nv_cards)
    has_suspended_nv = bool(nv_cards) and not has_active_nv
    nv_cache = None
    next_drm_map = {}

    def query_nvidia():
        nonlocal nv_cache
        if nv_cache is not None:
            return nv_cache
        if not nvidia_smi_path:
            nv_cache = ("unavailable", [])
        elif nv_cards and has_suspended_nv:
            nv_cache = ("suspended", [])
        else:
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
            nv_cache = ("ok", ordered)
        return nv_cache

    def query_drm_subset(subset):
        if not subset:
            return "unavailable", []
        pdevs = {c.get("pdev", "").lower() for c in subset if c.get("pdev")}
        rows, cmap = _drm_procs_for_pdevs(
            drm_records or [], prev_drm_map or {}, dt, target_pdevs=pdevs or None, pid_names=pid_names
        )
        next_drm_map.update(cmap)
        return "ok", rows

    def resolve_pref(pref):
        if pref == "nvidia":
            return query_nvidia()
        if pref == "amd_dgpu":
            return query_drm_subset(amd_dgpus)
        if pref == "amd_igpu":
            return query_drm_subset(amd_igpus)
        if pref == "intel":
            return query_drm_subset(intel_cards)
        # auto
        if nvidia_smi_path and (has_active_nv or not cards):
            st, rows = query_nvidia()
            if st == "ok":
                return st, rows
        if amd_dgpus:
            return query_drm_subset(amd_dgpus)
        if amd_igpus:
            return query_drm_subset(amd_igpus)
        if intel_cards:
            return query_drm_subset(intel_cards)
        if has_suspended_nv:
            return "suspended", []
        return "unavailable", []

    reqs = list(requested) if requested else ["auto"]
    by_id = {}
    for req in reqs:
        pref = hw._normalize_gpu_pref(req)
        key = "gpu" if pref == "auto" else f"gpu_{pref}"
        by_id[key] = resolve_pref(pref)

    primary_key = "gpu" if "gpu" in by_id else next(iter(by_id))
    primary_state, primary_rows = by_id[primary_key]
    return primary_state, primary_rows, by_id, next_drm_map


def build_snapshot(
    prev_procs,
    prev_jiffies,
    prev_time,
    cards,
    nvidia_smi_path,
    gpu_backend="auto",
    prev_drm_map=None,
):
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
    pid_names = {}

    for pid, p in curr_procs.items():
        pid_names[pid] = p["name"]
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

    raw_gpu_arg = str(gpu_backend or "auto").strip().lower()
    if raw_gpu_arg == "none":
        gpu_state, gpu_rows, gpu_by_id, curr_drm_map = "unavailable", [], {}, {}
    else:
        req_gpus = [g.strip() for g in raw_gpu_arg.split(",") if g.strip()] or ["auto"]
        needs_drm = any(sysmon.hw_monitors._normalize_gpu_pref(g) in ("auto", "amd_dgpu", "amd_igpu", "intel") for g in req_gpus)
        drm_records = sysmon.hw_monitors.read_drm_clients_raw() if needs_drm else []

        gpu_state, gpu_rows, gpu_by_id, curr_drm_map = _read_gpu_procs(
            cards,
            nvidia_smi_path,
            requested=req_gpus,
            drm_records=drm_records,
            prev_drm_map=prev_drm_map,
            dt=dt,
            pid_names=pid_names,
        )
    formatted_gpu_by_id = {}
    for gid, (gst, grows) in gpu_by_id.items():
        for gr in grows:
            pinfo = curr_procs.get(gr["pid"])
            gr["threads"] = pinfo["threads"] if pinfo else 1
        formatted_gpu_by_id[gid] = {"state": gst, "rows": grows[:TOP_LIMIT]}

    payload = {
        "totalProcs": len(curr_procs),
        "cpu": cpu_rows[:TOP_LIMIT],
        "memory": mem_rows[:TOP_LIMIT],
        "swap": swap_rows[:TOP_LIMIT],
        "disk": disk_rows[:TOP_LIMIT],
        "diskLimited": io_denied,
        "gpuState": gpu_state,
        "gpu": gpu_rows[:TOP_LIMIT],
        "gpuById": formatted_gpu_by_id,
    }
    if prev_drm_map is not None:
        return payload, curr_procs, curr_jiffies, now, curr_drm_map
    return payload, curr_procs, curr_jiffies, now


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--once", action="store_true")
    parser.add_argument("--watch", type=float, default=1.5)
    parser.add_argument("--gpu", default="auto")
    args = parser.parse_args()

    cards = sysmon.discover_drm_cards()
    nvidia_smi_path = shutil.which("nvidia-smi")

    raw_gpu_arg = str(args.gpu or "auto").strip().lower()
    req_gpus = [] if raw_gpu_arg == "none" else ([g.strip() for g in raw_gpu_arg.split(",") if g.strip()] or ["auto"])
    needs_drm = any(sysmon.hw_monitors._normalize_gpu_pref(g) in ("auto", "amd_dgpu", "amd_igpu", "intel") for g in req_gpus)

    prev_jiffies = _read_total_jiffies()
    prev_procs, _ = _scan_proc_snapshot()
    prev_drm_map = {}
    if needs_drm:
        for r in sysmon.hw_monitors.read_drm_clients_raw():
            prev_drm_map[(r["pid"], r["pdev"], r["client_id"])] = r["engine_ns"]
    prev_time = time.monotonic()
    time.sleep(0.25)

    payload, prev_procs, prev_jiffies, prev_time, prev_drm_map = build_snapshot(
        prev_procs, prev_jiffies, prev_time, cards, nvidia_smi_path, gpu_backend=args.gpu, prev_drm_map=prev_drm_map
    )
    sys.stdout.write(json.dumps(payload, separators=(",", ":")) + "\n")
    sys.stdout.flush()

    if args.once:
        return

    interval = max(0.5, min(15.0, args.watch))
    while True:
        time.sleep(interval)
        payload, prev_procs, prev_jiffies, prev_time, prev_drm_map = build_snapshot(
            prev_procs, prev_jiffies, prev_time, cards, nvidia_smi_path, gpu_backend=args.gpu, prev_drm_map=prev_drm_map
        )
        sys.stdout.write(json.dumps(payload, separators=(",", ":")) + "\n")
        sys.stdout.flush()


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        pass
