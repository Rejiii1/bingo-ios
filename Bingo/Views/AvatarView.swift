import SwiftUI

/// A round profile picture: the person's photo, or their initial on their
/// chosen color (or a color picked from their name).
struct AvatarView: View {
    let name: String
    var photo: Data?
    var colorHex: String?
    var size: CGFloat = 36

    var body: some View {
        Group {
            if let photo, let ui = UIImage(data: photo) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                ZStack {
                    background
                    Text(initial)
                        .font(.system(size: size * 0.45, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private var initial: String {
        String(name.trimmingCharacters(in: .whitespaces).first ?? "?").uppercased()
    }

    @ViewBuilder private var background: some View {
        if let colorHex, !colorHex.isEmpty {
            Color(hexString: colorHex)
        } else {
            let pair = AvatarView.gradient(for: name)
            LinearGradient(colors: [Color(hexString: pair.0), Color(hexString: pair.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    /// A stable two-color gradient from a name, so people without a picture
    /// still look distinct.
    static func gradient(for name: String) -> (String, String) {
        let pairs = [("#8B5CF6", "#6366F1"), ("#EC4899", "#F43F5E"), ("#F59E0B", "#F97316"), ("#10B981", "#14B8A6"),
                     ("#3B82F6", "#06B6D4"), ("#EF4444", "#F97316"), ("#84CC16", "#22C55E"), ("#6366F1", "#A855F7")]
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFFFFFF }
        return pairs[sum % pairs.count]
    }
}

extension Board {
    var ownerAvatar: some View { AvatarView(name: ownerDisplayName, photo: avatar, colorHex: avatarColor) }
}
