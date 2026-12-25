import SwiftUI

/// The speakers around, on the Devices page.
struct SpeakerRows: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            DevicesHeading("Speakers")
            VStack(spacing: 0) { applesList }.card()
        }
    }

    private var applesList: some View {
        let speaker = services.route.speaker
        let line = speaker?.name ?? "Choose a speaker"
        return HStack(spacing: 12) {
            DeviceTile(icon: "airplayaudio", color: speaker == nil ? Palette.textSecondary : Palette.green)
            DeviceText(name: "AirPlay & Bluetooth", line: line)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 14)).foregroundStyle(Palette.textSecondary)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(minHeight: 64)
        .accessibilityHidden(true)
        .overlay { RoutePicker(label: "AirPlay & Bluetooth", value: line) }
    }
}

struct DevicesHeading: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).role(.small, weight: .semibold).foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, 16).padding(.top, 24)
            .accessibilityAddTraits(.isHeader)
    }
}

struct DeviceTile: View {
    let icon: String
    let color: Color

    var body: some View {
        Image(systemName: icon).font(.system(size: 19, weight: .medium)).foregroundStyle(color)
            .frame(width: 44, height: 44).background(Palette.surfaceHigh, in: .rect(cornerRadius: Corner.sm))
            .accessibilityHidden(true)
    }
}

struct DeviceText: View {
    let name: String
    let line: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).role(.body, weight: .semibold).foregroundStyle(Palette.text)
            Text(line).role(.small).foregroundStyle(Palette.textSecondary)
        }
        .lineLimit(2)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
