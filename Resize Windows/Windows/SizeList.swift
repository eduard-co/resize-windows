// This file knows which sizes a person wants to see. That is the ready-made list in Resolution.swift,
// without the sizes they turned off, plus the sizes they added themselves.
//
// The main window, the Resize menu, the menu bar pop-up and the Safari button all show this list.
// People change it in the Sizes tab of the settings.

import Foundation

/// One column of sizes: a shape such as 16:9, or the person's own sizes.
///
/// An "enum" is a fixed list of choices. "nonisolated" means that any part of the app may use it.
nonisolated enum SizeGroup: Hashable, Identifiable, Sendable {
    /// The ready-made sizes of one shape.
    case ratio(AspectRatio)

    /// The sizes the person added.
    case own

    /// What tells one column apart from another. The column itself will do.
    var id: Self { self }
}

/// The sizes to show.
///
/// A "struct" is a small bundle of values that belong together. "Equatable" lets us check whether
/// two lists are the same.
nonisolated struct SizeList: Equatable, Sendable {
    /// The sizes the person added, smallest first. "private(set)" means that everyone may look at
    /// this, but that only the code in this struct may change it.
    private(set) var own: [Resolution] = []

    /// The ready-made sizes that were turned off. We remember these and not the ones that are on, so
    /// that a size we add in a later version shows up by itself.
    private(set) var hidden: Set<Resolution> = []

    /// How many own sizes there can be. The main window shows them as a column, and with more than
    /// this it would have to grow.
    static let mostOwn = 8

    /// Every ready-made size, in one long list.
    static let builtIn = AspectRatio.allCases.flatMap(\.resolutions)

    /// An empty list to start with: nothing added and nothing turned off.
    init() {}

    /// Makes a list from texts such as "1280 × 720", which is how it is saved. Anything that makes
    /// no sense is left out, because the saved settings could be damaged.
    init(own: [String], hidden: [String]) {
        for text in own {
            if let size = Resolution(label: text) { add(size) }
        }

        for text in hidden {
            if let size = Resolution(label: text) { show(size, false) }
        }
    }

    // MARK: - Looking

    /// The columns to show, from left to right. A shape without any sizes left is skipped, and so
    /// are the own sizes if there are none.
    var groups: [SizeGroup] {
        let ratios = AspectRatio.allCases.filter { !sizes(in: .ratio($0)).isEmpty }
        return ratios.map(SizeGroup.ratio) + (own.isEmpty ? [] : [.own])
    }

    /// The sizes in one column.
    func sizes(in group: SizeGroup) -> [Resolution] {
        switch group {
        case .ratio(let ratio): return ratio.resolutions.filter { !hidden.contains($0) }
        case .own: return own
        }
    }

    /// Is this ready-made size turned on?
    func isShown(_ size: Resolution) -> Bool { !hidden.contains(size) }

    /// Can this ready-made size be turned off? The last one can't, because the app would be empty.
    func canHide(_ size: Resolution) -> Bool {
        isShown(size) && hidden.count < Self.builtIn.count - 1
    }

    /// Is this size in the list already, either as an own size or as a ready-made one that is on?
    func contains(_ size: Resolution) -> Bool {
        own.contains(size) || (Self.builtIn.contains(size) && isShown(size))
    }

    /// Is there room for another own size?
    var isFull: Bool { own.count >= Self.mostOwn }

    // MARK: - Changing

    // "mutating" marks a function that changes the struct it belongs to.

    /// Adds a size. If it is a ready-made size that was turned off, it is turned on again instead.
    mutating func add(_ size: Resolution) {
        if Self.builtIn.contains(size) {
            show(size, true)
            return
        }

        // "guard" stops here if the size is in the list already or if there is no room.
        guard !own.contains(size), !isFull else { return }
        own.append(size)

        // Narrow sizes first. If two are equally wide, the lower one comes first.
        own.sort { ($0.width, $0.height) < ($1.width, $1.height) }
    }

    /// Takes away one of the person's own sizes.
    mutating func remove(_ size: Resolution) { own.removeAll { $0 == size } }

    /// Turns a ready-made size on or off.
    mutating func show(_ size: Resolution, _ isShown: Bool) {
        if isShown {
            hidden.remove(size)
        } else if Self.builtIn.contains(size), canHide(size) {
            hidden.insert(size)
        }
    }

    /// Turns every ready-made size on again.
    mutating func showAll() { hidden = [] }
}

/// An "extension" adds something to code that already exists. This one reads a size back from text.
nonisolated extension Resolution {
    /// Turns "1280 × 720" back into a size. The answer is nil, which means "nothing", if the text
    /// isn't a size.
    init?(label: String) {
        let parts = label.components(separatedBy: "×")
        guard parts.count == 2 else { return nil }
        self.init(width: parts[0], height: parts[1])
    }
}
