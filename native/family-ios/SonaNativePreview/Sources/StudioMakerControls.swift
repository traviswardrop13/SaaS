#if DEBUG || SONA_STUDIO
import SwiftUI

private typealias Ink = StudioEditorInk

/// All the controls edit the same brief shown beside the composer.
@MainActor struct StudioMakerControls: View {
    let plan: StudioBrief
    let choices: [String]
    @Binding var maker: StudioMaker
    @Binding var expanded: Bool
    @State private var allHeroes = false
    let onAdjust: () -> Void
    @Environment(\.dynamicTypeSize) private var size

    private var mode: String { plan.kind == "book" ? "book" : plan.play }
    private var interests: [StudioInterest] {
        plan.interests.compactMap { tag in StudioCatalog.shared.interests.first { $0.tag == tag } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if size.isAccessibilitySize {
                formatPicker
                practicePicker
            } else {
                HStack(spacing: 10) {
                    formatPicker
                    practicePicker
                }
            }
            if !interests.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(interests, id: \.tag) { interest in
                            Button {
                                maker.removed.insert(interest.tag)
                            } label: {
                                HStack(spacing: 5) {
                                    Text(interest.item + " " + interest.tag.capitalized)
                                    Image(systemName: "xmark").font(.caption2.weight(.bold))
                                }
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(Ink.mint, in: Capsule())
                                .frame(minHeight: 44)
                            }
                            .accessibilityLabel("Remove \(interest.tag)")
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var formatPicker: some View {
        Menu {
            ForEach(StudioMaker.modes, id: \.self) { value in
                entry(value, mode) {
                    maker.mode = value
                    onAdjust()
                }
            }
        } label: {
            menuLabel(StudioMaker.name(mode), icon: mode == "book" ? "book.fill" : "sparkles")
                .frame(maxWidth: .infinity)
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
        }
        .accessibilityLabel("Activity, \(StudioMaker.name(mode))")
        .accessibilityIdentifier("studio-kind")
    }

    @ViewBuilder private var practicePicker: some View {
        let target = plan.sound.isEmpty ? "Sound" : plan.sound + " sound"
        if choices.count == 1 && choices.first == plan.sound {
            Text(target).font(.subheadline.bold()).foregroundStyle(Ink.teal)
                .frame(minHeight: 44).padding(.horizontal, 10)
        } else {
            Menu {
                ForEach(choices, id: \.self) { sound in
                    Button {
                        maker.sound = sound
                        onAdjust()
                    } label: {
                        if plan.sound == sound { Label(sound, systemImage: "checkmark") }
                        else { Text(sound) }
                    }
                }
            } label: {
                menuLabel(target, icon: nil).background(.white, in: RoundedRectangle(cornerRadius: 14))
            }
            .accessibilityLabel("Practice sound, \(target)")
            .accessibilityIdentifier("studio-sound")
        }
    }

    private func menuLabel(_ title: String, icon: String?) -> some View {
        HStack(spacing: 6) {
            if let icon, !size.isAccessibilitySize { Image(systemName: icon).foregroundStyle(Ink.teal) }
            Text(title).font(.system(.subheadline, design: .rounded).bold()).fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.down").font(.caption.bold()).foregroundStyle(Ink.teal)
        }
        .padding(.horizontal, 10).frame(minHeight: 44)
    }

    private func entry(_ value: String, _ selected: String, change: @escaping () -> Void) -> some View {
        Button(action: change) {
            if value == selected { Label(StudioMaker.name(value), systemImage: "checkmark") }
            else { Text(StudioMaker.name(value)) }
        }
    }

    var settings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                onAdjust()
                expanded.toggle()
            } label: {
                HStack(spacing: 10) {
                    if let design = plan.design, !size.isAccessibilitySize {
                        StudioVehicle(picture: design.vehicle, paints: [:], palette: design.colors, filled: true)
                            .frame(width: 64, height: 48).accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Customize").font(.system(.headline, design: .rounded).bold())
                            .foregroundStyle(Ink.teal)
                        Text(summary)
                            .font(.subheadline).foregroundStyle(Ink.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.subheadline.bold())
                }
                .contentShape(Rectangle()).frame(minHeight: 44)
            }
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .accessibilityIdentifier("studio-customize")
            if expanded {
                Divider()
                if let d = plan.design {
                    heading(mode == "color" ? "Bonus picture" : "Ride")
                    vehicles(d)
                    heroes(d)
                    heading("Colors")
                    palettes(d)
                    setting("Mission", ["explore","rescue","deliver"], d.mission) { maker.mission = $0 }
                    setting("Challenge", ["easy","regular","tricky"], d.difficulty) { maker.difficulty = $0 }
                }
                setting("Mood", ["adventure","calm","silly"], plan.tone) { maker.tone = $0 }
                setting(mode == "book" || mode == "color" ? "Pages" : "Stops", ["4","6"], String(plan.length)) {
                    maker.length = Int($0)
                }
                if mode == "world" {
                    StudioRoutePicker(plan:plan, maker:$maker)
                }
                if maker != StudioMaker() {
                    Button("Use just my message") { maker = StudioMaker() }
                        .font(.subheadline.bold()).foregroundStyle(Ink.teal)
                        .frame(minHeight: 44)
                }
            }
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
        .buttonStyle(.plain)
    }

    private var summary: String {
        let count = "\(plan.length)" + (mode == "book" || mode == "color" ? " pages" : " stops")
        if let d = plan.design {
            let subject = mode == "color" ? d.palette : d.vehicle
            return [StudioMaker.name(subject), StudioMaker.name(d.mission), count].joined(separator: " · ")
        }
        return StudioMaker.name(plan.tone) + " · " + count
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.subheadline.bold()).accessibilityAddTraits(.isHeader)
    }

    private func setting(_ label: String, _ choices: [String], _ current: String,
                         select: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(choices, id: \.self) { value in
                entry(value, current) { select(value) }
            }
        } label: {
            HStack {
                heading(label)
                Spacer(minLength: 0)
                menuLabel(StudioMaker.name(current), icon: nil).foregroundStyle(Ink.teal)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityValue(StudioMaker.name(current))
    }

    private func vehicles(_ d: StudioDesign) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 140 : 76), spacing: 8)], spacing: 8) {
            ForEach(StudioMaker.vehicles, id: \.self) { ride in
                option(ride, chosen: d.vehicle == ride) { maker.vehicle = ride } icon: {
                    StudioVehicle(picture: ride, paints: [:], palette: d.colors, filled: true)
                        .frame(width: 72, height: 54)
                }
            }
        }
    }

    private func heroes(_ d: StudioDesign) -> some View {
        let favorites = ["auto", d.hero] + interests.map(\.buddy) + ["dragon","fox","penguin","panda"]
        var shortlist: [String] = []
        for hero in favorites where !shortlist.contains(hero) {
            shortlist.append(hero)
            if shortlist.count == 3 { break }
        }
        let heroes = allHeroes ? StudioMaker.heroes : shortlist
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                heading("Hero")
                Spacer(minLength: 8)
                Button(allHeroes ? "Show fewer" : "See all") { allHeroes.toggle() }
                    .frame(minHeight: 44)
                    .font(.subheadline.bold())
                    .foregroundStyle(Ink.teal)
                    .accessibilityLabel(allHeroes ? "Show fewer heroes" : "See all heroes")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 140 : 76), spacing: 8)], spacing: 8) {
                ForEach(heroes, id: \.self) { hero in
                    option(hero, chosen: d.hero == hero) { maker.hero = hero } icon: {
                        if hero == "auto" {
                            Image(systemName: "sparkles")
                                .font(.system(size: 28))
                                .foregroundStyle(Ink.teal)
                                .frame(width: 52, height: 52)
                        } else {
                            NativeSetupArtworkImage(path: "/assets/crafted/buddy-\(hero)-rest.webp")
                                .frame(width: 52, height: 52)
                        }
                    }
                }
            }
        }
    }

    private func palettes(_ d: StudioDesign) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 160 : 108))], spacing: 8) {
            ForEach(StudioMaker.palettes, id: \.self) { choice in
                option(choice, chosen: d.palette == choice) { maker.palette = choice } icon: {
                    HStack(spacing: -4) {
                        ForEach(StudioDesign(palette: choice).colors.prefix(5), id: \.self) { hex in
                            let number = Int(hex, radix: 16) ?? 0
                            Circle().fill(Color(red: Double(number >> 16) / 255,
                                                green: Double((number >> 8) & 255) / 255,
                                                blue: Double(number & 255) / 255))
                                .frame(width: 19, height: 19)
                                .overlay(Circle().stroke(.white, lineWidth: 1))
                        }
                    }
                }
            }
        }
    }

    private func option<Icon: View>(_ key: String, chosen: Bool, action: @escaping () -> Void,
                                    @ViewBuilder icon: () -> Icon) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                icon().accessibilityHidden(true)
                Text(StudioMaker.name(key)).font(.caption.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.vertical, 8)
            .background(chosen ? Ink.mint : Ink.paper, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                if chosen { RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.teal, lineWidth: 2) }
            }
            .overlay(alignment: .topTrailing) {
                if chosen {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .bold)).foregroundStyle(Ink.teal)
                        .background(.white, in: Circle()).padding(3).offset(x: 3, y: -3)
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("studio-option-" + key)
    }
}

struct StudioMakerSummary: View {
    let activity: StudioActivity
    let design: StudioDesign

    var body: some View {
        HStack(spacing: 12) {
            StudioVehicle(picture: activity.picture(at: 0), paints: [:], palette: design.colors, filled: true)
                .frame(width: 84, height: 63).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(StudioMaker.name(activity.play)).font(.system(.headline, design: .rounded).bold())
                Text([StudioMaker.name(design.mission), StudioMaker.name(design.difficulty), design.palette.capitalized]
                    .joined(separator: " · ")).font(.subheadline)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12).background(Ink.mint, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

struct StudioMakerPicture: View {
    let activity: StudioActivity
    let design: StudioDesign
    let index: Int

    var body: some View {
        let action = activity.route[index]
        let picture = activity.picture(at: index)
        return ZStack {
            if action == "color" {
                Ink.paper
            } else {
                GeometryReader { geo in
                    Image("customize-" + activity.steps[index].world)
                        .resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height)
                }
            }
            StudioVehicle(picture: picture, paints: [:], palette: design.colors, filled: action != "color")
                .frame(width: 80, height: 60)
                .shadow(color: Ink.ink.opacity(0.14), radius: 3, y: 3)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityLabel(StudioMaker.name(picture))
    }
}
#endif
