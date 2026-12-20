# Illari Configuration Specification

**Illari by Lumos Ra · Version 1.0 · 16 December 2026**  
Status: Discovery contract v1.  
Protocol baseline: Illari OSC Developer Reference v0.2 (13 December 2026).

## 1. Purpose

Configuration Discovery enables an OSC client to initialize from the IP address of an Illari host, discover its control targets and construct canonical OSC addresses. IllariKit is a thin client of this contract. The [OSC Developer Reference](DeveloperReference.md) remains authoritative for message signatures, units, transitions, gradient semantics and transport behavior. This document preserves the existing OSC grammar. Aggregate gradient capability describes member support; aggregate gradient commands are not introduced by this contract.

## 2. HTTP discovery

When OSC is enabled, start a read-only HTTP listener; stop it when OSC is disabled. Follow the same Local / Network access scope as OSC. Fixed HTTP TCP port: **9001**. The OSC UDP port remains independently configurable, default 9000. An IP-only client uses `http://<host>:9001/config.json`. Do not silently select a different HTTP port if binding fails; surface the failure in Illari. OSC may continue independently.

`GET /config.json` returns HTTP 200, UTF-8 JSON, `Content-Type: application/json` and `Cache-Control: no-store`. Generate a coherent snapshot from the current resource registry and session state on every request. Return 503 when configuration cannot be produced, 404 for other paths and 405 for unsupported methods. Do not return credentials, Hue UUIDs, tokens or unrelated device information. No write endpoints, CORS wildcard, internet exposure, automatic polling or Bonjour in MVP. Local HTTP is unencrypted; enable LAN access only on trusted networks.

## 3. Top-level contract

All seven fields are required.

| Field | Type | Meaning |
|---|---|---|
| schemaVersion | integer | 1; incompatible contracts require a new version |
| ip | IPv4 string | Reachable Illari host address, not Hue Bridge address |
| oscPort | integer | Actual OSC listener port, 1–65535 |
| addressing | object | Canonical address templates and uniform command mappings |
| lights | array | Discoverable standard light targets |
| rooms | array | Discoverable rooms, member references and scenes |
| realtime | object | Selected entertainment area and session state |

Use loopback for Local. For LAN requests advertise the local IPv4 interface used to serve the request, never 0.0.0.0. IPv6 discovery is deferred. Clients should reject unsupported schema versions and report unreachable endpoints. The HTTP port is fixed by the discovery contract and therefore not repeated in JSON.

## 4. Identity and resource models

Names are display labels. Slugs are canonical values from Illari's existing address registry; clients must not regenerate them. Light and room slugs are unique within their respective namespaces; scene slugs are unique within their room. Use the existing normalization, persistence and collision rules. A rename or membership change may require refreshing the snapshot.

- Light: `name`, `slug`, `capabilities`.
- Room: `name`, `slug`, `capabilities`, `lights` (light slug references), `scenes` (objects containing `name` and `slug`).
- Entertainment Area: `name`, `slug`, `capabilities`, `lights` (complete Light objects, with realtime-specific capabilities). The area slug is metadata, not an OSC address segment.

All arrays may be empty. Every room light reference and realtime light slug must resolve to a top-level light. No duplicate slugs within a namespace or duplicate membership references. Scenes are nested, not duplicated in a global list.

## 5. Unified capabilities

All targets use the same five required fields.

| Field | Type | Meaning |
|---|---|---|
| power | boolean | On/off operations supported |
| brightness | boolean | Independent output gain supported |
| color | boolean | HSL control supported |
| colorTemperature | integer array | Inclusive [min,max] Kelvin range, or [] if unsupported |
| gradient | boolean | Gradient support on a light or at least one member of an aggregate |

CT bounds must be positive and ordered min <= max. Do not advertise estimated ranges. Light capabilities describe supported operations in the respective control mode, independently of temporary session availability. Aggregate capabilities describe member support, not a guarantee of a dedicated aggregate OSC command. Realtime power means logical output enable, not necessarily native bridge power. Realtime CT may be implemented by color conversion; advertise only if supported.

For rooms and entertainment areas, aggregate all five capabilities from their eligible member lights. Each boolean (`power`, `brightness`, `color`, `gradient`) is the logical OR of the corresponding member values. An empty aggregate has all booleans false. For CT, ignore empty member ranges; return [] only when no member supports CT. Otherwise return [minimum of member minima, maximum of member maxima]. This envelope describes the overall available range, not a guarantee that every member supports every value (or that disjoint ranges have no gaps). For Standard rooms, apply CT only to compatible members; retain existing per-light range handling. Standard rooms skip unsupported members. Standard native group operations rely on Hue behavior where applicable; realtime aggregation must be handled by Illari. Realtime lights repeat the standard Light shape but derive capabilities independently for the stream.

A true aggregate gradient flag means at least one member supports gradients. The existing gradient grammar remains light-scoped: IllariKit can resolve compatible member lights and send existing gradient commands to them. No new room or area gradient OSC address is implied. Realtime room capabilities, when needed, are derived from the intersection of room membership and selected area membership using realtime light capabilities.

