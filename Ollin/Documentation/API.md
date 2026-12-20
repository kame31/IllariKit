# Swift API

Import `Ollin` and `IllariKit`. Call client, session and target methods on the main actor, as Ollin does in `setup()`, `draw()` and input callbacks. Keep the client alive for the life of the sketch. Resource handles refer to it weakly.

## Connect and refresh

```swift
let rig = Illari("http://127.0.0.1:9001/config.json", replyPort: 0, maxSendRate: 60)

override func setup() {
    extend(rig)
    rig.onReady { client in
        for room in client.rooms {
            print(room.name, room.slug, room.lights.map(\.name))
        }
    }
}
```

- `Illari(_ url: String, replyPort: Int = 0, maxSendRate: Double = 60)` starts asynchronous HTTP discovery. Zero asks the OS for an available UDP port. A fixed reply port must be free and distinct from the OSC destination.
- `configurationURL` is the requested URL. Optional `schemaVersion`, `ip` and `oscPort` describe the last validated snapshot. The client checks v1 fields, exact address grammar, slugs, references, ranges and aggregate capabilities before publishing it.
- `state: LoadState` is `.loading`, `.ready` or `.error(String)`. Ready means configuration and the local socket are available. `diagnostic: String?` records the latest client issue. Check Illari's monitor for server-side rejection.
- `onReady(_ callback: @escaping (Illari) -> Void)` runs once on success or immediately when ready. Use the supplied client and capture sketch references weakly. A failed load leaves callbacks pending until success or shutdown.
- `reload(_ url: String? = nil)` cancels the previous load and queued output. The previous resources remain inspectable on failure, with controls suspended until a successful reload. A changed endpoint invalidates handles. Stop an initiated session before changing endpoint or area. No state is replayed.
- `shutdown()` cancels work, clears callbacks and resources, requests Stop for a locally initiated session and closes UDP. The extension's `setup(_:)` and `beforeDraw(_:)` handle sketch attachment and replacement. Explicitly stop and confirm idle before quitting when release matters. Process crashes and packet loss can defeat cleanup.

In [command-line programs](../Examples/00-FirstLight/main.swift), use `try await rig.waitUntilReady()` to wait for discovery or catch a configuration error. Call `rig.flush()` after the last command to dispatch pending messages before exit. This bypasses the scheduled delay and does not confirm delivery. In a draw loop let the scheduler flush automatically.

## Discover and select

```swift
let warm = rig.select(rig.lights.filter { $0.capabilities.kelvin?.contains(2700) == true })
let mixed = rig.select(rig.room("study"), rig.light("desk-lamp"))
mixed.off(transition: 2)
warm.temperature(2700)
```

Use the slugs from your installation. The values above come from the [sample](../../Documentation/OSC/config.example.json).

| API on Illari or Realtime | Result |
|---|---|
| `lights`, `rooms` | Arrays of `Target` in discovery order, restricted to eligible resources for Realtime |
| `light(_ slug: String)`, `room(_ slug: String)` | Individual handles |
| `lights(_ slugs: String...)`, `rooms(_ slugs: String...)` | `Selection` by slug. Calling `lights()` or `rooms()` selects all in that namespace |
| `select(_ targets: Target...)`, `select(_ targets: [Target])` | Explicit selection including filtered arrays. An empty array stays empty |

A `Target` exposes `kind: TargetKind` (light, room or area), `slug`, `name`, `isRealtime`, `lights` (itself for a light), `scenes` and `capabilities`. Use the slug for identity. Display names can repeat. `Capabilities` exposes Boolean `power`, `brightness`, `color`, `gradient`, raw `colorTemperature: [Int]` and derived `kelvin: ClosedRange<Int>?`. Group flags are unions and Kelvin ranges are envelopes. Inspect individual members for narrower ranges or gaps.

`Controllable` exposes `selection` on both targets and selections. `Selection.targets` preserves the input. Execution checks each original scope before deduplicating. Larger scopes take precedence, with native rooms preferred over individual members. Only uncovered members of another partially overlapping selection are added. Unknown or stale targets, changed room membership, mixed clients or modes and ownership conflicts invalidate the selection. Unsupported fields or Kelvin values skip the affected resolved target with a diagnostic. Standard rooms delegate compatible-member behavior to Illari. Realtime groups require support from every member.

## Uniform control

Every method below accepts a final `transition: TimeInterval? = nil`. Omit it for Illari's Standard default or the next Realtime frame. Zero explicitly requests immediate output. Positive fractional seconds through 60 request a native transition or Illari interpolation. Durations are trailing float32 values except for named forms. Send a fade once.

