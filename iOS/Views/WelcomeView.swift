import SwiftUI

struct WelcomeView: View {
    @State private var showingAdd = false
    @State private var showingJoin = false

    var body: some View {
        ZStack {
            GlowBackground()
            VStack(spacing: 18) {
                Spacer()
                Text("LOKI")
                    .font(.system(size: 52, weight: .heavy))
                    .tracking(8)
                Text("Every good app starts with a good dog.")
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text("Track walks, jogs, play and bathroom breaks from your Apple Watch. Everything stays on your devices.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Spacer()
                Button("Add your dog") { showingAdd = true }
                    .buttonStyle(TintedButtonStyle())
                // A partner joining an existing household starts here instead.
                Button("Joining a household or getting a sitter pass? Connect here") { showingJoin = true }
                    .font(.subheadline.weight(.semibold))
                    .padding(.top, 4)
            }
            .padding(24)
        }
        .sheet(isPresented: $showingAdd) {
            NavigationStack { DogEditView(dog: nil) }
        }
        .sheet(isPresented: $showingJoin) {
            NavigationStack { HouseholdView() }
        }
    }
}
