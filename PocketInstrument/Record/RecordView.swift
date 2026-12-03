import AVFoundation
import EditCore
import SwiftUI
import UniformTypeIdentifiers

/// The Record page: the camera's live picture edge to edge over four fifths of the screen, with
/// a backlit counter, and under it a brushed metal deck. Across the deck the two lens rings of the
/// chosen page; under them, near the bottom edge, the shutter, with the modes (video, photo,
/// sound, as symbols) and a backlit readout of the camera's settings on its left, and on its
/// right the ring pages (LENS: zoom, focus; EXPO: shutter, then ISO by hand or exposure
/// compensation on automatic; WB: colour temperature, tint) beside the camera flip and Done.
/// Video and photo share every key; sound has its own screen, and the camera's keys rest. Every
/// take, sound too, goes into the bin's TAKES folder as soon as it stops, to put on the timeline
/// from there. The page stays open for more takes until Done. Held sideways, the deck is a
/// slim column beside the picture with the rings stood up on its outer edge, under the right
/// thumb, where it works them like a lens while filming. In
/// the picture's bottom corners: on the left the look keys (shot through, shown live and kept on
/// every take); on the right a live RGB histogram of the picture through the look, tapping or
/// swiping down out of the way. At its top right, the key that also saves takes to Photos (or
/// Files). Sound mode's screen is a small recorder desk (`SoundDesk`).
struct RecordView: View {
    var model: WorkspaceModel
    var onDone: () -> Void

    @State private var rig: CameraRig
    /// Where the picture was last tapped to focus, shown for a moment.
    @State private var focusMark: CGPoint?
    @State private var showsCubeImport = false
    /// The LUT panel or the FX panel is open over the picture.
    @State private var openPanel: LookEditor.Part?
    @AppStorage("record.ringPage") private var ringPage = RingPage.lens
    /// Takes are copied to Photos (or Files, for sound) as well as going into the bin.
    @AppStorage("record.saveToDevice") private var saveToDevice = false
    /// The look last shot with, so the next visit starts with it.
    @AppStorage("record.look") private var savedLook = Data()

    init(model: WorkspaceModel, mode: CameraRig.Mode, onDone: @escaping () -> Void) {
        self.model = model
        self.onDone = onDone
        _rig = State(initialValue: CameraRig(mode: mode))
    }

    /// How far the picture runs on under the deck's rounded edge.
    private static let lip: CGFloat = 16
    /// The two rings across the deck, upright; their width stood up sideways.
    private static let ringsHeight: CGFloat = 74
    private static let ringsWidth: CGFloat = 98
    /// Sideways, the column of keys between the picture and the rings.
    private static let keyColumn: CGFloat = 72
    /// The row of keys round the shutter.
    private static let rowHeight: CGFloat = 64

