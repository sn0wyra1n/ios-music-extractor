import SwiftUI

struct ExportLogView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        List(viewModel.logEntries) { entry in
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.line)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
            }
            .padding(.vertical, 2)
        }
    }
}
