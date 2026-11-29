import EditCore
import SwiftUI

/// Setting a look, on smoked glass, in two parts that open on their own. LUT: the two LUT slots
/// (A, the look, and B, its flavor), the STR lever (the LUT mixed with the clean picture), the
/// FLV lever (how much of B is in it: down A, up B) and the list of looks; a tap in the list fills
/// the lit slot, A unless B was tapped first. FX: the CON (contrast), CLR (clarity: down soft, up
/// crisp) and MOD (modulation: a wandering blur, prism and glitches) levers, which work without
/// a LUT too. The Record page and the bin both use it.
struct LookEditor: View {
    enum Part { case lut, fx }

    let part: Part
    /// The look now; nil is the clean picture.
    let look: Look?
    /// A new look (nil: clean). `committed` is false while a lever is still moving, so the
    /// picture follows the hand and only the release counts as a change.
    let onChange: (_ look: Look?, _ committed: Bool) -> Void
    /// Opens the `.cube` importer; nil leaves importing out.
    var onImport: (() -> Void)?

    /// The list fills B (the flavor) on the next tap, rather than A.
    @State private var fillsFlavor = false
    @State private var imported = LookLibrary.imported()

    /// The look the levers act on: no look is a clean one with the levers at rest.
    private var current: Look { look ?? .clean() }
    private var hasLUT: Bool { look.map { !$0.isClean } ?? false }

    var body: some View {
        switch part {
        case .lut:
            VStack(spacing: 0) {
                lutControls(current)
                Rectangle().fill(Theme.hairline).frame(height: 1)
                ScrollView {
                    list.padding(.vertical, 6)
                }
                .scrollIndicators(.hidden)
            }
            .onChange(of: hasLUT) { if !hasLUT { fillsFlavor = false } }
        case .fx:
            fxControls(current)
        }
    }

    /// Hands on a look, or nil when it's clean with nothing set.
    private func emit(_ look: Look, _ committed: Bool) {
        onChange(look.isClean && look.hasNeutralLevers ? nil : look, committed)
    }

    // MARK: Slots and levers

