import ChatHistoryModel
import ChatInputText
import Postbox
import TelegramCore
import XCTest

extension ChatHistoryMediaModeTests {
    func testAnEmojiOfTheDiceListIsSentAsDice() throws {
        let shared = try sharedCardAccount(), contents = AssistantContents(.welcomeMessages)
        let context = MediaModeTestContext(account: shared.account, accountManager: shared.accountManager)
        context.appConfiguration.data = .dictionary(["emojies_send_dice": .array([.string("🎲"), .string("❤\u{fe0f}")])])
        func sent(_ text: String, to namespace: PeerId.Namespace = Namespaces.Peer.CloudUser, in context: MediaModeTestContext) -> String? {
            let peerId = PeerId(namespace: namespace, id: ._internalFromInt64Value(2))
            _ = Sender.enqueue(input: ChatTextInputState(inputText: text), context: context, peerId: peerId, replyId: nil, threadId: nil, customChatContents: contents)
            guard contents.enqueued.count == 1, case let .message(text, _, _, media, _, _, _, _, _, _) = contents.enqueued[0] else { return nil }
            return (media?.media as? TelegramMediaDice).map { "dice \($0.emoji)\(text)" } ?? text
        }
        XCTAssertEqual(sent("🎲", in: context), "dice 🎲")
        XCTAssertEqual(sent("❤", in: context), "dice ❤")
        XCTAssertEqual(sent("🎲 1", in: context), "🎲 1")
        XCTAssertEqual(sent("🎲", to: Namespaces.Peer.SecretChat, in: context), "🎲")
        XCTAssertEqual(sent("🎲", in: shared), "🎲")
    }

    func testAnAlbumEndsWhereAFileBegins() throws {
        let shared = try sharedCardAccount(), contents = AssistantContents(.welcomeMessages)
        let photo = TelegramMediaImage(imageId: MediaId(namespace: Namespaces.Media.LocalImage, id: 1), representations: [], immediateThumbnailData: nil, reference: nil, partialReference: nil, flags: [])
        let file = TelegramMediaFile(fileId: MediaId(namespace: Namespaces.Media.LocalFile, id: 2), partialReference: nil, resource: LocalFileMediaResource(fileId: 2), previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: nil, mimeType: "image/png", size: 1, attributes: [], alternativeRepresentations: [])
        _ = Sender.enqueue(media: [file, photo, photo, file, file], caption: ChatTextInputState(inputText: "all"), context: shared, peerId: PeerId(namespace: Namespaces.Peer.CloudUser, id: ._internalFromInt64Value(2)), replyId: nil, threadId: nil, isCollage: true, customChatContents: contents)
        let sent = contents.enqueued.compactMap { message -> (text: String, key: Int64)? in if case let .message(text, _, _, _, _, _, _, key?, _, _) = message { (text, key) } else { nil } }
        XCTAssertEqual(sent.map { item in "\(item.text)\(sent.firstIndex { $0.key == item.key } ?? -1)" }, ["0", "all1", "1", "3", "3"])
    }
}
