import SwiftUI

/// The search for one end of a journey, for Casa or for Lavoro. The home has its own field, and the same list.
struct SearchScreen: View {
    let goal: SearchGoal
    @Bindable var model: SearchModel

    @Environment(Router.self) private var router
    @State private var isActive = true

    var body: some View {
        SearchList(goal: goal, model: model)
            .navigationTitle(title)
            .toolbar {
                SearchField(
                    text: $model.text, prompt: prompt, isActive: $isActive, number: router.searchNumber,
                    opensKeyboard: model.text.isEmpty)
            }
    }

    private var title: LocalizedStringKey {
        switch goal {
        case .newOrigin: "Partenza"
        case .destination, .newDestination: "Arrivo"
        case .home: "Casa"
        case .work: "Lavoro"
        }
    }

    private var prompt: LocalizedStringResource {
        switch goal {
        case .newOrigin: "Da dove parti?"
        case .destination, .newDestination: "Dove vuoi andare?"
        case .home: "Dove abiti?"
        case .work: "Dove lavori?"
        }
    }
}
