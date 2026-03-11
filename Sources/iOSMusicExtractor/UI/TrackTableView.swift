import SwiftUI

struct TrackTableView: View {
    @ObservedObject var viewModel: AppViewModel

    private var tableSelectionBinding: Binding<Set<TrackMetadata.ID>> {
        Binding(
            get: { viewModel.selectedTrackIDs },
            set: { viewModel.setTableSelection($0) }
        )
    }

    var body: some View {
        Table(viewModel.filteredTracks, selection: tableSelectionBinding, sortOrder: $viewModel.sortOrder) {
            TableColumn("Sel") { track in
                Toggle("", isOn: Binding(
                    get: { viewModel.selectedTrackIDs.contains(track.id) },
                    set: { newValue in viewModel.setSelection(for: track, isSelected: newValue) }
                ))
                .labelsHidden()
            }
            .width(36)

            TableColumn("Artist", value: \.artist)
                .width(min: 120, ideal: 180)
            TableColumn("Album", value: \.album)
                .width(min: 120, ideal: 180)
            TableColumn("Track Title", value: \.title)
                .width(min: 160, ideal: 240)

            TableColumn("Track #") { track in
                Text(track.trackNumber.map(String.init) ?? "-")
            }
            .width(70)

            TableColumn("Disc #") { track in
                Text(track.discNumber.map(String.init) ?? "-")
            }
            .width(70)

            TableColumn("Genre") { track in
                Text(track.genre ?? "-")
            }
            .width(min: 90, ideal: 120)

            TableColumn("Duration") { track in
                Text(track.durationDisplay)
                    .monospacedDigit()
            }
            .width(80)

            TableColumn("Format") { track in
                Text(track.fileExtension.uppercased())
            }
            .width(70)

            TableColumn("Bitrate") { track in
                Text(track.bitrateDisplay)
            }
            .width(90)
        }
        .tableStyle(.inset)
    }
}
