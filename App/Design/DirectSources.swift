import SwiftUI

/// The map and the full-height lists share the same source links.
struct DirectSources: View {
    let urls: [URL]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(urls, id: \.self) { url in
                Link(destination: url) {
                    Text(verbatim: url.host ?? url.absoluteString)
                        .font(.detail)
                        .underline()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.panel, in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}
