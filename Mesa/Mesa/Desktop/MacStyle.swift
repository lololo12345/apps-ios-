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
