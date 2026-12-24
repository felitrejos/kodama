/// Where an app's sound goes: wherever Kodama plays, or one speaker of your choosing.
enum Destination: Hashable {
    case kodama
    case device(uid: String)
}
