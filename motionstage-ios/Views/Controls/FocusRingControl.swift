import SwiftUI
import UIKit

/// Cinema lens ring control — a large arc anchored to the left viewport edge.
/// The position indicator is FIXED; the ring markings rotate as the value changes.
/// Markings and labels are on the OUTER rim so the user's hand doesn't obscure them.
/// Each lens parameter has a distinctive color. Supports user-set marks and haptic feedback.
struct LensRingControl: View {
    let parameter: LensParameter
    @Binding var value: Float
    var marks: [Float]
    var isMarkingMode: Bool = false
    var onChanged: ((Float) -> Void)?
    var onAddMark: (() -> Void)?
    var onRemoveMark: ((Float) -> Void)?
    var onClearMarks: (() -> Void)?

    // Geometry
    private let ringRadius: CGFloat = 200
    private let ringWidth: CGFloat = 64 // thicker ring (moved inner edge inward)
    private let knurlCount = 120
    private let totalSweep: Double = 300 // degrees for full value range
    private let visibleHalfArc: Double = 75 // degrees visible each side of indicator

    @State private var isDragging = false
    @State private var dragStartNormalized: Double = 0
    @State private var lastRatchetAngle: Double = 0

    /// The tint color for this ring, derived from the lens parameter.
    private var tint: Color { parameter.color }

