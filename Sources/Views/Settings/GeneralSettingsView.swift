import SwiftUI

/// Version information and update controls.
struct GeneralSettingsView: View {
    @Bindable var updateController: UpdateController

    var body: some View {
        Form {
            Section("Updates") {
                LabeledContent("Version") {
                    Text("\(UpdateController.currentVersion) (\(UpdateController.currentBuild))")
                        .font(CueFont.mono(12))
                        .monospacedDigit()
                        .foregroundStyle(CueColors.textMuted)
                }

                Toggle(
                    "Check for updates automatically",
                    isOn: $updateController.automaticallyChecksForUpdates
                )

                HStack {
                    Button("Check for Updates…") {
                        updateController.checkForUpdates()
                    }
                    .disabled(!updateController.canCheckForUpdates)

                    Spacer()
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}
