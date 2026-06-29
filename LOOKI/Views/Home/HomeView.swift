import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: JourneyStore
    @State private var isCreating = false

    var body: some View {
        NavigationStack {
            Group {
                if store.journeys.isEmpty {
                    emptyState
                } else {
                    List {
                        if let latest = store.journeys.first {
                            Section {
                                NavigationLink {
                                    if latest.kind == .photo {
                                        CaptureFlowView(journeyID: latest.id, mode: .continueJourney)
                                    } else {
                                        JourneyTimelineView(journeyID: latest.id)
                                    }
                                } label: {
                                    ContinueJourneyRow(journey: latest)
                                }
                            }
                        }

                        ForEach(journeySections) { section in
                            Section(section.title) {
                                ForEach(section.journeys) { journey in
                                    NavigationLink {
                                        JourneyTimelineView(journeyID: journey.id)
                                    } label: {
                                        JourneyRow(journey: journey)
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("LOOKI")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isCreating = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Create Journey")
                }
            }
            .fullScreenCover(isPresented: $isCreating) {
                CreateJourneyFlowView()
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()
            Text("No Journeys yet")
                .font(.title.bold())
            Text("Start with one anchor photo. LOOKI will help you line up the next one later.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            PrimaryButton(title: "Create Journey", systemImage: "plus", action: { isCreating = true })
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var journeySections: [JourneySection] {
        let photoSections = JourneyTemplate.allCases.compactMap { template -> JourneySection? in
            let journeys = store.journeys.filter { $0.kind == .photo && $0.template == template }
            guard !journeys.isEmpty else { return nil }
            return JourneySection(id: "photo-\(template.id)", title: template.title, journeys: journeys)
        }

        let videoJourneys = store.journeys.filter { $0.kind == .video }
        let voiceJourneys = store.journeys.filter { $0.kind == .voice }

        return photoSections
            + [JourneySection(id: "video", title: "Video", journeys: videoJourneys)].filter { !$0.journeys.isEmpty }
            + [JourneySection(id: "voice", title: "Voice", journeys: voiceJourneys)].filter { !$0.journeys.isEmpty }
    }
}

private struct JourneySection: Identifiable {
    let id: String
    let title: String
    let journeys: [Journey]
}

private struct ContinueJourneyRow: View {
    let journey: Journey

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: journey.template.symbolName)
                .frame(width: 42, height: 42)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 4) {
                Text("Continue \(journey.name)")
                    .font(.headline)
                Text(journey.countLabel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }
}

private struct JourneyRow: View {
    let journey: Journey

    var body: some View {
        HStack {
            Image(systemName: journey.kind == .photo ? journey.template.symbolName : journey.kind.symbolName)
                .foregroundStyle(.secondary)
                .frame(width: 28)
            VStack(alignment: .leading) {
                Text(journey.name)
                Text(journey.rowSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private extension Journey {
    var countLabel: String {
        switch kind {
        case .photo:
            "\(captures.count) photos"
        case .video:
            "\(captures.count) videos"
        case .voice:
            "\(captures.count) voice notes"
        }
    }

    var rowSubtitle: String {
        switch kind {
        case .photo:
            "\(aspectRatio.rawValue) · \(captures.count) photos"
        case .video:
            "Video · local"
        case .voice:
            "Voice · local"
        }
    }
}
