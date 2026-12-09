import SwiftUI

#if os(macOS)
import AppKit
typealias PlatformImage = NSImage
#else
import UIKit
typealias PlatformImage = UIImage
#endif

extension Image {
    init(platformImage: PlatformImage) {
        #if os(macOS)
        self.init(nsImage: platformImage)
        #else
        self.init(uiImage: platformImage)
        #endif
    }
}

// MARK: - View

struct ArtworkView: View {
    let image: PlatformImage?
    let size: CGFloat
    let placeholderSymbol: String

    init(image: PlatformImage?, size: CGFloat, placeholderSymbol: String = "music.note") {
        self.image = image
        self.size = size
        self.placeholderSymbol = placeholderSymbol
    }

    private var cornerRadius: CGFloat { max(4, size * 0.08) }

    var body: some View {
        Group {
            if let image {
                Image(platformImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.quaternary)
                    .overlay(
                        Image(systemName: placeholderSymbol)
                            .font(.system(size: size * 0.35))
                            .foregroundStyle(.secondary)
                    )
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}
