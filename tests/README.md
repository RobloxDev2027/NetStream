# Reproduce the checks

Run from the package root with Python 3, Node.js and a Luau CLI supporting buffer bit operations, math.isfinite and vectors. Set the LUAU environment variable if the executable is outside PATH.

```sh
python tests/run.py --million --only-tests
python tests/run.py --million --only-tests --codegen
python tests/run.py --only-bench
python tests/run.py --only-bench --codegen
node tests/scheduler-model.test.js
python tests/export.py
```

The runner combines the module body with local Roblox service substitutes in a temporary file. The adapter uses a virtual clock, synchronous remote submission and a deferred callback list. The 32 recipients share one active client decoder. The rest exercise server fan-out and queue isolation. The two network passes select standard and wide IDs. The tests/v6 fixture is the v6.0.0-beta.1 baseline. The v5 fixture is isolated outside the Rojo tree. The standalone JavaScript model checks conceptual invariants only.

For live timing, use an empty Studio test place with the model in ReplicatedStorage. Install RTT.server.luau as a Script in ServerScriptService and RTT.client.luau as a LocalScript in StarterPlayerScripts. Start a local server with two clients. Reserve IDs 60000 and 60001. Each client measures 5 warm-ups and 100 attempts per mode with a two-second timeout. Both transports use the same U16 codec and validation predicate. Native calls omit NetStream scheduling and admission overhead. Run separately for v6.0 and v6.1 on fresh servers. Check counts before comparing quantiles. Remove both scripts after testing.

The million suites use fixed seeds 6101 and 619. The default runner omits these longer suites. Only the counters test changes module text, initializing IDs near exhaustion and state revisions near wrap. It fails if the expected injection points change. The other tests use the unmodified source. The 100-peer test inspects outbound buffers on simulated peers, then enables one active client for RPC and listener checks.

# Studio regression checklist

Use the 6.1.0-beta.1 model on server and clients; disable old copies. Configure before registering routes.

1. Start a local server with at least two clients. Register identical reliable U16 routes on all peers, including server policies for incoming client traffic.
2. In one server callback enqueue messages for client A, then call FireClientNow for client B. Confirm B receives its message, and A receives all queued messages. Repeat with FireBatchClientNow. Inspect GetStats().TargetFlushes and DirectScalars/DirectBatches.
3. With bounded packet/heartbeat limits, create pending traffic for several clients. Verify a packet that cannot fit the remaining byte window does not block smaller work for a different peer or alternate transport. Inspect BudgetBypasses and BudgetStops. Confirm reliable messages arrive in same-route order and queue totals return to zero.
4. Exercise UInt, Bool, Vector3, String, Buffer, Optional and multi-field schemas, including malformed/short headers and invalid counts using a disposable test place. Confirm malformed traffic does not dispatch and MalformedPackets increments.
5. Re-run the four-mode RTT test with 5 warmups and at least 50 measured exchanges per mode. Record RTT median/p95/p99, sent and received bytes, rejected and timeout counts. Use a native RemoteEvent baseline if comparing absolute latency.
6. Run sustained same-route batches and mixed-route broadcasts; compare throughput, memory, callback errors, rate-limit events, queue occupancy and delivery counts against v6.0.0-beta.1.
7. Repeat RPC cancellation, timeout, state acknowledgement/resync, player disconnect and SecureUI stale-action tests.

The Node scheduler reference test validates conceptual budget, isolation and accounting invariants only; it is not an engine integration test.

8. Repeat the RTT test after calling NetStream.Configure({CompactUInt=true}) before route registration on both peers. Confirm the NetStream U16 counter decreases from 10 to 6 bytes per eligible message. Native baseline uses standard codec frames. Capture real Roblox bandwidth separately.
9. Repeat a mixed-traffic session with at least two actual clients. Disconnect one client under load, confirm the other continues, and record retained heap and GC over a soak. Verify quantized positions around zero and at both endpoints before using them in gameplay.
