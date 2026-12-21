import SwiftUI

enum LabMode: String, CaseIterable, Identifiable {
    case qubit = "Qubit Lab"
    case toric = "Toric Code"
    case css = "CSS Codes"

    var id: String { rawValue }
}

final class AppModel: ObservableObject {
    @Published var mode: LabMode = .toric
}

struct ContentView: View {
    @StateObject private var appModel = AppModel()
    @StateObject private var qubitModel = QubitViewModel()
    @StateObject private var toricModel = ToricViewModel()
    @StateObject private var cssModel = CSSViewModel()

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Group {
                switch appModel.mode {
                case .qubit:
                    QubitLabView(model: qubitModel)
                case .toric:
                    ToricCodeView(model: toricModel)
                case .css:
                    CSSLabView(model: cssModel)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 1180, minHeight: 760)
        .preferredColorScheme(.dark)
        .background(Color(red: 0.035, green: 0.045, blue: 0.07))
    }

    private var topBar: some View {
        HStack {
            Text("QUBIT3D")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .tracking(2)
                .foregroundStyle(Color.white.opacity(0.6))

            Spacer()

            Picker("Lab", selection: $appModel.mode) {
                ForEach(LabMode.allCases) { lab in
                    Text(lab.rawValue).tag(lab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 320)
        }
        .padding(.horizontal, 20)
        .frame(height: 44)
        .background(Color(red: 0.05, green: 0.06, blue: 0.09))
        .overlay(alignment: .bottom) {
            Divider().overlay(Color.white.opacity(0.08))
        }
    }
}
