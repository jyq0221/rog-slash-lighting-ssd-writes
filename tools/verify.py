"""Recompute the published stage summaries using only the included CSV files.

Run with Python 3.9+ from any directory. This script does not query Windows.
"""
from pathlib import Path
import csv
from decimal import Decimal as D

DATA = Path(__file__).resolve().parents[1] / "data"
RATE_FIELDS = ("c_write_mib_s", "wpn_write_mib_s", "disk_write_mib_s", "wpn_cpu_pct")


def read(name):
    with (DATA / name).open(encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def check(condition, message):
    if not condition:
        raise ValueError(message)


def main():
    raw, summary = read("measurements.csv"), read("summary.csv")
    phases = [row["phase"] for row in summary]
    check(len(raw) == 46 and len(set(phases)) == len(phases) == 10, "Unexpected sample counts")
    check(list(dict.fromkeys(row["phase"] for row in raw)) == phases, "Phase list differs")
    check(all(D(b["run_end_s"]) > D(a["run_end_s"]) for a, b in zip(raw, raw[1:])), "Time order")
    print(f"{'phase':<15}{'n':>3} {'seconds':>9} {'C:':>10} {'host':>10} {'disk':>10}")
    total = D(0)
    for stage in summary:
        name = stage["phase"]
        items = [row for row in raw if row["phase"] == name]
        check(len(items) == int(stage["intervals"]), name + " interval count")
        seconds = D(0)
        for item in items:
            for field in ("notifications", "toast_lighting"):
                check(stage[field] == item[field], name + " " + field)
            check(D(item["interval_s"]) > 0, name + " duration")
            seconds += D(item["interval_s"])
            check(seconds == D(item["phase_elapsed_s"]), name + " elapsed")
        total += seconds
        check(seconds == D(stage["duration_s"]), name + " total time")
        for field in RATE_FIELDS:
            mean = sum(D(x[field]) * D(x["interval_s"]) for x in items) / seconds
            check(abs(mean - D(stage[field])) <= D("0.0000005"), name + " " + field)
        n_times = len({x["wal_mtime_rel_s"] for x in items})
        check(n_times == int(stage["wal_mtime_observations"]), name + " WAL time")
        if name == "probe11_off":
            check(all(D(x["wpn_write_mib_s"]) == 0 for x in items), "Probe host rate")
            check(n_times == 1 and len({x["wal_bytes"] for x in items}) == 1, "Probe WAL")
        rates = " ".join(f"{D(stage[f]):10.4f}" for f in RATE_FIELDS[:3])
        print(f"{name:<15}{len(items):>3} {seconds:>9.3f} {rates}")
    calls = read("rpc-pairs.csv")
    check(len(calls) == 5, "RPC sample count")
    for pair in calls:
        diff = D(pair["server_rel_s"]) - D(pair["client_rel_s"])
        check(diff >= 0 and diff * D(1000000) == D(pair["delta_us"]), "RPC time delta")
    check(total == D("147.539"), "Sampled duration")
    print(f"OK: {len(raw)} intervals, {total} sampled seconds, {len(calls)} event pairs.")


if __name__ == "__main__":
    main()
