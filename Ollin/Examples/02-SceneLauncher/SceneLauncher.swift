import IllariKit
import Ollin
import Studio

/// Start here. One click on a scene produces one request, even on repeated clicks.
@main final class SceneLauncher: Study {
    var selectedRoom: Target?
    var lastRequest: String?

    override func draw() {
        begin("02   Scene launcher")
        chooseRoom()
        if let scene = chooseScene() {
            activate(scene)
        }
        finish()
    }

    // MARK: - Interface

    func chooseRoom() {
        var panel = sidebar
        label("Rooms", in: panel.nextRow())
        if let room = targetList(
            rig.rooms, in: panel.remaining, id: "rooms", selected: selectedRoom?.slug ?? "")
        {
            selectedRoom = room
        }
    }

    func chooseScene() -> RoomScene? {
        var panel = stage
        guard let room = selectedRoom else {
            label("Choose a room to see its scenes", in: panel.remaining, align: .center)
            return nil
        }
        label(room.name, in: panel.nextRow(), color: .white)
        label("Last requested   /   " + (lastRequest ?? "None"), in: panel.bottomRow())
        guard !room.scenes.isEmpty else {
            label("No saved scenes in this room", in: panel.remaining, align: .center)
            return nil
        }

        return list(
            room.scenes, in: panel.remaining, id: "scenes/" + room.slug, columns: 2,
            title: { $0.name + "   /   " + $0.slug },
            selected: { self.requestName($0) == self.lastRequest })
    }

    // MARK: - Output to Illari

    // Scene slugs are unique only inside their room.
    func requestName(_ scene: RoomScene) -> String { scene.room.slug + " / " + scene.slug }

    func activate(_ scene: RoomScene) {
        scene.activate(transition: duration)
        lastRequest = requestName(scene)
    }

    override func didReload() {
        if selectedRoom?.lights.isEmpty == true { selectedRoom = nil }
    }
}