    var body: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            let full = CGSize(
                width: geo.size.width + insets.leading + insets.trailing,
                height: geo.size.height + insets.top + insets.bottom)
            let wide = full.width > full.height
            // Upright the deck takes the bottom fifth, or what its keys need; sideways a slim column
            // with the rings on its outer edge, clear of the island.
            // The shutter row sits close to the bottom edge, just clear of the home indicator.
            let bottomPad = max(insets.bottom * 0.55, 10)
            let deck =
                wide
                ? 12 + Self.keyColumn + 10 + Self.ringsWidth + max(insets.trailing - 10, 10)
                : max(full.height * 0.2, 10 + Self.ringsHeight + 8 + Self.rowHeight + bottomPad)
            // What covers the edges of the picture: the island and the deck's lip.
            let chrome = EdgeInsets(
                top: insets.top, leading: wide ? insets.leading : 0, bottom: wide ? insets.bottom : Self.lip,
                trailing: wide ? Self.lip : 0)
            ZStack(alignment: wide ? .trailing : .bottom) {
                VStack(spacing: 0) {
                    screen(chrome: chrome)
                        .overlay(alignment: .top) { counter.padding(.top, chrome.top + 8) }
                    // Sound mode's EQ on its own plate under the screen.
                    if showsEQ {
                        EQFaceplate(recorder: rig.sound)
                            .frame(height: wide ? 130 : 176)
                            .padding(.horizontal, 10)
                            .padding(.leading, wide ? insets.leading : 0)
                            .padding(.trailing, wide ? Self.lip : 0)
                            .padding(.bottom, wide ? insets.bottom : Self.lip + 8)
                            .padding(.top, 8)
                    }
                }
                .frame(
                    width: wide ? full.width - deck + Self.lip : full.width,
                    height: wide ? full.height : full.height - deck + Self.lip
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                controls(wide: wide, insets: insets, bottomPad: bottomPad)
                    .frame(width: wide ? deck : full.width, height: wide ? full.height : deck)
            }
            .frame(width: full.width, height: full.height)
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.2), value: showsEQ)
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .task {
            model.beginRecording()
            rig.onTake = { take in Task { await model.addTake(take, saveToDevice: saveToDevice) } }
            rig.onError = { model.alertMessage = $0 }
            if let look = try? JSONDecoder().decode(Look.self, from: savedLook), LookLibrary.isAvailable(look) {
                rig.setLook(look)
            }
            await rig.start()
        }
        .onDisappear { rig.stop() }
        .onChange(of: rig.mode) { openPanel = nil }
        .onChange(of: rig.isRecording) { if rig.isRecording, rig.mode == .video { openPanel = nil } }
        .onChange(of: rig.look) { _, look in
            savedLook = look.flatMap { try? JSONEncoder().encode($0) } ?? Data()
        }
        .fileImporter(
            isPresented: $showsCubeImport, allowedContentTypes: [UTType(filenameExtension: "cube") ?? .data]
        ) { result in
            guard case .success(let url) = result else { return }
            do {
                rig.setLook(try LookLibrary.importCube(from: url))
            } catch {
                model.alertMessage = "That look couldn't be imported. \(error.localizedDescription)"
            }
        }
    }

    // MARK: Screen

    /// The picture, edge to edge; `chrome` is how much of each edge is covered (the island, the
    /// deck's lip), which the keys and readouts over it stay clear of.
    @ViewBuilder
    private func screen(chrome: EdgeInsets) -> some View {
        ZStack {
            Color.black
            if rig.mode == .sound {
                SoundDesk(recorder: rig.sound, isRecording: rig.isRecording, access: rig.micAccess)
                    .padding(chrome)
                    .padding(.top, 30)
            } else if rig.cameraAccess == .denied {
                notice(
                    "Camera access is off", "Turn it on in Settings to record video and photos here.", settings: true
                )
                .padding(chrome)
            } else if !rig.hasCamera {
                notice("No camera", "This device has no camera to record with. Sound still works.", settings: false)
                    .padding(chrome)
            } else {
                CameraPreview(rig: rig)
                    .overlay {
                        // The picture through the look, over the plain one; taps go through.
                        if rig.canShowLooks {
                            LookPreview(rig: rig).opacity(rig.look == nil ? 0 : 1).allowsHitTesting(false)
                        }
                    }
                    .onTapGesture { point in
                        rig.focus(atLayerPoint: point)
                        focusMark = point
                        Haptics.tap()
                    }
                    .overlay(alignment: .topLeading) { focusSquare }
                if rig.flash { Color.white.opacity(0.7).allowsHitTesting(false) }
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach([LookEditor.Part.lut, .fx], id: \.self) { part in
                        LookKey(rig: rig, part: part, isOpen: openPanel == part) {
                            withAnimation(.easeOut(duration: 0.15)) { openPanel = openPanel == part ? nil : part }
                        }
                    }
                    Spacer(minLength: 6)
                    ScopeCorner(rig: rig)
                }
                .padding(10)
                .padding(chrome)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                if let openPanel {
                    // A tap anywhere else closes the panel.
                    Color.black.opacity(0.001)
                        .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { self.openPanel = nil } }
                    LookPanel(rig: rig, part: openPanel) {
                        withAnimation(.easeOut(duration: 0.15)) { self.openPanel = nil }
                        showsCubeImport = true
                    }
                    .padding(.leading, chrome.leading + 10)
                    .padding(.top, chrome.top + 44)
                    .padding(.bottom, chrome.bottom + 44)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .bottomLeading)))
                }
            }
            if let status = model.importStatus {
                VStack(alignment: .leading) {
                    HStack(spacing: 6) {
                        ProgressView().tint(Theme.signal).controlSize(.mini)
                        Text(status.uppercased()).font(Theme.mono(9, weight: .bold)).foregroundStyle(Theme.label)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.black.opacity(0.7)))
                    .padding(.horizontal, 10)
                    .padding(.leading, chrome.leading)
                    .padding(.top, chrome.top + 40)
                    Spacer()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            saveKey
                .padding(.top, chrome.top + 8)
                .padding(.trailing, chrome.trailing + 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
    }

    // MARK: Lens rings

    private var showsEQ: Bool { rig.mode == .sound && rig.micAccess != .denied }

    private var showsRings: Bool { rig.mode != .sound && rig.cameraAccess == .granted && rig.hasCamera }

    enum RingPage: String, CaseIterable {
        case lens = "LENS"
        case exposure = "EXPO"
        case balance = "WB"

        var title: String {
            switch self {
            case .lens: "Lens"
            case .exposure: "Exposure"
            case .balance: "White balance"
            }
        }
    }

    private func rings(vertical: Bool) -> some View {
        let layout = vertical ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(spacing: 6))
        return layout {
                switch ringPage {
                case .lens:
                    ringRow(
                        rig.lensMode == .zoom ? "ZOOM" : "PRIME", String(format: "%.1f×", rig.zoom),
                        vertical: vertical, ring: zoomRing(vertical: vertical),
                        key: rig.hasLensChoice
                            ? PlateKey(
                                active: rig.lensMode == .prime, enabled: !rig.isRecording, label: "Prime lenses",
                                hint:
                                    "On, each lens on its own with everything by hand; the ring changes lens at its marks. Off, one smooth zoom across the lenses, with exposure and white balance automatic or held."
                            ) { rig.setLensMode(rig.lensMode == .zoom ? .prime : .zoom) } : nil)
                    ringRow(
                        "FOCUS", focusReadout, vertical: vertical, ring: focusRing(vertical: vertical), note: primeNote,
                        key: PlateKey(
                            active: !rig.isAutoFocus, enabled: rig.canFocus, label: "Manual focus",
                            hint: "Turn the ring to focus by hand. Off, the camera focuses itself."
                        ) { rig.toggleManualFocus() })
                case .exposure:
                    ringRow(
                        rig.isAutoExposure ? "AE" : rig.canExpose ? "SHUTTER" : "AE LOCK", shutterReadout,
                        vertical: vertical, ring: shutterRing(vertical: vertical), note: primeNote,
                        key: PlateKey(
                            active: !rig.isAutoExposure, enabled: rig.canExpose || rig.canLockExposure,
                            label: rig.canExpose ? "Manual exposure" : "Hold exposure",
                            hint: "On, the shutter and ISO hold where you set them. Off, the camera exposes itself."
                        ) { rig.toggleAutoExposure() })
                    if rig.isAutoExposure {
                        ringRow(
                            "EV", evReadout, vertical: vertical, ring: evRing(vertical: vertical),
                            key: PlateKey(
                                active: rig.exposureBias != 0, enabled: rig.exposureBias != 0,
                                label: "Exposure compensation", hint: "Back to the camera's own exposure."
                            ) { rig.setExposureBias(0) })
                    } else {
                        ringRow(
                            "ISO", "\(Int(rig.iso.rounded()))", vertical: vertical, ring: isoRing(vertical: vertical),
                            note: primeNote)
                    }
                case .balance:
                    ringRow(
                        rig.isAutoWhiteBalance ? "AWB" : rig.canBalance ? "WB" : "WB LOCK", kelvinReadout,
                        vertical: vertical, ring: kelvinRing(vertical: vertical), note: primeNote,
                        key: PlateKey(
                            active: !rig.isAutoWhiteBalance, enabled: rig.canBalance || rig.canLockBalance,
                            label: rig.canBalance ? "Manual white balance" : "Hold white balance",
                            hint: "On, the colour holds where you set it. Off, the camera balances itself."
                        ) { rig.toggleAutoWhiteBalance() })
                    ringRow(
                        "TINT", tintReadout, vertical: vertical, ring: tintRing(vertical: vertical), note: primeNote,
                        key: PlateKey(
                            active: rig.tint != 0 && !rig.isAutoWhiteBalance && rig.canBalance,
                            enabled: rig.tint != 0 && !rig.isAutoWhiteBalance && rig.canBalance, label: "Tint",
                            hint: "Back to no tint."
                        ) { rig.setWhiteBalance(tint: 0) })
                }
        }
    }

    /// The ring pages as a stack of three small keys; the lit one's rings are on the deck.
    private var pageKeys: some View {
        VStack(spacing: 3) {
            ForEach(RingPage.allCases, id: \.self) { page in
                Button {
                    ringPage = page
                    Haptics.detent()
                } label: {
                    Text(page.rawValue).font(Theme.mono(8, weight: .bold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.instrument(.key, active: ringPage == page && showsRings, height: 19))
                .accessibilityLabel("\(page.title) rings")
                .accessibilityAddTraits(ringPage == page ? .isSelected : [])
            }
        }
        .disabled(!showsRings)
        .opacity(showsRings ? 1 : 0.4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Camera controls")
    }

    /// A ring's name plate as a key: manual or automatic, or back to zero.
    private struct PlateKey {
        let active: Bool
        let enabled: Bool
        let label: String
        let hint: String
        let action: () -> Void
    }

    /// Said over a ring that ZOOM can't turn by hand.
    private var primeNote: String? { rig.lensMode == .zoom && rig.hasLensChoice ? "BY HAND IN PRIME" : nil }

    /// A ring with its name and reading beside it. With a `key`, the name plate is a key; a
    /// `note` is shown over the ring while it can't be turned.
    private func ringRow(
        _ title: String, _ readout: String, vertical: Bool, ring: LensRing, note: String? = nil, key: PlateKey? = nil
    ) -> some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))
        let plate = VStack(spacing: 1) {
            Text(title).font(Theme.mono(7, weight: .bold)).foregroundStyle(Theme.secondaryLabel)
            Text(readout).font(Theme.mono(10, weight: .bold)).foregroundStyle(LensRing.engraving)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        return layout {
            if !vertical { plateKey(plate, key: key, vertical: false) }
            ring.overlay {
                if let note, !ring.enabled {
                    Text(note)
                        .font(Theme.mono(7, weight: .heavy))
                        .tracking(1)
                        .foregroundStyle(LensRing.engraving)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.75)))
                        .rotationEffect(.degrees(vertical ? -90 : 0))
                        .fixedSize()
                        .allowsHitTesting(false)
                }
            }
            // Stood up, the plate sits at the ring's foot, under the thumb.
            if vertical { plateKey(plate, key: key, vertical: true) }
        }
    }

    @ViewBuilder
    private func plateKey(_ plate: some View, key: PlateKey?, vertical: Bool) -> some View {
        if let key {
            Button(action: key.action) { plate.frame(width: vertical ? 34 : 44) }
                .buttonStyle(.instrument(.dark, active: key.active, height: 34))
                .frame(width: vertical ? nil : 48)
                .disabled(!key.enabled)
                .accessibilityLabel(key.label)
                .accessibilityValue(key.active ? "On" : "Off")
                .accessibilityHint(key.hint)
        } else {
            plate.frame(width: vertical ? 46 : 48, height: vertical ? 34 : nil).accessibilityHidden(true)
        }
    }

    /// A small square where the picture was tapped to focus, fading after a moment.
    @ViewBuilder
    private var focusSquare: some View {
        if let focusMark {
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(LensRing.engraving, lineWidth: 1.5)
                .frame(width: 64, height: 64)
                .offset(x: focusMark.x - 32, y: focusMark.y - 32)
                .allowsHitTesting(false)
                .transition(.opacity)
                .task(id: focusMark) {
                    try? await Task.sleep(for: .milliseconds(900))
                    withAnimation { self.focusMark = nil }
                }
        }
    }

    /// Zoom on a doubling scale, so 0.5×, 1×, 2× sit evenly round the ring.
    private func zoomRing(vertical: Bool) -> LensRing {
        let range = log2(rig.zoomRange.lowerBound)...log2(rig.zoomRange.upperBound)
        let labelled = rig.zoomMarks.map { LensRing.Mark(position: log2($0), label: Self.zoomLabel($0)) }
        let between = stride(from: (range.lowerBound * 4).rounded(.up) / 4, through: range.upperBound, by: 0.25)
            .filter { position in !labelled.contains { abs($0.position - position) < 0.1 } }
            .map { LensRing.Mark(position: $0, label: nil) }
        return LensRing(
            title: "Zoom", readout: String(format: "%.1f times", rig.zoom), marks: labelled + between, range: range,
            degreesPerUnit: 40, value: log2(rig.zoom), vertical: vertical,
            onChange: { rig.setZoom(pow(2, $0)) },
            onEnd: { position in
                // Lets go close to an engraved stop and it settles on it.
                if let stop = labelled.first(where: { abs($0.position - position) < 0.08 }) {
                    rig.setZoom(pow(2, stop.position))
                }
            })
    }

    private static func zoomLabel(_ zoom: Double) -> String {
        if zoom < 1 { return String(format: ".%.0f", zoom * 10) }
        return zoom == zoom.rounded() ? "\(Int(zoom))" : String(format: "%.1f", zoom)
    }

    /// Focus from AF, past the lens's nearest, out to its farthest.
    private func focusRing(vertical: Bool) -> LensRing {
        var marks = [
            LensRing.Mark(position: CameraRig.autoFocusDial, label: "AF"),
            LensRing.Mark(position: 0, label: "MIN"),
            LensRing.Mark(position: 1, label: "∞"),
        ]
        marks += stride(from: 0.1, to: 1, by: 0.1).map { LensRing.Mark(position: $0, label: nil) }
        return LensRing(
            title: "Focus", readout: rig.isAutoFocus ? "Automatic" : focusReadout, marks: marks,
            range: CameraRig.autoFocusDial...1, degreesPerUnit: 100, value: rig.focusDial, vertical: vertical,
            enabled: rig.canFocus,
            onChange: { rig.turnFocus(to: $0) },
            onEnd: { _ in rig.settleFocus() })
    }

    private var focusReadout: String {
        rig.isAutoFocus ? "AF" : String(format: "%.0f%%", max(0, rig.focusDial) * 100)
    }

    // MARK: Exposure and colour rings

    /// The shutter as the camera has it: set by hand, or the camera's own on automatic.
    private var shownShutter: Double { rig.isAutoExposure ? rig.cameraData.shutter : rig.shutterSpeed }

    private var shutterReadout: String {
        let seconds = shownShutter
        guard seconds > 0 else { return "1/–" }
        return seconds >= 1 ? String(format: "%.1fs", seconds) : "1/\(Int((1 / seconds).rounded()))"
    }

    /// The shutter on a doubling scale of its speed, so each stop is the same turn; faster to
    /// the right. On automatic it turns by itself as the camera exposes, and turning it takes
    /// exposure by hand.
    private func shutterRing(vertical: Bool) -> LensRing {
        let range = log2(1 / rig.longestShutter)...log2(1 / rig.shutterRange.lowerBound)
        let labelled: [(Double, String)] = [
            (24, "24"), (30, "30"), (48, "48"), (60, "60"), (125, "125"), (250, "250"), (500, "500"),
            (1000, "1K"), (2000, "2K"), (4000, "4K"), (8000, "8K"),
        ]
        var marks = labelled.map { LensRing.Mark(position: log2($0.0), label: $0.1) }
        marks += [25.0, 50, 100].map { LensRing.Mark(position: log2($0), label: nil) }
        marks = marks.filter { range.contains($0.position) }
        let value = shownShutter > 0 ? log2(1 / shownShutter) : range.lowerBound
        return LensRing(
            title: "Shutter", readout: shutterReadout, marks: marks, range: range, degreesPerUnit: 40,
            value: min(range.upperBound, max(range.lowerBound, value)), vertical: vertical, enabled: rig.canExpose,
            onChange: { rig.setShutter(1 / pow(2, $0)) },
            onEnd: { position in
                // 1/48, 1/50, 1/60 and the rest catch as it's let go near them.
                if let stop = marks.min(by: { abs($0.position - position) < abs($1.position - position) }),
                    abs(stop.position - position) < 0.06
                {
                    rig.setShutter(1 / pow(2, stop.position))
                }
            })
    }

    private func isoRing(vertical: Bool) -> LensRing {
        let range = Double(log2(rig.isoRange.lowerBound))...Double(log2(rig.isoRange.upperBound))
        var marks = [25.0, 50, 100, 200, 400, 800, 1600, 3200, 6400, 12800].map {
            LensRing.Mark(position: log2($0), label: $0 >= 10_000 ? "\(Int($0 / 1000))K" : "\(Int($0))")
        }
        marks += stride(from: (range.lowerBound * 3).rounded(.up) / 3, through: range.upperBound, by: 1.0 / 3)
            .filter { position in !marks.contains { abs($0.position - position) < 0.1 } }
            .map { LensRing.Mark(position: $0, label: nil) }
        marks = marks.filter { range.contains($0.position) }
        return LensRing(
            title: "ISO", readout: "\(Int(rig.iso.rounded()))", marks: marks, range: range, degreesPerUnit: 30,
            value: Double(log2(max(1, rig.iso))), vertical: vertical, enabled: rig.canExpose,
            onChange: { rig.setISO(Float(pow(2, $0))) },
            onEnd: { position in
                if let stop = marks.first(where: { abs($0.position - position) < 0.06 }) {
                    rig.setISO(Float(pow(2, stop.position)))
                }
            })
    }

    private var evReadout: String {
        abs(rig.exposureBias) < 0.05 ? "0.0" : String(format: "%+.1f", rig.exposureBias)
    }

    /// Exposure compensation in stops, in thirds, while exposure is automatic.
    private func evRing(vertical: Bool) -> LensRing {
        let range = Double(rig.biasRange.lowerBound)...Double(rig.biasRange.upperBound)
        let marks = stride(from: (range.lowerBound * 3).rounded(.up) / 3, through: range.upperBound, by: 1.0 / 3)
            .map { position -> LensRing.Mark in
                let whole = abs(position - position.rounded()) < 0.01
                let n = Int(position.rounded())
                return LensRing.Mark(position: position, label: whole ? (n > 0 ? "+\(n)" : "\(n)") : nil)
            }
        return LensRing(
            title: "Exposure compensation", readout: evReadout + " stops", marks: marks, range: range,
            degreesPerUnit: 34, value: Double(rig.exposureBias), vertical: vertical,
            onChange: { rig.setExposureBias(Float($0)) },
            onEnd: { rig.setExposureBias(Float(($0 * 3).rounded() / 3)) })
    }

    private var shownKelvin: Float { rig.isAutoWhiteBalance ? rig.cameraData.kelvin : rig.kelvin }

    private var kelvinReadout: String {
        shownKelvin > 0 ? "\(Int((shownKelvin / 100).rounded()) * 100)K" : "AWB"
    }

    /// Colour temperature in thousands of kelvin, tungsten to shade. On automatic it follows the
    /// camera; turning it holds the white balance.
    private func kelvinRing(vertical: Bool) -> LensRing {
        let range = Double(CameraRig.kelvinRange.lowerBound / 1000)...Double(CameraRig.kelvinRange.upperBound / 1000)
        var marks = [2.5, 3.2, 4.3, 5.6, 7.5, 9].map {
            LensRing.Mark(position: $0, label: "\(Int($0 * 1000))")
        }
        marks += stride(from: 3.0, through: 8.5, by: 0.5)
            .filter { position in !marks.contains { abs($0.position - position) < 0.2 } }
            .map { LensRing.Mark(position: $0, label: nil) }
        let value = Double(shownKelvin > 0 ? shownKelvin : 5600) / 1000
        return LensRing(
            title: "White balance", readout: kelvinReadout, marks: marks, range: range, degreesPerUnit: 36,
            value: min(range.upperBound, max(range.lowerBound, value)), vertical: vertical, enabled: rig.canBalance,
            onChange: { rig.setWhiteBalance(kelvin: Float($0 * 1000)) },
            onEnd: { position in
                // 3200 and 5600 and the other engraved stops catch.
                if let stop = marks.first(where: { $0.label != nil && abs($0.position - position) < 0.08 }) {
                    rig.setWhiteBalance(kelvin: Float(stop.position * 1000))
                }
            })
    }

    private var tintReadout: String {
        guard !rig.isAutoWhiteBalance, abs(rig.tint) >= 0.5 else { return "0" }
        return rig.tint < 0 ? "G\(Int(-rig.tint.rounded()))" : "M\(Int(rig.tint.rounded()))"
    }

    /// Tint, green to magenta, in tens.
    private func tintRing(vertical: Bool) -> LensRing {
        let marks = stride(from: -5.0, through: 5.0, by: 0.5).map { position -> LensRing.Mark in
            let labels: [Double: String] = [-5: "G50", -2.5: "G25", 0: "0", 2.5: "M25", 5: "M50"]
            return LensRing.Mark(position: position, label: labels[position])
        }
        return LensRing(
            title: "Tint", readout: tintReadout, marks: marks, range: -5...5, degreesPerUnit: 20,
            value: rig.isAutoWhiteBalance ? 0 : Double(rig.tint / 10), vertical: vertical, enabled: rig.canBalance,
            onChange: { rig.setWhiteBalance(tint: Float($0 * 10)) },
            onEnd: { position in
                if abs(position) < 0.15 { rig.setWhiteBalance(tint: 0) }
            })
    }

    private func notice(_ title: String, _ detail: String, settings: Bool) -> some View {
        VStack(spacing: 10) {
            Text(title.uppercased()).font(Theme.mono(11, weight: .bold)).foregroundStyle(Theme.label)
            Text(detail).font(.footnote).foregroundStyle(Theme.secondaryLabel).multilineTextAlignment(.center)
            if settings, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") { UIApplication.shared.open(url) }
                    .buttonStyle(.instrument(.key, height: 36))
                    .frame(width: 160)
            }
        }
        .padding(24)
    }

    /// The take's running time while recording, lit; dark and zero otherwise.
    private var counter: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 30)) { context in
            let elapsed = rig.recordingStarted.map { context.date.timeIntervalSince($0) } ?? 0
            HStack(spacing: 6) {
                Circle()
                    .fill(rig.isRecording ? Theme.playhead : Theme.playhead.opacity(0.25))
                    .frame(width: 7, height: 7)
                TimecodeText(
                    time: MediaTime(seconds: elapsed), frameRate: 30, size: 13,
                    color: rig.isRecording ? Color(hex: 0xFFB54A) : Color(hex: 0xFFB54A).opacity(0.4))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.black.opacity(0.65)))
        }
        .accessibilityElement()
        .accessibilityLabel(rig.isRecording ? "Recording" : "Ready")
    }

    // MARK: Controls

    /// The deck: a brushed metal module under the picture. The rings across it, and under them
    /// the shutter, between the modes over the camera readout on its left and the ring pages, flip
    /// and Done on its right. Sideways it's a slim column beside the picture: the keys in a line
    /// down its inner side and the rings stood up on its outer edge. Video and photo share every key, so
    /// moving between them changes only the shutter's colour; in sound the camera's keys rest.
    private func controls(wide: Bool, insets: EdgeInsets, bottomPad: CGFloat) -> some View {
        Group {
            if wide {
                HStack(spacing: 10) {
                    VStack(spacing: 8) {
                        takesKey
                        flipKey
                        pageKeys
                        Spacer(minLength: 0)
                        shutterKey
                        Spacer(minLength: 0)
                        modeKeys
                        CameraLCD(rig: rig, stacked: true).frame(height: 56)
                    }
                    .frame(width: Self.keyColumn)
                    // The rings on the outer edge, where the right thumb works them while filming.
                    deckRings(vertical: true).frame(width: Self.ringsWidth)
                }
                .padding(.leading, 12)
                .padding(.trailing, max(insets.trailing - 10, 10))
                .padding(.vertical, max(insets.bottom, 10))
            } else {
                VStack(spacing: 8) {
                    deckRings(vertical: false).frame(height: Self.ringsHeight)
                    HStack(spacing: 10) {
                        VStack(spacing: 6) {
                            modeKeys
                            CameraLCD(rig: rig)
                        }
                        .frame(maxWidth: .infinity)
                        shutterKey
                        rightKeys.frame(maxWidth: .infinity)
                    }
                    .frame(height: Self.rowHeight)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, bottomPad)
            }
        }
        .background(DeckPlate(side: wide ? .leading : .top, cornerRadius: Self.lip + 6))
    }

    /// The chosen page's two rings; they rest, dimmed, while there's no camera to work.
    private func deckRings(vertical: Bool) -> some View {
        rings(vertical: vertical)
            .disabled(!showsRings)
            .opacity(showsRings ? 1 : 0.35)
            .animation(.easeInOut(duration: 0.18), value: showsRings)
    }

    private var shutterKey: some View {
        ShutterKey(
            mode: rig.mode, isRecording: rig.isRecording, enabled: canShoot, diameter: Self.rowHeight
        ) { rig.shutter() }
    }

    /// The ring pages, and beside them the camera flip over Done.
    private var rightKeys: some View {
        HStack(spacing: 6) {
            pageKeys
            VStack(spacing: 6) {
                flipKey
                takesKey
            }
        }
    }

    /// The modes as three small symbols on one strip: video, photo, sound.
    private var modeKeys: some View {
        ModeStrip(mode: rig.mode, locked: rig.isRecording) { rig.setMode($0) }.frame(height: 24)
    }

    /// Done, with how many takes went in this visit.
    private var takesKey: some View {
        Button {
            onDone()
        } label: {
            HStack(spacing: 4) {
                Text("DONE").font(Theme.mono(9, weight: .bold))
                Text("\(model.takesThisVisit)").font(Theme.mono(8, weight: .bold)).opacity(0.65)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.instrument(.key, height: 29))
        .disabled(rig.isRecording)
        .accessibilityLabel("Done")
        .accessibilityValue("\(model.takesThisVisit) takes added")
    }

    /// Copies every take out to the phone too: Photos for video and photos, Files for sound.
    /// Turning it on asks for leave to add to Photos.
    private var saveKey: some View {
        Button {
            if saveToDevice {
                saveToDevice = false
                Haptics.detent()
            } else {
                Task {
                    if await DeviceSaver.canAddToPhotos() {
                        saveToDevice = true
                        Haptics.detent()
                    } else {
                        model.alertMessage =
                            "CineSlice isn't allowed to add to Photos. Turn it on in Settings › CineSlice › Photos."
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                LED(isOn: saveToDevice)
                Image(systemName: rig.mode == .sound ? "folder" : "photo.on.rectangle")
                    .font(.system(size: 10, weight: .semibold))
                Text(rig.mode == .sound ? "FILES" : "PHOTOS").font(Theme.mono(9, weight: .bold))
            }
            .foregroundStyle(Theme.label)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.black.opacity(0.7)))
            .overlay(
                Capsule().strokeBorder(saveToDevice ? Theme.signal.opacity(0.7) : Theme.aluminum.opacity(0.5), lineWidth: 1)
            )
            .padding(8)
            .contentShape(Rectangle())
            .padding(-8)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(rig.mode == .sound ? "Also save to Files" : "Also save to Photos")
        .accessibilityValue(saveToDevice ? "On" : "Off")
        .accessibilityHint(
            "Takes still go into the bin. On, a copy also goes to Photos, with its look, or for sound to the Files app."
        )
    }

    @ViewBuilder
    private var flipKey: some View {
        let usable = rig.mode != .sound && rig.hasCamera && rig.cameraAccess == .granted
        Button {
            rig.flipCamera()
        } label: {
            Image(systemName: "arrow.triangle.2.circlepath.camera")
                .font(.system(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.instrument(.key, height: 29))
        .disabled(!usable || rig.isRecording)
        .opacity(usable ? 1 : 0.3)
        .accessibilityLabel("Switch camera")
        .accessibilityValue(rig.position == .front ? "Front" : "Back")
    }

    private var canShoot: Bool {
        switch rig.mode {
        case .video: rig.cameraAccess == .granted && rig.hasCamera
        case .photo: rig.cameraAccess == .granted && rig.hasCamera
        case .sound: rig.micAccess == .granted
        }
    }
}

/// The modes as a selector strip: three symbols in one recessed well, the chosen one on a lit
/// cap that slides to it. While a take runs the others can't be chosen.
private struct ModeStrip: View {
    let mode: CameraRig.Mode
    let locked: Bool
    let onSelect: (CameraRig.Mode) -> Void

    @Namespace private var cap

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        HStack(spacing: 0) {
            ForEach(CameraRig.Mode.allCases, id: \.self) { item in
                let chosen = item == mode
                Button {
                    onSelect(item)
                } label: {
                    ZStack {
                        if chosen {
                            KeyCap(kind: .dark, isLit: true, compact: true)
                                .padding(2)
                                .matchedGeometryEffect(id: "cap", in: cap)
                        }
                        Image(systemName: item.symbol)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(chosen ? Theme.signal : Theme.secondaryLabel)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // A taller touch than it looks.
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                    .padding(.vertical, -8)
                }
                .buttonStyle(.plain)
                .disabled(locked && !chosen)
                .opacity(locked && !chosen ? 0.4 : 1)
                .accessibilityLabel(item.title.capitalized)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .background(shape.fill(Color.black.opacity(0.6)))
        .overlay(shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
        .animation(.spring(response: 0.25, dampingFraction: 0.85), value: mode)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mode")
    }
}

/// The deck's body: olive brushed graphite like the workspace chassis, rounded where it meets
/// the picture (its top upright, its left sideways), with screws in those corners.
private struct DeckPlate: View {
    let side: Edge
    let cornerRadius: CGFloat

    var body: some View {
        let top = side == .top
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: cornerRadius, bottomLeadingRadius: top ? 0 : cornerRadius,
            topTrailingRadius: top ? cornerRadius : 0, style: .continuous)
        shape.fill(
            LinearGradient(
                colors: [Color(hex: 0x4B5539), Color(hex: 0x3A4230), Color(hex: 0x20251A)],
                startPoint: top ? .top : .leading, endPoint: top ? .bottom : .trailing)
        )
        .overlay(BrushedMetal(strength: 0.8).clipShape(shape))
        .overlay(Grain(opacity: 0.5).clipShape(shape))
        .overlay(alignment: top ? .top : .leading) {
            let layout = top ? AnyLayout(HStackLayout()) : AnyLayout(VStackLayout())
            layout {
                Screw(angle: 20)
                Spacer()
                Screw(angle: -50)
            }
            .padding(7)
        }
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.22), Color.white.opacity(0.03), .clear],
                    startPoint: top ? .top : .leading, endPoint: top ? .bottom : .trailing),
                lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.5), radius: 8, y: top ? -2 : 0)
        .accessibilityHidden(true)
    }
}

