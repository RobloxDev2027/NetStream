# Changelog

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
