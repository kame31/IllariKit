# Illari OSC

**Developer Reference · Illari by Lumos Ra**

Version 0.2 · 13 December 2026
Protocol status: control 0.2, name-based addressing, draft
Reference baseline: Illari 1.0 (20), engineering report dated 13 December 2026

Illari connects creative applications to physical light. Open Sound Control (OSC) lets you address Philips Hue lights, rooms, scenes and gradients from TouchDesigner, Max, openFrameworks, custom applications and other OSC-capable environments, without implementing Hue discovery, authentication, rate limiting or Entertainment transport yourself.

This reference describes the public sender-facing interface: setup, address grammar, data types, color and spatial models, transport behavior, session lifecycle and integration patterns. It applies to human developers and automated agents alike.

**Breaking change.** Numeric resource segments are rejected. Regenerate installation-specific examples from the Address Space export and replace previous paths in clients. Bridge configurations remain unchanged. The generated snapshot is authoritative for assignments on this installation.

## Contents

1. [Quick start](#1-quick-start)
2. [Standard and Realtime Control](#2-standard-and-realtime-control)
3. [Address Space and resource identity](#3-address-space-and-resource-identity)
4. [OSC transport and message format](#4-osc-transport-and-message-format)
5. [Argument types and ranges](#5-argument-types-and-ranges)
6. [Complete command reference](#6-complete-command-reference)
7. [Color, brightness and power](#7-color-brightness-and-power)
8. [Transition Time](#8-transition-time)
9. [Spatial gradients](#9-spatial-gradients)
10. [Standard Control scheduling](#10-standard-control-scheduling)
11. [Realtime sessions](#11-realtime-sessions)
12. [Hybrid control and ownership](#12-hybrid-control-and-ownership)
13. [Discovery, exports and diagnostics](#13-discovery-exports-and-diagnostics)
14. [Creative coding integration](#14-creative-coding-integration)
15. [Failure handling and troubleshooting](#15-failure-handling-and-troubleshooting)
16. [Compatibility and validated limits](#16-compatibility-and-validated-limits)
17. [Integration checklist](#17-integration-checklist)

## 1. Quick start

### 1.1 Requirements

- Illari with the OSC extension, running on a supported Apple device. A Mac is the recommended installation host.
- A compatible Philips Hue Bridge connected and authorized in Illari, with at least one controllable light.
- An OSC 1.0 sender supporting UDP, int32, float32 and strings.
- For Realtime Control: a compatible Entertainment Area and additional local Entertainment authorization.
- For a remote sender: a trusted local network and connectivity to the Illari host.

The sender talks to **Illari**, not directly to the Hue Bridge. It does not need any Hue credentials.

### 1.2 Enable OSC

1. Connect your bridge in Illari and confirm ordinary lighting control works.
2. Open **Settings → Extensions → OSC**.
3. Enable the OSC server. It is disabled by default.
4. Select **Local** for a sender on the same machine, or **Network** (default) for a sender on another trusted device.
5. Copy the endpoint shown in the app. Default local endpoint: IPv4 address `127.0.0.1`, UDP port `9000`. Both examples and client configuration must use the actual configured port.
6. Open Performance Monitor and export the Address Space as Markdown or JSON. Choose a color-capable light and inspect its operations.
7. Send a low-intensity test command; inspect Message Monitor and the actual light.

The endpoint is a dedicated Illari OSC listener. It has no additional `/illari` prefix. Do not send these messages to the bridge IP or its Entertainment UDP port.

### 1.3 First message

The following notation is used throughout this document: an address followed by its ordered OSC arguments. It is not a textual UDP payload, shell command or JSON. An OSC library must encode the binary OSC message.

All names in example addresses are **illustrative slugs**. Replace them with the verified address segments from your own Address Space. Assume Desk Lamp supports HSL, CT and brightness, and Gradient Strip supports gradients. The room and scene segments identify a room and a scene within that room.

```text
/light/desk-lamp/set "power" 1 "hsl" 25.0 100.0 50.0 "brightness" 4.0 "transition" 1.0
```

This is a single logical mutation: enable output, set a warm orange color, set low gain, and request a one-second transition. The explicit power field makes the example independent of whether the light was previously off.

```text
/light/desk-lamp/ctb 2300.0 4.0 0.75
/light/desk-lamp/off 1.0
```

The first message selects warm white and 4% gain over 750 ms. The second requests a one-second fade to off. Send them at separate times if the first should remain visible. A transition duration is not a wait instruction.

No Entertainment Area is required for these Standard messages.

## 2. Standard and Realtime Control

Illari exposes one logical control language with two explicit modes.

| | Standard Control | Realtime Control |
|---|---|---|
| Address namespace | `/light/…`, `/room/…` | `/stream/light/…`, `/stream/room/…`, `/stream/area/…` |
| Bridge transport | Hue REST v2 | Hue Entertainment v2 |
| Best for | State changes, scenes, room orchestration, native fades | Generative animation, spatial patterns, audiovisual and continuous control |
| Requires active stream | No | Yes |
| Target scope | Eligible lights and rooms not reserved by a conflicting owner | Active, explicitly selected Entertainment Area |
| Transition when omitted | Illari's configured Default Transition Time | Next scheduled frame, no additional interpolation |
| Transition when positive | Native bridge/device transition | Illari-generated interpolation |
| Scenes | Supported | Not supported |
| High-rate OSC input | Coalesced into rate-limited state changes | Sampled into scheduled complete frames |

```text
/light/desk-lamp/hslb        180.0 100.0 50.0 20.0 2.0
/stream/light/desk-lamp/hslb 180.0 100.0 50.0 20.0 2.0
```

Both request the same logical color, gain and duration. Only the transport namespace differs. Physical output may differ due to color mapping, native dimming and device characteristics.

- Unprefixed commands always use Standard Control.
- The `/stream` prefix explicitly selects Realtime Control.
- Realtime never starts implicitly or silently falls back to REST.
- Standard never silently moves an operation into a live stream.
- Both modes can coexist for non-overlapping targets.

## 3. Address Space and resource identity

### 3.1 Address structure

| Target | Standard address template | Realtime address template |
|---|---|---|
| Individual light | `/light/{light}/{operation}` | `/stream/light/{light}/{operation}` |
| Room | `/room/{room}/{operation}` | `/stream/room/{room}/{operation}` |
| Scene | `/room/{room}/scene/{scene}/activate` | Not supported |
| Entire selected area | Not applicable | `/stream/area/{operation}` |
| Gradient light | `/light/{light}/gradient/{operation}` | `/stream/light/{light}/gradient/{operation}` |
| Session lifecycle | Not applicable | `/stream/start`, `/stream/stop`, `/stream/status` |

Braces describe placeholders and are not sent. Use the canonical lowercase, hyphen-separated name segment shown in Address Space for each light, room or scene. Addresses are exact, including spelling, separators and case. Examples use singular `light` and `room`. Do not send raw display names containing spaces, wildcard patterns, Hue UUIDs, obsolete numeric target IDs, gradient point indices or Entertainment channel numbers.

### 3.2 Name-based addressing

Addresses are derived from the names assigned to lights, rooms and scenes in Hue/Illari. Illari generates a normalized, URL-like segment called a **slug** and maps it internally to the stable physical resource. There is no requirement for clients to discover, maintain or submit a numerical resource ID.

| Display name | Canonical segment (typical) | Example |
|---|---|---|
| Desk Lamp | `desk-lamp` | `/light/desk-lamp/hsl` |
| Living Room | `living-room` | `/room/living-room/brightness` |
| Warm Evening (scene in Living Room) | `warm-evening` | `/room/living-room/scene/warm-evening/activate` |
| Gradient Strip | `gradient-strip` | `/stream/light/gradient-strip/gradient/hsl` |
| Küche | `kuche` | `/room/kuche/on` |

The displayed name remains unchanged in the app.

**Normalization contract for the revised protocol:**

1. Normalize with a deterministic, locale-independent process; transliterate Unicode to Latin where possible, remove diacritics, and lowercase. For example, `Küche` becomes `kuche` and `Straße` becomes `strasse`.
2. Replace runs of whitespace, punctuation and other characters outside ASCII a–z and 0–9 with a single hyphen. Trim leading/trailing hyphens. OSC-reserved characters such as slash, wildcard and pattern syntax are never part of a segment.
3. Produce a nonempty segment containing ASCII lowercase letters, digits and separating hyphens. If normalization yields no usable characters, fall back to the resource type (`light`, `room` or `scene`). If the result is digits only, prefix the type and a hyphen (for example `light-123`).
4. Limit each final segment to 48 ASCII characters, including any uniqueness suffix, so even a full room/scene path fits within the 128-character address limit. Trim separators after truncation and reserve suffix space as needed.
5. Ensure uniqueness in its namespace. Persist the assigned mapping. Use the generated segment rather than trying to reproduce transliteration, truncation or collision handling in every client.

Ordinary unique names require no suffix: Desk Lamp simply becomes `desk-lamp`.

### 3.3 Collisions and scope

Lights share one light-name namespace; rooms share a separate room-name namespace. Scenes share a name namespace within their owning room. A lamp and a room can therefore have the same slug, and different rooms can each contain a scene called Relax.

Duplicate or normalized-equivalent names must never control multiple resources or select a resource arbitrarily. The registry allocates readable suffixes when needed: for example, two lights both called Desk Lamp become `desk-lamp` and `desk-lamp-2`. Further collisions use the next available suffix. Literal suffixed names also participate in the same uniqueness check. Suffixes are assigned once and not renumbered as the inventory changes. Initial allocations use a deterministic underlying resource ordering. The Address Space shows the exact resulting address next to the original display name.

Examples:

```text
/light/desk-lamp/hsl 30.0 100.0 50.0
/light/desk-lamp-2/hsl 240.0 100.0 50.0
/room/living-room/scene/relax/activate
/room/bedroom/scene/relax/activate
```

A room name remains a single segment; light addresses remain flat (no extra room segment). The scene's room segment supplies its scope. There is no need for a separate address-space format for Realtime.

### 3.4 Identity, renaming and migration

Internally, Illari retains stable bridge/resource identity, including the scene's owning room. Neither a slug nor a display name becomes the coordinator's physical-resource key. The mapping survives app restart, sorting, inventory refresh and unrelated area-membership changes. No duplicate resource state is created by changing a public address.

- If a display name changes but normalizes to the same base segment, the existing address remains unchanged.
- If a rename changes the normalized base, Illari allocates the new canonical name, resolves any collision and publishes the changed address. Copy the updated address into your sketch. A room rename also changes the room prefix of its scene addresses.
- The old segment is retired, rather than silently redirected to a different resource. Deleted resources' names are reserved; names previously assigned to one resource must not be automatically reassigned to another, even across a bridge change. A resource returning to its own former name may reclaim its own reserved segment. Scenes' reservations are scoped by stable room identity.
- Existing pending work is resolved to its original internal resource at acceptance, not re-resolved by a name at dispatch. Existing ownership, scene membership, availability and handoff rules continue to apply.
- Resource mappings are installation-specific. Verify the reference on another installation, after a renamed target or room, or after a bridge replacement. A familiar name alone is not proof of identity.
- The initial numeric public addresses are superseded; no public numeric alias or hidden fallback is included in this revised protocol. This is a pre-release breaking address change; update existing sketches and export snapshots. Numeric values in OSC arguments (color, gain, power, counts, time, position and reply ports) are unaffected.

This policy deliberately favors predictable routing over automatically recycling attractive names. In ambiguous or stale cases, Illari rejects the request rather than illuminating the wrong light. Client code should normally use the canonical segment exported by Illari, not implement a separate slug allocator.

A **room** refers to the associated physical member lights. A **scene** is a native saved scene in its owning room, not a description of color values sent over OSC. An **area** is the selected Entertainment configuration, not a room-name segment.

Use an individual light for gradient operations. There is no implicit spatial gradient extending across a mixed room or the entire Entertainment Area.

## 4. OSC transport and message format

### 4.1 UDP and encoding

- OSC 1.0 over UDP. Use a normal OSC encoder/decoder; do not send plain-text command lines.
- Accepted OSC argument types: int32 (`i`), float32 (`f`) and ASCII string (`s`).
- Use float32 for numeric color, gain, time and position values, int32 for power, explicit counts and reply ports, and strings for named keys.
- Prefer exact declared types even if an installed parser permits integer values in float positions.
- Do not send OSC doubles, int64, booleans, blobs, arrays or other unlisted types.
- Immediate OSC bundles are supported. Order within an accepted immediate bundle is preserved by the controller. Future-timetag scheduling and clock synchronization are not supported. A bundle is not a physical transaction across lights.
- UDP may lose, duplicate or reorder datagrams. Illari uses accepted message order, not a guaranteed sender sequence. Send a final state and preferably verify it; no exactly-once delivery guarantee exists.

### 4.2 Listener limits

Current implementation profile reported on 13 December 2026:

| Limit | Value |
|---|---:|
| Maximum OSC datagram | 8192 bytes |
| Bundle nesting depth | 4 |
| Messages per packet | 64 |
| Arguments per message | 272 |
| Address length | 128 characters |
| String argument length | 32 characters |
| Input packet admission | 1000 packets/s |
| Input command admission | 2000 commands/s |
| Session status reply rate | 8/s |

These are admission limits, not target sending rates or promises of throughput. Prefer compact messages, modest polling and bounded sender traffic. Malformed, oversized or excessive input may be rejected or dropped. Avoid large bundles or network fragmentation where possible.

### 4.3 Network access and trust

Local uses the loopback address. Network permits access over the trusted LAN; current LAN binding is IPv4 wildcard, and the displayed interface address is a suggestion when multiple network interfaces exist. Verify connectivity to that address.

OSC commands are not authenticated by a Hue application key and the OSC input itself is not the encrypted Hue Entertainment link. A reachable LAN sender can control exposed lighting and session operations. Use an isolated/trusted network, do not forward the OSC port to the internet, and restrict access at the network layer.

The OSC interface does not expose credential retrieval, bridge pairing, area creation/editing or arbitrary configuration changes. Perform those operations locally through Illari.

## 5. Argument types and ranges

| Symbol | Meaning | Wire type | Unit / allowed range |
|---|---|---|---|
| H | Hue | float32 | Degrees; finite values wrap modulo 360 to [0, 360) |
| S | Saturation | float32 | 0–100% |
| L | HSL Lightness | float32 | 0–100%; color component, not master brightness |
| B | Brightness | float32 | 0–100%; independent output gain |
| CT | Color Temperature | float32 | Positive Kelvin within target capability |
| T | Transition Time | float32 | 0–60 seconds, fractional values allowed |
| P | Gradient position | float32 | 0–1, quantized to 1/10000 |
| Power | Output enable | int32 | 0 = off, 1 = on |
| N | Gradient stop count | int32 | 2–64, only where explicitly required |
| replyPort | Status response port | int32 | 1–65535 |
| key | Named command field | string | Exact supported ASCII key |

The public color values are **not** normalized to 0–1 except gradient position. CT is **Kelvin**, not Celsius, mirek, RGB, XY or degrees of hue. Time is **seconds**, not milliseconds.

Use finite numbers and respect advertised ranges. Invalid values, unsupported operations and ambiguous states can be rejected. Hue wraps; do not rely on automatic clipping of S/L/B/P/T. Use the target's exported CT range, including room-member compatibility. The design allows hardware-range CT clamping when the effective value is reported; check the installed implementation's behavior rather than depending on out-of-range input.

In signatures:
- Spaces separate OSC arguments.
- Square brackets mean an optional argument; they are not transmitted.
- Parenthesized groups describe repeated arguments, not OSC arrays.
- Quoted values represent OSC strings. The quotes are not part of the encoded string.
- Decimal literals show intended float32 values; whole-number power/count/port values show int32.

## 6. Complete command reference

The tables consolidate the operation families in the concept contract and implementation report. Verify the installed Address Space before relying on an operation on a particular target or build. Defined does not mean currently available.

### 6.1 Uniform commands

Let `BASE` be one of:

- `/light/{light}`
- `/room/{room}`
- `/stream/light/{light}`
- `/stream/room/{room}`
- `/stream/area`

Append the suffix to BASE. Uniform commands are capability-dependent. Realtime commands additionally require an owned, ready session and correct membership.

| Category | Suffix | Arguments | Effect |
|---|---|---|---|
| Power | `/on` | [T] | Enable output using retained valid state |
| Power | `/off` | [T] | Disable output |
| Color | `/hue` | H [T] | Change only HSL hue |
| Color | `/saturation` | S [T] | Change only HSL saturation |
| Color | `/lightness` | L [T] | Change only HSL lightness |
| Color | `/hsl` | H S L [T] | Set complete uniform HSL color |
| Color | `/ct` | CT [T] | Select uniform color temperature |
| Intensity | `/brightness` | B [T] | Change only master output gain |
| Intensity | `/b` | B [T] | Exact brightness alias |
| Combined | `/hslb` | H S L B [T] | Set HSL and master gain in one mutation |
| Combined | `/ctb` | CT B [T] | Set color temperature and master gain in one mutation |
| Combined | `/set` | Named key/value groups | Apply compatible selected fields together |

Examples:

```text
/light/desk-lamp/on 1.0
/light/desk-lamp/hsl 35.0 85.0 50.0
/light/desk-lamp/hue 200.0 0.5
/light/desk-lamp/saturation 70.0
/light/desk-lamp/lightness 65.0
/light/desk-lamp/brightness 12.0 2.0
/room/living-room/ctb 2700.0 15.0 3.5
/room/living-room/off 3.0
/stream/area/hslb 220.0 90.0 50.0 10.0 1.5
```

Partial HSL uses the fallback rules below. Standard room commands apply each field to capable lights. For example, HSLB controls color and brightness on a color lamp, brightness alone on a dimmer and neither on a smart plug. Explicit power also switches plugs. Use a full HSL value when a color lamp has no uniform HSL basis. Native group writes are preferred when all applicable values agree. Different gamuts, temperature clamps, power states or overlapping commands may require separate writes. Single lights and Realtime targets still require full support.

### 6.2 Flexible combined command: /set

Use named fields if you want to send an arbitrary compatible combination without separate messages.

```text
BASE/set key value(s) [key value(s)] ...
```

| Key (string) | Following values |
|---|---|
| `"hue"` | H |
| `"saturation"` | S |
| `"lightness"` | L |
| `"hsl"` | H S L |
| `"brightness"` or `"b"` | B |
| `"ct"` | CT |
| `"power"` | Power (int32) |
| `"transition"` | T |

Fields may appear in any order. Only the fields included in the mutation are changed. The transition is expressed by its named key, not an unlabelled trailing number. Combined fields share the specified transition for that mutation.

```text
/light/desk-lamp/set "brightness" 20.0 "transition" 1.5
/light/desk-lamp/set "hsl" 180.0 100.0 50.0 "b" 12.0
/light/desk-lamp/set "ct" 2300.0 "brightness" 8.0 "transition" 2.0
/light/desk-lamp/set "power" 1 "ct" 2700.0 "b" 6.0 "transition" 0.75
/light/desk-lamp/set "hue" 210.0 "saturation" 80.0
/stream/area/set "power" 1 "hsl" 200.0 80.0 50.0 "brightness" 10.0
```

The following combinations are invalid:

- Unknown keys; incorrect type, arity or range.
- Duplicate or equivalent keys, including both brightness and b.
- A full HSL value together with hue, saturation or lightness.
- CT together with HSL or any individual HSL component.
- A transition without an actual state field, an empty mutation, or an ambiguous partial color.

```text
# Invalid: conflicting modes
/light/desk-lamp/set "hsl" 180.0 100.0 50.0 "ct" 2700.0

# Invalid: duplicate gain
/light/desk-lamp/set "b" 10.0 "brightness" 25.0

# Invalid: unlabelled transition
/light/desk-lamp/set "brightness" 10.0 2.0
```

The controller validates a mutation before changing its logical state. Prefer combined commands for related fields. HSLB and CTB represent the same logical mutation as the equivalent named form. Illari can combine compatible values into a single native request; a logical atomic operation does not guarantee simultaneous optical completion across several devices.

### 6.3 Scene activation (Standard only)

```text
/room/{room}/scene/{scene}/activate [T]
```

```text
/room/living-room/scene/relax/activate
/room/living-room/scene/energize/activate 5.0
```

Recalls the actual saved native scene with optional transition. Scene address names are room-local; verify both the room and scene segments together. Scene activation is a discrete action, not a continuous sample. There is no OSC command to create or edit scenes in this interface. Do not animate through repeated scene recall or attempt a `/stream/…/scene/…` command. A scene touching stream-owned or otherwise reserved resources is rejected.

### 6.4 Gradient commands (individual gradient light only)

Let GBASE be `/light/{light}/gradient` or `/stream/light/{light}/gradient`.

| Suffix | Arguments |
|---|---|
| `/hsl` | (P H S L) repeated 2–64 times [T] |
| `/set` | `"hsl"` N (P H S L) repeated N times, with optional named brightness/b, power and transition fields |
| `/point/hsl` | P H S L [T] |
| `/point/set` | P followed by compatible named HSL fields and optional transition |
| `/point/remove` | P [T] |

See [Spatial gradients](#9-spatial-gradients) for the required endpoint and point-edit rules. Uniform brightness, power, and transition semantics apply to the entire light; no standalone point B or CT command is specified.

### 6.5 Stream session commands

These are lifecycle operations, not light mutations.

| Address | Arguments | Purpose |
|---|---|---|
| `/stream/start` | None | Request the explicitly selected area to start |
| `/stream/stop` | None | Request Illari's owned session to stop |
| `/stream/status` | [replyPort:int32] | Query session state and reason |

Response:

```text
/stream/status <state:string> <reasonCode:string>
```

The reply is addressed to the request source host; a supplied reply port selects the destination port on that host. If omitted, the concept contract returns to the source port; an explicit listen port is recommended. Start and Stop cannot take a transition argument or area ID. Session configuration is local in Illari.

There is no general ACK, readback, wildcard discovery or subscription endpoint in this initial interface.

## 7. Color, brightness and power

### 7.1 HSL is a color model

- Hue is an angular color coordinate. 0° = red, 120° = green, 240° = blue.
- Saturation controls colorfulness. At S=0, hue has no visible effect.
- HSL Lightness controls the color mixture: L=0 is black, L=100 is white, and L=50 expresses the fully saturated hue when S=100.
- Brightness B is an independent master gain applied to the color output.

For example:

| Command | Logical result |
|---|---|
| `/light/desk-lamp/hslb 0.0 100.0 50.0 20.0` | Saturated red at 20% gain |
| `/light/desk-lamp/brightness 10.0` | Same red, lower gain |
| `/light/desk-lamp/lightness 75.0` | Lighter/pinker red, retained 10% gain |
| `/light/desk-lamp/lightness 100.0` | White color, retained 10% gain |

Use B for master intensity. Use L when you intentionally want to change the HSL color. Do not treat the two as interchangeable sliders.

The design represents conventional sRGB HSL as linear RGB and applies independent gain. An HSL color can have a linear peak below full scale, so B=20 does not guarantee a native Hue dimming readback of exactly 20%, fixed lumen output or perceptually linear intensity. Hue gamut projection and device dimming influence the result.

### 7.2 Color modes and partial updates

- A full HSL/HSLB mutation selects uniform HSL mode, replacing the active gradient.
- CT/CTB selects uniform CT mode.
- Partial uniform H/S/L uses each light’s current uniform target, then its last observed or accepted uniform HSL (per bridge and light UUID), then the current CT approximation, otherwise HSL(0,100,50). Standard and Realtime share this in-memory history. Persistence is batched, independent of UI refresh. This does not bypass scene barriers or gradient point validation.
- B changes master gain independently of uniform color or gradient geometry.
- Omitted B preserves existing valid gain. For reproducible results, use HSLB/CTB or an explicit named mutation rather than guessing the existing state.
- Room partial commands preserve each member's own valid unspecified components. They are not an instruction to copy one member's color state to all members.

### 7.3 Color temperature

Send effective color temperature in Kelvin. Lower values correspond to warmer whites, higher values to cooler whites. Standard mode uses native CT where available. Realtime maps temperature to an approximate rendered white color rather than a native temperature-setting command.

Read the actual capability range in Address Space. Different models and room members can have different limits. A warm white rendered over RGB and the corresponding native white temperature are not guaranteed to have the same spectrum or visual appearance.

### 7.4 On, Off and zero gain

The intended logical model retains desired color, brightness and gradient independently of power. Explicit Off suppresses emission; explicit On enables retained valid intent. Color and gain updates while logically off can be retained without automatically enabling output.

B=0, or black HSL, represents zero optical output without destroying color intent. REST may need to implement blackout through native off while retaining logical state; the first hardware report confirms a B=0 → B>0 blackout/recovery spot check on one gradient-capable light. It does not establish exhaustive equivalence for every device.

For portable sketches:
- Explicitly include `"power" 1` with the first desired color/gain.
- Use brightness when modulating intensity; use On/Off for intentional power changes.
- Never assume a positive B after an explicit Off will turn the light on.
- Distinguish logical state, native bridge power state and rendered output. Entertainment black is not necessarily native power Off.

## 8. Transition Time

All documented state mutations and Standard scene recall accept an optional transition duration. Use float32 seconds, 0–60 inclusive. For direct positional commands append T; for named forms include `"transition"` followed by T.

| Duration | Standard | Realtime |
|---|---|---|
| Omitted | Configured Illari Default Transition Time | Apply on next frame without added interpolation |
| 0.0 | Request immediate native change | Apply on next frame |
| Positive | Native transition requested in rounded milliseconds | Illari computes intermediate frame values |

Examples:

```text
/light/desk-lamp/hslb 30.0 100.0 50.0 10.0
/light/desk-lamp/hslb 30.0 100.0 50.0 10.0 0.0
/light/desk-lamp/hslb 30.0 100.0 50.0 10.0 2.5
/stream/light/desk-lamp/hslb 30.0 100.0 50.0 10.0 2.5
```

In Standard mode, the transition starts when the request is dispatched and applied, not necessarily when OSC arrives. Scheduling and coalescing may delay it. Compatible pending commands may become one native patch; the design uses the duration of the latest surviving contributing mutation, while retaining its merged fields. Use one combined call whenever fields should share a duration.

In Realtime mode, software interpolation begins from the current rendered state and retargets continuously. The intended engine keeps color, B and power as independent tracks. For example:

```text
/stream/light/desk-lamp/hsl 0.0 100.0 50.0 5.0
# Two seconds later:
/stream/light/desk-lamp/b 10.0 1.0
```

The color transition continues on its original track; gain reaches its new value on an independent one-second track. A later color mutation retargets color, not unrelated lights or gain. Continuous new samples with positive T produce continuously changing targets rather than a queue of fades.

For frame-by-frame animation, normally omit T or send 0.0. For autonomous fades and sparse events, send a positive T once. Do not resend an unchanged fade every draw loop. A transition duration never blocks the OSC client or guarantees a corresponding measurement of optical completion.

## 9. Spatial gradients

A gradient is a color function along a normalized light-local axis, not a list of LEDs. Positions range from 0 (start) to 1 (end), independent of physical length, native gradient point count, renderer segments or Entertainment channel IDs.

### 9.1 Define or replace a complete gradient

A gradient definition contains 2–64 ordered, unique stops. It must include both endpoints P=0 and P=1. Each stop contains four float32 values: position, hue, saturation, HSL lightness. Internal position keys are quantized to 1/10000; positions that collide after quantization are not distinct.

```text
/light/gradient-strip/gradient/hsl
  0.0 0.0   100.0 50.0
  0.4 40.0  100.0 50.0
  1.0 240.0 100.0 50.0
  2.0
```

This is **one OSC message** containing 13 float arguments: three groups of four and one optional trailing transition. There is no explicit stop count on `gradient/hsl`. Omit the final argument to use the mode's default.

```text
/stream/light/gradient-strip/gradient/hsl 0.0 0.0 100.0 50.0 1.0 240.0 100.0 50.0
```

The Realtime version uses the same arguments.

### 9.2 Combined gradient, brightness and power

Use the named variant to define color stops and gain/power in a single mutation:

```text
/light/gradient-strip/gradient/set
  "hsl" 3
  0.0 0.0   100.0 50.0
  0.5 45.0  100.0 50.0
  1.0 240.0 100.0 50.0
  "brightness" 8.0
  "power" 1
  "transition" 2.0
```

Here the value after `"hsl"` is an int32 stop count. Exactly N groups of P H S L follow it. The remaining named fields are optional and compatible with the gradient mutation. Use `"b"` as the brightness alias, not both. Do not append an unlabelled T to the named form. Prefix with `/stream` for Realtime.

### 9.3 Edit a single point

Positions are float arguments, never address segments. Full HSL point edits add a stop at an unoccupied coordinate or replace an existing stop at the quantized coordinate.

```text
/light/gradient-strip/gradient/point/hsl 0.5 180.0 100.0 50.0 1.0
/stream/light/gradient-strip/gradient/point/hsl 0.5 180.0 100.0 50.0 1.0
```

For a partial edit:

```text
/light/gradient-strip/gradient/point/set 0.5 "hue" 210.0 "transition" 2.0
/stream/light/gradient-strip/gradient/point/set 0.5 "hue" 30.0 "saturation" 80.0
```

Supported color fields in the intended contract are hue, saturation, lightness or full hsl, with the same exclusivity rules as uniform set. The named transition is optional. No per-point power, brightness or CT field is specified. Existing points retain unspecified components. Inserting a partially specified point requires a valid current logical curve from which missing components can be derived. Always establish a complete valid gradient before doing point edits; do not rely on inferring an unknown gradient from hardware.

Remove an interior point:

```text
/light/gradient-strip/gradient/point/remove 0.5 1.0
/stream/light/gradient-strip/gradient/point/remove 0.5 0.0
```

Do not remove P=0 or P=1. Keep a valid gradient and avoid deleting an unknown point. Use complete replacement when moving many stop positions, changing topology repeatedly, or resetting composition. Repeatedly inserting new positions without removing previous stops can reach the 64-stop cap.

### 9.4 Spatial sampling and orientation

Illari retains an abstract logical curve and samples it at the native spatial resolution available for the active device and transport. Color interpolation is designed in linear RGB.

- Standard maps to supported native gradient color points and a common brightness.
- Realtime maps to the channels and renderer membership actually returned by the selected Entertainment configuration.
- A logical stop is not a physical channel and does not make the corresponding position individually addressable at LED resolution.
- Effective resolution, channel count and orientation depend on device, placement and area configuration. Never hard-code these from a product name.
- Reverse the normalized gradient orientation in Illari for oppositely mounted strips when needed. In a multi-light composition, define each light's world-space placement in the sender independently of its local normalized axis.

Standard cannot generally represent arbitrary independent intensity at each native gradient point. Mixed black/non-black gradient definitions that cannot be faithfully represented are rejected in the reported implementation. Avoid those for portable Standard examples. Use B for overall gain, power for an orderly blackout, and Realtime for compatible channel-dependent color/intensity compositions. All-black and zero-gain behavior is subject to supported blackout mapping.

## 10. Standard Control scheduling

Standard is suitable for control, orchestration and native transitions. It is not a REST frame-streaming protocol.

You can send OSC at interactive rates, including a 60 Hz creative-coding draw loop, without sending one REST write for every sample. Illari maintains latest desired state per physical resource, coalesces compatible values, and dispatches within shared rate budgets.

### 10.1 Implementation profile

| Budget | Minimum spacing |
|---|---:|
| All lighting writes combined | 101 ms (approximately 9.9/s aggregate) |
| Individual physical light | 251 ms (approximately 4/s) |
| Expanded room-origin updates per member | 501 ms (approximately 2/s) |
| Native group writes and scene recalls | 1001 ms (approximately 1/s) |

All relevant limits apply together. Expanded rooms consume individual physical write capacity; group optimization is only used when safe. Other Illari write producers using the shared transport also consume capacity. Reads have separate pacing.

These are conservative implementation choices documented in the first report, **not** measured bridge throughput ceilings, guarantees of each light receiving 4 updates/s simultaneously, or universal Hue specifications.

### 10.2 Latest state, final state and target changes

Illari's scheduler is designed to keep the latest valid unsuperseded state for each physical light, not replay every sample in a FIFO. A pending value remains eligible even if the sender stops or moves to another target. A newer sample does not cancel the pending final value of an unrelated light.

For example:

```text
/light/desk-lamp/hsl 0.0 100.0 50.0
/light/desk-lamp/hsl 120.0 100.0 50.0
/light/desk-lamp/hsl 240.0 100.0 50.0
/light/floor-lamp/hsl 60.0 100.0 50.0
```

If the earlier intermediate Desk Lamp values are coalesced, its intended final color remains blue while Floor Lamp gets its own independent state. This is a property of accepted, eligible state, not a guarantee that a final UDP packet reached Illari or every bridge write succeeds.

Rooms and lights resolve to the same underlying physical resources, avoiding independent queues fighting one another. Later accepted member control supersedes incompatible older room state where safe; a stale grouped write must not override newer member intent. Power and scene actions use ordered barriers rather than continuous-sample replay. Send these actions only when needed.

Disabling the listener clears unsent OSC work. Already dispatched changes may continue.

## 11. Realtime sessions

### 11.1 Configure an Entertainment Area

1. Complete Standard setup, then enter the Realtime section of OSC settings.
2. If prompted, authorize Entertainment locally: press the physical bridge link button and use Illari's authorization action. A regular app key alone may lack the Entertainment client secret.
3. Select an existing compatible Entertainment Area, or create/edit a managed Illari Entertainment Area.
4. Select eligible members and define required physical placement. Save and inspect the actual bridge-returned channel mapping. Check orientation for gradient lights.
5. Choose **On Stop** behavior.
6. Send `/stream/start`. Wait for Streaming before sending realtime state.

The currently reported implementation caps area selection at ten lights, subject to compatible renderer and geometry, actual bridge acceptance and channel mapping. This is not a validated installation capacity or a guarantee of ten devices at a particular refresh rate. Keep area configuration fixed while a session is active. If a save has an uncertain outcome, inspect the bridge and use Verify before attempting another write.

The editor budgets up to 10 lights and 20 renderer segments before saving. The bridge assigns the actual channels. Nearby segments, even on different lights, can share one channel. In Saved areas, tap a row to select it. Tap the selected app-managed area again to edit or delete it. External areas remain read-only.

In Realtime, a target must include every light sharing any of its channels. Use a room containing all linked lights or the whole area. A partial target is rejected as a conflict. The renderer averages the participating lights’ linear RGB samples per shared channel and emits one RGB triplet. Keep Current State uses these emitted samples. For independent output, move the lights apart and verify their channel IDs in the export after saving. Standard REST control remains independent.

### 11.2 Start and readiness

The listener and Entertainment session are separate. Enabling the listener does not acquire a stream or reserve lights. A start operation is asynchronous; wait for readiness instead of assuming immediate success.

Start via OSC and check readiness with the status query. The following example uses reply port 9001 (an example client listening port, not a second Illari command port):

```text
Client → Illari: /stream/start
Client → Illari: /stream/status 9001
Illari → Client: /stream/status "starting" "ok"

# Poll modestly until a state of streaming:
Client → Illari: /stream/status 9001
Illari → Client: /stream/status "streaming" "ok"

# Now send realtime commands:
Client → Illari: /stream/light/desk-lamp/set "power" 1 "hsl" 30.0 100.0 50.0 "b" 5.0
Client → Illari: /stream/light/desk-lamp/hue 90.0 3.0
Client → Illari: /stream/stop
```

Poll at 2–4 Hz at most for normal readiness, use a finite timeout (for example 10 seconds as a client policy, not an Illari guarantee), and inspect local diagnostics when blocked. Do not start or stop repeatedly on every animation frame.

### 11.3 Session states

The concept contract defines these state tokens; the report confirms a state/reason response. Match the exact installed reference before freezing an automated integration.

| State | Sender behavior |
|---|---|
| `idle` | No active owned stream. Inspect readiness or initiate a deliberate start. |
| `starting` | Wait; realtime state commands are not yet eligible. |
| `streaming` | Send compatible realtime state for active members. |
| `stopping` | Stop sending state; wait for release and cleanup. |
| `error` | Stop sending; inspect reason and local recovery UI. |

The state and reason are strings. Examples above use `ok`. The specification proposes reason codes such as `ready`, `area_missing`, `bridge_unavailable`, `area_busy`, `ownership_conflict`, `configuration_invalid`, `permission_required`, `transport_failed` and `release_unconfirmed`. This list has not been checked against the actual parser/status enum; use it as descriptive guidance, not a frozen set of literals. Log unknown reason strings and fail safely. Do not require one specific reason code to proceed if the installed reference defines another successful reason.

A status response describes software session state at response time. It is not acknowledgement of a color command, optical output, or necessarily current at reception. If responses are lost, stop assuming readiness. A disabled/unreachable listener cannot reply.

### 11.4 Frame output and client cadence

The reported V2 profile uses a monotonic 25 Hz software sender schedule (40 ms nominal interval). Illari computes complete coherent frames for the active area; the client can send updates for only the targets that change. No client-side HueStream packet, channel ID, DTLS key or frame sequence is required.

- A 60 FPS visual sketch may generate state at a higher rate than the bridge frame sender. Not every received sample is emitted separately.
- For efficient lighting output, keep visual rendering and OSC sending clocks independent. Send continuous lighting samples at an appropriate rate, initially around 25 Hz, or sparse target changes with transition durations.
- Omitted T makes immediate state changes at the next scheduled frame; positive T lets Illari synthesize intermediate frames.
- A healthy stream keeps the last state and completes transitions even when incoming OSC stops. Silence or closing a sketch does not stop the session.
- Software send cadence is not a measurement of LED refresh, latency, perceived smoothness or inter-light synchronization.

### 11.5 Stop policies

Set the policy locally before starting. It controls what happens after Illari has confirmed release of its owned stream.

| Policy | Intended result |
|---|---|
| Restore Previous | Restore captured pre-session device state via Standard Control |
| Keep Current State | Approximate the last rendered frame with supported REST state |
| Activate Scene | Recall a selected native scene whose affected lights are all within the released area |

Keep Current State is an approximation. Native REST may not reproduce realtime color, gradient intensities or exact last-frame appearance. Restore Previous relies on usable captured state and does not guarantee restoration of all autonomous external behavior. Scene choice must remain valid. There is no OSC override for the selected stop policy.

Send `/stream/stop` and wait for completion. If the sender disappears, confirm leaving OSC to stop the server and request restoration. Cancelling leaves OSC running.

## 12. Hybrid control and ownership

Realtime owns the selected area exclusively while active. Ownership applies to actual physical resources, not just textual OSC addresses.

| Target or operation | No active stream | During an owned stream |
|---|---|---|
| Standard light | Available if otherwise eligible | Allowed outside area; rejected inside |
| Standard room or scene | Available if otherwise eligible | Allowed only when all affected members are disjoint |
| Realtime light | Rejected | Must be an eligible area member |
| Realtime room | Rejected | Must be wholly contained in the active area |
| Realtime area | Rejected | Addresses eligible current area members |
| Gradient | Eligible individual light only | Same rules, with compatible individual gradient light |
| Start/Stop/Status | Session lifecycle | Session lifecycle |

A room with even one overlapping light must not be partially updated via a Standard room command. Split your intended disjoint controls into explicitly identified individual targets when appropriate, not to bypass ownership.

Example setup: Desk Lamp and Gradient Strip are in the selected area; Living Room and Reading Lamp are entirely outside it.

```text
/stream/start
# Wait for Streaming.
/stream/light/desk-lamp/hslb 200.0 100.0 50.0 10.0
/stream/light/gradient-strip/gradient/hsl 0.0 40.0 100.0 50.0 1.0 240.0 100.0 50.0
/light/reading-lamp/ctb 2700.0 8.0 3.0
/room/living-room/scene/relax/activate 2.0
/stream/stop
```

Reservations, rituals, in-flight mutations, uncertain release or another controller can block otherwise compatible commands. Respect local ownership indicators. No input namespace grants takeover rights. Use explicit local stop or supported reconciliation actions, not repeated requests to fight another owner.

External Hue accessories, automations and controllers may change physical state outside Illari's coordination. For repeatable installations, arrange an isolated test scope and coordinate with other authorized controllers. Do not assume all external actions can be prevented or restored.

## 13. Discovery, exports and diagnostics

### 13.1 Address Space

Use **Settings → Extensions → OSC → Performance Monitor** to export the Address Space. Search the file by display name and copy complete addresses and examples. **Documentation & Examples** opens [the developer repository](../../README.md).

There are two distinct kinds of documentation:

- **This Developer Reference:** generic protocol, semantics, usage and integration patterns.
- **Generated Address Space:** installation/build-specific operations, exact supported signatures, address slugs, current capabilities and availability.

The generated reference is produced from shared operation metadata. A raw display name or physical channel number is not an alternate OSC address. The lookup shows the canonical slug, including any disambiguation suffix.

### 13.2 Export for humans and agents

Export **Markdown** for readable installation documentation and **JSON** for machine-readable integration. Treat exports as versioned snapshots, not live queries. Always obtain a fresh export after resource or area changes, and after installing an updated build.

When building a sender or generating an example:

1. Read the actual export and identify the selected endpoint, build/schema information where present, target slug, mode and operation.
2. Verify argument types, arity, units, optional transition and target capability range.
3. Resolve room/scene/area membership and any currently unavailable operation.
4. Bind the selected endpoint and resource mappings to configuration variables. Use readable illustrative defaults in generic examples, and require users to configure their actual target slugs before sending.
5. Keep the raw human-readable display label separate from the canonical wire slug. Include the exact canonical address, including suffixes, in generated examples. If provided, retain opaque internal identity only as metadata, never as an OSC path segment.
6. If a required operation or capability is absent, disable that example/control with a clear explanation. Do not invent an OSC path or switch transport.
7. Request or load a new export rather than guessing after a mapping or version change.

Schema `2.0-draft` identifies `OSC 1.0 / control 0.2`. Look up targets by kind and room context. Each named target includes name, slug and path. Copy operations[].address and example verbatim. Check mode, signature, arguments, namedFields, repeatedStops, condition, available and omittedTransition. Channel numbers and lightID are diagnostic metadata.

### 13.3 Message Monitor

Inspect incoming addresses, arguments, target and acceptance/rejection outcomes as available. Use it to diagnose incorrect/stale address slugs, invalid ranges, omitted readiness, capability or ownership conflicts and unexpected control traffic.

The reported implementation retains a bounded 200-entry history. Pausing the display does **not** pause OSC control. It is a diagnostic view, not a durable per-command delivery log or optical acknowledgement.

### 13.4 Performance Monitor

Inspect available software counters for incoming traffic, coalescing, REST dispatch, configured/actual sender cadence, missed deadlines and active scope. Distinguish:

- received/accepted OSC messages;
- coalesced desired state;
- REST dispatch and bridge acknowledgement;
- successful Entertainment socket send;
- actual physical light behavior.

Only the last one measures what the audience sees. A successful software frame send is not an acknowledgement from every lamp.

### 13.5 Configuration discovery

Use the [configuration specification](ConfigurationSpecification.md) for HTTP discovery. The v1 snapshot contains OSC templates and resources. Use the Address Space export for diagnostic details such as shared channels.

## 14. Creative coding integration

### 14.1 First sender

Read the endpoint and light slug from the snapshot. On an explicit user gesture, send one OSC message such as the HSLB example in section 6.1 to a compatible target. Start with low gain. Inspect the monitor before driving a continuous loop.

### 14.2 Realtime client state machine

Language-independent pseudocode, not OSC messages:

```text
configure verified endpoint and eligible targets
open UDP OSC receive port

when operator requests Start:
    send /stream/start once
    begin status polling (e.g. every 500 ms) with receive port
    set a finite readiness timeout

on /stream/status response from expected Illari host:
    if state == streaming and this is the intended session:
        allow realtime samples
    otherwise:
        suspend realtime samples
        show status / reason
    if state == error or start timed out:
        stop automatic start attempts; ask operator to inspect Illari

while operator's animation is active and stream is ready:
    update visual simulation on its own clock
    send current lighting state at a bounded, independent cadence
    omit T or use zero for immediate animation samples
    use positive T once for autonomous fades
    check session status at a modest cadence

when operator requests Stop:
    fence further state sends
    send /stream/stop
    wait for Idle or inspect error / confirmed OSC exit
```

Because the initial status interface has no session identifier or query correlation token documented, keep one deliberate operator-controlled session and treat status freshness cautiously. Do not assume that a historical Streaming reply grants authority over a different current area. A sketch closing or failing is not reliable cleanup; always provide a user-accessible Stop, and use confirmed exit from OSC during recovery.

### 14.3 Example collection coverage

The following is a suggested example curriculum, not a list of shipped sketches. A repository should demonstrate every protocol family in a small, reproducible creative study. A few integrated examples can cover several rows.

| Study | Mode | Demonstrates |
|---|---|---|
| First Light | Standard | Endpoint, readable target addresses, explicit On/Off, gain, optional T |
| Chromatic Controller | Both | Hue, saturation, HSL lightness, HSL/HSLB, brightness alias, CT/CTB |
| Composed Gesture | Both | Named set, mixed compatible fields, one mutation and independent color/gain |
| Room Atmospheres | Standard | Room scope, native transitions, scene recall, discrete actions |
| Input Field | Standard | Pointer/sensor samples, latest-state coalescing, switching targets and final state |
| Gradient Palette | Both | Normalized stops, whole curve and named gradient set, point insert/edit/remove |
| Spatial Wave | Realtime | Start/readiness/Stop, individual and area control, spatial interpolation |
| Temporal Tracks | Realtime | Positive/zero/omitted T, independent transitions, retargeting and hold after sender silence |
| Light Ensemble | Realtime | Multiple independently addressed lights, wholly contained rooms, dynamic geometry |
| Hybrid Installation | Both | Realtime area with disjoint Standard scenes or ambient lights |
| Audio-reactive Field | Realtime | Independent visual/send clocks, bounded smooth audiovisual modulation |
| Session and Diagnostics | Both | Status replies, safe Stop, capability checks, monitor and recovery workflow |

Avoid rapid high-contrast flashes or uncontrolled high brightness. Use low initial gain, an explicit activation control, clear target selection, and a local Stop path. Demonstrate monitor behavior with safe low-level traffic rather than trying to deliberately overload the installation. Do not include automatic pairing, scope expansion, forced takeover, creation/deletion of existing configurations, or hidden lighting writes.

For gradient studies, prefer a fixed set of logical stops that can be edited or replaced without accumulating unbounded positions. For multi-light studies, make spatial coordinates configurable independently of OSC target names. For scene studies, expose user-selected native scenes rather than embedding installation-specific scene addresses in example logic.

## 15. Failure handling and troubleshooting

| Symptom | Checks and recovery |
|---|---|
| No messages appear | Confirm OSC is enabled and Listening, actual IP/port, correct UDP encoding, interface/firewall and network reachability. Localhost does not reach a remote Mac. |
| Port binding fails | Another process may own the port. Select a free port in Illari and update the sender. Stop an owned session before changing the endpoint. |
| Renamed or duplicate target | Refresh Address Space and copy the actual canonical slug. A renamed target may have a new address; a duplicate may carry a unique suffix. Old addresses are not silently reassigned. |
| Packet appears but is rejected | Check exact address and types, canonical target slug, valid capability/range, argument count, named-key conflicts and mode. |
| Color does not change | Confirm logical power and gain, target is available, pending Standard work has had time to dispatch, partial HSL has a valid basis, and the selected device supports color. |
| Brightness behaves differently than expected | Distinguish HSL Lightness from master B; check device gamut, dimming and color peak. B is not a lumen or native dimming percentage guarantee. |
| Fast REST animation skips samples | Expected coalescing. Use Realtime for continuous animation. Send explicit final target values and inspect pending/failed state. |
| Stream start fails or stays Starting | Verify bridge connection, additional local Entertainment authorization, area selection and mapping, eligible lights and ownership. Inspect session reason and local diagnostics. |
| Realtime packets received but no effect | Wait for Streaming, verify selected area and membership, check capability and use the correct prefix. No implicit fallback. |
| Room/scene rejected | Check any overlapping physical member, ritual/stream reservation, mixed capability or out-of-date room/scene addresses. |
| Gradient differs from preview | Check physical orientation, actual native points/channels, saved geometry, quantization, gamut and Standard global-dimming constraints. |
| Closing the sketch leaves light running | Expected healthy-session hold. Send /stream/stop or confirm leaving OSC; verify selected stop policy. |
| Listener fails during streaming | Use confirmed exit from OSC; streams can be independent of listener health. Check release before restarting. |
| Bridge reconnect, app kill or network interruption | Reconcile actual bridge ownership and device state. Do not assume automatic release or restoration; do not replay stale input. Explicitly restart only when safe. |

Mobile backgrounding requests service shutdown; termination cleanup is best effort. The report does not establish sustained hidden-window, sleep/wake or network-interface migration reliability on Catalyst. A process kill or lost network can leave state requiring manual recovery. Illari does not automatically reacquire a lost stream on reconnect. Uncertain ownership can hold a reservation until safe reconciliation.

## 16. Compatibility and validated limits

### 16.1 Evidence from the first implementation

The engineering report documents the preceding numeric-address implementation. These results remain useful baseline evidence for the control transports; the following evidence predates the control 0.2 routing and example tests:

| Capability | Evidence |
|---|---|
| Build | Signed generic iOS and Mac Catalyst builds; SwiftPM and simulator test suites passed within reported coverage |
| Wire and scheduling | Offline grammar, atomic logical mutation, pacing, synthetic 60 Hz input, ownership and frame fixtures |
| Hardware bridge | Philips Hue Bridge V2 (BSB002), one tested firmware snapshot |
| Standard hardware | HSLB, CTB-equivalent named set, blackout recovery, native gradient and point edits; one-member group and scene spot checks |
| Entertainment | Encrypted owner-verified start/send/stop/release on V2 via a Swift harness |
| Single gradient run | One member, three returned channels, 25 Hz sender, about four seconds |
| Mixed run | Three physical members, five returned channels, about 25 Hz sender over approximately four seconds; no missed deadlines reported |
| Gradient resolution | Tested device inventory reported five native REST points and seven renderer segments; actual returned Entertainment channel counts depended on configuration |

### 16.2 What is not established

- 50 Hz or a higher realtime profile, ten simultaneous lights at a guaranteed rate, maximum supported channels, or reliable unattended operation.
- Bridge Pro hardware compatibility or any quantitative improvement over Bridge V2.
- Optical refresh rate, end-to-end light latency, inter-light skew, spectral accuracy or visual equivalence of the two transport modes.
- Sustained platform stability, every lifecycle fault mode, all stop policies on all hardware, or full live client-to-light validation.
- Compatibility with every model discovered in the installation, every third-party Zigbee device, or untested gradient geometry.
- Frozen public protocol version or complete authenticated vendor-specification reconciliation.

Use the reported 25 Hz profile as a conservative starting point. Recheck capabilities, firmware and the actual mapping on every installation. A cap is not a certification. Qualify each target configuration under realistic load and duration before relying on it in an exhibition or unattended environment.

Illari OSC provides creative lighting control. It is not a certified emergency lighting, critical show control or safety system. Keep independent physical control available and preserve operator access. Before commercial distribution, reconcile applicable vendor requirements and third-party example-library licenses; the first engineering report explicitly leaves that review open.

## 17. Integration checklist

For a human developer, code generator or agent working against Illari OSC:

- [ ] Use the installed app's current Address Space export alongside this protocol reference.
- [ ] Verify endpoint, trusted network scope, actual canonical resource addresses, capability ranges and active ownership.
- [ ] Choose Standard for state/orchestration and Realtime for intentional continuous output.
- [ ] Encode the exact OSC path and typed arguments; H/S/L/B are degrees or percent, CT Kelvin, T seconds, P normalized.
- [ ] Keep HSL Lightness and Brightness separate.
- [ ] Use combined mutations for related state; do not split HSLB/CTB unnecessarily.
- [ ] Initialize known power, HSL/CT or gradient state; do not rely on ambiguous partial updates.
- [ ] For gradients, validate endpoint positions, stop count/order, quantization and target resolution.
- [ ] For scenes, use room-scoped scene names and discrete triggers.
- [ ] For Realtime, require explicit area selection, authorization, Start and verified readiness.
- [ ] Use bounded input cadence, lower gain, deliberate activation, explicit Stop and correct restoration expectations.
- [ ] Handle invalid/rejected commands and uncertain ownership without silent fallback, force takeover or stale replay.
- [ ] Distinguish accepted state, software transport metrics and observed physical illumination.
- [ ] Revalidate on configuration or version changes and publish only measured compatibility claims.

### Scope deliberately excluded

The initial interface does not specify OSC ritual triggering, remote area/pairing/configuration management, general command ACKs, live resource discovery queries, unsolicited subscriptions, OSCQuery, multi-bridge orchestration, per-LED addressing, MCP, Tuna, Art-Net, sACN or DMX. Do not invent paths for roadmap features.

### Reference maintenance

Maintain this guide with the typed registry. Regenerate both exports and sketches and rerun routing, migration and collision tests before release. Validate hardware separately.

Internal source documents for this draft:

- Illari OSC Extension Specification, v1.1, 2026-12-13.
- Illari OSC Engineering and Validation Report, 2026-12-13, app 1.0 (20), baseline 7fcfd99.

The implementation repository, a current generated Address Space and the applicable test results must be used to resolve any remaining discrepancy before public protocol freeze. The name-based addressing decision in this revision explicitly supersedes the prior numeric-address requirement.

---

Illari by Lumos Ra
