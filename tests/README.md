# Reproduce the checks

Run from the package root with Python 3, Node.js and a Luau CLI supporting buffer bit operations, math.isfinite and vectors. Set the LUAU environment variable if the executable is outside PATH.

```sh
python tests/run.py
python tests/run.py --codegen
node tests/scheduler-model.test.js
python tests/export.py
```

The runner combines the module body with local Roblox service substitutes in a temporary file. The adapter uses a virtual clock, synchronous remote submission and a deferred callback list. The 32 recipients share one active client decoder. The rest exercise server fan-out and queue isolation. The two network passes select standard and wide IDs. The v5 fixture is isolated outside the Rojo tree. The standalone JavaScript model checks conceptual invariants only.

For live timing, use an empty Studio test place with the model in ReplicatedStorage. Install RTT.server.luau as a Script in ServerScriptService and RTT.client.luau as a LocalScript in StarterPlayerScripts. Start a local server with two clients. Reserve IDs 60000 and 60001. Each client measures 5 warm-ups and 100 attempts per mode with a two-second timeout. Both transports use the same U16 codec and validation predicate. Native calls omit NetStream scheduling and admission overhead. Run separately for v5 and v6. Check counts before comparing quantiles. Remove both scripts after testing.

# Studio regression checklist

Use the 6.0.0-beta.1 model on server and clients; disable old copies. Configure before registering routes.

1. Start a local server with at least two clients. Register identical reliable U16 routes on all peers, including server policies for incoming client traffic.
2. In one server callback enqueue messages for client A, then call FireClientNow for client B. Confirm B receives its message, and A receives all queued messages. Repeat with FireBatchClientNow. Inspect GetStats().TargetFlushes and DirectScalars/DirectBatches.
3. With bounded packet/heartbeat limits, create pending traffic for several clients. Verify a packet that cannot fit the remaining byte window does not block smaller work for a different peer or alternate transport. Inspect BudgetBypasses and BudgetStops. Confirm reliable messages arrive in same-route order and queue totals return to zero.
4. Exercise UInt, Bool, Vector3, String, Buffer, Optional and multi-field schemas, including malformed/short headers and invalid counts using a disposable test place. Confirm malformed traffic does not dispatch and MalformedPackets increments.
5. Re-run the four-mode RTT test with 5 warmups and at least 50 measured exchanges per mode. Record RTT median/p95/p99, sent and received bytes, rejected and timeout counts. Use a native RemoteEvent baseline if comparing absolute latency.
6. Run sustained same-route batches and mixed-route broadcasts; compare throughput, memory, callback errors, rate-limit events, queue occupancy and delivery counts against v5.6.2-preview.1.
7. Repeat RPC cancellation, timeout, state acknowledgement/resync, player disconnect and SecureUI stale-action tests.

The Node scheduler reference test validates conceptual budget, isolation and accounting invariants only; it is not an engine integration test.
