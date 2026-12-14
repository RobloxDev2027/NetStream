# NetStreamV2

Version: **5.6.1-preview.1**

Modern typed networking for Roblox, with binary schemas, reliable and unreliable events, batching, priority scheduling, inline and deferred dispatch, server policies, RPC, authoritative state and SecureUI.

## Installation

Import `NetStreamV5-v5.6.1.rbxmx` into Roblox Studio, move the root ModuleScript to ReplicatedStorage and rename it to `NetStream` if desired. Keep its Binary child ModuleScript intact. Alternatively, use the sources in `src/NetStream/` with Rojo (init.lua is the parent ModuleScript).

## Status

This is a preview import of the existing model, not a new runtime-tested release. The Luau sources are extracted from the model without intentional code changes. Live multiplayer load testing and production readiness verification remain outstanding.
