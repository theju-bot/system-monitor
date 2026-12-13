#!/usr/bin/python3
"""Lightweight system telemetry reader for theju-bot.sysmon.

Reads RAM, CPU, GPU, Swap, and optional hardware monitors (disk, battery,
thermals, fans) using Linux procfs/sysfs and GPU tools.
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

import hw_monitors
from hw_monitors import (
    compute_cpu_pct,
    discover_drm_cards,
    parse_meminfo,
    parse_nvidia_csv,
    parse_proc_stat,
    read_cpu_freq_mhz,
    read_cpu_temp,
    read_gpu,
    read_int,
    read_memory_and_swap,
    read_text,
    run_bounded,
    safe_text,
)


def sample(
    prev_stat,
    cards,
    nvidia_smi_path,
    gpu_backend="auto",
    extras=None,
    prev_drm=None,
    dt=None,
):
    curr_stat = parse_proc_stat(read_text("/proc/stat"))
    cpu_pct = compute_cpu_pct(prev_stat, curr_stat)
    mem = read_memory_and_swap()

    raw_gpu_arg = str(gpu_backend or "auto").strip().lower()
    if raw_gpu_arg == "none":
        req_gpus = []
        needs_drm = False
        curr_drm = None
        primary_gpu = hw_monitors._unavailable_gpu()
        gpus_map = {}
    else:
        req_gpus = [g.strip() for g in raw_gpu_arg.split(",") if g.strip()] or ["auto"]
        needs_drm = any(hw_monitors._normalize_gpu_pref(g) in ("auto", "amd_dgpu", "amd_igpu", "intel") for g in req_gpus)
        curr_drm = hw_monitors.aggregate_drm_engine_ns(hw_monitors.read_drm_clients_raw()) if needs_drm else None
        fdinfo_rates = hw_monitors.compute_drm_engine_rates(prev_drm, curr_drm, dt or 0.0) if needs_drm else None
        primary_gpu, gpus_map = hw_monitors.read_gpu_backends(
            cards, nvidia_smi_path, requested=req_gpus, fdinfo_rates=fdinfo_rates
        )

    payload = {
        "cpuPct": cpu_pct,
        "cpuTempC": read_cpu_temp(),
        "cpuFreqMhz": read_cpu_freq_mhz(),
    }
    payload.update(mem)
    payload.update(primary_gpu)
    payload["gpus"] = gpus_map

    extra_set = set(extras or ())
    if "disk" in extra_set:
        payload.update(hw_monitors.read_disk_usage("/"))
    if "battery" in extra_set:
        payload.update(hw_monitors.read_battery())
    if "temp" in extra_set:
        payload.update(hw_monitors.read_thermals())
    if "fan" in extra_set:
        payload.update(hw_monitors.read_fans())

    if prev_drm is not None or dt is not None:
        return payload, curr_stat, curr_drm
    return payload, curr_stat


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--once", action="store_true")
    parser.add_argument("--watch", type=float, default=2.0)
    parser.add_argument("--gpu", default="auto")
    parser.add_argument("--extras", default="")
    parser.add_argument("--probe", action="store_true")
    parser.add_argument("--test", default="")
    args = parser.parse_args()

    cards = discover_drm_cards()
    nvidia_smi_path = shutil.which("nvidia-smi")

    if args.probe:
        sys.stdout.write(json.dumps(hw_monitors.probe_capabilities(cards, nvidia_smi_path), separators=(",", ":")) + "\n")
        return

    if args.test:
        sys.stdout.write(json.dumps(hw_monitors.test_monitor(args.test, cards, nvidia_smi_path), separators=(",", ":")) + "\n")
        return

    extras = [e.strip() for e in args.extras.split(",") if e.strip()]
    raw_gpu_arg = str(args.gpu or "auto").strip().lower()
    req_gpus = [] if raw_gpu_arg == "none" else [g.strip() for g in raw_gpu_arg.split(",") if g.strip()]
    needs_drm = any(hw_monitors._normalize_gpu_pref(g) in ("auto", "amd_dgpu", "amd_igpu", "intel") for g in req_gpus)

    prev_stat = parse_proc_stat(read_text("/proc/stat"))
    prev_drm = hw_monitors.aggregate_drm_engine_ns(hw_monitors.read_drm_clients_raw()) if needs_drm else {}
    t0 = time.monotonic()
    time.sleep(0.15)
    t1 = time.monotonic()
    payload, prev_stat, prev_drm = sample(
        prev_stat,
        cards,
        nvidia_smi_path,
        gpu_backend=args.gpu,
        extras=extras,
        prev_drm=prev_drm,
        dt=max(0.05, t1 - t0),
    )
    t_prev = t1
    sys.stdout.write(json.dumps(payload, separators=(",", ":")) + "\n")
    sys.stdout.flush()

    if args.once:
        return

    interval = max(0.5, min(30.0, args.watch))
    while True:
        time.sleep(interval)
        t_now = time.monotonic()
        payload, prev_stat, prev_drm = sample(
            prev_stat,
            cards,
            nvidia_smi_path,
            gpu_backend=args.gpu,
            extras=extras,
            prev_drm=prev_drm,
            dt=max(0.05, t_now - t_prev),
        )
        t_prev = t_now
        sys.stdout.write(json.dumps(payload, separators=(",", ":")) + "\n")
        sys.stdout.flush()


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        pass
