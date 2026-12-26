import AgentsCard
import CalendarCard
import ClipboardCard
import FilesCard
import Foundation
import LevelsCard
import MediaCard
import NotchCore
import NotchServices
#if DEBUG
import HelloCard
import PilotCard
#endif

/// Everything the cards need from macOS. Checks swap in made-up ones.
struct CardServices {
    var archiver: any FileArchiving = SystemArchiver()
    var sharing: any FileSharing = SystemFileSharing()
    var previewer: any FilePreviewing = SystemFilePreview()
    var thumbnails: any ThumbnailProviding = SystemThumbnails()
    var pasteboard: any PasteboardAccess = SystemPasteboard()
    var pasteboardPermission: any Permission = PasteboardPermission()
    var players: [any MediaPlayer] = [ScriptedPlayer(.music), ScriptedPlayer(.spotify)]
    var calendars: any CalendarAccess = SystemCalendars()
    var calendarPermission: any Permission = CalendarPermission()
    var volume: any VolumeControlling = SystemVolume()
    var brightness: any BrightnessControlling = SystemBrightness()
    var agentLink: (URL) -> any AgentLink = { SocketAgentLink(path: $0.appending(path: "agents.sock")) }
    var agentHooks: (URL) -> any AgentConnecting = {
        SystemAgentHooks(helper: Bundle.main.bundleURL.appending(path: "Contents/Helpers/notchdeck-hook"), backups: $0.appending(path: "Agent Settings Backups"))
    }
    var sessionOpener: any SessionOpening = SystemSessionOpener()
    #if DEBUG
    var pilotModels: (URL) -> any ModelInstalling = { SimulatedModels(folder: $0.appending(path: "Pilot")) }
    var pilot: any VoicePilot = SimulatedPilot()
    #endif
}

/// The only file that lists cards. Order here is the order in a new deck.
enum CardCatalog {
    static func cards(storage: URL, services: CardServices = CardServices()) -> [any NotchCard] {
        var cards: [any NotchCard] = [
            FilesCard(storage: storage, archiver: services.archiver, sharing: services.sharing,
                      previewer: services.previewer, thumbnails: services.thumbnails),
            ClipboardCard(storage: storage, pasteboard: services.pasteboard, permission: services.pasteboardPermission),
            AgentsCard(storage: storage, link: services.agentLink(storage), hooks: services.agentHooks(storage), opener: services.sessionOpener),
            MediaCard(players: services.players),
            CalendarCard(storage: storage, access: services.calendars, permission: services.calendarPermission),
            LevelsCard(volume: services.volume, brightness: services.brightness),
        ]
        #if DEBUG
        cards.append(PilotCard(storage: storage, models: services.pilotModels(storage), pilot: services.pilot))
        cards.append(HelloCard())
        #endif
        return cards
    }
}
