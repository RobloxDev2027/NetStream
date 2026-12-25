# NetStream v6.3

**Typed, performance-oriented networking for Roblox.**

![Version](https://img.shields.io/badge/version-6.3.0--beta.1-blue)
![Language](https://img.shields.io/badge/language-Luau-00A2FF)
![Platform](https://img.shields.io/badge/platform-Roblox-lightgrey)
![Status](https://img.shields.io/badge/status-beta-orange)

NetStream v6 is a binary networking library built around explicit schemas, compact packet encoding, per-peer queues, and server-authoritative communication. It provides reliable and unreliable events, request/response calls, state replication, and server-controlled UI actions through one API.

**6.3.0-beta.1** is available for Studio testing. Install matching copies on both sides. See the [migration guide](MIGRATION.md), [changes](CHANGELOG.md), [test instructions](tests/README.md) and [verification report](VERIFICATION.md) before deployment.

## What's new in v6.3

- Opt-in `CompactUIntBatches` compares ordinary unsigned packet bytes with exact run-length, arithmetic progression and relative-bit encodings. Only genuinely smaller packets use tag 0xA9.
- Pack more logical samples into tight wire budgets without relaxing per-peer limits, pacing, queue admission, rate or server policy checks.
- Correct compact UInt singleton sends with small packet ceilings and preserve F32/F64 signed zero in state changes and deltas.
- Per-route `CompressBatch = false` keeps high-entropy or CPU-sensitive routes on ordinary encoding even when the feature is enabled globally.

```lua
local NetStream = require(game.ReplicatedStorage.NetStream)
NetStream.Configure({CompactUIntBatches = true})
local Samples = NetStream.Event("Samples", {
    Id = 60101,
    Schema = NetStream.Types.U16,
    From = "Server",
})
-- server: Samples:FireBatchClient(player, values)
-- client: Samples:ConnectBatch(function(values) ... end)

local RandomIds = NetStream.Event("RandomIds", {
    Id = 60102, Schema = NetStream.Types.U32,
    From = "Server", CompressBatch = false,
})
```

Configure both matched endpoints before registering routes; keep disabled by default during migration. 0xA9 includes the existing route ID, schema hash and logical sample count plus one mode byte. No external dependency is required. Encoded test fixture sizes:

| 128 U16 samples | Default | Compact | Reduction |
|---|---:|---:|---:|
| Repeated runs | 264 B | 22 B | 91.7% |
| Arithmetic ramp | 264 B | 12 B | 95.5% |
| Narrow range | 264 B | 61 B | 76.9% |
| Constant | 264 B | 13 B | 95.1% |
| Full-range random fixture | 264 B | 264 B | 0% |

Bytes exclude Roblox transport overhead. Encoding and decoding may cost more CPU; opt out of routes where bandwidth savings do not justify it. See [verification](VERIFICATION.md) for the measured tradeoff and [migration](MIGRATION.md) for wire details.

## What changes in v6.2

- Receive homogeneous batches through one queue entry while retaining the original per-message callbacks and server policy checks. Clients can opt into one frozen array per packet with `ConnectBatch`.
- Check the entire cross-route bundle against the receiver’s budgets before dispatch. Enable `CompactBundles` for shorter UInt entries on matched clients.
- Encode signed and unsigned variable-length integers, Vector2, Color3, UDim, UDim2, Rect, NumberRange and CFrame. Choose compressed colors or rotations explicitly.
- Index pending LatestOnly updates by route and share immutable broadcast entries. The [verification report](VERIFICATION.md) includes latency caveats and results from 100 simulated clients.

## Core v6 behavior

- Busy servers divide the heartbeat byte budget across active peers under pressure. A hard per-peer ceiling also applies to direct sends and manual flushes.
- Queued reliable events survive a failed send attempt. Monitor retry counters and handle backpressure when a destination stays blocked.
- Vector3 and unsigned batch decoding use specialized paths. Identical singleton broadcasts reuse one encoded payload for all eligible recipients.
- Server RPC handlers reject repeated request IDs per peer and route. Optional wide IDs extend the lifetime of busy sessions.

## Contents

- [Features](#features)
- [Installation](#installation)
- [Minimal example](#minimal-example)
- [Quick start](#quick-start)
- [Schema types](#schema-types)
- [Events and routing](#events-and-routing)
- [Batching and priority](#batching-and-priority)
- [Unreliable events](#unreliable-events)
- [Remote procedure calls](#remote-procedure-calls)
- [State replication](#state-replication)
- [SecureUI](#secureui)
- [Configuration](#configuration)
- [Diagnostics and codecs](#diagnostics-and-codecs)
- [Performance](#performance)
- [Security and integration guidelines](#security-and-integration-guidelines)
- [Troubleshooting](#troubleshooting)
- [Repository layout](#repository-layout)

## Features

| Feature | Description |
| --- | --- |
| Typed binary schemas | Explicit field widths, range encoding, optional fields and compact fixed-width values. |
| Reliable and unreliable events | Select the transport that matches the importance of each message. |
| Grouped packing | Amortize protocol headers across same-route messages. |
| Cross-route batching | Bundle eligible packets for different routes. |
| Priority scheduling | Background, Normal, High and Urgent queue priorities. |
| Inline and deferred dispatch | Optional inline callbacks and budgeted deferred processing. |
| Server policies | Validate and authorize client messages before dispatch. |
| RPC | Callback-based requests with cancellation, timeouts and pending-request limits. |
| State | Per-player snapshots, acknowledged revisions, delta updates and resynchronization. |
| SecureUI | Replicated view state and server-authorized, revision-aware commands. |
| Diagnostics | Encoded bytes, message and packet counters, queue depth and dispatch statistics. |

## Installation

### Roblox Studio

1. Locate [NetStream-v6.3.0-beta.1.rbxmx](NetStream-v6.3.0-beta.1.rbxmx) in this beta package.
2. In Studio, import the model using **Insert from File**.
3. Move the root ModuleScript into `ReplicatedStorage` and rename it to `NetStream`.
4. Keep the `Binary` child ModuleScript inside it.

```text
ReplicatedStorage
└── NetStream (ModuleScript)
    └── Binary (ModuleScript)
```

Do not create the transport RemoteEvents manually. NetStream initializes its transport when routes are registered.

### Rojo

Clone the repository and use the included `default.project.json`. The project maps `src/NetStream` into `ReplicatedStorage.NetStream`.

```sh
git clone https://github.com/RobloxDev2027/NetStream.git
cd NetStream
rojo serve
```

Connect the Rojo Studio plugin to the running server. For an existing Rojo project, merge the NetStream mapping into your project's ReplicatedStorage configuration rather than replacing your project.

## Minimal example

For a first test, create a ModuleScript named `Network` in ReplicatedStorage:

```lua
--!strict
local NetStream = require(game.ReplicatedStorage.NetStream)
local T = NetStream.Types

return NetStream.Event("Score", {
    Id = 1,
    From = "Server",
    Schema = {T.U32}
})
```

In a LocalScript, register the listener:

```lua
--!strict
local Score = require(game.ReplicatedStorage.Network)

Score:Connect(function(value: number)
    print("Score:", value)
end)
```

In a server Script, register the same route and send after the client has registered its listener:

```lua
--!strict
local Score = require(game.ReplicatedStorage.Network)

local Accepted = Score:FireAll(100)
print("Recipients accepted:", Accepted)
```

Run the server send from your game's client-ready handler or a server-side test action after the client is ready. The returned count is local acceptance, not delivery confirmation. This example is independent of the shop example below; assign unique route IDs if combining them.

## Quick start

This example sends a bounded purchase request from a client and returns the server's decision. The server owns the balance and price; the client cannot specify either.

Create a ModuleScript named `Network` in ReplicatedStorage. Require the same module from the client and server so route IDs, directions and schemas remain consistent.

### 1. Shared routes — ReplicatedStorage.Network

```lua
--!strict

local Storage = game:GetService("ReplicatedStorage")
local NetStream = require(Storage.NetStream)
local T = NetStream.Types

local Buy = NetStream.Event("Buy", {
    Id = 1,
    From = "Client",
    Schema = {T.U16},
    MaxPerSecond = 5,
    Burst = 3
})

local BuyResult = NetStream.Event("BuyResult", {
    Id = 2,
    From = "Server",
    Schema = {T.Bool, T.U32}
})

return {Buy = Buy, BuyResult = BuyResult}
```

### 2. Server — ServerScriptService.ShopServer

```lua
--!strict

local Storage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local NetStream = require(Storage.NetStream)
local Network = require(Storage.Network)

Storage:SetAttribute("ShopReady", false)

local Balances: {[Player]: number} = {}
local Prices: {[number]: number} = {[1] = 25, [2] = 50}

Players.PlayerRemoving:Connect(function(player)
    Balances[player] = nil
end)

NetStream.SetServerPolicy(Network.Buy, {
    Validate = function(player: Player, itemId: number): boolean
        return Prices[itemId] ~= nil
    end
})

Network.Buy:Connect(function(player: Player, itemId: number)
    local Price = Prices[itemId]
    local Balance = Balances[player] or 100
    local Success = false

    if Price ~= nil and Balance >= Price then
        Success = true
        Balance -= Price
        Balances[player] = Balance
        -- Grant the item using your server-owned inventory here.
    end

    Network.BuyResult:FireClient(player, Success, Balance)
end)

Storage:SetAttribute("ShopReady", true)
```

This is an in-memory example, not a persistent economy or a complete inventory system.

### 3. Client — StarterGui.ScreenGui.TextButton.LocalScript

```lua
--!strict

local Storage = game:GetService("ReplicatedStorage")
local Network = require(Storage.Network)
local Button = script.Parent :: TextButton

Network.BuyResult:Connect(function(success: boolean, balance: number)
    Button.Text = if success then "Purchased: " .. balance else "Not enough coins"
end)

Button.Activated:Connect(function()
    if Storage:GetAttribute("ShopReady") ~= true then return end

    if not Network.Buy:FireServer(1) then
        Button.Text = "Network busy"
    end
end)
```

The server receives the sending Player automatically. A client receives only the declared payload. A successful send return value indicates local acceptance or submission, not a server acknowledgment or successful purchase.

## Schema types

Access schema descriptors through `NetStream.Types`.

| Type | Payload representation |
| --- | --- |
| `T.UInt(bits)` | Unsigned integer, 1–32 bits. |
| `T.Int(bits)` | Signed integer, 1–32 bits. |
| `T.U8`, `T.U16`, `T.U32` | Unsigned 8-, 16-, 32-bit integers. |
| `T.I8`, `T.I16`, `T.I32` | Signed 8-, 16-, 32-bit integers. |
| `T.Range(min, max)` | Integer encoded relative to an inclusive range, up to 32 bits wide. |
| `T.Bool` | One bit. |
| `T.F32` | 32-bit floating-point value. |
| `T.F64` | 64-bit floating-point value. |
| `T.VarUInt` | Unsigned 32-bit value, 1–5 bytes using canonical base-128. |
| `T.VarInt` | Signed 32-bit value, 1–5 bytes using ZigZag and canonical base-128. |
| `T.Vector2` | Two float32 coordinates. |
| `T.Color3` | Three finite float32 components. |
| `T.Color3U8` | RGB rounded to 8 bits per channel. Inputs must be in [0, 1]. |
| `T.UDim`, `T.UDim2` | Each dimension uses a float32 scale and a signed 32-bit offset. |
| `T.NumberRange`, `T.Rect` | Ordered min and max, in 2 or 4 float32 components. |
| `T.CFrame` | Three position and nine rotation float32 values, 48 bytes. |
| `T.PackedCFrame` | Float32 position and a 47-bit rotation, 143 bits before padding. |
| `T.Vector3` | Three 32-bit floating-point components. |
| `T.QuantizedVector3(bits, fractionalBits)` | Three signed fixed-point components. Choose 2–24 bits per axis and 0–24 fractional bits. |
| `T.String` | 16-bit byte length followed by string bytes. |
| `T.Buffer` | 16-bit byte length followed by buffer bytes. |
| `T.Optional(type)` | Presence bit followed by the value if present. |

A schema can be one descriptor or a dense array of up to 64 descriptors. Field sizes are not complete packet sizes: headers, length prefixes, optional presence bits and final byte padding also matter. Variable-length values must fit configured packet limits.

```lua
local T = NetStream.Types
local Schema = {T.U32, T.Range(1, 10), T.Bool, T.Optional(T.String)}
```

Declare the same schema in the same order on both peers. Use `Range` when the legal value domain is smaller than a conventional integer width.

### Choosing a representation

Use VarUInt for values that usually fit below 128. VarInt uses one byte from −64 through 63. Both can exceed the four bytes of U32 or I32 when values are large. Decoding rejects truncated, overflowing and overlong integers. Fields can begin at any bit offset.

CFrame codecs accept finite positions and proper rotation matrices with row norm-squared, dot-product and determinant tolerances of 0.001. PackedCFrame stores the index of the largest absolute quaternion component and three signed, 15-bit quantized components. It reconstructs the omitted positive component after sign normalization. A standalone encoded frame occupies 26 bytes including standard framing, compared with 56 for CFrame. Select it for visuals that can tolerate angular error. The [test results](VERIFICATION.md) describe the observed error and pending Studio checks. Color3U8 has a per-channel rounding error up to 1/510 plus float32 rounding. Ordinary Color3 and CFrame remain separate choices.

### Choosing a position precision

For example, `T.QuantizedVector3(16, 5)` uses six payload bytes. Each axis covers −1024 through 1023.96875 in steps of 1/32. The maximum rounding error is 1/64 per axis, relative to the input Vector3. Values outside that interval raise an error. Use `T.Vector3` when you need the full range or precision.

For b bits and f fractional bits, let step = 2^(-f) and span = 2^(b-1-f). The range is [−span, span−step]. Rounding is to the nearest grid point with ties away from zero. State compares the original values before encoding. Two distinct inputs can therefore produce a revision with the same decoded position. The bulk array methods support the original Vector3 type only.

## Events and routing

`NetStream.Event(name, options)` registers a route and starts the transport if needed.

| Option | Meaning |
| --- | --- |
| `Id` | Required unique integer, 1–65535. |
| `Schema` | Required payload descriptor or descriptor array. |
| `From` | `"Client"` or `"Server"`; omit for bidirectional routes. Prefer explicit direction. |
| `Unreliable` | Use unreliable transport; defaults to false. |
| `Immediate` | Request immediate sending by default; defaults to false. |
| `Inline` | Allow inline callback dispatch; defaults to false. |
| `Priority` | Background, Normal, High or Urgent; defaults to Normal. |
| `LatestOnly` | Replace eligible queued stale values; requires unreliable transport. |
| `CompressBatch` | Set false to opt an eligible UInt route out of the globally enabled compact batch feature. |
| `MaxPerSecond` | Positive integer rate limit for client-originated traffic on the route. |
| `Burst` | Positive integer token bucket capacity; defaults to MaxPerSecond. |

Reserve IDs centrally. Ordinary events consume one ID, RPC and State reserve three consecutive IDs, and SecureUI reserves four.

### Sending and listeners

| Method | Side | Result |
| --- | --- | --- |
| `route:FireServer(...)` | Client | Boolean acceptance |
| `route:FireServerNow(...)` | Client | Boolean acceptance |
| `route:FireClient(player, ...)` | Server | Boolean acceptance |
| `route:FireClientNow(player, ...)` | Server | Boolean acceptance |
| `route:FireAll(...)` | Server | Count accepted |
| `route:FireExcept(player, ...)` | Server | Count accepted |
| `route:FireList(players, ...)` | Server | Count accepted |
| `route:FireSet(playerSet, ...)` | Server | Count accepted |
| `route:Connect(callback)` | Receiving side | Connection with Disconnect |
| `route:Once(callback)` | Receiving side | One-shot connection |
| `route:DisconnectAll()` | Either | Removes route listeners |
| `route:Inbox(capacity)` | Receiving side | Bounded polling inbox, capacity 1–256 |

```lua
local Connection = Route:Connect(function(value)
    print(value)
end)

Connection:Disconnect()
```

The listener above is client-side. Server callbacks receive `player` before the payload. Event listeners and policy predicates must not yield. For asynchronous work, explicitly hand off to a separate task after validation.

An inbox supports `Poll()`, `Count()`, `Dropped()` and `Disconnect()`. It drops the oldest entry when full; Poll returns a packed argument table or nil.

## Batching and priority

Use normal sends for routine gameplay updates. Reserve immediate sends for latency-sensitive actions; they attempt to flush promptly but still operate within transport and queue constraints. Inline dispatch is a separate receiving-side option and can fall back to deferred processing.

For a non-internal route with a single required UInt, Bool or Vector3 field (without LatestOnly), the optimized bulk-send API accepts an array of values:

```lua
local Samples = NetStream.Event("Samples", {
    Id = 10,
    From = "Server",
    Schema = {T.U16},
    Priority = "Normal"
})

-- Server: submit multiple values in one call.
local Accepted = Samples:FireBatchClient(player, {10, 20, 30, 40})
```

With `Connect`, the client registers the identical route and receives one callback per decoded value. Bulk sends also support `FireBatchServer`, `FireBatchClientNow` and `FireBatchServerNow`. Rate, queue and packet limits still apply.

### Receive one array per packet

For a client that processes many samples together, register the following listener on the same Samples route.

```lua
local subscription = Samples:ConnectBatch(function(values)
    for _, sample in values do
        print(sample)
    end
end)
```

Keep the batch callback synchronous and non-yielding. The array is frozen and can contain a single value. Packet boundaries can split or combine application sends. A batch subscription is exclusive and supports incoming client routes with a single required UInt, Bool or Vector3 field. Internal routes and LatestOnly are excluded. Disconnect the subscription before switching modes. Drain traffic before switching because pending messages are not transferred to a replacement subscription. Server handlers still receive one value at a time and validate each sample separately.

DispatchBacklog counts pending messages, while DispatchJobs counts physical queue entries. FlatPackets counts homogeneous multi-value decodes. BatchCallbacks counts packet callback invocations. A packet callback processes its whole array in one call and charges the slice for all of its messages. Large batches can exceed the remaining slice allowance in that call. Use ordinary listeners for per-value time slicing.

| Priority | Suggested usage |
| --- | --- |
| Background | Nonessential telemetry and low-urgency updates |
| Normal | General gameplay events |
| High | Important responsive gameplay updates |
| Urgent | Infrequent latency-sensitive actions |

Priority affects scheduling; it does not guarantee delivery order across different routes or bypass Roblox networking limits.

## Unreliable events

Use unreliable traffic for replaceable observations, not inventory, currency, purchases or other critical state.

Register this on both peers:

```lua
local Aim = NetStream.Unreliable("Aim", {
    Id = 20,
    From = "Client",
    Schema = {T.Vector3},
    LatestOnly = true,
    MaxPerSecond = 30,
    Burst = 10
})
```

Server:

```lua
NetStream.SetServerPolicy(Aim, {
    Validate = function(player: Player, direction: Vector3): boolean
        return direction.Magnitude <= 1.001
    end
})

Aim:Connect(function(player: Player, direction: Vector3)
    -- Treat the direction as an observation, not proof of a hit.
end)
```

Client: `Aim:FireServer(direction)`. Unreliable packets may be lost or arrive out of order. LatestOnly coalesces eligible pending values; it is not a guaranteed latest-value delivery protocol.

## Remote procedure calls

RPC uses asynchronous callbacks, not yielding remote invocations. Reserve three consecutive IDs per RPC. Register this once on each peer:

```lua
local GetPrice = NetStream.RPC("GetPrice", {
    Id = 100,
    Request = {T.U16},
    Response = {T.U32},
    Timeout = 5,
    MaxPerSecond = 5,
    Burst = 3
})
```

Server binding (authorization is required):

```lua
local Prices = {[1] = 25, [2] = 50}

GetPrice:Bind(function(player: Player, itemId: number): number
    return assert(Prices[itemId], "Unknown item")
end, function(player: Player, itemId: number): boolean
    return Prices[itemId] ~= nil
end)
```

Client request:

```lua
local Handle, Error = GetPrice:RequestServer(function(status, price)
    if status == "ok" then
        print("Price:", price)
    else
        warn("RPC:", status)
    end
end, 1)

if not Handle then
    warn("Request not accepted:", Error)
end
```

- `rpc:RequestClient(player, callback, ...)` sends a server-to-client request; bind its handler on the client without an authorization argument.
- A request handle exposes `Cancel()` and `IsPending()`.
- Local admission failures include busy, queue_full and exhausted. Callback statuses include ok, timeout, remote_error, cancelled, send_failed, disconnected and destroyed.
- RPC handlers must not yield. Authorization failure can result in a timeout rather than an application-level reply. Do not use a client RPC response as proof of entitlement or authoritative game state.

## State replication

`NetStream.State` maintains a server-owned record per player. It sends snapshots or smaller deltas when possible, tracks acknowledgments and retries, and allows resynchronization.

Register once on both peers:

```lua
local Profile = NetStream.State("Profile", {
    Id = 200,
    Schema = {T.U32, T.U16, T.Bool}
})
```

Server, after the client has registered its routes:

```lua
Profile:Set(player, 1500, 12, true)
```

Client:

```lua
local function Render(values, revision)
    print("Coins:", values[1])
    print("Level:", values[2])
    print("Premium:", values[3])
    print("Revision:", revision)
end

Profile:OnChanged(Render)

local Values, Revision = Profile:Get()
if Values then
    Render(Values, Revision)
end
```

| Method | Purpose |
| --- | --- |
| `state:Set(player, ...)` | Server sets the complete current tuple; returns revision. |
| `state:Get(player)` | Server reads the latest record. |
| `state:Get()` | Client reads local replicated values and revision. |
| `state:OnChanged(callback)` | Client installs a listener; nil clears it. |
| `state:Resync()` | Client requests a fresh snapshot. |

State supports 1–62 required, immutable fields; optional and buffer fields are not supported. Each State reserves three IDs. State replication is not persistent storage.

## SecureUI

SecureUI combines replicated view state with server-authorized UI actions. It checks revision and command sequence information to reject stale or replayed requests; it does not make the client or its interface trusted.

Register once on both peers:

```lua
local Counter = NetStream.SecureUI("Counter", {
    Id = 300,
    Schema = {T.U32},
    Actions = 1,
    MaxPerSecond = 8
})
```

Server:

```lua
Counter:Bind(function(player: Player, command: number, revision: number)
    local Values = Counter:Get(player)
    if Values then
        Counter:Set(player, Values[1] + 1)
    end
end, function(player: Player, command: number, values): boolean
    return command == 1 and values[1] < 100
end)

-- Initialize after this player's client has registered the routes.
Counter:Set(player, 0)
```

Client:

```lua
local function Increment()
    local Values, Revision = Counter:Get()
    if Values then
        Counter:Submit(Revision, 1)
    end
end

Counter:OnChanged(function(values, revision)
    print("Counter:", values[1])
end)
```

Call Increment from a button handler. Submit returns local acceptance, not confirmation. The authoritative view update is the result. Revalidate action-specific gameplay rules on the server. SecureUI reserves four consecutive IDs.

## Compact unsigned events

Enable this on **both** peers before creating routes, with the same version on each side.

```lua
NetStream.Configure({CompactUInt = true})
```

A singleton ordinary event with one required UInt field can use a four-byte header. The 0xA7 tag specifies a single unsigned value. The next two bytes carry the little-endian route ID and the last byte carries the exact bit width. Receivers check direction, transport, width, length, zero padding and the registered route. Other formats retain their existing headers. Internal routes and LatestOnly keep standard framing. Standalone codecs and multi-value batches use standard framing unless the separate CompactUIntBatches feature is enabled. Bundles have a separate switch. Compact singleton sends fit their actual packet length; queue byte estimates remain conservative. An older client rejects a compact frame. Roll out both copies together.

`NetStream.ClearCache()` invalidates the bounded descriptor and frozen-array caches. It leaves registered routes and accepted queue snapshots intact. CompactSent counts submitted compact packets. CompactReceived counts admitted compact packets.

### Compact bundles

Set `CompactBundles = true` on both ends alongside `CrossRouteBatching = true`. This switch is independent of CompactUInt and defaults to false. Reliable server-to-client UInt bundles use tag 0xA8, one byte of count, and one entry per message. Each entry has a little-endian 16-bit route ID, an 8-bit width and the unsigned value with zero padding. Only the required UInt schema with exactly that width can match. The receiver accepts standard 0xA6 bundles in either mode. A mismatched client rejects 0xA8. Eight U16 samples on eight different eligible routes occupy 42 encoded bytes compared with 74 in a standard bundle.

Admission covers the whole packet. If the rate, dispatch backlog or byte ceiling is exceeded, the receiver rejects the whole bundle before any callbacks run. This does not create a transaction for game code, roll back callbacks or guarantee application delivery. Check DispatchDrops, DispatchByteDrops and RateLimitedPackets. CompactBundlesSent and CompactBundlesReceived track the new format.

## Configuration

Defaults are designed around bounded queues and dispatch work. Configure both peers before registering routes, keeping packing options consistent. Change limits only after measuring your workload.

```lua
NetStream.Configure({
    GroupedPacking = true,
    CrossRouteBatching = true,
    DeferredDispatch = true,
    RequireServerPolicies = true,
    DispatchSlicesPerHeartbeat = 4,
    DispatchSliceSeconds = 0.0005
})
```

### Key defaults

| Option | Default |
| --- | ---: |
| CompactUInt | false |
| CompactUIntBatches | false |
| CompactBundles | false |
| GroupedPacking | true |
| CrossRouteBatching | true |
| DeferredDispatch | true |
| RequireServerPolicies | true |
| MaxPacketBytes | 4096 |
| MaxQueuedMessages | 512 |
| MaxQueuedBytes | 262144 |
| MaxGlobalQueuedMessages | 16384 |
| MaxGlobalQueuedBytes | 8388608 |
| MaxPacketsPerSecond | 240 |
| MaxMessagesPerSecond | 30000 |
| MaxBytesPerSecond | 2097152 |
| MaxPacketsPerFlush | 16 |
| MaxPacketsPerHeartbeat | 128 |
| MaxBytesPerHeartbeat | 262144 |
| MaxDispatchBacklog | 2048 |
| MaxPeerBacklog | 512 |
| MaxDispatchBytes | 8388608 |
| DispatchMaxPerSlice | 128 |
| DispatchSliceSeconds | 0.0005 |
| DispatchSlicesPerHeartbeat | 4 |
| AdaptiveScheduling | true |
| MaxPeerBytesPerHeartbeat | 67108864 |
| EarlyFlush | false |
| Profile | false |
| WideRPC | false |
| MaxPendingRPC | 512 |
| MaxPeerRPC | 32 |

These are library limits, not guaranteed throughput. Roblox transport constraints still apply. Avoid oversized unreliable payloads. Read the effective configuration with `NetStream.GetConfig()`.

## Diagnostics and codecs

```lua
local Stats = NetStream.GetStats()

print("Version:", NetStream.GetVersion())
print("Sent bytes:", Stats.SentBytes)
print("Received bytes:", Stats.ReceivedBytes)
print("Sent messages:", Stats.SentMessages)
print("Sent packets:", Stats.SentBatches)
print("Queued messages:", Stats.QueuedMessages)
print("Rejected:", Stats.Rejected)
print("Inline dispatches:", Stats.InlineDispatches)
print("Inline fallbacks:", Stats.InlineFallbacks)
```

Counters are local to each runtime and cumulative. Subtract two snapshots to measure a workload. SentBytes and ReceivedBytes track encoded NetStream buffers, not all underlying Roblox transport bytes. For route queue details, use `GetQueueStats(player)` on the server or `GetQueueStats()` on the client.

With `Profile = true`, subtract snapshots of `EncodeSeconds` (queued tuple and flat batches), `DecodeSeconds` (general decode), `QueueSeconds` (entire drain), `DispatchSeconds` and `DispatchWaitSeconds` (deferred jobs). Divide wait time by the change in `DispatchTimed` for mean queue delay. Timers overlap and exclude direct sends, specialized receive paths or inline callbacks where applicable. `HeapKiB` samples the entire VM. Compute rates from counter changes divided by elapsed seconds. `CacheHits`, `CacheMisses` and `CacheEvictions` describe frozen batches. `BroadcastReuses` counts shared packet sends. `PeerBudgetStops`, `PressureFrames`, `DeferredReliable` and `RetryStops` distinguish scheduling pressure from send failures.

The codec can also encode and decode a typed tuple without sending a message:

```lua
local Codec = NetStream.CreateCodec({T.U16, T.Bool}, 400)
local Encoded = Codec.Encode(42, true)
local Value, Enabled = Codec.Decode(Encoded)

print(buffer.len(Encoded), Value, Enabled)
```

`Codec.TryDecode(buffer)` returns success and a packed argument table, or false and an error string. It is not a networking call.

Other controls: `Start()`, `IsStarted()`, `Flush()`, `FlushTarget(player)` (server; omit player on client), and `Destroy()`. Destroy shuts down the shared library instance; do not call it just to disconnect one route.

For a codec with one required UInt, Bool or Vector3 field, `EncodeBatch(values)` accepts 1–255 dense values and creates a standard packet. `DecodeBatch(data)` returns a flat array. `TryDecodeBatch(data)` returns a success flag followed by the array or error. These standalone methods use the regular packet header with the codec route and schema. They do not handle compact transport frames.

## Performance

### v6.2 benchmark highlights

| Workload | v6.1 | v6.2 | Change |
| --- | ---: | ---: | ---: |
| U16 public decoding | 244 ns | 71 ns | 70.8% less time |
| 128-message dispatch | 96.66 µs | 74.83 µs | 22.6% less time |
| Broadcast throughput | 715K/s | 789K/s | 10.3% higher |
| Eight-route U16 bundle | 74 B | 42 B | 43.2% smaller |
| CFrame payload | 48 B | 18 B | 62.5% smaller |

Timings are standalone native Luau measurements, not live Roblox transport benchmarks. Compact bundles and PackedCFrame are opt-in; PackedCFrame is lossy. Interpreted broadcast p99 regressed by 6.8%. See the verification report for methodology and limitations.


The [benchmark report](VERIFICATION.md) compares the beta to v6.1.0-beta.1 under the standalone Luau CLI. Studio RTT and transport bandwidth remain unmeasured.

The protocol's standard single-route header is 8 bytes. Same-route U16 batching amortizes that header. Illustrative sizes for a single packet, excluding Roblox transport overhead:

| U16 messages | Raw payload | Encoded packet | Payload efficiency |
| ---: | ---: | ---: | ---: |
| 1 standard | 2 B | 10 B | 20.00% |
| 1 compact | 2 B | 6 B | 33.33% |
| 10 | 20 B | 28 B | 71.43% |
| 50 | 100 B | 108 B | 92.59% |
| 100 | 200 B | 208 B | 96.15% |
| 255 | 510 B | 518 B | 98.46% |

The bulk figures are theoretical, assuming all values fit in one same-route packet without fragmentation or cross-route framing. Actual size depends on schemas, rate limits, queue limits and packing decisions.

In a Studio RTT test of the previous v5.6.1-preview.1, individual U16 requests and echoes each reported 10 encoded bytes per direction. Observed RTT was generally around 49–51 ms, with isolated samples of 32.84 ms and 33.27 ms. The run disconnected before the planned final summary. These are observations from one environment, not a latency guarantee or a cross-library performance claim.

For meaningful comparisons, measure native transport RTT, warmed-up p50/p95/p99, delivered messages, encoded bytes per message, CPU and memory under equivalent workloads. A sequential ping-pong test does not establish maximum batching throughput.

## Security and integration guidelines

- Leave RequireServerPolicies enabled. Register server Validate and/or Authorize predicates for client-originated events. Predicates must return true and must not yield.
- Treat all client inputs as untrusted. Verify server-owned balances, permissions, cooldowns, range and game state before mutations.
- Keep callbacks short and non-yielding; hand off asynchronous work deliberately and revalidate before committing state.
- Use reliable routes for important data and explicit application acknowledgments where completion matters.
- Handle false send returns and RPC failures. Queue acceptance is not delivery confirmation.
- Register matching routes before sending and use a client-ready handshake when initial state matters. Avoid ID collisions and mixed protocol versions.
- Keep the Binary child with its parent ModuleScript and avoid loading duplicate library copies.
- NetStream provides schema validation and policy hooks, not encryption, anti-cheat guarantees or a substitute for game-specific security.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| Unknown route option | Verify the installed version and supported option spelling. |
| Conflicting route registration | Check IDs, names, schemas and all options for duplicates or mismatches. |
| Client messages are ignored | Check From, server policies, rate limits and listener registration. |
| Callback errors or missing results | Ensure callbacks and predicates do not yield; inspect CallbackErrors and YieldRejected. |
| Send returns false | Inspect queue limits, Rejected, SendFailures and GetQueueStats. |
| State not updating | Confirm server Set, client route registration, revision handling and OnChanged listener. |
| Startup fails | Confirm the same model version is installed on both sides and Binary is a child. |

## Repository layout

```text
NetStream/
├── src/
│   └── NetStream/
│       ├── init.lua
│       └── Binary.lua
├── NetStream-v6.3.0-beta.1.rbxmx
├── default.project.json
├── tests/
├── MIGRATION.md
├── CHANGELOG.md
├── VERIFICATION.md
└── README.md
```

The Luau files and Roblox model contain the beta implementation. No formal license has been added to this repository. For bugs or improvement suggestions, use [GitHub Issues](https://github.com/RobloxDev2027/NetStream/issues) and include the version, minimal reproduction, expected behavior and relevant diagnostic counters.
