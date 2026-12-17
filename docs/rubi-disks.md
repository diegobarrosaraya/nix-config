# Rubi disks

Runbook for rubi's two NVMe drives. The plan is in `docs/superpowers/plans/2026-12-17-rubi-second-nvme.md`.

## Layout

| Drive | Model | State | Contents |
|---|---|---|---|
| nvme1n1 | Kingston SNV2S1000G, 1 TB | in use | ESP, LUKS2 `rubi-root`, btrfs (`/`, `/nix`, `/persist`, swapfile) |
| nvme0n1 | Samsung MZAL81T0HDLB, 954 GB | unused, no partition table | old Ubuntu install, still on disk: FAT32 ESP at 1 MiB, ext4 at 1,076 MiB, LUKS2 at 3,124 MiB (found 2026-12-17). Names `nvme0n1` and `nvme1n1` can swap between boots, so use `/dev/disk/by-id/nvme-SAMSUNG_MZAL81T0HDLB-00BLL_S7DXNF0X535251`. |

## Baseline (2026-12-17, before any move)

Test: `fio --rw=randrw --rwmixread=70 --bs=4k --iodepth=32 --numjobs=4 --size=4G --runtime=60 --time_based --direct=1 --ioengine=libaio`, file in `/var/tmp` on the Kingston (btrfs on LUKS). fio 3.42.

| | Read | Write |
|---|---|---|
| IOPS | 17,965 | 7,732 |
| Bandwidth | 70 MB/s | 30 MB/s |
| Mean completion latency | 4.2 ms | 6.4 ms |
| p99 | 40 ms | 74 ms |
| p99.9 | 179 ms | 300 ms |
| p99.99 | 388 ms | 549 ms |

Conditions:

- The system was not idle. I/O pressure "full" avg10 was 10.7% before the run, load average 9.6 (Claude sessions, browser, call apps).
- Kingston temperature went from 65 C to 69 C during the run.
- The light thermal throttling counter (`Thermal Temp. 1 Total Time`) rose from 612,724 s to 612,765 s: the drive spent 41 of the 60 seconds in light throttling. The heavy counter did not change.
- Compare later runs against these numbers only under similar background load. Repeat the run after the Task 3 moves and after the Task 4 flags.

## SMART (2026-12-17)

Both drives pass. Kingston: 3% wear, 31.6 TB written, 63 to 64 C at rest, 170 h light and 43 h heavy thermal throttling in its life. Samsung: 2% wear, 15.4 TB written, 52 C, 1.4 h and 7 s of throttling.

Command: `nix shell nixpkgs#smartmontools -c bash -c 'sudo env "PATH=$PATH" smartctl -a /dev/nvme1n1'`. Sudo is passwordless. It resets PATH, so pass it through with `env`.