/// The shutter: a red record key for video and sound (a square while it runs), a white one for
/// photos, in a machined ring.
private struct ShutterKey: View {
    let mode: CameraRig.Mode
    let isRecording: Bool
    let enabled: Bool
    var diameter: CGFloat = 78
    let action: () -> Void

    var body: some View {
        let key = diameter * 0.74
        let stop = diameter * 0.36
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Theme.ivory, Theme.aluminum, Color(hex: 0x8E9084)], startPoint: .top,
                            endPoint: .bottom)
                    )
                    .frame(width: diameter, height: diameter)
                    .shadow(color: .black.opacity(0.6), radius: 4, y: 3)
                Circle().fill(Theme.obsidian).frame(width: diameter * 0.87, height: diameter * 0.87)
                RoundedRectangle(cornerRadius: isRecording ? 6 : key / 2, style: .continuous)
                    .fill(mode == .photo ? Theme.ivory : Theme.playhead)
                    .frame(width: isRecording ? stop : key, height: isRecording ? stop : key)
                    .shadow(color: (mode == .photo ? Theme.ivory : Theme.playhead).opacity(0.6), radius: 6)
            }
            .animation(.easeInOut(duration: 0.18), value: isRecording)
            .animation(.easeInOut(duration: 0.2), value: mode)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }

    private var label: String {
        switch mode {
        case .photo: "Take photo"
        case .video: isRecording ? "Stop recording" : "Record video"
        case .sound: isRecording ? "Stop recording" : "Record sound"
        }
    }
}

