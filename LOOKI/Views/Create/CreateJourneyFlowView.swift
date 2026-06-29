import SwiftUI
import UIKit

struct CreateJourneyFlowView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: JourneyStore
    @StateObject private var draft = CreateJourneyDraft()
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                switch draft.step {
                case .kind:
                    ChooseJourneyKindView(draft: draft)
                case .name:
                    CreateJourneyNameView(draft: draft) {
                        finishCreation()
                    }
                case .template:
                    ChooseTemplateView(draft: draft)
                case .ratio:
                    ChooseAspectRatioView(draft: draft)
                case .anchor:
                    CaptureAnchorStepView(draft: draft)
                case .overlay:
                    CreateOverlayStepView(draft: draft) {
                        finishCreation()
                    }
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if draft.step == .kind {
                        Button("Cancel") { dismiss() }
                    } else {
                        Button {
                            goBack()
                        } label: {
                            Label("Back", systemImage: "chevron.left")
                        }
                    }
                }
            }
            .alert("Could not save Journey", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func goBack() {
        switch draft.step {
        case .kind:
            dismiss()
        case .template:
            draft.step = .kind
        case .name:
            draft.step = draft.kind == .photo ? .template : .kind
        case .ratio:
            draft.step = .name
        case .anchor:
            draft.step = .ratio
        case .overlay:
            draft.step = .anchor
        }
    }

    private var navigationTitle: String {
        switch draft.step {
        case .kind:
            "Choose Type"
        case .name:
            "Name Journey"
        case .template:
            "Choose Category"
        default:
            "Create Journey"
        }
    }

    private func finishCreation() {
        guard draft.kind == .photo else {
            do {
                _ = try store.createJourney(name: draft.name, kind: draft.kind)
                dismiss()
            } catch {
                errorMessage = "The Journey could not be saved."
            }
            return
        }

        guard let anchorImage = draft.anchorImage else { return }
        do {
            _ = try store.createJourney(
                name: draft.name,
                template: draft.template,
                aspectRatio: draft.aspectRatio,
                anchorImage: anchorImage,
                overlaySettings: draft.overlaySettings
            )
            dismiss()
        } catch {
            errorMessage = "The anchor photo could not be saved."
        }
    }
}

struct ChooseJourneyKindView: View {
    @ObservedObject var draft: CreateJourneyDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("What kind of Journey?")
                    .font(.title2.weight(.semibold))

