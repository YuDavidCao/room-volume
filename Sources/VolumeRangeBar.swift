import SwiftUI

/// One bar for the whole range: a handle for quiet places, a handle for loud ones, and a mark for the volume now.
struct VolumeRangeBar: View {
    @Binding var settings: VolumeSettings
    let now: Float?

    private static let handleSize: CGFloat = 32
    private static let trackHeight: CGFloat = 8
    private static let space = "track"

    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { proxy in
                let width = proxy.size.width - Self.handleSize
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary).frame(height: Self.trackHeight)
                    Capsule().fill(.tint)
                        .frame(width: CGFloat(settings.loudVolume - settings.quietVolume) * width + Self.handleSize,
                               height: Self.trackHeight)
                        .offset(x: CGFloat(settings.quietVolume) * width)
                    handle("Volume in a quiet place", symbol: "moon.fill", value: settings.quietVolume, width: width) {
                        settings.setQuietVolume($0)
                    }
                    handle("Volume in a loud place", symbol: "megaphone.fill", value: settings.loudVolume, width: width) {
                        settings.setLoudVolume($0)
                    }
                    if let now { marker(now, width: width) }
                }
                .frame(maxHeight: .infinity)
                .coordinateSpace(name: Self.space)
            }
            .frame(height: 56)
            .sensoryFeedback(.selection, trigger: settings.quietVolume)
            .sensoryFeedback(.selection, trigger: settings.loudVolume)
            // The bar always runs from silent on the left to full on the right, like the system volume.
            .environment(\.layoutDirection, .leftToRight)

            let quiet = Text("\(Image(systemName: "moon.fill")) Quiet \(settings.quietVolume.percent)")
            let loud = Text("\(Image(systemName: "megaphone.fill")) Loud \(settings.loudVolume.percent)")
            ViewThatFits(in: .horizontal) {
                HStack { quiet; Spacer(); loud }
                VStack(alignment: .leading) { quiet; loud }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.subheadline)
            .monospacedDigit()
            .accessibilityHidden(true)
        }
    }

    private func handle(
        _ label: String, symbol: String, value: Float, width: CGFloat, set: @escaping (Float) -> Void
    ) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: Self.handleSize, height: Self.handleSize)
            .background(.tint, in: .circle)
            .overlay(Circle().stroke(.background, lineWidth: 2))
            // Easier to grab than it looks.
            .contentShape(Circle().inset(by: -8))
            .offset(x: CGFloat(value) * width)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space)).onChanged {
                set(Float(($0.location.x - Self.handleSize / 2) / width))
            })
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(value.percent)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: set(value + VolumeSettings.rangeStep)
                case .decrement: set(value - VolumeSettings.rangeStep)
                @unknown default: break
                }
            }
    }

    private func marker(_ now: Float, width: CGFloat) -> some View {
        Image(systemName: "arrowtriangle.down.fill")
            .font(.system(size: 12))
            .frame(width: Self.handleSize)
            .offset(x: CGFloat(now) * width, y: -24)
            .animation(.default, value: now)
            .accessibilityHidden(true)
    }
}