/// The camera's live picture.
private struct CameraPreview: UIViewRepresentable {
    let rig: CameraRig

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        rig.attach(view.previewLayer)
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}
}

/// Tucks a corner panel away: a tap, or a swipe down, folds it to a small key; a tap or a
/// swipe up on the key brings it back.
private struct Folding: ViewModifier {
    @Binding var shows: Bool

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 12).onEnded { g in
                let down = g.translation.height > 16 && abs(g.translation.height) > abs(g.translation.width)
                let up = g.translation.height < -16 && abs(g.translation.height) > abs(g.translation.width)
                if (shows && down) || (!shows && up) { fold() }
            })
    }

    func fold() {
        withAnimation(.easeInOut(duration: 0.18)) { shows.toggle() }
        Haptics.tap()
    }
}

/// A folded corner panel's key: a small smoked capsule.
private struct FoldedKey: View {
    let title: String
    var lit = false

    var body: some View {
        HStack(spacing: 4) {
            if lit { Circle().fill(Theme.signal).frame(width: 5, height: 5) }
            Text(title).font(Theme.mono(9, weight: .bold)).foregroundStyle(Theme.label)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.7)))
        .overlay(Capsule().strokeBorder(Theme.aluminum.opacity(0.5), lineWidth: 1))
    }
}