                Text("Choose this first. You can name it next.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                ForEach(JourneyKind.allCases) { kind in
                    kindButton(kind)
                }
            }

            Text("Saved on this iPhone. Share only when you choose.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PrimaryButton(title: "Continue", systemImage: "arrow.right") {
                draft.step = draft.kind == .photo ? .template : .name
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(.regularMaterial)
        }
    }

    private func kindButton(_ kind: JourneyKind) -> some View {
        let isSelected = draft.kind == kind

        return Button {
            draft.kind = kind
        } label: {
            HStack(spacing: 14) {
                Image(systemName: kind.symbolName)
                    .font(.system(size: 22, weight: .semibold))
                    .frame(width: 42, height: 42)
                    .background(isSelected ? .white.opacity(0.16) : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 3) {
                    Text(kind.rawValue)
                        .font(.headline)

                    Text(kindDescription(for: kind))
                        .font(.footnote)
                        .foregroundStyle(isSelected ? .white.opacity(0.78) : .secondary)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .foregroundStyle(isSelected ? .white : .primary)
            .background(isSelected ? Color.black : Color(.systemBackground), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.clear : Color(.separator), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private func kindDescription(for kind: JourneyKind) -> String {
        switch kind {
        case .photo:
            "Take matching photos over time"
        case .video:
            "Record videos in one Journey"
        case .voice:
            "Save voice notes in one Journey"
        }
    }
}

struct CreateJourneyNameView: View {
    @ObservedObject var draft: CreateJourneyDraft
    var onDone: () -> Void
    @FocusState private var isNameFocused: Bool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Name your \(draft.kind.rawValue) Journey")
                            .font(.title2.weight(.semibold))

                        Text("Keep it short and easy to recognize.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    TextField(placeholder, text: $draft.name)
                        .font(.body)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.next)
                        .focused($isNameFocused)
                        .id("journeyNameField")
                        .onSubmit {
                            if draft.canContinueFromName {
                                isNameFocused = false
                                continueFromName()
                            }
                        }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaPadding(.bottom, 12)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo("journeyNameField", anchor: .center)
                    }
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        isNameFocused = false
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                PrimaryButton(
                    title: draft.kind == .photo ? "Choose Ratio" : "Save Journey",
                    systemImage: draft.kind == .photo ? "aspectratio" : "checkmark",
                    isDisabled: !draft.canContinueFromName
                ) {
                    isNameFocused = false
                    continueFromName()
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(.regularMaterial)
            }
        }
    }

    private func continueFromName() {
        if draft.kind == .photo {
            draft.step = .ratio
        } else {
            onDone()
        }
    }

    private var placeholder: String {
        switch draft.kind {
        case .photo:
            photoPlaceholder
        case .video:
            "Workout videos"
        case .voice:
            "Daily voice notes"
        }
    }

    private var photoPlaceholder: String {
        switch draft.template {
        case .baby:
            "Baby's first year"
        case .fitness:
            "Fitness progress"
        case .pet:
            "Pet growth"
        case .couple:
            "Us together"
        case .parents:
            "Mom and Dad"
        case .house:
            "House project"
        case .coffee:
            "Travel photos"
        case .custom:
            "My Journey"
        }
    }
}

struct ChooseTemplateView: View {
    @ObservedObject var draft: CreateJourneyDraft
    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Choose a category")
                        .font(.title2.weight(.semibold))

                    Text("Pick what this photo Journey is about.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(JourneyTemplate.allCases) { template in
                        templateButton(template)
                    }
                }

                if draft.template == .custom {
                    HStack(spacing: 12) {
                        Image(systemName: "folder.badge.plus")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.purple)
                            .frame(width: 36, height: 36)
                            .background(Color.purple.opacity(0.12), in: Circle())

                        VStack(alignment: .leading, spacing: 3) {
                            Text("Create your own")
                                .font(.subheadline.weight(.semibold))
                            Text("Use this for anything, like a private album.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                    .padding(14)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PrimaryButton(title: "Continue", systemImage: "arrow.right") {
                draft.step = .name
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(.regularMaterial)
        }
    }

    private func templateButton(_ template: JourneyTemplate) -> some View {
        let isSelected = template == draft.template
        let tint = template.tintColor

        return Button {
            draft.template = template
        } label: {
            VStack(spacing: 10) {
                Image(systemName: template.symbolName)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(isSelected ? .white : tint)
                    .padding(10)
                    .background(isSelected ? .white.opacity(0.14) : tint.opacity(0.12), in: Circle())

                Text(template.title)
                    .font(.subheadline.weight(.semibold))

                if template == .custom {
                    Text("Create your own")
                        .font(.caption)
                        .foregroundStyle(isSelected ? .white.opacity(0.78) : .secondary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
            .aspectRatio(1.42, contentMode: .fit)
            .multilineTextAlignment(.center)
            .foregroundStyle(isSelected ? .white : .primary)
            .background(isSelected ? Color.black : tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.clear : tint.opacity(0.16), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}

private extension JourneyTemplate {
    var tintColor: Color {
        switch self {
        case .baby:
            Color.pink
        case .fitness:
            Color.green
        case .pet:
            Color.orange
        case .couple:
            Color.red
        case .parents:
            Color.blue
        case .house:
            Color.teal
        case .coffee:
            Color.indigo
        case .custom:
            Color.purple
        }
    }
}

struct ChooseAspectRatioView: View {
    @ObservedObject var draft: CreateJourneyDraft
    @State private var selectedRatio: JourneyAspectRatio?
    private let columns = [
        GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 16)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Aspect ratio stays with this Journey unless you create a new anchor.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let selectedRatio {
                    AspectRatioPreviewCard(ratio: selectedRatio)
                        .padding(.top, 2)
                }

                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(JourneyAspectRatio.allCases) { ratio in
                        ratioButton(ratio)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PrimaryButton(title: "Continue", systemImage: "arrow.right", isDisabled: selectedRatio == nil) {
                guard let selectedRatio else { return }
                draft.aspectRatio = selectedRatio
                draft.step = .anchor
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(.regularMaterial)
        }
    }

    private func ratioButton(_ ratio: JourneyAspectRatio) -> some View {
        let isSelected = ratio == selectedRatio

        return Button {
            selectedRatio = ratio
        } label: {
            VStack(spacing: 12) {
                RatioIcon(ratio: ratio)
                    .frame(height: 34)

                Text(ratio.rawValue)
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(1.25, contentMode: .fit)
            .foregroundStyle(isSelected ? .white : .black)
            .background(isSelected ? Color.black : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}

private struct AspectRatioPreviewCard: View {
    let ratio: JourneyAspectRatio

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Preview")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            RatioFrame(ratio: ratio) {
                SimulatedPhotoPreview(ratio: ratio)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(.black.opacity(0.08), lineWidth: 1)
                    }
            }
            .frame(maxWidth: .infinity)
            .frame(maxHeight: 260)

            Text("\(ratio.rawValue) frame")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct SimulatedPhotoPreview: View {
    let ratio: JourneyAspectRatio

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let subjectHeight = min(size.height * 0.48, size.width * 0.7)

            ZStack {
                VStack(spacing: 0) {
                    Color(red: 0.72, green: 0.86, blue: 0.98)
                    Color(red: 0.76, green: 0.86, blue: 0.74)
                        .frame(height: size.height * 0.36)
                }

                Circle()
                    .fill(Color.yellow.opacity(0.7))
                    .frame(width: max(size.width * 0.13, 18), height: max(size.width * 0.13, 18))
                    .position(x: size.width * 0.78, y: size.height * 0.22)

                RoundedRectangle(cornerRadius: 18)
                    .fill(Color.black.opacity(0.18))
                    .frame(width: subjectHeight * 0.28, height: subjectHeight)
                    .position(x: size.width * 0.5, y: size.height * 0.56)

                RoundedRectangle(cornerRadius: 8)
                    .stroke(.white.opacity(0.9), lineWidth: 2)
                    .padding(8)
            }
        }
    }
}

private struct RatioIcon: View {
    let ratio: JourneyAspectRatio

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .stroke(lineWidth: 2)
            .frame(width: width, height: height)
    }

    private var width: CGFloat {
        switch ratio {
        case .square: 34
        case .fourThree: 40
        case .threeFour: 30
        case .sixteenNine: 46
        case .nineSixteen: 26
        case .fourFive: 32
        case .free: 38
        }
    }

    private var height: CGFloat {
        switch ratio {
        case .square: 34
        case .fourThree: 30
        case .threeFour: 40
        case .sixteenNine: 26
        case .nineSixteen: 46
        case .fourFive: 40
        case .free: 32
        }
    }
}

struct CaptureAnchorStepView: View {
    @ObservedObject var draft: CreateJourneyDraft

    var body: some View {
        CaptureView(
            title: "Anchor",
            aspectRatio: draft.aspectRatio,
            overlaySettings: draft.overlaySettings,
            isAnchorSetup: true,
            onOverlayChanged: { overlay in
                draft.overlaySettings = overlay
            }
        ) { image, _ in
            draft.anchorImage = image
            draft.step = .overlay
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct CreateOverlayStepView: View {
    @ObservedObject var draft: CreateJourneyDraft
    var onDone: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let image = draft.anchorImage {
                    RatioFrame(ratio: draft.aspectRatio) {
                        PhotoImageView(image: image)
                            .rotationEffect(.degrees(180))
                            .overlay {
                                ZStack {
                                    OverlayGuideView(
                                        settings: draft.overlaySettings,
                                        isEditing: true,
                                        onChanged: { draft.overlaySettings = $0 }
                                    )

                                    ForEach(draft.overlaySettings.secondaryGuides) { guide in
                                        OverlayGuideView(
                                            settings: guide.overlaySettings,
                                            isEditing: false
                                        )
                                    }
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .padding(.horizontal, 24)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Picker("Guide", selection: $draft.overlaySettings.type) {
                        ForEach(OverlayGuideType.allCases) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)

                    DisclosureGroup("Guide Options") {
                        VStack(spacing: 14) {
                            Slider(value: $draft.overlaySettings.opacity, in: 0.15...1) {
                                Text("Brightness")
                            }

                            Slider(value: $draft.overlaySettings.size.width, in: 0.2...0.95) {
                                Text("Width")
                            }

                            Slider(value: $draft.overlaySettings.size.height, in: 0.2...0.95) {
                                Text("Height")
                            }

                            Slider(value: $draft.overlaySettings.rotation, in: -45...45) {
                                Text("Turn")
                            }
                        }
                        .padding(.top, 8)
                    }
                }
                .padding(16)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 24)
            }
            .padding(.vertical, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PrimaryButton(title: "Save Journey", systemImage: "checkmark", action: onDone)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(.regularMaterial)
        }
    }
}
