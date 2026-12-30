import LoomCore
import LoomTelegram
import LoomUI
import SwiftSignalKit
import TelegramCore
import TelegramUtils
import Colors
import ChatMessageContent

final class StoryChromeAreaState {
    var areas: [MediaArea] = []
    var counts: [Int] = []
    var reactions: AvailableReactions?
    var frames: [Int64: EmojiFrameRegistration] = [:]
    var weatherFiles: [String: TelegramMediaFile] = [:]
    var weatherDisposables: [String: MetaDisposable] = [:]
    var key = ""

    deinit {
        for disposable in weatherDisposables.values {
            disposable.dispose()
        }
    }
}

extension StoryChromeView {
    func setAreas(_ item: EngineStoryItem, key: String, reactions: AvailableReactions?, animated: Bool) {
        let areas = item.mediaAreas
        let counts = areas.map { area -> Int in
            guard case let .reaction(_, reaction, _) = area else { return 0 }
            return Int(item.views?.reactions.first(where: { $0.value == reaction })?.count ?? 0)
        }
        guard key != areaState.key || areas != areaState.areas || counts != areaState.counts ||
                reactions?.reactions.count != areaState.reactions?.reactions.count else { return }
        areaState.counts = counts
        areaState.key = key
        areaState.areas = areas
        areaState.reactions = reactions
        publishAreas(animated: animated)
    }

    private func publishAreas(animated: Bool) {
        let state = areaState
        var kept: [Int64: EmojiFrameRegistration] = [:]
        func frames(_ id: Int64?, _ file: TelegramMediaFile?) -> Value {
            guard let id else { return "" }
            kept[id] = kept[id] ?? state.frames[id] ?? EmojiFrames.register(fileId: id, file: file, context: context)
            return .string(kept[id]?.key ?? "")
        }
        let records = state.areas.enumerated().map { index, area -> Value in
            let c = area.coordinates
            var fields: LoomRecord = [
                "kind": .string(area.kind), "index": .int(index), "rotation": .double(c.rotation),
                "x": .double(c.x), "y": .double(c.y), "w": .double(c.width), "h": .double(c.height)
            ]
            switch area {
            case let .reaction(_, reaction, flags):
                let dark = flags.contains(.isDark)
                let found = state.reactions?.reactions.first(where: { $0.value == reaction }), effect = found?.aroundAnimation?._parse()
                let sticker = found?.selectAnimation._parse()
                let id: Int64? = if case let .custom(fileId) = reaction { fileId } else { sticker?.fileId.id }
                fields["sticker"] = frames(id, sticker)
                fields["effect"] = frames(effect?.fileId.id, effect)
                fields["dark"] = .bool(dark)
                fields["flipped"] = .bool(flags.contains(.isFlipped))
                fields["count"] = .int(state.counts[index])
            case let .weather(_, emoji, temperature, argb):
                let file = weatherFile(emoji)
                fields["sticker"] = frames(file?.fileId.id, file)
                let color = PlatformColor(argb: UInt32(bitPattern: argb))
                fields["color"] = .string(LoomColorHex.clampedSRGB(color.withAlphaComponent(1), omittingOpaqueAlpha: true))
                fields["cornerRadius"] = c.cornerRadius.map(Value.double) ?? .null
                fields["lightness"] = .double(color.lightness)
                fields["temperature"] = .string(temperature.isFinite ? LoomLocaleFormatters.temperature(temperature) : "")
                fields["emoji"] = .string(emoji)
            default: break
            }
            return .record(fields)
        }
        state.frames = kept
        handle("setAreas", [.bool(animated), .list(records), .string(state.key), .double(bounds.width), .double(bounds.height), .double(System.backingScale)])
    }

    private func weatherFile(_ emoji: String) -> TelegramMediaFile? {
        let state = areaState
        if state.weatherDisposables[emoji] == nil {
            let disposable = MetaDisposable()
            state.weatherDisposables[emoji] = disposable
            let stripped = emoji.replacingOccurrences(of: "\u{fe0f}", with: "")
            let lookup = context.diceCache.animatedEmojies(for: [emoji]) |> map { items in
                (items[emoji] ?? items[stripped] ?? items[stripped + "\u{fe0f}"])?.file._parse()
            } |> deliverOnMainQueue
            disposable.set(lookup.start(next: { [weak self] file in
                guard let self else { return }
                let changed = self.areaState.weatherFiles[emoji]?.fileId != file?.fileId
                self.areaState.weatherFiles[emoji] = file
                if changed {
                    self.publishAreas(animated: false)
                }
            }))
        }
        return state.weatherFiles[emoji]
    }
}
