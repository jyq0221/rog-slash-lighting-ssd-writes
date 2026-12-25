# ROG Zephyrus G16 GU605MV · Sustained system drive writes with Slash Lighting notifications

**[简体中文报告与完整复现步骤](README.zh-CN.md)** · [PDF 中文技术报告](ASUS-GU605MV-report-zh-CN.pdf) · [Measurements](data/measurements.csv) · [Data notes](data/README.md)

On one GU605MV, a **single silent notification left in Notification Center** coincided with sustained writes while the Armoury Crate notification animation was enabled. Repeating the test with the same sender and message, with only this lighting option switched off, reduced average C: writes from **6.911 to 0.251 MiB/s**. Windows notifications and the main lighting switch stayed on.

This is a user report from one Windows session. Other models, builds and the behavior after a reboot remain unverified.

## Workaround observed on this laptop

In Armoury Crate, open **Device → GU605MV → Slash Lighting → App Notification**. Some layouts place Slash Lighting under **More**. Turn off **Show animated toast notifications** (Chinese UI on this machine, **通知时显示基本灯效**). The laptop will no longer play that notification effect. See [ASUS’s Slash Lighting guide](https://rog.asus.com/ph/support/faq/1056407/) for the feature and UI.

Clearing notifications gave only temporary relief. There is no need to delete the Windows notification database or disable the notification service.

## Key measurements

Values are duration-weighted means in MiB/s. The two single-probe rows provide the closest comparison.

| Retained notifications | Animation | Seconds | C: | WPN host I/O | Physical disk |
|---|---|---:|---:|---:|---:|
| 11 existing, mixed senders | On | 6.971 | 45.427 | 43.9645 | 44.908 |
| None | On | 6.723 | 0.837 | 0.0000 | 0.948 |
| 1 silent test | On | 9.049 | 6.911 | 6.0345 | 6.629 |
| 1 silent test | Off | 25.855 | 0.251 | 0.0000 | 0.387 |
| 11 silent tests | Off | 62.971 | 0.179 | 0.0000 | 0.269 |
| Test notifications removed | Off | 6.613 | 0.131 | 0.0000 | 0.231 |

[All 10 phases](data/summary.csv) cover 46 intervals and 147.539 sampled seconds. With animation off and 11 test notifications retained, all 12 observations showed 0.0000 MiB/s for the service host. The notification database write-ahead log (WAL) stayed at 972,352 bytes with the same observed modification time.

The WPN column covers process I/O for the host of `WpnUserService_*`, including possible non-disk writes. C: includes all writers, and the physical disk also holds D:. Counters were sampled sequentially. A displayed zero is subject to rounding. These observations cannot establish lifetime SSD wear or a fixed cost per notification.

## Environment

Measured on 2026-12-25 with BIOS GU605MV.329, Windows 11 Home China x64 26H2 build 26300.10251 and `wpnuserservice.dll` 10.0.26100.9949. Armoury Crate app and service installation entries reported 6.7.6.0. Both `ArmouryCrate.UserSessionHelper.exe` and `ArmouryCrate.Service.exe` reported file version 6.7.4.0. The NVMe model was HFS001TEJ9X101N, firmware 51000A20. SFC verification passed. DISM reported a repairable component store. Its relevance is unknown.

## Short engineering reproduction

Use a test account with an empty Notification Center. Avoid clearing personal alerts. Keep Windows notifications, the main lighting switch and the ASUS background services enabled. Minimize Armoury Crate and pause large downloads or copies. If the workaround is already effective, there is no need to reproduce the high-write condition on your own SSD.

1. With notification animation enabled, record an idle baseline. Run from the repository root in an interactive **Windows PowerShell 5.1** session. The following command only samples counters and file metadata.

   ```powershell
   .\tools\Measure-WpnWrites.ps1 -Samples 5 -IntervalSeconds 2 | Format-Table -AutoSize
   ```

2. Retain one silent, non-popup toast. The optional command below posts a real local notification, waits two seconds, checks its presence, samples and attempts to remove only its own notification. Verify the baseline again after removal. Keep the high-write test short.

   ```powershell
   .\tools\New-WpnProbe.ps1 -Count 1 -Samples 5 -IntervalSeconds 2 | Format-Table -AutoSize
   ```

3. Turn off **only** the toast animation. Repeat step 2 with the same sender and duration. Compare `HostMiBps`, `CMiBps` and `TimeChanged`. The original off test used a longer window. Use `-Samples 8 -IntervalSeconds 3` to approximate it.
4. Optional, **with animation off**, check 11 unique test notifications for about one minute. Confirm the test items disappear afterwards.

   ```powershell
   .\tools\New-WpnProbe.ps1 -Count 11 -Samples 12 -IntervalSeconds 5 | Format-Table -AutoSize
   ```

Review the scripts before running them. The optional sender uses the Windows PowerShell application ID, random group and unique tags. Notifications are visible to Notification Center and permitted listeners. They expire after one minute for a single test or three minutes for 11. Neither script changes settings. Discard runs with warnings, missing counters or a probe count mismatch. These portable tools were prepared after the original measurements. The new sender was syntax-checked and tested offline only.

## Leads for ASUS engineering

A separate five-second RPC trace showed [five nearby client and server start events](data/rpc-pairs.csv) at approximately 1.06-second intervals, involving Armoury Crate’s user session helper and the WPN host. The activity IDs differed. The timing alone cannot establish the operation performed. Read-only database snapshots showed changing row IDs for 576 `HandlerSettings` entries across 72 handler IDs with unchanged values.

Please check whether the helper periodically enumerates unchanged notifications or refreshes settings. A useful regression test is to re-enable the effect on a fixed build, verify that a new toast triggers the configured lighting, then retain the unchanged toast for 60 seconds. Writes should settle near idle after initial processing. Repeat after a reboot and on a clean installation.

## Verify or share results

Run `python tools/verify.py` with Python 3.9+ to recompute all phase means and event deltas offline. To [share a result](https://github.com/jyq0221/rog-slash-lighting-ssd-writes/issues/new?template=reproduction.md), please include model, BIOS, Windows build, Armoury Crate versions, notification count, toggle state, interval lengths and both write rates. Negative results help narrow the scope. Omit serial numbers, usernames, alert contents, notification databases and raw ETL traces.
