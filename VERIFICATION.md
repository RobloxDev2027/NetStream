# NetStream 6.2.0-beta.1 verification

**Ready for a Studio trial.** The reference is [6.1.0-beta.1 at d583b9f](https://github.com/RobloxDev2027/NetStream/tree/d583b9f14021d533fa4d218825da611ff8296a7c). The two reference modules are archived in tests/v61. See [reproduction instructions](tests/README.md), [migration notes](MIGRATION.md) and the [changelog](CHANGELOG.md).

## Bundle admission

In 6.1 the receiver could deliver the first of two events in a reliable bundle and then drop the second when a budget ran out. The [regression test](tests/bundle-limits.luau) reproduced this independently with a one-message peer backlog, a 250-byte dispatch budget and a one-message rate budget. All three cases now finish with zero callbacks, zero admitted messages and zero admitted batches. Admission checks cover the whole packet. Application callbacks can still fail independently, and callers still need to handle overload and resynchronization.

The separate [bundle tests](tests/bundles.luau) cover both frame formats, retries, inline callbacks, truncation at every byte boundary and invalid metadata. Eight distinct U16 routes used 74 bytes in the default format and 42 bytes with CompactBundles enabled on both ends. This saves 32 bytes (43.2%) for that example. These are encoded lengths before Roblox transport overhead and compression.

## Local checks

Both standalone Luau runs passed at optimization level 2, once in the interpreter and once with code generation. See [VM log](tests/verified-vm.log) and [codegen log](tests/verified-native.log). Counts below apply to each run. The same workloads were repeated in both modes.

- 1,611,720 codec checks, plus focused checks for variable integers, flat batches, malformed values, state sizing, queue limits, listener mutation, retries, cancellation, UI recovery and RPC counters. Counter tests initialize internal values near exhaustion in an instrumented copy.
- Six million workload operations across quantized vectors, malformed packets, randomized tuples, queued delivery, RPC and state, and listener lifecycles.
- Two million sample submissions across 100 independently loaded clients in a single VM. Fifty clients used Connect and fifty used ConnectBatch. All 1,000,000 ordered samples arrived. Of 1,000,000 LatestOnly submissions, 900,000 were replaced before sending and 100,000 reached the intended client. The test also checked 200,000 bundled values, 2,000 RPC replies and 2,000 state acknowledgements. All client backlogs drained with zero callback errors or dispatch drops. Four forced collections per run put the whole VM at 5,722–5,723 KiB. This short simulation cannot establish long-term memory stability.
- 50,006 rotation cases with stand-in constructors. The maximum observed PackedCFrame angular error was 0.00805°. Its 18-byte payload carries three float32 position values and a compressed rotation. The ordinary CFrame payload uses 48 bytes. Engine behavior still needs a Studio run.
- Separately, the JavaScript scheduler reference model passed 100,004 cases. This model checks conceptual invariants independently of the Luau implementation.

The harness uses a virtual clock, local signals and synchronous simulated transport. Device performance, actual network latency, Roblox GC behavior and production player capacity remain unmeasured.

## Measured receive work

The [receive harness](tests/receive-bench.luau) reports medians after one warm-up and seven timed rounds per version. Each round runs 100,000 public codec calls or 600 simulated receives of 128 values, with heartbeat and callback dispatch. It checks the sum, backlog, errors and drops. Lower time is better.

| Workload | VM 6.1 | VM 6.2 | Codegen 6.1 | Codegen 6.2 |
|---|---:|---:|---:|---:|
| Public U16 codec.Decode, ns per value | 329.4 | 137.3 | 244.2 | 71.4 |
| Connect, 128 callbacks, µs per packet | 97.68 | 87.46 | 96.66 | 74.83 |
| ConnectBatch, one callback, µs per packet | — | 6.69 | — | 5.06 |

The public unsigned decoder skips intermediate tables for a single value. Its elapsed time fell 58.3% in the VM and 70.8% with codegen. Existing per-value callbacks took 10.5% and 22.6% less time respectively. The optional ConnectBatch handler sums the same 128 values in one call. It has a different callback contract and can exceed a slice target, so keep that handler short.

The separate [low-level benchmarks](tests/bench.luau) alternate version order across one warm-up and nine measured rounds. Changes ranged from 4.6% less elapsed time to 2.9% more. Codegen fixed-schema encoding rose from 340.4 to 350.4 ns and raw Binary U16 decoding rose from 203.9 to 208.2 ns. These raw entry points differ from the public codec path above.

## Simulated broadcast cost

The [broadcast harness](tests/transport.luau) timed queueing and mock submission for 32 recipients, 138 encoded bytes each. Each version ran six 1,000-frame rounds separately. Each column shows the median of that metric across the last five rounds. The times measure server work per frame. Throughput counts submitted messages.

| Mode and version | p50 µs | p95 µs | p99 µs | Messages/s |
|---|---:|---:|---:|---:|
| VM 6.1 | 43.9 | 66.2 | 107.5 | 659,949 |
| VM 6.2 | 42.9 | 63.5 | 114.8 | 684,816 |
| Codegen 6.1 | 38.6 | 73.1 | 145.5 | 715,012 |
| Codegen 6.2 | 37.1 | 54.2 | 98.7 | 788,576 |

VM p99 rose 6.8%. Codegen p99 fell, but the runs varied substantially. Host scheduling and garbage collection were uncontrolled. Recheck the tail on target hardware before tuning dispatch limits. The [VM results](tests/vm.tsv) and [codegen results](tests/native.tsv) include all broadcast rounds and the medians from both codec benchmarks.

## Studio checks before deployment

The package includes an importable model and a generator for a standalone Studio test place. Both embedded module sources match the source files. All embedded scripts compiled in the CLI. Standalone analysis lacks Roblox globals, engine types and the ModuleScript resolver. Studio import, engine type checking, live transport and sustained load still need verification.

Open the generated place in Studio and start Server & Clients with two clients. The server should print the datatype result. Each client should report four timing summaries and a successful batch probe with 128 samples and eight channels. Check for timeouts and rejected requests before comparing percentiles. Run [the remaining checklist](tests/README.md) on fresh servers with matched schemas, including disconnects, slow peers, bandwidth and memory over time. Keep CompactBundles off until both sides support the new tag.
