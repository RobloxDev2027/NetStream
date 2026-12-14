# Studio regression checklist

Use the 5.6.2 model on server and clients; disable old copies. Configure before registering routes.

1. Start a local server with at least two clients. Register identical reliable U16 routes on all peers, including server policies for incoming client traffic.
2. In one server callback enqueue messages for client A, then call FireClientNow for client B. Confirm B receives its message, and A receives all queued messages. Repeat with FireBatchClientNow. Inspect GetStats().TargetFlushes and DirectScalars/DirectBatches.
3. With bounded packet/heartbeat limits, create pending traffic for several clients. Verify a packet that cannot fit the remaining byte window does not block smaller work for a different peer or alternate transport. Inspect BudgetBypasses and BudgetStops. Confirm reliable messages arrive in same-route order and queue totals return to zero.
4. Exercise UInt, Bool, Vector3, String, Buffer, Optional and multi-field schemas, including malformed/short headers and invalid counts using a disposable test place. Confirm malformed traffic does not dispatch and MalformedPackets increments.
5. Re-run the previous three-mode RTT test with 5 warmups and at least 50 measured exchanges per mode. Record RTT median/p95/p99, sent and received bytes, rejected and timeout counts. Use a native RemoteEvent baseline if comparing absolute latency.
6. Run sustained same-route batches and mixed-route broadcasts; compare throughput, memory, callback errors, rate-limit events, queue occupancy and delivery counts against v5.6.1.
7. Repeat RPC cancellation, timeout, state acknowledgement/resync, player disconnect and SecureUI stale-action tests. These subsystems were not redesigned in this patch.

The Node scheduler reference test validates conceptual budget, isolation and accounting invariants only; it is not an engine integration test.
