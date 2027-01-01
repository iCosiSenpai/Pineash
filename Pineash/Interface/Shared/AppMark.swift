//
//  AppMark.swift
//  Pineash
//

import SwiftUI

/// Pineash's own icon, drawn from the same artwork.
struct AppMark: View {
    var size: CGFloat = 56

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
            .fill(LinearGradient(
                colors: [Color(red: 1, green: 0.96, blue: 0.86), Color(red: 1, green: 0.75, blue: 0.47)],
                startPoint: .top,
                endPoint: .bottom,
            ))
            .overlay {
                Image(.logo)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.07)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
