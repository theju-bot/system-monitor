#!/usr/bin/python3
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "bin"))
import proclist
import sysmon


class SysmonTests(unittest.TestCase):
    def test_cpu_delta(self):
        prev = sysmon.parse_proc_stat("cpu  100 0 50 800 50 0 0 0 0 0\n")
        curr = sysmon.parse_proc_stat("cpu  140 0 70 840 50 0 0 0 0 0\n")
        self.assertEqual(sysmon.compute_cpu_pct(prev, curr), 60)

    def test_meminfo_ram_and_swap(self):
        sample = "\n".join([
            "MemTotal:       16000000 kB",
            "MemAvailable:    6400000 kB",
            "SwapTotal:       8000000 kB",
            "SwapFree:        5600000 kB",
        ])
        info = sysmon.parse_meminfo(sample)
        mem_used = info["MemTotal"] - info["MemAvailable"]
        swap_used = info["SwapTotal"] - info["SwapFree"]
        self.assertEqual(round(mem_used / info["MemTotal"] * 100), 60)
        self.assertEqual(round(swap_used / info["SwapTotal"] * 100), 30)

    def test_nvidia_parse_sanitizes_markup(self):
        raw = "59, 1024, 6144, 48, NVIDIA <img src=x> RTX 4050\n"
        parsed = sysmon.parse_nvidia_csv(raw)
        self.assertEqual(parsed["gpuPct"], 59)
        self.assertNotIn("<", parsed["gpuName"])
        self.assertNotIn(">", parsed["gpuName"])

    def test_suspended_dgpu_skips_nvidia_smi(self):
        cards = [{"dev": "/nonexistent", "vendor": "0x10de", "runtime_status": "suspended"}]
        gpu = sysmon.read_gpu(cards, "/bin/false")
        self.assertEqual(gpu["gpuState"], "suspended")
        self.assertEqual(gpu["gpuPct"], 0)

    def test_parse_nvidia_pmon_and_compute_apps(self):
        pmon = "\n".join([
            "# gpu pid type sm mem enc dec jpg ofa fb ccpm command",
            "    0  17780 C+G 36 7 - 0 - - 194 0 mpv",
            "    0  2222  G   -  - - - - - 42  0 Xwayland",
        ])
        rows = proclist.parse_nvidia_pmon(pmon)
        self.assertEqual(rows[17780]["gpuPct"], 36)
        self.assertEqual(rows[17780]["gpuMemMiB"], 194)
        self.assertIsNone(rows[2222]["gpuPct"])
        self.assertEqual(rows[2222]["gpuMemMiB"], 42)
        proclist.parse_nvidia_compute_apps("9999, /usr/bin/python3, 512\n", rows)
        self.assertEqual(rows[9999]["name"], "python3")
        self.assertEqual(rows[9999]["gpuMemMiB"], 512)
        self.assertIsNone(rows[9999]["gpuPct"])

    def test_parse_proc_status_mem(self):
        status = "\n".join([
            "Name:\tfirefox",
            "VmRSS:\t  512000 kB",
            "VmSwap:\t   16384 kB",
        ])
        rss, swap = proclist.parse_proc_status_mem(status)
        self.assertEqual(rss, 512000 * 1024)
        self.assertEqual(swap, 16384 * 1024)

    def test_live_snapshot_shapes(self):
        import time
        prev_stat = sysmon.parse_proc_stat(sysmon.read_text("/proc/stat"))
        prev_j = proclist._read_total_jiffies()
        prev_p, _ = proclist._scan_proc_snapshot()
        t0 = time.monotonic()
        time.sleep(0.06)
        s_payload, _ = sysmon.sample(prev_stat, [], None)
        for key in ("cpuPct", "ramPct", "ramUsedBytes", "ramTotalBytes", "swapPct", "gpuPct", "gpuState"):
            self.assertIn(key, s_payload)
        self.assertGreater(s_payload["ramTotalBytes"], 0)

        p_payload, _, _, _ = proclist.build_snapshot(prev_p, prev_j, t0, [], None)
        for key in ("totalProcs", "cpu", "memory", "swap", "disk", "gpu", "gpuState"):
            self.assertIn(key, p_payload)
        self.assertGreater(p_payload["totalProcs"], 0)
        self.assertGreater(len(p_payload["memory"]), 0)
        self.assertIn("threads", p_payload["memory"][0])

    def test_amd_and_intel_sysfs_classification_and_reads(self):
        import tempfile
        hw = sysmon.hw_monitors
        with tempfile.TemporaryDirectory() as tmp:
            # Mock AMD iGPU (apu == 1)
            amd_igpu_dev = os.path.join(tmp, "card2", "device")
            os.makedirs(os.path.join(amd_igpu_dev, "hwmon", "hwmon1"), exist_ok=True)
            for fname, val in [
                ("vendor", "0x1002\n"),
                ("apu", "1\n"),
                ("gpu_busy_percent", "42\n"),
                ("mem_info_vram_used", str(256 * 1024 * 1024)),
                ("mem_info_vram_total", str(512 * 1024 * 1024)),
            ]:
                with open(os.path.join(amd_igpu_dev, fname), "w") as f:
                    f.write(val)
            with open(os.path.join(amd_igpu_dev, "hwmon", "hwmon1", "temp1_input"), "w") as f:
                f.write("61500\n")

            igpu_card = hw.classify_drm_card(os.path.join(tmp, "card2"), amd_igpu_dev)
            self.assertEqual(igpu_card["kind"], "amd_igpu")
            igpu_res = hw.read_amd_card(igpu_card)
            self.assertEqual(igpu_res["gpuPct"], 42)
            self.assertEqual(igpu_res["gpuVramUsedMiB"], 256)
            self.assertEqual(igpu_res["gpuVramTotalMiB"], 512)
            self.assertEqual(igpu_res["gpuTempC"], 62)

            # Mock AMD dGPU (no apu file, populated pp_dpm_pcie)
            amd_dgpu_dev = os.path.join(tmp, "card3", "device")
            os.makedirs(amd_dgpu_dev, exist_ok=True)
            for fname, val in [
                ("vendor", "0x1002\n"),
                ("gpu_busy_percent", "75\n"),
                ("pp_dpm_pcie", "0: 2.5GT/s, x1\n1: 16.0GT/s, x16 *\n"),
            ]:
                with open(os.path.join(amd_dgpu_dev, fname), "w") as f:
                    f.write(val)
            dgpu_card = hw.classify_drm_card(os.path.join(tmp, "card3"), amd_dgpu_dev)
            self.assertEqual(dgpu_card["kind"], "amd_dgpu")
            dgpu_res = hw.read_amd_card(dgpu_card)
            self.assertEqual(dgpu_res["gpuPct"], 75)

            # Mock AMD iGPU without `apu` sysfs (Linux 7.x kernel fallback via vddnb / empty pp_dpm_pcie)
            amd_igpu7_dev = os.path.join(tmp, "card5", "device")
            os.makedirs(os.path.join(amd_igpu7_dev, "hwmon", "hwmon2"), exist_ok=True)
            for fname, val in [("vendor", "0x1002\n"), ("gpu_busy_percent", "18\n"), ("pp_dpm_pcie", " \n")]:
                with open(os.path.join(amd_igpu7_dev, fname), "w") as f:
                    f.write(val)
            with open(os.path.join(amd_igpu7_dev, "hwmon", "hwmon2", "in1_label"), "w") as f:
                f.write("vddnb\n")
            self.assertEqual(hw.classify_drm_card(os.path.join(tmp, "card5"), amd_igpu7_dev)["kind"], "amd_igpu")

            # Mock Intel GPU (i915 freq sysfs)
            intel_dev = os.path.join(tmp, "card4", "device")
            intel_card_dir = os.path.join(tmp, "card4")
            os.makedirs(intel_dev, exist_ok=True)
            with open(os.path.join(intel_dev, "vendor"), "w") as f:
                f.write("0x8086\n")
            with open(os.path.join(intel_card_dir, "gt_cur_freq_mhz"), "w") as f:
                f.write("750\n")
            with open(os.path.join(intel_card_dir, "gt_max_freq_mhz"), "w") as f:
                f.write("1500\n")
            intel_card = hw.classify_drm_card(intel_card_dir, intel_dev)
            self.assertEqual(intel_card["kind"], "intel_igpu")
            intel_res = hw.read_intel_card(intel_card)
            self.assertEqual(intel_res["gpuPct"], 50)

            # Auto preference falls back to AMD dGPU when NVIDIA is suspended
            cards = [
                {"card": "card1", "dev": "/none", "vendor": "0x10de", "runtime_status": "suspended", "kind": "nvidia"},
                dgpu_card,
                igpu_card,
                intel_card,
            ]
            self.assertEqual(hw.read_gpu(cards, "/bin/true", preferred="auto")["gpuBackendUsed"], "amd_dgpu")
            self.assertEqual(hw.read_gpu(cards, "/bin/true", preferred="amd_igpu")["gpuBackendUsed"], "amd_igpu")
            self.assertEqual(hw.read_gpu(cards, "/bin/true", preferred="intel")["gpuBackendUsed"], "intel")
            self.assertEqual(hw.read_gpu(cards, "/bin/true", preferred="nvidia")["gpuState"], "suspended")

    def test_monitor_diagnostics_and_extra_readers(self):
        hw = sysmon.hw_monitors
        nv_cards = [{"card": "card1", "dev": "/none", "vendor": "0x10de", "runtime_status": "active", "kind": "nvidia"}]
        missing_nv = hw.test_monitor("nvidia", cards=nv_cards, nvidia_smi_path="")
        self.assertFalse(missing_nv["ok"])
        self.assertEqual(missing_nv["status"], "missing_dep")
        self.assertIn("nvidia-smi", missing_nv["message"])

        no_amd = hw.test_monitor("amd_dgpu", cards=[], nvidia_smi_path="")
        self.assertFalse(no_amd["ok"])
        self.assertEqual(no_amd["status"], "unsupported")

        disk = hw.read_disk_usage("/")
        self.assertTrue(disk["diskPresent"])
        self.assertGreater(disk["diskTotalBytes"], 0)

        snap, _ = sysmon.sample(None, [], None, extras={"disk", "battery", "temp", "fan"})
        for key in ("diskPresent", "batteryPresent", "tempPresent", "fanPresent"):
            self.assertIn(key, snap)

    def test_simultaneous_multi_gpu_and_fdinfo_rates(self):
        import tempfile
        hw = sysmon.hw_monitors
        with tempfile.TemporaryDirectory() as tmp:
            igpu_dev = os.path.join(tmp, "card2", "device")
            os.makedirs(igpu_dev, exist_ok=True)
            with open(os.path.join(igpu_dev, "vendor"), "w") as f:
                f.write("0x1002\n")
            with open(os.path.join(igpu_dev, "apu"), "w") as f:
                f.write("1\n")
            with open(os.path.join(igpu_dev, "gpu_busy_percent"), "w") as f:
                f.write("0\n")

            igpu_card = hw.classify_drm_card(os.path.join(tmp, "card2"), igpu_dev)
            nv_card = {"card": "card1", "dev": "/none", "pdev": "0000:01:00.0", "vendor": "0x10de", "runtime_status": "suspended", "kind": "nvidia"}

            prev_rec = [{"pid": 1, "driver": "amdgpu", "pdev": igpu_card["pdev"], "client_id": "10", "engine_ns": 1_000_000_000, "vram_bytes": 100}]
            curr_rec = [{"pid": 1, "driver": "amdgpu", "pdev": igpu_card["pdev"], "client_id": "10", "engine_ns": 1_250_000_000, "vram_bytes": 100}]
            rates = hw.compute_drm_engine_rates(
                hw.aggregate_drm_engine_ns(prev_rec),
                hw.aggregate_drm_engine_ns(curr_rec),
                1.0,
            )
            self.assertEqual(rates[igpu_card["pdev"]], 25)

            primary, gpus_map = hw.read_gpu_backends(
                [nv_card, igpu_card],
                "/bin/true",
                requested=["gpu", "gpu_nvidia", "gpu_amd_igpu"],
                fdinfo_rates=rates,
            )
            self.assertEqual(primary["gpuPct"], 25)
            self.assertEqual(gpus_map["gpu_nvidia"]["gpuState"], "suspended")
            self.assertEqual(gpus_map["gpu_amd_igpu"]["gpuPct"], 25)

            snap_none, _ = sysmon.sample(None, [nv_card, igpu_card], "/bin/true", gpu_backend="none")
            self.assertEqual(snap_none["gpus"], {})
            self.assertEqual(snap_none["gpuState"], "unavailable")

            alias_res = hw.test_monitor("gpu_nvidia", cards=[nv_card], nvidia_smi_path="")
            self.assertEqual(alias_res["id"], "gpu_nvidia")
            self.assertEqual(alias_res["status"], "missing_dep")


if __name__ == "__main__":
    unittest.main()
