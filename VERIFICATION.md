# NetStream 6.3.0-beta.1 verification

**Release candidate for Studio trials, not a production certification.** Both saved 6.2.0-beta.1 modules matched public NetStream main commit `fd930479bbe950d7323710df57cb4ba4fdf7fe08`; the more recent README was preserved. The previous source is archived in tests/v62. GitHub and live games were not modified.

## Confirmed findings and repairs

- Compact UInt singleton sends previously rejected an actual eight-byte frame when the configured packet limit was eight bytes, because the writer checked the ordinary header length. Immediate, queued, batch and broadcast paths now admit actual eligible compact singletons, preserving conservative queue byte accounting.
- F32/F64 signed zero was discarded by state equality and delta checks. Both no-op detection and patch selection now retain it.
- Added opt-in UInt batch encoding (0xA9) with run, progression and relative-bit modes. The sender selects a genuinely smaller packet, may admit a larger eligible batch under a tight wire limit, and counts the **actual** sent bytes. Receiver checks matching route, schema, logical count, decode boundaries, modes and existing policies. High-entropy routes may opt out with CompressBatch=false. Existing format tags and default schema/wire behavior remain unchanged. See [migration](MIGRATION.md).

## Encoded fixture bytes

128 U16 values, including the complete NetStream header, before Roblox transport framing or actual network compression:

| Pattern | 6.2 ordinary | 6.3 compact | Reduction |
|---|---:|---:|---:|
| Repeated runs | 264 | 22 | 91.7% |
| Arithmetic ramp | 264 | 12 | 95.5% |
| Narrow range | 264 | 61 | 76.9% |
| Constant | 264 | 13 | 95.1% |
| Full-range random | 264 | 264 | 0% |

A simulated 64-byte peer and heartbeat window accepted all 128 progression samples in one 12-byte packet, without relaxing logical limits. Ordinary framing would fit at most 28 U16 samples in one such packet. This is a deterministic mock result, not a measured Roblox latency/bandwidth claim.

## Fresh QA

Both complete Luau 0.750 `-O2` runs passed (interpreter and native codegen), including:

- 1,611,720 inherited counted codec checks; 100,000 new seeded batch cases with 600,000 counted checks and byte-exact comparison to 6.2 ordinary packets. Modes selected 36,298 run, 13,137 ramp and 15,064 relative packets. Both every UInt width 1–32 and logical counts through 255 were exercised. Compressed output never exceeded the ordinary equivalent.
- 10 named focused scenarios and 15 dedicated malformed compact packet cases. Tests include disabled receiver, tight packet limits, exact byte meters, frozen split batches, reliable retry, per-sample server authorization, logical backlog/rate rejection and per-route opt-out. Red logs preserve reproduced issues before fixes.
- Six million seeded workload operations across codec, malformed input, queued delivery, RPC/state and listener lifecycles per run.
- Independent 100-client simulation, including one million ordered samples, one million LatestOnly submissions (900,000 replaced before transmission), 200,000 bundled values, 2,000 RPC replies and 2,000 state acknowledgements; no unexpected drops or callback errors.
- 50,006 rotation cases using stand-in constructors. Separate scheduler model: 100,004 cases.
- Source and test compilation, model and Studio place source equality, embedded script compilation; all passed. Standalone analyzer produced 51 diagnostic lines in both baseline and candidate (Roblox runtime and resolver not supplied), not a clean Roblox strict certification.

The same seeds in native/interpreter runs establish repeatability, not twice as many unique cases. Live Roblox engine behavior, real network physics, client/server RTT, memory stability in long sessions, device speed and strict Roblox Studio types are still unverified.

## Timing measurements

Native codegen, shared Linux host, 20 alternating 2,500-call batches, median of batch means, ns per **128-value packet**, using actual standalone Binary codec. This measures CPU, not network latency.

| Pattern | Ordinary encode | Compact encode | Ordinary decode | Compact decode |
|---|---:|---:|---:|---:|
| Runs | 1,399 | 4,371 | 964 | 1,450 |
| Ramp | 1,374 | 4,998 | 1,070 | 1,941 |
| Narrow | 1,472 | 10,446 | 1,011 | 6,789 |
| Constant | 1,387 | 3,948 | 988 | 1,061 |
| Random | 1,349 | 5,313 | 1,064 | 1,056 |

Compression deliberately spends extra CPU to save bandwidth. Leave high-entropy routes on the ordinary path. No broad speedup is claimed. The supplementary preliminary default-writer native comparison (before adding the per-route opt-out check) recorded public scalar decode at 72.8 → 71.2 ns and 128 ordinary callbacks at 104.77 → 100.79 µs, with variable tail timings. Host scheduling is uncontrolled. See tests/rc63/native-bench.tsv and compact-bench.tsv; older root logs/benchmarks are historical 6.2 evidence.

## Reproduction and Studio gates

From package root with Python, Node.js and Luau CLI 0.750, run `python tests/run.py --million --only-tests` and repeat with `--codegen`; run `node tests/scheduler-model.test.js`, `python tests/export.py`, and `python tests/place.py`. See tests/rc63/verified-native.log and verified-vm.log. Use `python tests/run.py --only-bench --codegen` and `luau -O2 --codegen tests/compact-batch-bench.luau` to reproduce benchmarks. The generated Studio place includes actual Roblox datatype, RTT and compact batch probes. Run [the remaining checklist](tests/README.md) in a disposable place before deployment. Deploy matching readers and writers; the feature is off by default.
