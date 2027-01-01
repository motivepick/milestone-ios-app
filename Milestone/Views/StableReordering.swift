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
        }
        isHolding = shouldHold(collectionView, at: session.location(in: collectionView), over: destination)
        if isHolding { return UICollectionViewDropProposal(operation: .move, intent: .unspecified) }
        return original?.collectionView?(collectionView, dropSessionDidUpdate: session, withDestinationIndexPath: destination)
            ?? UICollectionViewDropProposal(operation: .cancel)
    }

    func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: any UICollectionViewDropCoordinator) {
        let coordinator = isHolding ? RedirectedDropCoordinator(coordinator, to: shownIndexPath(collectionView)) : coordinator
        original?.collectionView(collectionView, performDropWith: coordinator)
        reset()
    }

    func collectionView(_ collectionView: UICollectionView, dropSessionDidEnd session: any UIDropSession) {
        original?.collectionView?(collectionView, dropSessionDidEnd: session)
        reset()
    }

    /// The destination is the row under the finger, and the frames stay keyed by the index paths the rows had when the drag started,
    /// so the frame of the dragged row is where the collection view currently shows it, even after it moved.
    private func shouldHold(_ collectionView: UICollectionView, at location: CGPoint, over destination: IndexPath?) -> Bool {
        guard let dragged else { return false }
        return Self.shouldHold(at: location.y, dragged: dragged, over: destination) { collectionView.layoutAttributesForItem(at: $0)?.frame }
    }

    nonisolated static func shouldHold(at y: CGFloat, dragged: IndexPath, over destination: IndexPath?, frame: (IndexPath) -> CGRect?) -> Bool {
        guard let destination, destination != dragged, destination.section == dragged.section,
              let target = frame(destination), let current = frame(dragged) else { return false }
        return !moveKeepsTheFingerOverTheRow(at: y, dragged: current, target: target)
    }

    private func shownIndexPath(_ collectionView: UICollectionView) -> IndexPath? {
        guard let dragged, let shown = collectionView.layoutAttributesForItem(at: dragged)?.frame else { return nil }
        let others = (0..<collectionView.numberOfItems(inSection: dragged.section)).filter { $0 != dragged.item }
            .compactMap { collectionView.layoutAttributesForItem(at: IndexPath(item: $0, section: dragged.section))?.frame }
        return IndexPath(item: Self.shownIndex(of: shown, among: others), section: dragged.section)
    }

    /// The index the dragged row takes when dropped where it is shown, among the other rows of its section.
    nonisolated static func shownIndex(of dragged: CGRect, among others: [CGRect]) -> Int {
        others.filter { $0.minY < dragged.minY }.count
    }

    /// After the move the dragged row takes the edge of the target row that is closer to it.
    /// A move that leaves the finger outside the dragged row would be undone by the next update.
    nonisolated static func moveKeepsTheFingerOverTheRow(at y: CGFloat, dragged: CGRect, target: CGRect) -> Bool {
        target.minY < dragged.minY ? y < target.minY + dragged.height : y > target.maxY - dragged.height
    }

    private func reset() {
        session = nil
        dragged = nil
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
