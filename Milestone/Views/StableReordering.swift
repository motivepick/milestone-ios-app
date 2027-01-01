import SwiftUI
import UIKit

extension View {
    /// Stops a short row dragged slowly over a taller one from swapping with it back and forth, must be applied to a view inside a row.
    ///
    /// While dragging, the list moves the dragged row to the place of the row under the finger. When the finger is over the part
    /// of the taller row that the taller row covers both before and after the move, every next touch update moves the rows back.
    /// So, as in a table view, a move is only allowed when the finger ends up over the new place of the dragged row.
    func stableListReordering() -> some View {
        background(StableReorderingInstaller())
    }
}

private struct StableReorderingInstaller: UIViewRepresentable {
    func makeUIView(context: Context) -> InstallerView {
        let view = InstallerView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: InstallerView, context: Context) {
        uiView.install()
    }

    final class InstallerView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            install()
        }

        func install() {
            var view = superview
            while let current = view, !(current is UICollectionView) { view = current.superview }
            guard let collection = view as? UICollectionView,
                  let original = collection.dropDelegate, !(original is StableReorderingDropDelegate) else { return }
            let proxy = StableReorderingDropDelegate(original: original)
            objc_setAssociatedObject(collection, &StableReorderingDropDelegate.key, proxy, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            collection.dropDelegate = proxy
        }
    }
}

final class StableReorderingDropDelegate: NSObject, UICollectionViewDropDelegate {
    nonisolated(unsafe) static var key: UInt8 = 0

    // Read by the Objective-C runtime to forward the rest of the delegate methods, always on the main thread
    nonisolated(unsafe) private weak var original: (any UICollectionViewDropDelegate)?
    private var session: ObjectIdentifier?
    private var dragged: IndexPath?
    /// Where the collection view currently shows the dragged row
    private var placeholder: IndexPath?
    private var isHolding = false

    init(original: any UICollectionViewDropDelegate) {
        self.original = original
    }

    nonisolated override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || (original?.responds(to: selector) ?? false)
    }

    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? {
        original
    }

    func collectionView(_ collectionView: UICollectionView, dropSessionDidUpdate session: any UIDropSession, withDestinationIndexPath destination: IndexPath?) -> UICollectionViewDropProposal {
        if ObjectIdentifier(session) != self.session {
            // The drag starts over the dragged row
            self.session = ObjectIdentifier(session)
            dragged = destination
            placeholder = destination
        }
        isHolding = shouldHold(collectionView, at: session.location(in: collectionView), over: destination)
        if isHolding { return UICollectionViewDropProposal(operation: .move, intent: .unspecified) }
        if let destination, destination != dragged { placeholder = destination }
        return original?.collectionView?(collectionView, dropSessionDidUpdate: session, withDestinationIndexPath: destination)
            ?? UICollectionViewDropProposal(operation: .cancel)
    }

    func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: any UICollectionViewDropCoordinator) {
        let coordinator = isHolding ? RedirectedDropCoordinator(coordinator, to: placeholder) : coordinator
        original?.collectionView(collectionView, performDropWith: coordinator)
        reset()
    }

    func collectionView(_ collectionView: UICollectionView, dropSessionDidEnd session: any UIDropSession) {
        original?.collectionView?(collectionView, dropSessionDidEnd: session)
        reset()
    }

    private func shouldHold(_ collectionView: UICollectionView, at location: CGPoint, over destination: IndexPath?) -> Bool {
        guard let destination, let dragged, destination != dragged, destination != placeholder, destination.section == dragged.section,
              let target = collectionView.layoutAttributesForItem(at: destination)?.frame,
              let current = collectionView.layoutAttributesForItem(at: dragged)?.frame else { return false }
        return !Self.moveKeepsTheFingerOverTheRow(at: location.y, dragged: current, target: target)
    }

    /// After the move the dragged row takes the edge of the target row that is closer to it.
    /// A move that leaves the finger outside the dragged row would be undone by the next update.
    nonisolated static func moveKeepsTheFingerOverTheRow(at y: CGFloat, dragged: CGRect, target: CGRect) -> Bool {
        target.minY < dragged.minY ? y < target.minY + dragged.height : y > target.maxY - dragged.height
    }

    private func reset() {
        session = nil
        dragged = nil
        placeholder = nil
        isHolding = false
    }
}

/// Drops the row where the collection view shows it, not where the finger is, when the last move was held back.
private final class RedirectedDropCoordinator: NSObject, UICollectionViewDropCoordinator {
    private let base: any UICollectionViewDropCoordinator
    let destinationIndexPath: IndexPath?

    init(_ base: any UICollectionViewDropCoordinator, to destination: IndexPath?) {
        self.base = base
        destinationIndexPath = destination
    }

    var items: [any UICollectionViewDropItem] { base.items }
    var proposal: UICollectionViewDropProposal { UICollectionViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath) }
    var session: any UIDropSession { base.session }

    func drop(_ dragItem: UIDragItem, to placeholder: UICollectionViewDropPlaceholder) -> any UICollectionViewDropPlaceholderContext {
        base.drop(dragItem, to: placeholder)
    }

    func drop(_ dragItem: UIDragItem, toItemAt indexPath: IndexPath) -> any UIDragAnimating {
        base.drop(dragItem, toItemAt: indexPath)
    }

    func drop(_ dragItem: UIDragItem, intoItemAt indexPath: IndexPath, rect: CGRect) -> any UIDragAnimating {
        base.drop(dragItem, intoItemAt: indexPath, rect: rect)
    }

    func drop(_ dragItem: UIDragItem, to target: UIDragPreviewTarget) -> any UIDragAnimating {
        base.drop(dragItem, to: target)
    }
}
