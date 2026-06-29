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
                case .name:
                    CreateJourneyNameView(draft: draft)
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
            .navigationTitle("Create Journey")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
            .alert("Could not save Journey", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func finishCreation() {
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

struct CreateJourneyNameView: View {
    @ObservedObject var draft: CreateJourneyDraft
    @FocusState private var isNameFocused: Bool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Name this Journey")
                        .font(.title2.bold())

                    TextField("Morning coffee", text: $draft.name)
                        .font(.title3)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.next)
                        .focused($isNameFocused)
                        .id("journeyNameField")
                        .onSubmit {
                            if draft.canContinueFromName {
                                isNameFocused = false
                                draft.step = .template
                            }
                        }
                }
                .padding(24)
                .padding(.bottom, 110)
            }
            .scrollDismissesKeyboard(.interactively)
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
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(
                    title: "Choose Template",
                    systemImage: "square.grid.2x2",
                    isDisabled: !draft.canContinueFromName
                ) {
                    isNameFocused = false
                    draft.step = .template
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Color(.systemBackground))
            }
        }
    }
}

struct ChooseTemplateView: View {
    @ObservedObject var draft: CreateJourneyDraft
    private let columns = [
        GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 16)
    ]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(JourneyTemplate.allCases) { template in
                    templateButton(template)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 110)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Choose Ratio", systemImage: "aspectratio") {
                draft.step = .ratio
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color(.systemBackground))
        }
    }

    private func templateButton(_ template: JourneyTemplate) -> some View {
        let isSelected = template == draft.template

        return Button {
            draft.template = template
        } label: {
            VStack(spacing: 12) {
                Image(systemName: template.symbolName)
                    .font(.system(size: 28, weight: .semibold))
                    .frame(height: 34)

                Text(template.rawValue)
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 112)
            .foregroundStyle(isSelected ? .white : .black)
            .background(isSelected ? Color.black : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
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

                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(JourneyAspectRatio.allCases) { ratio in
                        ratioButton(ratio)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 110)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Continue", systemImage: "arrow.right", isDisabled: selectedRatio == nil) {
                guard let selectedRatio else { return }
                draft.aspectRatio = selectedRatio
                draft.step = .anchor
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color(.systemBackground))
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
            .frame(height: 112)
            .foregroundStyle(isSelected ? .white : .black)
            .background(isSelected ? Color.black : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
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
        ) { image in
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
                                OverlayGuideView(
                                    settings: draft.overlaySettings,
                                    isEditing: true,
                                    onChanged: { draft.overlaySettings = $0 }
                                )
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .padding(.horizontal, 24)
                }

                Form {
                    Picker("Guide", selection: $draft.overlaySettings.type) {
                        ForEach(OverlayGuideType.allCases) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }

                    Slider(value: $draft.overlaySettings.opacity, in: 0.15...1) {
                        Text("Opacity")
                    }

                    Slider(value: $draft.overlaySettings.size.width, in: 0.2...0.95) {
                        Text("Width")
                    }

                    Slider(value: $draft.overlaySettings.size.height, in: 0.2...0.95) {
                        Text("Height")
                    }

                    Slider(value: $draft.overlaySettings.rotation, in: -45...45) {
                        Text("Rotation")
                    }
                }
                .frame(minHeight: 320)
            }
            .padding(.bottom, 110)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Save Journey", systemImage: "checkmark", action: onDone)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Color(.systemBackground))
        }
    }
}
