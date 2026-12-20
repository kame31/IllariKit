# OSC coverage

[OSC control 0.2](../../Documentation/OSC/DeveloperReference.md) defines the operations below. [Configuration v1](../../Documentation/OSC/ConfigurationSpecification.md) supplies their address templates. Tests are in [IllariTests.swift](../Tests/IllariKitTests/IllariTests.swift). Example numbers refer to the [sketch guide](Examples.md). A dash means the exact operation is exercised only by tests.

## Uniform commands

Append each suffix to any supported base. Standard bases are `/light/{slug}` and `/room/{slug}`. Realtime bases are `/stream/light/{slug}`, `/stream/room/{slug}` and `/stream/area`. All require compatible targets. Positional commands accept optional trailing T. Named forms take a transition key.

| Suffix | Swift | Examples | Automated tests |
|---|---|---|---|
| /on | on() | 01, 03, 04 | uniform, parity, stream |
| /off | off() | 01, 03, 04 | uniform, parity, discrete |
| /hue | hue(h) | — | uniform, parity, coalescing |
| /saturation | saturation(s) | — | uniform, parity |
| /lightness | lightness(l) | — | uniform, parity |
| /hsl | hsl(h,s,l), rgb(r,g,b), color(c) | 00 | uniform, parity, selectionAndCallback |
| /ct | temperature(k) | — | uniform, parity |
| /brightness | brightness(b) | 01, 03 | uniform, parity, coalescing |
| /b | b(gain) | — | uniform, parity |
| /hslb | hsl, rgb or color with brightness | 01, 04 | uniform, parity |
| /ctb | temperature with brightness | 01 | uniform, parity |
| /set | set(Mutation(...)) | [Root sketch](../../README.md) | uniform, parity, invalidCommands |

## Scoped operations

Gradient suffixes follow `/light/{slug}/gradient` or `/stream/light/{slug}/gradient` on an eligible individual light. Swift uses the canonical brightness key in named messages. Point positions are float arguments.

| Address or suffix | Scope | Swift | Examples | Automated tests |
|---|---|---|---|---|
| /room/{room}/scene/{scene}/activate | Standard room | scene(slug).activate() | 02 | discrete, stream, noAreaAndOverlappingRoom |
| /hsl | Gradient, both modes | gradient(colors or stops) | 03 | gradients, stream |
| /set | Gradient, both modes | gradient with brightness or power | 03, 04 | gradients, parity |
| /point/hsl | Gradient, both modes | point(position,color) | 03 | gradients, parity |
| /point/set | Gradient, both modes | setPoint(position,mutation) | 03 | gradients, stream |
| /point/remove | Gradient, both modes | removePoint(position) | 03 | gradients, parity |
| /stream/start | Session | realtime.start() | 03, 04 | stream, cancelAndTimeout |
| /stream/stop | Owned session | realtime.stop() | 03, 04 | stream, cleanup, foreignSessionAndUnknownStatus |
| /stream/status [port] | Query | realtime.status(includeReplyPort:) | 03, 04 | stream, udpLoopback, foreignSessionAndUnknownStatus |
| /stream/status state reason | Reply | state, reason, isReady | All | timeoutAndRecovery, foreignSessionAndUnknownStatus, udpLoopback |

Run `swift test` from the root. The suite uses synthetic discovery, a recording transport, byte round trips and UDP loopback. It checks encoding and client behavior. It cannot certify delivery, Bridge performance or optical output.

## Manual hardware checklist

- [ ] Verify consent, a safe low gain, Illari Config URL, UDP endpoint and Message Monitor. Check First Light for one random color request per second with a one-second transition. Verify that the four interactive sketches start and reload without light changes.
- [ ] Select one light and its room together. Check one native room request, On/Off retention, gain zero and recovery, CT bounds, omitted, zero and fractional transitions.
- [ ] Exercise the six picker bindings, release a fast drag and check the final value.
- [ ] Recall the same scene twice and verify both requests and physical behavior.
- [ ] Test a gradient replacement, insertion, partial edit, move and removal in both modes. Inspect physical orientation.
- [ ] Start explicitly, verify status, test a contained room and a disjoint Standard light. Check overlapping rooms and scenes are blocked. Verify shared-channel restrictions in Illari.
- [ ] Interrupt replies, verify output suspension, then reconcile ownership. Stop, verify idle and restoration, test live reload and close. Confirm a session started elsewhere stays untouched.
