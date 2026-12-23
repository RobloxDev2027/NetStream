# Moving from 5.6.2-preview.1 to 6.0.0-beta.1

1. Back up the existing NetStream module and test in a separate place. Replace the parent and Binary child together. The model filename follows the requested v6 convention. GetVersion() returns 6.0.0-beta.1.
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