## 6. Addressing and protocol

The accompanying example and schema define the exact templates. Substitute canonical slugs and operation suffixes; braces are placeholders. Scene activation is room-scoped. The realtime prefix is explicit; never implicitly start a stream or fall back to REST. The uniform command map includes the documented brightness alias `b`; `lightness` is the HSL component, not master brightness. `on` and `off` are separate commands, not a `/power` suffix.

| Operation | Arguments (optional T in brackets) |
|---|---|
| on, off | [T] |
| hue, saturation, lightness | H, S or L [T] |
| brightness, b | B [T] |
| hsl | H S L [T] |
| ct | CT [T] |
| hslb | H S L B [T] |
| ctb | CT B [T] |
| set | Named fields per Developer Reference |
| scene activate | [T] |

H wraps in degrees; S/L/B are percentages; CT is Kelvin; T is float32 seconds, 0–60. Power in named forms is int32 0 or 1. Use the Developer Reference for exact signatures, including session start/stop/status and named fields. Templates describe protocol grammar, not universal availability. Clients gate commands by target capabilities, existing address grammar and session membership. For aggregate gradient operations, resolve eligible member lights rather than inventing a new address. No dynamic argument schemas are introduced.

### Gradient control

Retain the existing light-local normalized gradient model: 2–64 ordered unique stops, mandatory positions 0 and 1, position precision 1/10000. Each stop contains P H S L float32 values. Full gradient HSL accepts repeated groups and optional trailing T; named gradient set accepts the explicit stop count and compatible named fields. Existing point editing and other gradient operations remain governed by the Developer Reference. Standard and realtime gradient templates are included. Illari maps logical stops to native gradient points or streaming representation. No physical segment counts or channel IDs are required by the client.

## 7. Realtime

`realtime.state` is a normalized snapshot enum: idle, starting, active, stopping, error. Map actual internal session states to these values; do not change the streaming lifecycle to fit the enum. `area` is null when no area is selected; an absent area cannot be active. A selected area remains discoverable while idle. Only members of the selected area are realtime light targets. Realtime room control uses existing room addressing and eligibility rules, not a new room model. Area-wide commands use `/stream/area/{command}`. Session ownership and status semantics remain those of the OSC reference. A snapshot is not a subscription or a guarantee of current session ownership.

## 8. IllariKit integration

1. Accept the configuration URL and fetch it with a bounded timeout.
2. Validate schema version, required fields and semantic invariants; reject invalid configuration with an actionable error.
3. Build light and room lookup maps, scoped scene maps and realtime membership lookup.
4. Construct OSC addresses from templates and canonical slugs. Send to the advertised IP and OSC port using the existing OSC protocol.
5. Expose explicit refresh; atomically replace cached configuration only after successful validation. Never silently reroute a stale target.

Standard high-frequency input remains subject to existing coalescing and rate limiting (design profile: 4 writes/s per light, 2/s per room, final unsuperseded mutation dispatched). Do not expose rate limits in discovery or add client throttling as a prerequisite. Realtime frame scheduling remains internal. Actual performance must be verified on the installed build.

## 9. Validation and acceptance

The companion [schema](config.schema.json) uses JSON Schema Draft 2020-12. [Example configuration](config.example.json) is a complete illustrative snapshot. Structural validation does not replace semantic checks: ordered CT bounds, uniqueness, referential integrity, actual capability availability, aggregate OR and CT envelope consistency, reachable IP, session consistency and canonical registry correspondence must also be tested. The schema fixes the v1 template grammar and rejects unknown fields; additive extensions require a coordinated schema/client update.

Acceptance tests: enable/disable and binding failure; loopback versus LAN scope; configured OSC port changes; empty installation; unsupported CT; mixed-capability room and entertainment area (including one gradient-capable member, one CT-capable member, disjoint CT ranges and empty membership); duplicate display names with distinct canonical slugs; scoped duplicate scene names; selected and absent entertainment area; idle and active snapshots; refresh after resource changes; successful standard, gradient and realtime commands using discovered addresses; aggregate gradient support does not imply a native group gradient command; no credentials in responses.

## 10. Deferred scope and decisions

Deferred: direct Entertainment Channel control, channel mapping, spatial XYZ positions, physical gradient segment metadata, Bonjour, push updates, additional HTTP endpoints and remote access. No new OSC address families are required; verify existing group behavior and implement compatible-member filtering where necessary.

Use the URL displayed by Illari. TCP 9001 serves configuration independently of the UDP listener. Configuration state `active` corresponds to the OSC status token `streaming`. Confirm readiness via OSC. The schema allows digit-only slug shapes, but OSC resource segments additionally require a nonnumeric slug. Area slugs are metadata. Realtime aggregate capability summaries do not establish eligibility. The whole room must be in the area and every addressed member must support the requested operation. Shared channels can impose additional restrictions that v1 cannot express.
