import SwiftUI

/// Preserve existing levels and best scores without a second reward economy.
struct NativeRewardsHost: View {
    @ObservedObject var records: NativeFamilyState
    var arcadeLevels: NativeArcadeLevelsAccess? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SonaNavigation {
            ScrollView {
                if let arcadeLevels, arcadeLevels.isCurrent() {
                    NativeArcadeLevelsRoadSection(access: arcadeLevels)
                } else {
                    Text("Game levels are unavailable right now.").padding()
                }
            }
            .background(SonaPalette.paper.ignoresSafeArea())
            .foregroundStyle(SonaPalette.ink)
            .navigationTitle("Game levels")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