| Call | Meaning |
|---|---|
| `on()`, `off()` | Enable or disable retained intent |
| `hue(_:)`, `saturation(_:)`, `lightness(_:)` | One normalized HSL component |
| `brightness(_:)`, `b(_:)` | Independent master gain |
| `hsl(h,s,l, brightness: gain)` | Complete HSL |
| `rgb(r,g,b, brightness: gain)`, `color(.orange, brightness: gain)` | sRGB or Ollin Color converted to HSL. Alpha is ignored |
| `temperature(2700, brightness: gain)` | Kelvin within the target's inclusive bounds |
| `set(_ update: Mutation)` | One named atomic update |

All numeric controls use `Double`. RGB, HSL and gain are finite 0...1. Hue is in turns, converted to degrees. S, L and gain become percentages. Optional `brightness` defaults to nil, selecting HSL or CT alone. Supplying it selects HSLB or CTB. A zero gain retains color. A positive gain or color alone does not explicitly request power.

```swift
let wall = rig.light("omniglow")
wall.set(.init(hsl: HSL(.orange), brightness: 0.12, power: true), transition: 1.5)
wall.set(.init(hue: 0.6, saturation: 0.8), transition: 0)
```

`HSL(h,s,l)` and `HSL(color)` expose `hue`, `saturation`, `lightness` and an opaque Ollin `color` for preview. `Mutation(hsl:hue:saturation:lightness:temperature:brightness:power:)` takes optional fields, all defaulting to nil. Use an HSL triple, individual components or Kelvin exclusively. Power is a Bool encoded as int32. Provide at least one field. Atomicity applies per OSC message.

## Scenes and spatial gradients

```swift
rig.room("study").scene("focus").activate(transition: 3)
wall.gradient([.red, .orange, .blue], brightness: 0.15, power: true)
wall.point(0.7, .blue)
wall.setPoint(0.7, .init(hue: 0.42), transition: 0.5)
wall.removePoint(0.7)
```

- A Standard room's `scenes: [RoomScene]` and `scene(_ slug: String)` use room-local identity. Each scene exposes `room`, `name`, `slug` and `activate(transition:)`. Each activation is a separate request.
- `gradient(_:brightness:power:transition:)` accepts `[Color]`, `[GradientStop]` or `IllariKit.Gradient`. Gain and power are optional. Either selects the named form. Only individual gradient lights accept these calls.
- `GradientStop(position, color)` and `GradientStop(position, hsl: value)` expose `position` and `hsl`. Construct a reusable curve with `try IllariKit.Gradient(stops)` or `try IllariKit.Gradient(colors: colors)`. Its `stops` have increasing positions quantized to 1/10000. Provide 2...64 distinct stops including 0 and 1. Array overloads report validation failures in diagnostics.
- `point(position, color, transition:)` inserts or replaces. `setPoint(position, mutation, transition:)` accepts only full or partial HSL. `removePoint(position, transition:)` removes a known interior point. Send a complete curve first. Local topology tracks requests, never device state. Replace the whole curve after packet loss, a scene, color mode or session change, reload or a move.

## Realtime

```swift
// In a Start button handler
rig.realtime.start()

// In draw(), while the operator wants output
if rig.realtime.isReady {
    rig.realtime.area.color(.orange, brightness: 0.15)
}

// In a Stop button handler
rig.realtime.stop()
```

`rig.realtime` exposes `hasArea`, `area`, `lights`, `rooms`, `snapshotState: String?`, `replyPort: Int?`, `state: SessionState`, `reason: String` and `isReady`. Guard `hasArea` before using the area. A snapshot of active maps to streaming for display only. Live states include idle, starting, streaming, stopping, error and `unknown(String)`. Reason strings pass through unchanged.

`start(timeout: TimeInterval = 10)` queries idle first, requests Start once and polls at roughly 2.5 Hz while pending. Check `isReady` asynchronously in draw. A fresh streaming reply is required after a local start. A foreign stream is observed only. `status(includeReplyPort: Bool = true)` requests a reply, optionally using the source port implicitly. While configured, the monitor polls every two seconds at idle and every second during streaming. Three seconds without a streaming update suspend output. After a timeout, stop locally initiated output and verify idle before retrying.

`stop()` cancels a pending preflight or requests Stop and fences output while waiting up to ten seconds for release. No session identifier exists on the wire. Coordinate senders and verify uncertain release in Illari. Keep the configured area fixed. An overlapping Standard room or scene is rejected in full. Explicit Standard controls outside the area remain available. Membership cannot reveal linked Entertainment channels. Illari can reject a partial channel group.

## Scheduling

`maxSendRate` defaults to 60 Hz and accepts finite values of at least 1. It bounds continuous flush cadence, not total datagrams across different targets. A scheduled task flushes final values even after draw stops. Independent fields survive coalescing. Identical recent samples are suppressed for up to 250 ms. Power, scene and point operations preserve invocation order. `cancelPendingUpdates()` discards the continuous tail when changing an interaction's scope. Reload and session changes invalidate affected queued work. Illari owns Bridge rate limiting. UDP can lose or reorder messages.