/// The histogram in the picture's corner; tap or swipe it down to a small RGB key, and back.
private struct ScopeCorner: View {
    let rig: CameraRig
    @AppStorage("record.showsHistogram") private var shows = true

    var body: some View {
        Button {
            Folding(shows: $shows).fold()
        } label: {
            if shows {
                HistogramScope(histogram: rig.histogram).frame(width: 120, height: 56)
            } else {
                FoldedKey(title: "RGB")
            }
        }
        .buttonStyle(.plain)
        .modifier(Folding(shows: $shows))
        .accessibilityLabel(shows ? "Hide histogram" : "Show histogram")
    }
}

/// The camera's settings, live, on a small backlit display in the deck: f-stop, shutter and ISO
/// over white balance and the frame rate (STILL in photo). Values set by hand burn brighter. In
/// video, a tap picks the frame rate.
private struct CameraLCD: View {
    let rig: CameraRig
    /// One value a line, for the narrow sideways deck.
    var stacked = false

    private static let glow = Color(hex: 0xFFB54A)

    var body: some View {
        if rig.mode == .video {
            Menu {
                ForEach(rig.frameRates, id: \.self) { rate in
                    Button {
                        rig.setFrameRate(rate)
                    } label: {
                        if rate == rig.frameRate {
                            Label("\(rate) fps", systemImage: "checkmark")
                        } else {
                            Text("\(rate) fps")
                        }
                    }
                }
            } label: {
                display
            }
            .disabled(rig.isRecording)
            .accessibilityHint("Picks the frame rate.")
        } else {
            display
        }
    }

