//
//  iTermBrowserRestorableState.swift
//  iTerm2
//
//  Created by George Nachman on 6/27/25.
//

@available(macOS 11, *)
struct iTermBrowserRestorableState {
    var interactionState: NSData?
    /// The page shown when saved. Lets a restored Sumi page (a Document tab)
    /// be recognised before WebKit has loaded it again.
    var url: String?

    var dictionaryValue: [String: Any] {
        let dict: [CodingKeys: Any?] = [
            .interactionState: interactionState,
            .url: url
        ]
        return dict.compactMapValues {
            $0
        }.reduce(into: [:]) { result, element in
            result[element.key.rawValue] = element.value
        }
    }

    private enum CodingKeys: String, CodingKey {
        case interactionState
        case url
    }

    static func create(from dictionary: [String: Any]) -> Self {
        return Self(
            interactionState: dictionary[CodingKeys.interactionState.rawValue] as? NSData,
            url: dictionary[CodingKeys.url.rawValue] as? String)
    }
}
