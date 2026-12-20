import IllariKit

/// Slugs in brackets are the identifiers to use in code.
@MainActor func printResources(_ illari: Illari) {
    print("\nLights")
    for light in illari.lights {
        print("  \(light.name)  [\(light.slug)]")
    }

    print("\nRooms")
    for room in illari.rooms {
        print("  \(room.name)  [\(room.slug)]")
    }

    print("\nEntertainment area")
    guard illari.realtime.hasArea else {
        print("  None selected")
        return
    }

    let area = illari.realtime.area
    print("  \(area.name)  [\(area.slug)]")
    for light in area.lights {
        print("    \(light.name)  [\(light.slug)]")
    }
}
