import RestageKit
import SwiftUI

struct VersionEditorView: View {
    @ObservedObject var model: VersionEditorModel

    static let canvasSize = CGSize(width: 520, height: 230)

    private static let space = "versionEditor"
    private static let screenGap: CGFloat = 12
    private static let labelHeight: CGFloat = 16
    private static let cascadeStep: CGFloat = 6
    private static let labelStep: CGFloat = 14
    private static let frontLayer: Double = 1_000_000
    private static let tints: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .yellow, .red]

    private struct Drag: Equatable {
        let screen: Int
        let item: Int
        let translation: CGSize
    }

    @State private var drag: Drag?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            canvas
            if model.isEditable {
                HStack {
                    Text(L10n.string("version_editor.hint"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Toggle(L10n.string("version_editor.snap"), isOn: $model.snapsToCells)
                        .toggleStyle(.checkbox)
                }
            }
        }
    }

    private var canvas: some View {
        let rects: [CGRect] = screenRects
        return ZStack(alignment: .topLeading) {
            ForEach(model.screens.indices, id: \.self) { index in
                screenBackground(index, in: rects[index])
            }
            ForEach(model.screens.indices, id: \.self) { screen in
                ForEach(model.screens[screen].items.indices, id: \.self) { item in
                    itemView(item, of: screen, rects: rects)
                }
            }
        }
        .frame(width: Self.canvasSize.width, height: Self.canvasSize.height, alignment: .topLeading)
        .coordinateSpace(name: Self.space)
    }

    private var screenRects: [CGRect] {
        let order: [Int] = model.screens.indices.sorted {
            model.screens[$0].center.x < model.screens[$1].center.x
        }
        let widths: CGFloat = model.screens.reduce(0) { $0 + $1.area.width }
        let tallest: CGFloat = model.screens.map(\.area.height).max() ?? 1
        let gaps: CGFloat = Self.screenGap * CGFloat(max(0, model.screens.count - 1))
        let height: CGFloat = Self.canvasSize.height - Self.labelHeight
        let scale: CGFloat = min(
            (Self.canvasSize.width - gaps) / max(widths, 1), height / max(tallest, 1))
        var rects: [CGRect] = Array(repeating: .zero, count: model.screens.count)
        var x: CGFloat = 0
        for index in order {
            let size = CGSize(
                width: model.screens[index].area.width * scale,
                height: model.screens[index].area.height * scale)
            rects[index] = CGRect(
                x: x, y: Self.labelHeight + (height - size.height) / 2,
                width: size.width, height: size.height)
            x += size.width + Self.screenGap
        }
        return rects
    }

    private func screenBackground(_ index: Int, in rect: CGRect) -> some View {
        let names: [ScreenName] = model.screenNames
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color.primary.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.25), lineWidth: 1))
                .frame(width: rect.width, height: rect.height)
                .offset(y: Self.labelHeight)
            Text(names.indices.contains(index) ? ScreenLabel.text(names[index]) : "")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: rect.width, alignment: .topLeading)
        .offset(x: rect.minX, y: rect.minY - Self.labelHeight)
        .allowsHitTesting(false)
    }

    private func baseRect(_ item: ItemDraft, in screen: CGRect) -> CGRect {
        let unit: CGRect = EditorPlacement.unitRect(of: item)
        return CGRect(
            x: screen.minX + unit.minX * screen.width,
            y: screen.minY + unit.minY * screen.height,
            width: unit.width * screen.width,
            height: unit.height * screen.height)
    }

    private func cascade(_ item: Int, of screen: Int) -> CGFloat {
        let items: [ItemDraft] = model.screens[screen].items
        let unit: CGRect = EditorPlacement.unitRect(of: items[item])
        let earlier: Int = items.prefix(item).filter { EditorPlacement.unitRect(of: $0) == unit }.count
        return CGFloat(earlier) * Self.cascadeStep
    }

    private func labelRow(_ item: Int, of screen: Int) -> CGFloat {
        let items: [ItemDraft] = model.screens[screen].items
        let origin: CGPoint = EditorPlacement.unitRect(of: items[item]).origin
        let earlier: Int = items.prefix(item).filter {
            EditorPlacement.unitRect(of: $0).origin == origin
        }.count
        return CGFloat(earlier) * Self.labelStep
    }

    private func itemView(_ item: Int, of screen: Int, rects: [CGRect]) -> some View {
        let entry: ItemDraft = model.screens[screen].items[item]
        let rect: CGRect = baseRect(entry, in: rects[screen])
        let shift: CGFloat = cascade(item, of: screen)
        let current: Drag? = drag.flatMap { $0.screen == screen && $0.item == item ? $0 : nil }
        let tint: Color = Self.tints[item % Self.tints.count]
        let row: CGFloat = current == nil ? labelRow(item, of: screen) - shift : 0
        return RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(tint.opacity(current == nil ? 0.14 : 0.4))
            .overlay(
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(tint.opacity(0.9), lineWidth: 1))
            .overlay(alignment: .topLeading) {
                Text(entry.app)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(tint.opacity(0.9), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                    .fixedSize()
                    .offset(x: 2, y: 2 + max(row, 0))
            }
            .frame(width: max(rect.width - shift, 8), height: max(rect.height - shift, 8))
            .offset(
                x: rect.minX + shift + (current?.translation.width ?? 0),
                y: rect.minY + shift + (current?.translation.height ?? 0))
            .zIndex(
                current == nil
                    ? Self.frontLayer - Double(rect.width * rect.height) - Double(item) * 0.001
                    : Self.frontLayer)
            .help(entry.app)
            .gesture(dragGesture(item, of: screen, from: rect, rects: rects), including: model.isEditable ? .all : .none)
            .contextMenu {
                if model.isEditable {
                    Button(L10n.string("version_editor.remove")) {
                        model.remove(item: item, of: screen)
                    }
                }
            }
    }

    private func dragGesture(
        _ item: Int, of screen: Int, from rect: CGRect, rects: [CGRect]
    ) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named(Self.space))
            .onChanged { value in
                drag = Drag(screen: screen, item: item, translation: value.translation)
            }
            .onEnded { value in
                drag = nil
                guard let target = rects.firstIndex(where: { $0.contains(value.location) }) else {
                    return
                }
                let area: CGRect = rects[target]
                let moved: CGRect = rect.offsetBy(dx: value.translation.width, dy: value.translation.height)
                model.move(
                    item: item, of: screen, to: target,
                    origin: CGPoint(
                        x: (moved.minX - area.minX) / area.width,
                        y: (moved.minY - area.minY) / area.height),
                    pointer: CGPoint(
                        x: (value.location.x - area.minX) / area.width,
                        y: (value.location.y - area.minY) / area.height))
            }
    }
}
