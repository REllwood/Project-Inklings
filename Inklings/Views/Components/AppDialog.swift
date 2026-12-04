import SwiftUI

/// The app's own confirmation dialog. Every confirmation in Inklings goes through this, never a
/// system alert. It traps focus, announces itself to VoiceOver, and cancels with Escape, the
/// Cancel button or a click outside.
@Observable
final class DialogPresenter {
    struct Request: Identifiable {
        let id = UUID()
        var title: String
        var message: String
        var confirmTitle: String
        var icon: String
        var isDestructive: Bool
        var onConfirm: () -> Void
    }

    private(set) var request: Request?

    func confirm(_ title: String, message: String, confirmTitle: String, icon: String = "exclamationmark.triangle",
                 destructive: Bool = false, onConfirm: @escaping () -> Void) {
        request = Request(title: title, message: message, confirmTitle: confirmTitle, icon: icon,
                          isDestructive: destructive, onConfirm: onConfirm)
    }

    func cancel() { request = nil }

    func accept() {
        let action = request?.onConfirm
        request = nil
        action?()
    }
}

private struct AppDialogHost: ViewModifier {
    let presenter: DialogPresenter

    func body(content: Content) -> some View {
        let showing = presenter.request != nil
        content
            .disabled(showing)
            .accessibilityHidden(showing)
            .overlay {
                if let request = presenter.request {
                    AppDialogView(request: request, presenter: presenter)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
            }
            .animation(.spring(duration: 0.26, bounce: 0.12), value: presenter.request?.id)
    }
}

extension View {
    func appDialogs(_ presenter: DialogPresenter) -> some View { modifier(AppDialogHost(presenter: presenter)) }
}

private struct AppDialogView: View {
    let request: DialogPresenter.Request
    let presenter: DialogPresenter
    @FocusState private var focused: Choice?

    enum Choice { case cancel, confirm }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.black.opacity(0.32))
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { presenter.cancel() }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: request.icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(request.isDestructive ? Color.red : Color.accentColor)
                        .frame(width: 40, height: 40)
                        .background((request.isDestructive ? Color.red : Color.accentColor).opacity(0.13), in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(request.title)
                            .font(.system(.title3, design: .serif).weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text(request.message)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    Button("Cancel") { presenter.cancel() }
                        .keyboardShortcut(.cancelAction)
                        .focused($focused, equals: .cancel)
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    Button(request.confirmTitle) { presenter.accept() }
                        .focused($focused, equals: .confirm)
                        .buttonStyle(.borderedProminent)
                        .tint(request.isDestructive ? .red : .accentColor)
                        .controlSize(.large)
                        .keyboardShortcut(request.isDestructive ? nil : .defaultAction)
                }
            }
            .padding(24)
            .frame(maxWidth: 440)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.08)))
            .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
            .padding(32)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityLabel(request.title)
            .onKeyPress(.escape) {
                presenter.cancel()
                return .handled
            }
        }
        .onAppear {
            focused = request.isDestructive ? .cancel : .confirm
            AccessibilityNotification.Announcement("\(request.title). \(request.message)").post()
        }
    }
}
