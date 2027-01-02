import SwiftUI
import UIKit

/// A field for a new task that grows with the text, so a long thought can be read before it is added.
/// SwiftUI text fields either hide the keyboard on Return or insert a line break first, and the multiline one
/// grows for a moment. This one handles Return before anything changes, so the keyboard stays for the next task
/// without a jump. A task name is one line, so a pasted line break becomes a space.
struct NewTaskField: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    @Binding var isFocused: Bool
    let onReturn: () -> Void

    static var lineHeight: CGFloat { UIFont.preferredFont(forTextStyle: .body).lineHeight }

    func makeUIView(context: Context) -> UITextView {
        let field = UITextView()
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.backgroundColor = .clear
        field.isScrollEnabled = false
        field.textContainerInset = .zero
        field.textContainer.lineFragmentPadding = 0
        field.returnKeyType = .default
        field.delegate = context.coordinator
        field.accessibilityIdentifier = "newTask"
        field.accessibilityLabel = placeholder
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let label = context.coordinator.placeholder
        label.text = placeholder
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .placeholderText
        label.isAccessibilityElement = false
        label.translatesAutoresizingMaskIntoConstraints = false
        field.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: field.leadingAnchor),
            label.topAnchor.constraint(equalTo: field.topAnchor),
            label.widthAnchor.constraint(lessThanOrEqualTo: field.widthAnchor),
        ])
        return field
    }

    func updateUIView(_ field: UITextView, context: Context) {
        context.coordinator.parent = self
        if field.text != text { field.text = text }
        context.coordinator.placeholder.isHidden = !text.isEmpty
        if isFocused != field.isFirstResponder {
            // Changing the first responder while SwiftUI updates the views is not allowed
            DispatchQueue.main.async {
                if isFocused { field.becomeFirstResponder() } else { field.resignFirstResponder() }
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView field: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        let height = field.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: width, height: max(height, Self.lineHeight))
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: NewTaskField
        let placeholder = UILabel()

        init(parent: NewTaskField) { self.parent = parent }

        func textView(_ field: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard text == "\n" else { return true }
            parent.onReturn()
            return false
        }

        func textViewDidChange(_ field: UITextView) {
            let text = field.text as NSString
            if text.rangeOfCharacter(from: .newlines).location != NSNotFound {
                // Every line break is one UTF-16 unit replaced by one, so the caret stays where it was
                let selection = field.selectedRange
                field.text = text.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
                field.selectedRange = selection
            }
            placeholder.isHidden = field.hasText
            parent.text = field.text
        }

        func textViewDidBeginEditing(_ field: UITextView) {
            if !parent.isFocused { parent.isFocused = true }
        }

        func textViewDidEndEditing(_ field: UITextView) {
            if parent.isFocused { parent.isFocused = false }
        }
    }
}
