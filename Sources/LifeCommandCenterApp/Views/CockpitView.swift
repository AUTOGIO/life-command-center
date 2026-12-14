import LifeCommandCenterCore
import SwiftUI

struct CockpitView: View {
    let model: LCCAppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Apple-Native Personal OS Suite")
                            .font(.title2.bold())
                        Text("Direct launchers for your installed ~/Applications/my-apps native instruments.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Open Settings…") {
                        model.showingSettings = true
                    }
                    .buttonStyle(.borderedProminent)
                }

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3),
                    spacing: 14
                ) {
                    ForEach(model.installedApps) { item in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: item.isInstalled ? "app.badge.checkmark" : "app.dashed")
                                    .foregroundStyle(item.isInstalled ? .green : .secondary)
                                Text(item.name)
                                    .font(.headline)
                                    .lineLimit(1)
                            }
                            Text(item.isInstalled ? "Installed in my-apps" : "Not installed")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if item.name == "Daily Pulse", let pulse = model.pulseSummary {
                                Text("\(pulse.attentionCount) attention · \(pulse.localGit) local repos")
                                    .font(.caption2)
                                    .foregroundStyle(pulse.attentionCount > 0 ? .orange : .green)
                            }
                            HStack {
                                Spacer()
                                Button("Open") {
                                    model.openApp(item)
                                }
                                .buttonStyle(.bordered)
                                .disabled(!item.isInstalled)
                            }
                        }
                        .padding(14)
                        .background(.background.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(24)
        }
        .navigationTitle("System Cockpit")
    }
}
