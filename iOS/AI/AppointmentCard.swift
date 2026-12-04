import SwiftUI
import EventKit
import EventKitUI

/// "Next appointment: Mar 14, 3:30 PM" with an Add to Calendar button.
/// Opens Apple's own new-event screen, filled in, so you check it and tap Add.
/// Goes to your default calendar app's calendar. LOKI never reads your calendar.
struct AppointmentCard: View {
    let date: Date
    let hasTime: Bool
    let dogName: String
    let clinic: String
    @State private var adding = false
    @State private var added = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Next appointment", systemImage: "calendar.badge.clock")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(hasTime ? date.formatted(date: .complete, time: .shortened) : date.formatted(date: .complete, time: .omitted))
                .font(.headline)
            Button { adding = true } label: {
                Label(added ? "Added to Calendar" : "Add to Calendar", systemImage: added ? "checkmark.circle.fill" : "calendar.badge.plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(TintedButtonStyle(tint: added ? .lokiMint : .lokiSky))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 16)
        .sheet(isPresented: $adding) {
            EventEditor(title: "\(dogName.isEmpty ? "Dog" : dogName) vet appointment",
                        start: date, allDay: !hasTime, location: clinic) { saved in
                added = added || saved
                adding = false
            }
            .ignoresSafeArea()
        }
    }
}

/// Apple's add-event screen. Works without asking for calendar access.
private struct EventEditor: UIViewControllerRepresentable {
    let title: String
    let start: Date
    let allDay: Bool
    let location: String
    var done: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = title
        event.startDate = start
        event.endDate = allDay ? start : start.addingTimeInterval(3600)
        event.isAllDay = allDay
        if !location.isEmpty { event.location = location }
        event.notes = "Added from LOKI Walks."
        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = event
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let done: (Bool) -> Void
        init(done: @escaping (Bool) -> Void) { self.done = done }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            done(action == .saved)
        }
    }
}
