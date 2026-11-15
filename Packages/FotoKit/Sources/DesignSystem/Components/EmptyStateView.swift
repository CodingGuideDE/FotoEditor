import SwiftUI

/// Large symbol, one line of title, optional message and an optional primary action.
public struct EmptyStateView<Actions: View>: View {
    private let systemImage: String
    private let title: String
    private let message: String?
    private let actions: Actions

    public init(systemImage: String, title: String, message: String? = nil, @ViewBuilder actions: () -> Actions) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.actions = actions()
    }

    public var body: some View {
        VStack(spacing: DS.Spacing.l) {
            Image(systemName: systemImage)
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(Color.textSecondary)
            VStack(spacing: DS.Spacing.s) {
                Text(title)
                    .font(.emptyStateTitle)
                if let message {
                    Text(message)
                        .font(.controlLabel)
                        .foregroundStyle(Color.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            actions
        }
        .padding(DS.Spacing.xl)
        .frame(maxWidth: 420)
    }
}

extension EmptyStateView where Actions == EmptyView {
    public init(systemImage: String, title: String, message: String? = nil) {
        self.init(systemImage: systemImage, title: title, message: message) { EmptyView() }
    }
}
