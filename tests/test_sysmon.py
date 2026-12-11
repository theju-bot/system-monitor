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


if __name__ == "__main__":
    unittest.main()
