//
//  Notice.swift
//  Pineash
//

import SwiftUI

/// A short message that needs the user's attention, with what to do about it.
struct Notice: View {
    enum Kind {
        case success
        case attention
        case failure

        var systemImage: String {
            switch self {
            case .success: "checkmark.circle.fill"
            case .attention: "exclamationmark.triangle.fill"
            case .failure: "xmark.octagon.fill"
            }
        }

        var color: Color {
            switch self {
            case .success: .green
            case .attention: .orange
            case .failure: .red
            }
        }
    }

    let kind: Kind
    let title: Text
    var message: Text?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: kind.systemImage)
                .foregroundStyle(kind.color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                title
                    .font(.headline)
                if let message {
                    message
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// Numbered instructions the user carries out outside the app.
struct NumberedSteps: View {
    let steps: [Text]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: "\(index + 1).circle.fill")
                        .foregroundStyle(.tint)
                        .accessibilityLabel(Text("Step \(index + 1)"))
                    step
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .font(.subheadline)
        .padding(.vertical, 4)
    }
}
