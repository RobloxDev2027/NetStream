# Changelog

## 6.3.0-beta.1

- Fix compact UInt immediate, queued and broadcast sends when their actual singleton wire size fits the packet limit but the ordinary header does not.
- Preserve F32/F64 signed zero across state no-op checks and delta selection.
- Add opt-in CompactUIntBatches (0xA9) with exact run, progression and relative modes. Keep every ordinary route/schema and prior packet tag unchanged by default.
- Choose a larger logical batch only if the compressed packet fits the remaining wire budget and all original logical caps. Account actual compressed bytes, and add explicit per-route CompressBatch=false.
- Added deterministic malformed, mismatched client, retry, pressure, authorization and width tests; updated Studio test place.

## 6.2.0-beta.1

- Admit cross-route bundles as a unit under rate, message and byte pressure. Add optional 0xA8 framing for UInt bundles.
- Add validated flat decoding and ConnectBatch for clients. Retain per-item policy checks on server receive, per-message accounting and ordered callback dispatch.
- Add a direct unsigned CreateCodec decoder, standalone batch methods, canonical variable integers and nine Roblox field descriptors. Compressed color and rotation formats are explicit choices.
- Share non-replaceable broadcast entries and index queued LatestOnly replacements per route.
- Include a 100-client simulation with distinct client decoders, a Studio test place generator and benchmark fixtures based on 6.1.0-beta.1.

## 6.1.0-beta.1

- Restore rate credits on failed immediate sends by charging only successful submissions. Count UInt singletons on receipt.
- Verify all bundle route IDs, widths and signatures before dispatch. Release peer jobs on removal and detach listener references on disconnect.
- Check RPC and SecureUI minimum sizes before registering routes. Bound single-route batch sizes by configured peer backlog and message limits.
- Add opt-in four-byte UInt singleton headers and a quantized Vector3 field. Keep standard framing enabled by default.
- Accelerate scalar decoding and reuse complete broadcast frames without allocating a row list for every remaining peer. Bound immutable descriptor caching and add ClearCache.
- Include direct v6.0 comparisons, focused regressions, fault recovery, sender boundaries and six million workload operations. Studio verification is pending.

## 6.0.0-beta.1

- Add adaptive heartbeat shares, persistent per-frame peer spend, optional early flushes and a hard byte ceiling. Keep alternating transports and priority aging. Count a heartbeat dispatch slice against its configured budget.
- Retain failed queued reliable events and bundles until a later frame. Restore client pacing credit when deferring a failed queued send. Preserve separate RPC failure and state retry paths.
- Compact queue prefixes in place. Attach dispatch metadata to private rows. Limit temporary tuple storage to available entries. Delay state patch allocation until a changed field fits.
- Bound the frozen array cache at 64 route entries with FIFO replacement and weak input references. Reuse a singleton broadcast packet only for its own queued snapshot.
- Add fixed-width unsigned and aligned Vector3 decoding, direct scalar writes and exported event and request types. Keep the original schema hashes and eight-byte packet format.
- Enforce increasing authorized server RPC request IDs per route and peer. Offer optional extended IDs. Reuse the registered handler wrapper. Support state wraparound and isolate yielding state listeners.
- Add profiling, queue, cache and retry counters. Include the test adapter, CLI benchmarks and Studio RTT scripts. Move the transport to a separate v6 folder.

## 5.6.2-preview.1

- Fix targeted flushes stopping when an unrelated peer owns the global queue cursor.
- Enable immediate single and bulk sends when the destination has no queued work, even if other peers have pending work.
- Try both transport queues when one cannot fit the remaining heartbeat byte budget; continue visiting other peers within bounded scheduling limits.
- Avoid exception-based packet header checks on the receive hot path; preserve magic, size, route ID, count and schema hash validation.
- Add TargetFlushes and BudgetBypasses diagnostic counters.
- Preserve the existing 8-byte header, route options, schema encoding and public networking methods.

### Verification

100,004 deterministic reference-model cases passed (4 targeted cases plus 100,000 randomized scheduler cases). Source patch anchors and protocol constants checked. The reference model does not execute the Luau implementation. Roblox Studio execution, multiplayer load tests, fresh RTT/throughput and memory profiling are outstanding.

See [tests/README.md](tests/README.md) for Studio regression steps.
