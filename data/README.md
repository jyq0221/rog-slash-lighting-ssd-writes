# Measurement notes · 数据说明

[中文说明](../README.zh-CN.md) · [English overview](../README.md)

## Files and clocks

- [measurements.csv](measurements.csv) has 46 exported intervals in capture order. Wall-clock times are replaced with relative times. Service instance suffixes, process IDs and notification details are excluded.
- [summary.csv](summary.csv) contains 10 duration-weighted phase summaries. Each numeric rate is calculated as `sum(interval_s × rate) / sum(interval_s)` within that phase. The 147.539 sampled seconds span 829.163 seconds including gaps. Time between phases is excluded from every mean.
- [rpc-pairs.csv](rpc-pairs.csv) is a separate five-second trace excerpt. Its zero is independent of the measurement timeline.

## Fields

| Field | Meaning |
|---|---|
| `phase` | `originalN` for N existing mixed notifications, `cleared` for an empty center, `probeN_on/off` for newly generated test notifications, `cleanup` after their removal |
| `notifications` | Retained count for the test condition |
| `toast_lighting` | Armoury Crate Slash Lighting app notification effect only. The main light switch stayed on |
| `run_end_s` | Interval end relative to the start of the first interval, including gaps |
| `phase_elapsed_s` | Sum of recorded intervals in this phase through the current row |
| `interval_s` | Interval length in seconds, rounded to 0.001 s |
| `c_write_mib_s` | Logical volume C: write rate, all processes |
| `disk_write_mib_s` | Physical disk write rate, including C: and D: |
| `wpn_write_mib_s` | I/O write transfer rate of the process hosting the user’s Windows Push Notifications service |
| `wpn_cpu_pct` | Host process kernel plus user CPU time divided by elapsed time, expressed as a percentage of one logical processor |
| `wal_bytes` | Observed length of `%LOCALAPPDATA%\Microsoft\Windows\Notifications\wpndatabase.db-wal`, in bytes |
| `wal_mtime_rel_s` | File modification timestamp relative to the same origin as `run_end_s` |
| `intervals`, `duration_s` | Count and sum of sampled intervals for the phase |
| `wal_mtime_observations` | Number of distinct observed modification timestamps in that phase. A value of 1 means all observations agreed |

The original collector read `DiskWriteBytesPersec` from the raw Windows CIM classes `Win32_PerfRawData_PerfDisk_LogicalDisk` and `Win32_PerfRawData_PerfDisk_PhysicalDisk`. For the host it read [Win32_Process.WriteTransferCount](https://learn.microsoft.com/en-us/windows/win32/cimwin32prov/win32-process). Each rate comes from a counter difference divided by elapsed seconds and 1,048,576. Sequential collection and different update times can make short-interval rates diverge. The host counter can include non-disk operations. The host process was identified through the running [per-user service](https://learn.microsoft.com/en-us/windows/application-management/per-user-services-in-windows).

The exported interval rates have 3 decimal places for volume and disk, 4 for the host, and 2 for host CPU. Additional digits in the summaries preserve the arithmetic performed on those rounded inputs. They do not add measurement precision. Neither WAL size nor timestamp is a count of writes. Unchanged metadata alone cannot exclude writes.

## RPC excerpt

The trace was taken with one test notification retained and the animation on. The provider was `Microsoft-Windows-RPC`, event IDs 5 and 6, interface `926516e8-d891-45bc-9de5-6959fb8ecac5`, operation 45. Pairs are selected by interface, operation and temporal adjacency. The server column labels the service associated with the observed `svchost.exe` process.

`client_rel_s` and `server_rel_s` are start timestamps in seconds relative to the first selected client event. `delta_us` is their difference in microseconds. Client and server activity IDs differed. These are candidate associations only. No call latency, API semantics or specific write attribution can be inferred from these pairs alone.

## Recalculation

From the repository root use `python tools/verify.py` with Python 3.9 or later. The script requires only the standard library and operates offline. It verifies counts, durations, means, WAL observations and RPC deltas. It cannot independently validate the original hardware or the cause of the writes.

The bundled PowerShell sampler is a portable follow-up tool. It uses a stopwatch for the host and the disk counter clock for C:, rounds both rates to 3 decimal places, and omits the physical disk and CPU. `SizeChanged` and `TimeChanged` compare adjacent WAL observations. A blank represents unavailable data.

## 中文速查

- `measurements.csv` 按实测先后列出 46 个区间，`summary.csv` 按 10 个阶段汇总。阶段均值为各区间速率乘以区间秒数后求和，再除以该阶段采样总秒数。阶段之间的空档不计入均值。
- `c_write_mib_s`、`wpn_write_mib_s`、`disk_write_mib_s` 依次表示 C 盘、通知服务宿主 I/O 和整块物理盘的写入速率。`wpn_cpu_pct` 以一个逻辑处理器为 100%。WAL 文件大小和修改时间属于辅助观察，不能用来计算写入次数。
- `rpc-pairs.csv` 使用独立的相对时间。`delta_us` 是两端开始事件相差的微秒数。接口和方法号供工程师筛选同类事件，活动标识不同，不能将这些时间差解释为耗时。
- 在仓库根目录运行 `python tools/verify.py` 即可离线复算 CSV。复测工具中的速率显示三位小数，缺失值留空。