    private func lutControls(_ look: Look) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                slot("A", name: hasLUT ? look.name : "CLEAN", lit: !fillsFlavor) { fillsFlavor = false }
                slot("B", name: look.flavor?.name ?? "+ FLAVOR", lit: fillsFlavor, empty: look.flavor == nil) {
                    fillsFlavor.toggle()
                }
                .disabled(!hasLUT)
                .opacity(hasLUT ? 1 : 0.4)
                if look.flavor != nil {
                    Button {
                        var next = look
                        next.flavor = nil
                        fillsFlavor = false
                        emit(next, true)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Theme.aluminum)
                            .frame(width: 22, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove flavor")
                }
            }
            HStack(alignment: .top, spacing: 24) {
                BankLever(
                    title: "STR", name: "Strength", value: look.intensity, range: 0...1, rest: 1,
                    readout: percent(look.intensity), enabled: hasLUT
                ) { value, done in
                    var next = look
                    next.intensity = value
                    emit(next, done)
                }
                BankLever(
                    title: "FLV", name: "Flavor", value: look.flavor?.amount ?? 0, range: 0...1, rest: 0.5,
                    readout: look.flavor.map { $0.amount < 0.5 ? "A" : $0.amount > 0.5 ? "B" : "A·B" } ?? "–",
                    enabled: look.flavor != nil,
                    spokenValue: look.flavor.map {
                        "\(Int(($0.amount * 100).rounded())) percent \($0.name), the rest \(look.name)"
                    }
                ) { value, done in
                    var next = look
                    next.flavor?.amount = value
                    emit(next, done)
                }
            }
            .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private func fxControls(_ look: Look) -> some View {
        VStack(spacing: 6) {
            Text("FX")
                .font(Theme.mono(7, weight: .heavy))
                .tracking(1.5)
                .foregroundStyle(Theme.aluminum.opacity(0.6))
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 8) {
                BankLever(
                    title: "CON", name: "Contrast", value: look.contrast, range: -1...1, rest: 0,
                    readout: signed(look.contrast)
                ) { value, done in
                    var next = look
                    next.contrast = value
                    emit(next, done)
                }
                BankLever(
                    title: "CLR", name: "Clarity", value: look.clarity, range: -1...1, rest: 0,
                    readout: signed(look.clarity)
                ) { value, done in
                    var next = look
                    next.clarity = value
                    emit(next, done)
                }
                BankLever(
                    title: "MOD", name: "Modulation", value: look.modulation, range: 0...1, rest: 0,
                    readout: percent(look.modulation)
                ) { value, done in
                    var next = look
                    next.modulation = value
                    emit(next, done)
                }
            }
            .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))" }

    private func signed(_ value: Double) -> String {
        let n = Int((value * 100).rounded())
        return n > 0 ? "+\(n)" : "\(n)"
    }

    /// A LUT slot: its letter and the LUT in it, lit while the list fills it.
    private func slot(
        _ letter: String, name: String, lit: Bool, empty: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(letter)
                    .font(Theme.mono(8, weight: .heavy))
                    .foregroundStyle(lit ? Theme.obsidian : Theme.aluminum)
                    .frame(width: 14, height: 14)
                    .background(RoundedRectangle(cornerRadius: 3).fill(lit ? Theme.signal : Theme.instrument))
                Text(name)
                    .font(Theme.mono(8, weight: .bold))
                    .foregroundStyle(empty ? Theme.secondaryLabel : Theme.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .frame(height: 30)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(lit ? 0.08 : 0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(lit ? Theme.signal.opacity(0.7) : Theme.hairline, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(letter == "A" ? "Look A, \(name)" : "Flavor B, \(empty ? "none" : name)")
        .accessibilityHint(letter == "A" ? "Choose the look from the list." : "Then choose a second look to mix in.")
        .accessibilityAddTraits(lit ? .isSelected : [])
    }

    // MARK: List

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !fillsFlavor {
                row("CLEAN", mark: hasLUT ? nil : .a) {
                    fillsFlavor = false
                    onChange(current.withoutLUT(), true)
                }
            }
            ForEach(groups, id: \.title) { group in
                Text(group.title.uppercased())
                    .font(Theme.mono(7, weight: .heavy))
                    .tracking(1.5)
                    .foregroundStyle(Theme.aluminum.opacity(0.6))
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .padding(.bottom, 3)
                    .accessibilityAddTraits(.isHeader)
                ForEach(group.looks, id: \.id) { choice in
                    row(choice.name, mark: mark(for: choice)) { choose(choice) }
                }
            }
            if let onImport, !fillsFlavor {
                Rectangle().fill(Theme.hairline).frame(height: 1).padding(.vertical, 6)
                Button(action: onImport) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.down").font(.system(size: 11, weight: .semibold))
                        Text("IMPORT .CUBE…").font(Theme.mono(10, weight: .bold))
                        Spacer()
                    }
                    .foregroundStyle(Theme.label)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var groups: [(title: String, looks: [Look])] {
        LookLibrary.builtInGroups + (imported.isEmpty ? [] : [("Imported", imported)])
    }

    private enum Mark { case a, b }

    private func mark(for choice: Look) -> Mark? {
        if look?.id == choice.id { return .a }
        if look?.flavor?.id == choice.id { return .b }
        return nil
    }

    /// Fills the lit slot. A new A keeps the levers and the flavor; B starts half and half, or
    /// keeps the amount it had. Choosing A's own LUT for B does nothing.
    private func choose(_ choice: Look) {
        let look = current
        if fillsFlavor, hasLUT {
            guard choice.id != look.id else { return }
            var next = look
            next.flavor = Look.Flavor(id: choice.id, name: choice.name, amount: look.flavor?.amount ?? 0.5)
            fillsFlavor = false
            emit(next, true)
        } else {
            emit(look.replacingFirst(with: choice), true)
        }
    }

    private func row(_ name: String, mark: Mark?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                switch mark {
                case .b:
                    Text("B")
                        .font(Theme.mono(7, weight: .heavy))
                        .foregroundStyle(Theme.obsidian)
                        .frame(width: 10, height: 10)
                        .background(RoundedRectangle(cornerRadius: 2).fill(Theme.aluminum))
                default:
                    Circle()
                        .fill(mark == .a ? Theme.signal : Theme.aluminum.opacity(0.2))
                        .frame(width: 6, height: 6)
                        .shadow(color: mark == .a ? Theme.signal : .clear, radius: 3)
                        .frame(width: 10)
                }
                Text(name)
                    .font(Theme.mono(10, weight: .bold))
                    .foregroundStyle(mark == .a ? Theme.signal : Theme.label)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(mark == .a ? Theme.signal.opacity(0.1) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(mark == .a ? "Look" : mark == .b ? "Flavor" : "")
        .accessibilityAddTraits(mark != nil ? .isSelected : [])
    }
}

/// One lever of the bank: a backlit readout over a recessed vertical slot with a brushed cap,
/// ticks down its side and a lit line from rest to the cap. Drag the cap (or anywhere along the
/// slot) up or down; it catches at rest and the ends with a detent. Double-tap puts it back to
/// rest. VoiceOver swipes it in tenths.
struct BankLever: View {
    let title: String
    /// The name VoiceOver says.
    let name: String
    let value: Double
    let range: ClosedRange<Double>
    /// Where it sits untouched: the double-tap goes back here, and the lit line starts here.
    let rest: Double
    let readout: String
    var enabled = true
    var spokenValue: String?
    /// The new value; `done` on release.
    let onChange: (_ value: Double, _ done: Bool) -> Void

    @State private var grabbed: Double?
    @State private var lastDetent: Double?

    private let slotHeight: CGFloat = 96
    private let capHeight: CGFloat = 16

    private var span: Double { range.upperBound - range.lowerBound }
    private func fraction(_ v: Double) -> CGFloat { CGFloat((v - range.lowerBound) / span) }

    var body: some View {
        VStack(spacing: 5) {
            Text(enabled ? readout : "–")
                .font(Theme.mono(8, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(enabled ? Theme.signal : Theme.aluminum.opacity(0.4))
                .shadow(color: enabled ? Theme.signal.opacity(0.7) : .clear, radius: 3)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 32, height: 15)
                .background(RoundedRectangle(cornerRadius: 3).fill(Color.black))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5))
            slot
            Text(title)
                .font(Theme.mono(7, weight: .heavy))
                .tracking(1)
                .foregroundStyle(Theme.aluminum.opacity(enabled ? 0.9 : 0.4))
        }
        .frame(width: 40)
        .opacity(enabled ? 1 : 0.55)
        .allowsHitTesting(enabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(enabled ? (spokenValue ?? readout) : "Off")
        .accessibilityAdjustableAction { direction in
            guard enabled else { return }
            let step = span / 10 * (direction == .increment ? 1 : -1)
            onChange(min(range.upperBound, max(range.lowerBound, ((value + step) * 10).rounded() / 10)), true)
        }
    }

    private var slot: some View {
        let travel = slotHeight - capHeight
        let y = { (v: Double) in capHeight / 2 + travel * (1 - fraction(v)) }
        return ZStack(alignment: .top) {
            // Ticks down the left: long at the ends and at rest.
            ForEach(0...8, id: \.self) { i in
                let v = range.lowerBound + span * Double(i) / 8
                let long = i == 0 || i == 8 || abs(v - rest) < 0.001
                Rectangle()
                    .fill(Theme.aluminum.opacity(long ? 0.6 : 0.3))
                    .frame(width: long ? 6 : 3, height: 1)
                    .offset(x: long ? -12 : -10.5, y: y(v) - 0.5)
            }
            Capsule()
                .fill(Color.black.opacity(0.85))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5))
                .frame(width: 6, height: slotHeight)
            // Lit from rest to the cap.
            if enabled {
                let top = min(y(value), y(rest))
                Capsule()
                    .fill(Theme.signal)
                    .shadow(color: Theme.signal, radius: 3)
                    .frame(width: 2, height: max(0, abs(y(value) - y(rest))))
                    .offset(y: top)
            }
            cap.offset(y: y(value) - capHeight / 2)
        }
        .frame(width: 34, height: slotHeight, alignment: .top)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { drag in
                    let start = grabbed ?? value
                    if grabbed == nil { grabbed = value }
                    move(to: start - Double(drag.translation.height / travel) * span, done: false)
                }
                .onEnded { drag in
                    let start = grabbed ?? value
                    move(to: start - Double(drag.translation.height / travel) * span, done: true)
                    grabbed = nil
                    lastDetent = nil
                }
        )
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                Haptics.detent()
                onChange(rest, true)
            })
    }

    /// A brushed cap with grip lines and a lit index across its middle.
    private var cap: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Theme.ivory, Theme.aluminum, Color(hex: 0x7D8074)], startPoint: .top, endPoint: .bottom)
            )
            .overlay(BrushedMetal(strength: 0.8).clipShape(RoundedRectangle(cornerRadius: 3)).blendMode(.multiply))
            .overlay {
                VStack(spacing: 2.5) {
                    Rectangle().fill(Color.black.opacity(0.25)).frame(height: 0.5)
                    Rectangle().fill(enabled ? Theme.signal : Color.black.opacity(0.5)).frame(height: 1.5)
                    Rectangle().fill(Color.black.opacity(0.25)).frame(height: 0.5)
                }
                .padding(.horizontal, 4)
            }
            .frame(width: 30, height: capHeight)
            .shadow(color: .black.opacity(0.7), radius: 2, y: 2)
    }

    /// The value, caught at rest and the ends for a moment as the hand passes them.
    private func move(to raw: Double, done: Bool) {
        var v = min(range.upperBound, max(range.lowerBound, raw))
        if abs(v - rest) < span * 0.025 { v = rest }
        let detent: Double? = [range.lowerBound, rest, range.upperBound].first { $0 == v }
        if let detent, detent != lastDetent { Haptics.detent() }
        lastDetent = detent
        onChange(v, done)
    }
}
