# Upgrade from 6.2.0-beta.1 to 6.3.0-beta.1

Replace **both** the NetStream parent and Binary child on server and clients in a disposable test place. Existing options, route IDs, signatures, standard headers, RPC and state layouts remain compatible. `CompactUIntBatches` defaults to false; all readers must run 6.3 before enabling it on either side. Configure before Start or route registration. `CompressBatch = false` on an event opts out a CPU-sensitive route even when compression is globally enabled. Keep route settings matched.

0xA9 retains the existing 8-byte header structure (tag, little-endian U16 route ID, U32 schema hash and U8 logical count). Only required single UInt, non-internal batch routes with at least two samples may use it. The mode byte is followed by:
- 1: repeated pairs of U8 run length and canonical VarUInt value, exactly summing to the logical count, with no consecutive identical run values;
- 2: canonical VarUInt first value and signed ZigZag VarInt step, checked for nonzero step and exact range;
- 3: U8 offset width, canonical VarUInt minimum and packed offsets (zero high padding; at least one zero offset). Width must fit the route.

Every selected compressed packet is strictly smaller than the ordinary equivalent. Receiver rejects malformed modes and logical counts before callbacks; original rate, peer backlog, global dispatch byte, direction, delivery and per-value policy checks remain. Queue accounting retains the conservative uncompressed estimate; actual wire meters use the sent length. A compressed send can fit more samples into the same wire window, but never more than the configured logical batch caps.

Monitor `CompactUIntBatchesSent`, `CompactUIntBatchesReceived`, and `CompactUIntBatchBytesSaved` (the latter compares successful compact packets to ordinary encoding for the same count). Keep high-entropy routes on ordinary packets. NetStream is not a guarantee of reliable application-level delivery; callbacks and admission can fail independently.

Roll back by disabling the feature everywhere before restoring the previous module pair in fresh servers. A 6.2 endpoint cannot read 0xA9. No persisted data migration is needed.

# Upgrade from 6.1.0-beta.1 to 6.2.0-beta.1

1. Replace NetStream and Binary together in a fresh server. Keep identical route declarations on both ends. Existing CompactUInt and WideRPC settings remain independent of CompactBundles.
2. Keep CompactBundles disabled while comparing results. Existing event schemas keep their standard encodings. A full receiver now rejects a complete cross-route packet when even one extra entry would exceed admission limits. Monitor dispatch and rate counters.
3. For client-side bulk processing, choose an unused incoming UInt, Bool or Vector3 route. ConnectBatch receives one immutable array per packet. Existing Connect handlers require no changes. One batch invocation can exceed a per-slice message target. Keep callbacks short.
4. Change both peers before using new field types or enabling CompactBundles. Legacy clients reject the new frame tag. Leave full CFrame or Color3 in place when quantization is unacceptable. Validate the new Roblox constructors in Studio before release.
5. To revert, restore the 6.1 schemas, replace batch listeners with ordinary listeners, remove new options, and deploy the previous two modules together. No persisted data is changed.

The historical instructions below describe earlier betas.

# From 6.0.0-beta.1 to 6.1.0-beta.1

1. Import NetStream-v6.1.0-beta.1.rbxmx as ReplicatedStorage.NetStream with its Binary child. Replace both sides together in a fresh test server. Keep CompactUInt off for the initial comparison.
2. Keep route IDs, names, schemas, directions and WideRPC settings aligned. Register all bundled routes before the server sends. A mismatched route now rejects the whole bundle before callbacks begin. Resource and policy limits still apply per entry.
3. Check RPC request and response minimum sizes against the packet, per-peer queue and global queue byte limits. SecureUI also checks its actual command width. Previously unusable registrations can now throw at setup.
4. Run the test checklist and check ReceivedBatches dashboards. Earlier builds missed ordinary unsigned singleton packets in this counter. ClearCache is optional.
5. Enable CompactUInt on both sides only after all clients have the new module. To use quantized positions, choose the range and precision explicitly and change the schema at both ends. Neither feature changes existing default wire bytes.
6. To roll back, restore original schemas and config and replace both copies with 6.0.0-beta.1 in a new server. There is no persistent data migration.

# Moving from 5.6.2-preview.1 to 6.0.0-beta.1

1. Back up the existing NetStream module and test in a separate place. Replace the parent and Binary child together. GetVersion() returns 6.0.0-beta.1.
2. Use the included Rojo mapping or import the model as ReplicatedStorage.NetStream. Deploy both sides together in a fresh server. The __NetStreamV6 folder isolates the transport. A v5 client waiting for __NetStreamV5 cannot connect to it. Do not rename transport folders or hot-swap one side.
3. Keep existing IDs, fields, directions and policies. Standard events retain the 8-byte header and scalar bundle framing. Existing RPC IDs remain unsigned 32-bit by default. Ensure identical WideRPC settings before any registration. A mismatch causes schema rejection and may time out calls.
4. Run the Studio checklist in tests/README.md and compare counters with a v5 session. Roll back by replacing both modules with the prior pair in fresh servers. The library does not migrate persisted game data.

## Settings and behavior

Configure before Start, Event or any route registration. All additions below are optional.

```lua
local NetStream = require(game.ReplicatedStorage.NetStream)
NetStream.Configure({
    AdaptiveScheduling = true,
    MaxPeerBytesPerHeartbeat = 32768,
    EarlyFlush = false,
    WideRPC = false,
    Profile = false,
})
```

- The peer ceiling must fit MaxPacketBytes. The default 64 MiB ceiling leaves the global budget in control. Under pressure with multiple queued peers the scheduler permits up to twice the even byte share, rounded up, with a one-packet floor. Set AdaptiveScheduling to false to disable that adjustment. Explicit ceilings still apply. Immediate calls may enqueue when credits run out.
- EarlyFlush requests one deferred drain per frame for Urgent sends or a queue reaching 75% of message capacity or the byte threshold. The threshold is one packet with several active peers and up to two packets with one. Charges use conservative queued sizes. This can trade batching efficiency for lower waiting time.
- A true return means local acceptance. Queued reliable events retry on later frames when the transport raises an error. A persistent error can stall that peer's reliable queue until disconnect or destruction. Direct send failures return false. RPC requests can finish with send_failed. State updates have their own backoff. Lossy traffic may be discarded. Receivers can still reject reliable traffic under admission limits. Monitor SendFailures, Rejected, DispatchDrops, RateLimitedPackets and CancelledQueuedMessages.
- The server accepts increasing authorized RPC IDs per peer and route. Avoid client module restarts within a connection. IDs never wrap back onto an old request. WideRPC uses exact positive integer F64 values up to 2^53−1, adding four bytes per request or reply. Both modes return exhausted at their limit. SecureUI still has a separate U32 sequence. Treat repeated actions with new IDs as an application-level idempotency problem.
- State skips revision zero and compares revisions within a half-range window. Keep an active client within 2^31 revisions of the server. State change listeners must finish synchronously. Defer long work explicitly. Server-side authorization must independently confirm every change to game data.
