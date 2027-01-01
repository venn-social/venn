import PhotosUI
import SwiftUI

/// "This picture is wrong" — and, if you have a better one, here it is.
///
/// What it asks depends on what is there. With no picture there is nothing to
/// diagnose, so it goes straight to the upload; with one, it asks what is
/// wrong first, and the upload is optional — "that's the wrong cover" is
/// worth hearing from somebody who has no better picture to hand.
///
/// Mirrors web/components/CoverReport.tsx (rule 17).
struct CoverReportSheet: View {
    @State var viewModel: CoverReportViewModel
    let onClose: () -> Void

    @State private var pickedItem: PhotosPickerItem?
    @State private var preview: UIImage?

    var body: some View {
        NavigationStack {
            Screen {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                        if case let .sent(message) = viewModel.phase {
                            Text(message)
                                .font(Theme.Font.body)
                                .foregroundStyle(Theme.Color.textPrimary)
                        } else {
                            form
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.Spacing.lg)
                }
            }
            .navigationTitle(CoverReport.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onClose)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            Task { await load(item) }
        }
    }

    @ViewBuilder private var form: some View {
        if viewModel.hasCover {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                ForEach(CoverReport.reasonsForExistingCover) { option in
                    reasonRow(option)
                }
            }
        }

        picker

        Text(viewModel.note)
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.Color.textSecondary)

        if let failure = viewModel.failure {
            Text(failure)
                .font(Theme.Font.caption)
                .foregroundStyle(.red)
        }

        PrimaryButton(
            title: viewModel.phase == .sending ? "Sending…" : "Send",
            isEnabled: viewModel.canSend
        ) {
            Task { await viewModel.send() }
        }
    }

    private func reasonRow(_ option: CoverReport.Reason) -> some View {
        let isChosen = viewModel.reason == option
        return Button {
            viewModel.reason = option
        } label: {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: isChosen ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isChosen ? Theme.Color.accent : Theme.Color.textSecondary)
                Text(option.label)
                    .font(Theme.Font.body)
                    .foregroundStyle(Theme.Color.textPrimary)
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("cover_reason_\(option.rawValue)")
    }

    private var picker: some View {
        // Snapshot before the label closure — it is nonisolated under strict
        // concurrency and cannot read @State directly.
        let chosen = preview
        return PhotosPicker(selection: $pickedItem, matching: .images) {
            HStack(spacing: Theme.Spacing.md) {
                if let chosen {
                    Image(uiImage: chosen)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 60, height: 90)
                        .clipShape(.rect(cornerRadius: Theme.Radius.sm))
                } else {
                    RoundedRectangle(cornerRadius: Theme.Radius.sm)
                        .fill(Theme.Color.surfaceStrong)
                        .frame(width: 60, height: 90)
                        .overlay {
                            Image(systemName: "photo")
                                .foregroundStyle(Theme.Color.accent)
                        }
                }
                Text(chosen == nil ? "Choose a picture" : "Choose a different one")
                    .font(Theme.Font.body)
                    .foregroundStyle(Theme.Color.accent)
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .accessibilityIdentifier("cover_report_picker")
    }

    private func load(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data),
              // Reuses the avatar path's downscale-and-encode, at a size a
              // cover is actually rendered at. A photo straight off the
              // camera is ~12MP and would be refused by the size check in
              // the service before it ever reached the bucket.
              let jpeg = AvatarImage.jpegData(from: image, maxDimension: 1200)
        else { return }
        preview = UIImage(data: jpeg)
        viewModel.replacement = jpeg
    }
}

#Preview("No picture") {
    CoverReportSheet(
        viewModel: CoverReportViewModel(
            mediaID: UUID(),
            hasCover: false,
            userID: UUID(),
            service: PreviewCoverReportService()
        )
    ) {}
}

#Preview("Has a picture") {
    CoverReportSheet(
        viewModel: CoverReportViewModel(
            mediaID: UUID(),
            hasCover: true,
            userID: UUID(),
            service: PreviewCoverReportService()
        )
    ) {}
        .preferredColorScheme(.dark)
}

private struct PreviewCoverReportService: CoverReportServicing {
    func uploadReplacement(userID _: UUID, mediaID _: UUID, jpegData _: Data) async throws -> String {
        "preview/cover.jpg"
    }

    func report(mediaID _: UUID, reason _: CoverReport.Reason, replacementPath _: String?) async throws -> Bool {
        true
    }
}
