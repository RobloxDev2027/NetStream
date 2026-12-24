# NetStream 6.1.0-beta.1 verification

**Decision: Studio test candidate.** Baseline [3f34454](https://github.com/RobloxDev2027/NetStream/tree/3f34454d90e6cb3718619f67f16ce522720f8d80) supplied the original 6.0.0-beta.1 implementation. The baseline package matched its published SHA256SUMS. The two original modules are preserved under tests/v6. The original test runner passed in both execution modes before changes.

## Findings and fixes

Eight regression cases failed on the baseline. Severity reflects engineering impact. The release adds one control for listener mutation alongside these eight cases.

| Priority | Original behavior | New behavior |
|---|---|---|
| High | A bundle could call the first listener before discovering a later mismatched schema. | Preflight every route and field width. Reject the entire incompatible bundle before the first callback. Rate and dispatch limits still apply per entry. |
| Medium | A failed immediate scalar consumed its client token. | Successful submissions consume credit. A retry still respects the per-frame budget. |
| Medium | Direct bulk requests had the same lost-credit problem. | Charge the actual submitted count after success. |
| Medium | Removing a player left deferred jobs and byte charges pending. | Remove that player's jobs immediately while preserving other peers' FIFO order. |
| Medium | A minimum RPC response could exceed the configured packet budget. | Validate both directions against all three byte ceilings before reserving IDs. |
| Medium | SecureUI could accept a command schema that never fit the queue. | Check actual command width and queue ceilings before registering state. |
| Medium | Retained disconnected handles kept callbacks and neighboring nodes alive. | Detach links and callbacks. Track iteration separately to preserve listener mutation behavior. |
| Low | ReceivedBatches skipped ordinary unsigned singletons. | Count each admitted single packet once, keeping one batch charge per bundle. |

## Executed checks

[Reproduction](tests/README.md) · [VM log](tests/verified-vm.log) · [Codegen log](tests/verified-native.log)

Luau CLI -O2 and -O2 --codegen used executable SHA-256 672bf03aaff8a944d0f8a9fa68e131027ac3de97b1a6a29ce82fe22aab884562. The same suites passed in each mode. Duplicate modes do not double the number of distinct cases.

- Original codec suite passed 1,611,720 assertions. The original edge and simulated network suites passed with standard and wide RPC network runs.
- New focused regressions, compact 1–32-bit tests, bounded cache clearing, partial-batch sends, stale UI commands, missed updates, disconnect cleanup, 1,000 consecutive failed frames and recovery passed. Test-only sender initialization near the maximum IDs verified standard and wide RPC exhaustion, SecureUI exhaustion and state wrap. No production limits were lowered.
- Six million additional operations passed in each mode. One million quantized vector tuples, one million invalid packet cases, one million tuples across 10,000 randomized schema iterations, one million queued submissions to 100 simulated recipients, 500,000 RPC requests including 25,000 cancellations, 500,000 coalesced state writes and one million mixed listener deliveries. The queue test examines submitted buffers and recipient mapping. Other network tests use one active client decoder. State writes coalesce into 25,000 acknowledged updates.
- The independent JavaScript scheduler model passed 100,004 modeled cases. The XML export reloaded both ModuleScript sources byte-for-byte. Binary passed standalone static analysis. The entry module requires Roblox globals, types and the Studio require path for complete analysis.

## Timing comparison with 6.0.0-beta.1

Values are nanoseconds per call. A batch is one call. Each codec pair alternated order with one warmup and nine timed rounds. The table reports medians. Negative percentages mean less elapsed time. See [VM](tests/vm.tsv) and [codegen](tests/native.tsv) for raw values.

| Workload | VM before → after | Change | Codegen before → after | Change |
|---|---:|---:|---:|---:|
| U16 encode | 246.5 → 245.3 | −0.5% | 113.6 → 117.1 | +3.1% |
| U16 decode | 355.5 → 290.3 | −18.3% | 266.1 → 204.3 | −23.2% |
| 128 U16 decode | 8540.7 → 8747.7 | +2.4% | 7549.1 → 7583.4 | +0.5% |
| 32 Vector3 decode | 3346.0 → 3425.0 | +2.4% | 2441.1 → 2420.7 | −0.8% |
| Fixed encode | 526.1 → 519.4 | −1.3% | 343.0 → 346.2 | +0.9% |
| Fixed decode | 618.7 → 629.2 | +1.7% | 518.6 → 518.2 | −0.1% |

The 32-recipient broadcast harness measured server queueing and mock submission of 138 encoded bytes per recipient. The median of the final five 1,000-frame runs gave VM p50 of 51.3 → 44.7 µs and codegen p50 of 43.4 → 38.0 µs. Median p99 was 109.3 → 106.9 µs in VM and 155.7 → 154.1 µs with codegen. Each version ran separately. GC and host scheduling were uncontrolled. Recheck small regressions on dedicated hardware. No general speedup, heap savings or RTT change is implied.

The optional singleton UInt header reduces an eligible U16 NetStream buffer from 10 bytes to 6. A quantized 16-bit-per-axis vector carries 6 payload bytes versus 12 for the original Vector3 field. These sizes exclude Roblox framing and compression.

## Remaining work

- Run Studio import, strict analysis, multi-client delivery and disconnects, bandwidth capture, RTT and long-duration memory/GC tests. Include both default and compact settings. Review queue pressure with slow clients. The simulated clock cannot predict real dispatch budgets or network latency.
- Profile batch decoding and native scalar encoding again. A persistent send failure still blocks that peer's pending reliable queue until recovery or disconnect. Connections require application-level authorization and resync handling.
- No competitor ranking or 9.8 score is certified. The broader roadmap still includes generated serializers, additional Roblox datatypes and composite schemas, general buffer pooling, deadline scheduling and reproducible cross-library benchmarks. These are outside this beta's verified changes.