    /// The user mark closest to the current indicator position, if any.
    private var nearbyMark: Float? {
        let valueNorm = parameter.normalize(value)
        return marks.first { abs(parameter.normalize($0) - valueNorm) < 0.015 }
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            ZStack(alignment: .leading) {
                // Ring canvas
                Canvas { context, size in
                    let center = CGPoint(x: -ringRadius * 0.5, y: size.height / 2)
                    let norm = parameter.normalize(value)
                    let ringOffset = -norm * totalSweep

                    drawRingBand(context: context, center: center, offset: ringOffset)
                    drawRingEdges(context: context, center: center)
                    drawKnurledGrooves(context: context, center: center, offset: ringOffset)
                    drawMinorTicks(context: context, center: center, offset: ringOffset)
                    drawMajorMarkings(context: context, center: center, offset: ringOffset)
                    drawUserMarks(context: context, center: center, offset: ringOffset)
                    drawFixedIndicator(context: context, center: center)
                }
                .frame(width: ringRadius + 100, height: ringRadius * 2 + 20)
                .contentShape(
                    Path { p in
                        let center = CGPoint(x: -ringRadius * 0.5, y: (ringRadius * 2 + 20) / 2)
                        p.addArc(center: center, radius: ringRadius + ringWidth / 2 + 20,
                                 startAngle: .degrees(-visibleHalfArc), endAngle: .degrees(visibleHalfArc), clockwise: false)
                        p.addArc(center: center, radius: ringRadius - ringWidth / 2,
                                 startAngle: .degrees(visibleHalfArc), endAngle: .degrees(-visibleHalfArc), clockwise: true)
                        p.closeSubpath()
                    }
                )
                .gesture(dragGesture)

                // Value readout + mark button — inline at indicator position
                HStack(spacing: 12) {
                    valueReadout

                    if isMarkingMode {
                        markActionButton
                            .transition(.opacity.combined(with: .scale(scale: 0.85)))
                    }
                }
                .animation(.easeOut(duration: 0.15), value: isMarkingMode)
                .animation(.easeOut(duration: 0.1), value: nearbyMark)
                .offset(x: ringRadius * 0.5 + ringWidth / 2 + 46, y: 0)
            }

            Spacer()
        }
        .opacity(isDragging || isMarkingMode ? 1.0 : 0.65)
        .animation(.easeOut(duration: 0.15), value: isDragging)
        .animation(.easeOut(duration: 0.15), value: isMarkingMode)
    }

    // MARK: - Value Readout

    private var valueReadout: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(parameter.formatValue(value))
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundStyle(tint)
            Text(parameter.label)
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(Color.msHUDDim)
                .tracking(1.5)
        }
    }

    // MARK: - Mark Action Button

    /// Contextual mark button: shows MARK when no nearby mark, or × with value when on a mark.
    /// Tap to add/remove individual mark. Long press to clear all marks.
    private var markActionButton: some View {
        let nearby = nearbyMark
        let isRemove = nearby != nil
        let buttonTint = isRemove ? Color.msWarning : tint

        return HStack(spacing: 4) {
            Image(systemName: isRemove ? "xmark" : "mappin")
                .font(.system(size: 10, weight: .bold))
            Text(isRemove ? parameter.formatValue(nearby!) : "MARK")
                .font(.system(size: 9, weight: .bold))
                .tracking(1)
        }
        .foregroundStyle(buttonTint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(buttonTint.opacity(0.12))
                .overlay(Capsule().strokeBorder(buttonTint.opacity(0.3), lineWidth: 0.5))
        )
        .contentShape(Capsule())
        .onTapGesture {
            if let nearby {
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                onRemoveMark?(nearby)
            } else {
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                onAddMark?()
            }
        }
        .onLongPressGesture(minimumDuration: 0.4) {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            onClearMarks?()
        }
    }

    // MARK: - Drag Gesture

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { drag in
                if !isDragging {
                    isDragging = true
                    dragStartNormalized = parameter.normalize(value)
                    lastRatchetAngle = dragStartNormalized * totalSweep
                    UISelectionFeedbackGenerator().prepare()
                }

                let dragDelta = -drag.translation.height
                let sensitivity = totalSweep / 400.0
                let newNorm = dragStartNormalized + Double(dragDelta) * sensitivity / totalSweep
                let newValue = parameter.denormalize(newNorm)
                value = newValue
                onChanged?(newValue)

                // Ratchet haptic every 3° of ring rotation
                let currentAngle = parameter.normalize(newValue) * totalSweep
                if abs(currentAngle - lastRatchetAngle) >= 3.0 {
                    UISelectionFeedbackGenerator().selectionChanged()
                    lastRatchetAngle = currentAngle
                }

                // Mark snap haptic
                for mark in marks {
                    let markNorm = parameter.normalize(mark)
                    let valueNorm = parameter.normalize(newValue)
                    if abs(markNorm - valueNorm) < 0.005 {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        break
                    }
                }
            }
            .onEnded { _ in
                isDragging = false
            }
    }

    // MARK: - Drawing

    /// Main ring band — dark body with subtle parameter-tinted depth
    private func drawRingBand(context: GraphicsContext, center: CGPoint, offset: Double) {
        let arcStart = Angle.degrees(-visibleHalfArc - 5)
        let arcEnd = Angle.degrees(visibleHalfArc + 5)

        // Ring body
        let ringPath = Path { p in
            p.addArc(center: center, radius: ringRadius, startAngle: arcStart, endAngle: arcEnd, clockwise: false)
        }
        context.stroke(ringPath, with: .color(Color(white: 0.09)),
                        style: StrokeStyle(lineWidth: ringWidth, lineCap: .butt))

        // Subtle inner shadow (darker inner edge)
        let innerShadow = Path { p in
            p.addArc(center: center, radius: ringRadius - ringWidth / 2 + 4,
                      startAngle: arcStart, endAngle: arcEnd, clockwise: false)
        }
        context.stroke(innerShadow, with: .color(Color(white: 0.03)), lineWidth: 6)

        // Subtle outer chamfer highlight — parameter-tinted
        let outerHighlight = Path { p in
            p.addArc(center: center, radius: ringRadius + ringWidth / 2 - 2,
                      startAngle: arcStart, endAngle: arcEnd, clockwise: false)
        }
        context.stroke(outerHighlight, with: .color(tint.opacity(0.12)), lineWidth: 1.5)
    }

    /// Crisp inner and outer edge outlines — parameter-tinted
    private func drawRingEdges(context: GraphicsContext, center: CGPoint) {
        let arcStart = Angle.degrees(-visibleHalfArc - 5)
        let arcEnd = Angle.degrees(visibleHalfArc + 5)

        // Outer edge — tinted
        let outerPath = Path { p in
            p.addArc(center: center, radius: ringRadius + ringWidth / 2,
                      startAngle: arcStart, endAngle: arcEnd, clockwise: false)
        }
        context.stroke(outerPath, with: .color(tint.opacity(0.3)), lineWidth: 1)

        // Inner edge — subtler
        let innerPath = Path { p in
            p.addArc(center: center, radius: ringRadius - ringWidth / 2,
                      startAngle: arcStart, endAngle: arcEnd, clockwise: false)
        }
        context.stroke(innerPath, with: .color(tint.opacity(0.18)), lineWidth: 1)
    }

    /// Subtle machined knurl grooves — rotate with the ring
    private func drawKnurledGrooves(context: GraphicsContext, center: CGPoint, offset: Double) {
        for i in 0..<knurlCount {
            let baseAngle = Double(i) / Double(knurlCount) * 360.0
            let angle = Angle.degrees(baseAngle + offset)

            var normAngle = angle.degrees.truncatingRemainder(dividingBy: 360)
            if normAngle > 180 { normAngle -= 360 }
            if normAngle < -180 { normAngle += 360 }
            guard abs(normAngle) <= visibleHalfArc + 5 else { continue }

            let cosA = cos(angle.radians)
            let sinA = sin(angle.radians)

            let inner = CGPoint(
                x: center.x + (ringRadius - ringWidth / 2 + 5) * cosA,
                y: center.y + (ringRadius - ringWidth / 2 + 5) * sinA
            )
            let outer = CGPoint(
                x: center.x + (ringRadius + ringWidth / 2 - 5) * cosA,
                y: center.y + (ringRadius + ringWidth / 2 - 5) * sinA
            )

            var line = Path()
            line.move(to: inner)
            line.addLine(to: outer)

            let brightness = (i % 2 == 0) ? 0.16 : 0.07
            context.stroke(line, with: .color(Color(white: brightness)), lineWidth: 1)
        }
    }

    /// Minor tick marks — short, unlabeled, between major markings
    private func drawMinorTicks(context: GraphicsContext, center: CGPoint, offset: Double) {
        for minorValue in parameter.minorMarkings {
            let markNorm = parameter.normalize(minorValue)
            let markAngle = Angle.degrees(offset + markNorm * totalSweep)

            var normAngle = markAngle.degrees.truncatingRemainder(dividingBy: 360)
            if normAngle > 180 { normAngle -= 360 }
            if normAngle < -180 { normAngle += 360 }
            guard abs(normAngle) <= visibleHalfArc else { continue }

            let cosA = cos(markAngle.radians)
            let sinA = sin(markAngle.radians)

            let tickInner = CGPoint(
                x: center.x + (ringRadius + ringWidth / 2 + 1) * cosA,
                y: center.y + (ringRadius + ringWidth / 2 + 1) * sinA
            )
            let tickOuter = CGPoint(
                x: center.x + (ringRadius + ringWidth / 2 + 6) * cosA,
                y: center.y + (ringRadius + ringWidth / 2 + 6) * sinA
            )

            var tick = Path()
            tick.move(to: tickInner)
            tick.addLine(to: tickOuter)
            context.stroke(tick, with: .color(tint.opacity(0.2)), lineWidth: 0.75)
        }
    }

    /// Major markings — long ticks with labels, like engraved lens markings
    private func drawMajorMarkings(context: GraphicsContext, center: CGPoint, offset: Double) {
        let markingsList = parameter.markings

        for (index, (markValue, label)) in markingsList.enumerated() {
            let markNorm = parameter.normalize(markValue)
            let markAngle = Angle.degrees(offset + markNorm * totalSweep)

            var normAngle = markAngle.degrees.truncatingRemainder(dividingBy: 360)
            if normAngle > 180 { normAngle -= 360 }
            if normAngle < -180 { normAngle += 360 }
            guard abs(normAngle) <= visibleHalfArc else { continue }

            let cosA = cos(markAngle.radians)
            let sinA = sin(markAngle.radians)

            let isEndpoint = index == 0 || index == markingsList.count - 1
            let tickLength: CGFloat = isEndpoint ? 16 : 12

            let tickInner = CGPoint(
                x: center.x + (ringRadius + ringWidth / 2 + 1) * cosA,
                y: center.y + (ringRadius + ringWidth / 2 + 1) * sinA
            )
            let tickOuter = CGPoint(
                x: center.x + (ringRadius + ringWidth / 2 + tickLength) * cosA,
                y: center.y + (ringRadius + ringWidth / 2 + tickLength) * sinA
            )

            var tick = Path()
            tick.move(to: tickInner)
            tick.addLine(to: tickOuter)
            context.stroke(tick, with: .color(tint.opacity(0.55)), lineWidth: 1.5)

            let labelDistance = ringRadius + ringWidth / 2 + tickLength + 10
            let labelPt = CGPoint(
                x: center.x + labelDistance * cosA,
                y: center.y + labelDistance * sinA
            )
            if labelPt.x > 8 {
                let fontSize: CGFloat = isEndpoint ? 11 : 9
                let fontWeight: Font.Weight = isEndpoint ? .bold : .semibold
                let text = Text(label)
                    .font(.system(size: fontSize, weight: fontWeight, design: .monospaced))
                    .foregroundStyle(tint.opacity(0.6))
                context.draw(context.resolve(text), at: labelPt, anchor: .center)
            }
        }
    }

    /// User-set marks — bright lines spanning the full ring width
    private func drawUserMarks(context: GraphicsContext, center: CGPoint, offset: Double) {
        for mark in marks {
            let markNorm = parameter.normalize(mark)
            let markAngle = Angle.degrees(offset + markNorm * totalSweep)

            var normAngle = markAngle.degrees.truncatingRemainder(dividingBy: 360)
            if normAngle > 180 { normAngle -= 360 }
            if normAngle < -180 { normAngle += 360 }
            guard abs(normAngle) <= visibleHalfArc else { continue }

            let cosA = cos(markAngle.radians)
            let sinA = sin(markAngle.radians)

            let inner = CGPoint(
                x: center.x + (ringRadius - ringWidth / 2 - 4) * cosA,
                y: center.y + (ringRadius - ringWidth / 2 - 4) * sinA
            )
            let outer = CGPoint(
                x: center.x + (ringRadius + ringWidth / 2 + 14) * cosA,
                y: center.y + (ringRadius + ringWidth / 2 + 14) * sinA
            )

            var line = Path()
            line.move(to: inner)
            line.addLine(to: outer)
            context.stroke(line, with: .color(Color.msWarning.opacity(0.7)), lineWidth: 2)
            context.stroke(line, with: .color(Color.msWarning.opacity(0.2)), lineWidth: 5)
        }
    }

    /// Fixed position indicator at 0° — parameter-colored
    private func drawFixedIndicator(context: GraphicsContext, center: CGPoint) {
        let cosA: CGFloat = 1
        let sinA: CGFloat = 0

        let inner = CGPoint(
            x: center.x + (ringRadius - ringWidth / 2 - 10) * cosA,
            y: center.y + (ringRadius - ringWidth / 2 - 10) * sinA
        )
        let outer = CGPoint(
            x: center.x + (ringRadius + ringWidth / 2 + 8) * cosA,
            y: center.y + (ringRadius + ringWidth / 2 + 8) * sinA
        )

        var line = Path()
        line.move(to: inner)
        line.addLine(to: outer)

        context.stroke(line, with: .color(tint), lineWidth: 2.5)
        context.stroke(line, with: .color(tint.opacity(0.25)), lineWidth: 8)

        let triBase = ringRadius + ringWidth / 2 + 8
        let triTip = CGPoint(
            x: center.x + (triBase + 6) * cosA,
            y: center.y + (triBase + 6) * sinA
        )
        let triLeft = CGPoint(
            x: center.x + triBase * cosA - 4 * sinA,
            y: center.y + triBase * sinA + 4 * cosA
        )
        let triRight = CGPoint(
            x: center.x + triBase * cosA + 4 * sinA,
            y: center.y + triBase * sinA - 4 * cosA
        )

        var triangle = Path()
        triangle.move(to: triTip)
        triangle.addLine(to: triLeft)
        triangle.addLine(to: triRight)
        triangle.closeSubpath()
        context.fill(triangle, with: .color(tint))
    }
}

