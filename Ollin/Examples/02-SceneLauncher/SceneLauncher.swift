import IllariKit
import Ollin
import Studio

@main final class SceneLauncher: Study {
    private var roomID = "", last = "None"
    private var page = 0
    override func draw() {
        begin("02   Scene launcher")
        let rooms = rig.rooms
        label("ROOMS", 52, 155, 16, mint)
        if let i = list(
            "rooms", rooms.map { $0.name + "   /   " + $0.slug }, 180, 9, selected: { rooms[$0].slug == roomID }
        ) {
            roomID = rooms[i].slug
            page = 0
        }
        let room = rooms.first { $0.slug == roomID }
        let scenes = room?.scenes ?? []
        label(room?.name.short(40) ?? "Choose a room", 416, 164, 26)
        if room != nil && scenes.isEmpty { label("No saved scenes in this room", 416, 230, 18, dim) }
        let lastPage = max(0, (scenes.count - 1) / 14)
        page = min(page, lastPage)
        for i in scenes.indices.dropFirst(page * 14).prefix(14) {
            let scene = scenes[i]
            let id = roomID + " / " + scene.slug
            if button(
                (scene.name + "  ·  " + scene.slug).short(32), 416 + Double(i % 2) * 330,
                194 + Double(i % 14 / 2) * 50, 318, last == id)
            {
                scene.activate(transition: duration)
                last = id
            }
        }
        if lastPage > 0 {
            if button("Previous", 416, 558, 134) { page = max(0, page - 1) }
            if button("Next", 564, 558, 134) { page = min(lastPage, page + 1) }
        }
        label("Last requested    /    " + last.short(41), 416, 650, 18, mint)
        finish()
    }
}
