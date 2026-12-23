# NetStream 6.0.0-beta.1 verification

**Release decision — beta only.** Studio integration, real network behavior and production memory use remain open. No stable release was published.

## Baseline and scope

GitHub main at 1319dac98515d22a34f93c47cc7e0a2a13011a6a. Both 5.6.1 and 5.6.2 model exports were parsed. The 5.6.2 model matched the two baseline source files exactly. The v5 implementation is preserved in tests/v5 for comparison. The v6 XML export round-tripped both sources exactly. Studio import remains pending.

Review covered queue removal, pacing, budget bypasses, grouped and cross-route sends, registration, ingress, policies, listener lifetime, RPC completion, state, UI, encoding plans, wire validation, configuration, model packaging and historical timing notes.

| Finding | Action or residual risk |
|---|---|
| High • failed reliable submission removed accepted events | Keep rows, flat batches and bundles queued after an exception. Limit retry to a later frame. Persistent failures require operator attention. |
| High • duplicate authorized RPC could invoke a handler again | Reject non-increasing IDs per server route and player. New valid IDs still require application-level checks. |
| Medium • state stopped advancing past U32 | Skip zero and compare modular distances. Tested the receiving boundary with synthesized snapshots. |
| Medium • targeted sends could consume a full shared window | Account for peer spend across direct sends and queue recreation. Cap stressed queues at a sampled share. |
| Medium • dispatch pump could exceed its slice count | Count the heartbeat pump and preserve FIFO fallback. Non-yielding callbacks can still run too long. |
| Low • repeated encoding, per-job allocation and cache growth | Share private singleton broadcast packets, attach dispatch metadata to rows, compact in place and cap cached routes at 64. |

No unresolved critical or high defect was identified in the executed checks. This is a scoped review, with no independent security certification. Policy rejection, malformed inputs, route direction, rates and reserved routes remain enforced by the existing admission paths. Keep RequireServerPolicies enabled. Schema hashes detect mismatches and provide no authentication.

## Executed checks

- Luau CLI -O2, interpreted and --codegen. The same 1,611,720 assertions passed in each mode. They include individual batch elements, 1–32 bit unsigned widths, fixed and variable fields, nil and false, signed values, vectors, buffers, truncation, header mutations, padding and v5 comparisons. These are repeated checks across two modes, not independent extra cases.
- Both modes executed the actual module body against simulated services with WideRPC off and on. Each network run included 32 outbound peers, one receiving client, 201 additional routes, forced submission errors, cache eviction, mixed traffic, 10,000 stress frames with queue reconciliation, lost state updates and retries, policy rejection, rate controls, duplicate RPCs, cancellation, timeout, disconnect, destruction, listener removal, exceptions, yields and repeated UI actions. Simulated clock advanced about 209.5 seconds per run.
- Additional edge suite executed separately in each mode after capturing timings. It covers reentry, saturation, priority, revision wrap, late response isolation, RPC limits, send failure and destruction during dispatch. The combined runner now includes it.
- Node reference scheduler passed 100,004 model cases separately. It does not execute Luau or specify all adaptive behavior.
- Standalone luau-analyze reported no Binary diagnostics. Remaining init diagnostics concerned unavailable Roblox types, globals and the Studio module path. Studio strict checking remains pending.
- CLI executable SHA-256 was 672bf03aaff8a944d0f8a9fa68e131027ac3de97b1a6a29ce82fe22aab884562. Reproduction instructions are in tests/README.md.

## Timings

Raw results are in tests/vm.tsv and tests/native.tsv. The codec benchmark alternates execution order and uses the median of nine measured rounds after warm-up. Time is per call, including a whole batch when specified. Fixed encoding uses a prepared row. Negative changes mean less time.

| Workload | VM v5 → v6 ns | Change | Codegen v5 → v6 ns | Change |
|---|---:|---:|---:|---:|
| U16 encode | 336.5 → 290.8 | −13.6% | 161.3 → 139.6 | −13.4% |
| U16 decode | 499.6 → 413.4 | −17.2% | 356.1 → 369.4 | +3.7% |
| 128 U16 decode | 17,771 → 10,930 | −38.5% | 15,362 → 12,021 | −21.7% |
| 32 Vector3 decode | 8,523 → 3,949 | −53.7% | 7,022 → 3,882 | −44.7% |
| Fixed encode | 606.5 → 619.5 | +2.1% | 445.7 → 439.6 | −1.4% |
| Fixed decode | 763.6 → 770.5 | +0.9% | 710.5 → 716.4 | +0.8% |

Server-only benchmark sends one identical U16/string/boolean tuple to 32 simulated peers per frame. Each version ran six 1,000-frame rounds in sequence. Below are medians of the last five rounds per version. Times include submission and mock transport bookkeeping, excluding receive and actual networking.

| Mode | p50 µs | p95 µs | p99 µs | Messages/s |
|---|---:|---:|---:|---:|
| VM v5 | 80.9 | 176.2 | 280.7 | 329,556 |
| VM v6 | 62.0 | 123.8 | 294.7 | 430,151 |
| Codegen v5 | 47.5 | 151.2 | 952.8 | 370,581 |
| Codegen v6 | 38.8 | 102.8 | 208.7 | 639,247 |

Encoded size stayed at 138 bytes per recipient. One packet was submitted per message. Shared encoding saved repeated work without reducing wire size. VM p99 increased about 5%. Tail variation was large, especially with codegen. The cause is unresolved. Host scheduling and GC were uncontrolled. Repeat on dedicated hardware before drawing conclusions. Heap deltas crossed zero with collection. No allocation, GC or bandwidth reduction is established.

## Remaining release gates

Run Studio strict checking, import, multiplayer delivery, disconnect and soak tests with real scheduling and traffic. Measure RTT, tail regressions, CPU, GC and retained memory. Exercise the full sender counter limits, long-lived state recovery and persistent transport failures. The included Studio native comparison has not run. No Jolt, ByteNet, Zap or Blink comparison was performed.

The beta keeps the 8-byte format and existing bit-packed bool, optional, range, string and buffer paths. No automatic lossy quantization, new general delta format, shared mutable buffer pool or global schema cache was enabled. These would need workload evidence and, for format changes, coordinated migration. Existing state deltas use an encoded-size threshold with early exit. No calibrated CPU cost model is claimed. The profile counters cover selected paths only. No overall performance target is certified.