// MARK: - Previews

#if DEBUG

#Preview("Focus Distance — Amber") {
    @Previewable @State var distance: Float = 2.0

    ZStack {
        Color.msBackground.ignoresSafeArea()
        HStack {
            LensRingControl(
                parameter: .focusDistance,
                value: $distance,
                marks: [1.0, 3.5, 7.0]
            )
            Spacer()
        }
    }
    .preferredColorScheme(.dark)
}

#Preview("Focal Length — Blue") {
    @Previewable @State var focal: Float = 50

    ZStack {
        Color.msBackground.ignoresSafeArea()
        HStack {
            LensRingControl(
                parameter: .focalLength,
                value: $focal,
                marks: [24, 50, 85],
                isMarkingMode: true,
                onAddMark: {},
                onRemoveMark: { _ in },
                onClearMarks: {}
            )
            Spacer()
        }
    }
    .preferredColorScheme(.dark)
}

#Preview("Aperture — Emerald") {
    @Previewable @State var aperture: Float = 2.8

    ZStack {
        Color.msBackground.ignoresSafeArea()
        HStack {
            LensRingControl(
                parameter: .aperture,
                value: $aperture,
                marks: [2.8, 5.6],
                isMarkingMode: true,
                onAddMark: {},
                onRemoveMark: { _ in },
                onClearMarks: {}
            )
            Spacer()
        }
    }
    .preferredColorScheme(.dark)
}

#Preview("Focus — Marking Mode") {
    @Previewable @State var distance: Float = 2.0

    ZStack {
        Color.msBackground.ignoresSafeArea()
        HStack {
            LensRingControl(
                parameter: .focusDistance,
                value: $distance,
                marks: [1.0, 3.5, 7.0],
                isMarkingMode: true,
                onAddMark: {},
                onRemoveMark: { _ in },
                onClearMarks: {}
            )
            Spacer()
        }
    }
    .preferredColorScheme(.dark)
}

#endif
