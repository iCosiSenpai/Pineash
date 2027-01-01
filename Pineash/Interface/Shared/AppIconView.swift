//
//  AppIconView.swift
//  Pineash
//

import Kingfisher
import SwiftUI

struct AppIconView: View {
    let url: String
    var size: CGFloat = 52

    @Environment(\.displayScale) private var displayScale

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
    }

    var body: some View {
        KFImage(URL(string: url))
            // Decode the 512 px artwork at the size it is shown.
            .setProcessor(DownsamplingImageProcessor(size: CGSize(width: size, height: size)))
            .scaleFactor(displayScale)
            .cacheOriginalImage()
            .placeholder { shape.fill(.quaternary) }
            .resizable()
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.1), lineWidth: 1 / displayScale) }
            .accessibilityHidden(true)
    }
}
