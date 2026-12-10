import SwiftUI

/// A Finder-style document icon: a white page with a folded corner, a few text lines and the file extension.
/// Drawn with plain shapes and the cached `softShadow`, so a grid full of them costs nothing per frame.
struct DocumentIcon: View {
    let name: String
    var size: CGFloat = 52

    var body: some View {
        let w = size * 0.78, h = size
        let fold = w * 0.3
        let ext = (name as NSString).pathExtension.uppercased()
        ZStack(alignment: .topLeading) {
            PageShape(fold: fold)
                .fill(LinearGradient(colors: [.white, Color(hex32: 0xF1F1F4)], startPoint: .top, endPoint: .bottom))
            PageShape(fold: fold)
                .stroke(Color.black.opacity(0.16), lineWidth: 0.6)
            // The folded corner.
            FoldShape(fold: fold)
                .fill(LinearGradient(colors: [Color(hex32: 0xE2E2E7), Color(hex32: 0xC9C9D0)], startPoint: .bottomLeading, endPoint: .topTrailing))
                .overlay(FoldShape(fold: fold).stroke(Color.black.opacity(0.14), lineWidth: 0.5))
                .frame(width: w, height: h)
            VStack(alignment: .leading, spacing: h * 0.055) {
                ForEach(0..<5, id: \.self) { i in
                    Capsule().fill(Color.black.opacity(0.13)).frame(width: i == 4 ? w * 0.32 : w * (i == 0 ? 0.42 : 0.62), height: max(1, h * 0.022))
                }
            }
            .padding(.leading, w * 0.17)
            .padding(.top, h * 0.18)
        }
        .frame(width: w, height: h)
        .overlay(alignment: .bottom) {
            if !ext.isEmpty {
                Text(ext)
                    .font(.system(size: max(7, size * 0.15), weight: .bold))
                    .foregroundStyle(Color(hex32: 0x6E6E76))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: w * 0.9)
                    .padding(.bottom, h * 0.08)
            }
        }
        .softShadow(corner: 2, radius: size * 0.05, y: size * 0.03, opacity: 0.3)
        .frame(width: size, height: size)
    }
}

private struct PageShape: Shape {
    let fold: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c: CGFloat = 2
        p.move(to: CGPoint(x: r.minX + c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - fold, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + fold))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addQuadCurve(to: CGPoint(x: r.maxX - c, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - c), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        p.addQuadCurve(to: CGPoint(x: r.minX + c, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.closeSubpath()
        return p
    }
}

private struct FoldShape: Shape {
    let fold: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.maxX - fold, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - fold, y: r.minY + fold - 2))
        p.addQuadCurve(to: CGPoint(x: r.maxX - fold + 2, y: r.minY + fold), control: CGPoint(x: r.maxX - fold, y: r.minY + fold))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + fold))
        p.closeSubpath()
        return p
    }
}

/// Sidebar rows like Finder's: the symbol in the sidebar's tint (accent blue by default), the title in the text colour.
struct SidebarLabelStyle: LabelStyle {
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) {
            configuration.icon
                .font(.system(size: 14))
                .foregroundStyle(tint)
                .frame(width: 18)
            configuration.title
        }
    }
}

/// Icon of a web app: the service's colour as a squircle with a white symbol (no brand artwork),
/// shaped and shadowed like the built-in app icons.
struct WebAppIcon: View {
    let app: WebApp
    var size: CGFloat = 60

    var body: some View {
        if let own = CustomIcons.image(app.id) {
            // A picture imported in Ajustes → Iconos.
            CustomIconImage(image: own, size: size)
        } else {
            drawn
        }
    }

    private var drawn: some View {
        let base = Color(hex32: app.color)
        return RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
            .fill(LinearGradient(colors: [base.mix(with: .white, by: 0.18), base, base.mix(with: .black, by: 0.18)], startPoint: .top, endPoint: .bottom))
            .overlay {
                Image(systemName: app.symbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .overlay(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.7))
            // A small globe badge says «this is the web version».
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "globe")
                    .font(.system(size: size * 0.17, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(size * 0.045)
                    .background(Circle().fill(Color.black.opacity(0.35)))
                    .offset(x: size * 0.04, y: size * 0.04)
            }
            .frame(width: size, height: size)
            .softShadow(corner: size * 0.225, radius: size * 0.035, y: size * 0.025, opacity: 0.28)
    }
}

extension WebApp {
    @MainActor
    static func forURL(_ url: String) -> WebApp? {
        (catalog + Desk.shared.settings.customWebApps).first { $0.url == url }
    }
}

/// An app of the iPhone: its real icon when iOS gives it, otherwise a symbol on its colour.
struct PhoneAppIcon: View {
    let app: PhoneApp
    var size: CGFloat = 60

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
        if let image = SystemApps.icon(app.id) {
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.6))
        } else {
            let base = Color(hex32: app.color)
            shape
                .fill(LinearGradient(colors: [base.mix(with: .white, by: 0.18), base, base.mix(with: .black, by: 0.18)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    Image(systemName: app.symbol)
                        .font(.system(size: size * 0.46, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .overlay(shape.strokeBorder(.white.opacity(0.22), lineWidth: 0.7))
                .frame(width: size, height: size)
        }
    }
}
