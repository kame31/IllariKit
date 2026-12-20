# IllariKit for Ollin

Use Swift 6.3 or later, a compatible Xcode toolchain and macOS 26 or later with Metal. The package pins [Ollin](https://github.com/eaviles/Ollin) and its OSC library to the same revision. See the [Ollin MIT notice](Ollin-LICENSE.txt) and [upstream third-party notices](https://github.com/eaviles/Ollin/blob/8e43b5381a68de8ce0e7513e19e83874f9e0015c/THIRD-PARTY-NOTICES.md).

## Installation

In Xcode, choose **File → Add Package Dependencies**, enter `https://github.com/kame31/IllariKit.git`, choose branch `main` and add **IllariKit** to your sketch. Include **Ollin** as a direct dependency for drawing. Use the same Ollin revision as IllariKit. In a sandboxed app enable incoming and outgoing network connections and provide the local network usage description for LAN access.

For SwiftPM, use this manifest and save the sketch below as `Sources/StudioLight/StudioLight.swift`. Run `swift run StudioLight`. Commit your application's lockfile or pin the chosen IllariKit revision for reproducible builds.

```swift
// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "StudioLight",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/kame31/IllariKit.git", branch: "main"),
        .package(url: "https://github.com/eaviles/Ollin.git", revision: "8e43b5381a68de8ce0e7513e19e83874f9e0015c")
    ],
    targets: [
        .executableTarget(name: "StudioLight", dependencies: [
            .product(name: "Ollin", package: "Ollin"),
            .product(name: "IllariKit", package: "IllariKit")
        ])
    ]
)
```

## First sketch

Enable **Settings → Extensions → OSC** in Illari. Use Local on the same Mac, or Network on a trusted LAN and paste the Config URL shown by Illari. HTTP discovery uses TCP 9001. Use the advertised UDP destination for OSC, which the library discovers for you.

```swift
import Ollin
import IllariKit

@main final class StudioLight: Sketch {
    let rig = Illari("http://127.0.0.1:9001/config.json")

    override func setup() {
        extend(rig)
        rig.onReady { client in print(client.lights.map(\.slug)) }
    }

    override func draw() { background(.orange) }

    override func mousePressed() {
        guard rig.state == .ready else { return }
        rig.lights.first { $0.capabilities.color && $0.capabilities.brightness }?
            .color(.orange, brightness: 0.15, transition: 1.5)
    }
}
```

Click to request color and gain. An explicitly powered-off lamp can retain that request until you send `.on()`. For explicit power in the same mutation see the [root sketch](../README.md).

## Run locally

From the repository root, `swift build` builds the library and `swift test` runs offline tests. Open **Ollin/Examples/Package.swift** in Xcode and choose a scheme, or run one of these commands. All use the local checkout.

```sh
# FirstLight automatically sends one random color per second.
swift run --package-path Ollin/Examples FirstLight
swift run --package-path Ollin/Examples ColorPicker
swift run --package-path Ollin/Examples SceneLauncher
swift run --package-path Ollin/Examples GradientDesigner
swift run --package-path Ollin/Examples RealtimePlayground
```

## Troubleshooting

- **Loading fails** — Open the exact Config URL on the sketch host. Check the OSC switch, TCP port, network scope, macOS permissions and `rig.diagnostic`. Fix invalid v1 snapshots at the source, then reload.
- **No light change** — Check power, gain, slug and capabilities. Compare UDP IP and port with Illari's Message Monitor. Discovery can succeed even when a firewall blocks UDP.
- **Stream blocked** — Select an area in Illari and verify Bridge availability. Check `rig.realtime.reason`, the reply port and shared channels in the Address Space export. After a stale status, stop your own session, verify idle and start again. Never force another controller off.
- **No inspector** — Use Show Inspector (⌘/) in the running sketch. The first build downloads and compiles Ollin and can take several minutes.

[API](Documentation/API.md) · [Examples](Documentation/Examples.md) · [Protocol coverage](Documentation/ProtocolCoverage.md)