    private var display: some View {
        let live = rig.mode != .sound && rig.hasCamera && rig.cameraAccess == .granted
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        let format = rig.mode == .video ? "\(rig.frameRate)P" : rig.mode == .photo ? "STILL" : "MIC"
        return Group {
            if stacked {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        value(live ? aperture : "f/–")
                        value(format)
                    }
                    value(live ? shutter : "1/–", manual: live && !rig.isAutoExposure)
                    value(live ? iso : "ISO –", manual: live && !rig.isAutoExposure)
                    value(live ? kelvin : "––––K", manual: live && !rig.isAutoWhiteBalance)
                }
            } else {
                Grid(alignment: .leading, horizontalSpacing: 7, verticalSpacing: 2) {
                    GridRow {
                        value(live ? aperture : "f/–")
                        value(live ? shutter : "1/–", manual: live && !rig.isAutoExposure)
                        value(live ? iso : "ISO –", manual: live && !rig.isAutoExposure)
                    }
                    GridRow {
                        value(live ? kelvin : "––––K", manual: live && !rig.isAutoWhiteBalance)
                        value(format).gridCellColumns(2)
                    }
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        // The lit panel behind the glass: a faint amber wash, darker at the edges.
        .background(
            shape.fill(
                RadialGradient(
                    colors: [Self.glow.opacity(0.12), Color.black.opacity(0.92)], center: .center, startRadius: 0,
                    endRadius: 90))
        )
        .overlay(shape.strokeBorder(Color.black.opacity(0.8), lineWidth: 1.5))
        .overlay(shape.strokeBorder(Color.white.opacity(0.1), lineWidth: 1).padding(-1.5))
        .opacity(live ? 1 : 0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Camera settings")
        .accessibilityValue(live ? "\(aperture), \(shutter), \(iso), \(kelvin)" : "Off")
    }

    private func value(_ text: String, manual: Bool = false) -> some View {
        Text(text)
            .font(Theme.mono(9, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(Self.glow.opacity(manual ? 1 : 0.7))
            .shadow(color: Self.glow.opacity(manual ? 0.7 : 0.35), radius: 3)
    }

    private var data: CameraData { rig.cameraData }

    private var aperture: String { data.aperture > 0 ? String(format: "f/%.1f", data.aperture) : "f/–" }

    private var shutter: String {
        guard data.shutter > 0 else { return "1/–" }
        return data.shutter >= 1 ? String(format: "%.1fs", data.shutter) : "1/\(Int((1 / data.shutter).rounded()))"
    }

    private var iso: String { data.iso > 0 ? "ISO \(Int(data.iso.rounded()))" : "ISO –" }

    private var kelvin: String { data.kelvin > 0 ? "\(Int((data.kelvin / 100).rounded()) * 100)K" : "AWB" }
}

/// The look's two keys in the picture's other corner, small like the CAM and RGB keys: LUT
/// (lit while a LUT is on) and FX (lit while contrast, clarity or modulation is set), each opening
/// its own panel (`LookPanel`). They're easy to hit for their size: the touch area reaches past
/// the capsule.
private struct LookKey: View {
    let rig: CameraRig
    let part: LookEditor.Part
    let isOpen: Bool
    let action: () -> Void

    private var lit: Bool {
        guard let look = rig.look else { return false }
        return part == .lut ? !look.isClean : !look.hasNeutralLevers
    }

    var body: some View {
        Button(action: action) {
            FoldedKey(title: part == .lut ? "LUT" : "FX", lit: lit)
                .overlay(Capsule().strokeBorder(isOpen ? Theme.signal.opacity(0.8) : .clear, lineWidth: 1))
                .padding(10)
                .contentShape(Rectangle())
                .padding(-10)
        }
        .buttonStyle(.plain)
        .disabled(!rig.canShowLooks || (rig.isRecording && rig.mode == .video))
        .accessibilityLabel(part == .lut ? "Look" : "Effects")
        .accessibilityValue(part == .lut ? (lit ? rig.look?.title ?? "" : "Clean") : (lit ? "On" : "Off"))
        .accessibilityHint(
            part == .lut
                ? "The LUT the picture is shot through. It stays on the take, and can be changed in the bin."
                : "Contrast, clarity and modulation. They stay on the take, and can be changed in the bin.")
    }
}

/// A part of the look on a smoked panel above its key (`LookEditor`): LUT (slots, STR and FLV,
/// the list and importing a `.cube`) or FX (CON, CLR and MOD). The picture follows every
/// change; a tap outside closes it.
private struct LookPanel: View {
    let rig: CameraRig
    let part: LookEditor.Part
    /// Closes the panel to import a `.cube`.
    let onImport: () -> Void

    var body: some View {
        LookEditor(
            part: part, look: rig.look, onChange: { look, committed in rig.setLook(look, detent: committed) },
            onImport: onImport
        )
        .frame(width: part == .lut ? 220 : nil)
        .frame(maxHeight: part == .lut ? 460 : nil)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.88)))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(
                Theme.aluminum.opacity(0.5), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.5), radius: 8, y: 4)
    }
}

/// The picture through the look, drawn by the rig from its frame copy.
private struct LookPreview: UIViewRepresentable {
    let rig: CameraRig

    final class DisplayView: UIView {
        override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
        var displayLayer: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }
    }

    func makeUIView(context: Context) -> DisplayView {
        let view = DisplayView()
        view.backgroundColor = .clear
        view.displayLayer.videoGravity = .resizeAspectFill
        rig.attachLookRenderer(view.displayLayer.sampleBufferRenderer)
        return view
    }

    func updateUIView(_ view: DisplayView, context: Context) {}
}
