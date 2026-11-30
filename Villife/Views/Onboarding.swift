import SwiftUI

enum AccentChoice {
    static let colors: [Color?] = [nil, Color.blue, Color.purple, Color.pink, Color.green, Color.orange]

    static func color(_ index: Int) -> Color? {
        colors.indices.contains(index) ? colors[index] : nil
    }
}

struct OnboardingView: View {
    @AppStorage("appLanguage") private var language = ""
    @AppStorage("appearanceMode") private var mode = 2
    @AppStorage("accentIndex") private var accentIndex = 0
    @AppStorage("onboardingDone") private var done = false
    @State private var page = 0
    @State private var selected = Locale.preferredLanguages.first?.hasPrefix("ru") == true ? "ru" : "en"

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch page {
            case 0:
                languagePage
            case 1:
                themePage
            default:
                AuthFlowView(onDone: { done = true })
            }
        }
        .environment(\.locale, Locale(identifier: selected))
        .preferredColorScheme(.dark)
        .animation(.smooth(duration: 0.25), value: page)
    }

    private func header(_ title: LocalizedStringKey, _ subtitle: LocalizedStringKey) -> some View {
        VStack(spacing: 14) {
            VIcon("vl-flower-fill", size: 72).foregroundStyle(.white)
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? Color.accentColor : Color.white.opacity(0.25))
                        .frame(width: index == page ? 36 : 9, height: 9)
                }
            }
            Text(title)
                .font(.custom("Montserrat-ExtraBold", size: 30))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .padding(.top, 14)
            Text(subtitle)
                .font(.headline)
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
    }

    private func nextButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(.black)
                .padding(.horizontal, 44)
                .frame(height: 52)
                .background(Capsule().fill(Color.white))
        }
        .buttonStyle(.plain)
    }

    private var languagePage: some View {
        VStack(spacing: 28) {
            Spacer()
            header("Welcome to Villife!", "Choose the interface language")
            HStack(spacing: 12) {
                languageCard("Русский", "RU", "ru")
                languageCard("English", "EN", "en")
            }
            .padding(.horizontal, 24)
            nextButton("Next") {
                language = selected
                page = 1
            }
            Spacer()
        }
    }

    private func languageCard(_ title: String, _ code: String, _ value: String) -> some View {
        Button {
            selected = value
        } label: {
            VStack(spacing: 18) {
                Text(title).font(.title3.weight(.bold))
                Text(code).font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.5))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 120)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                if selected == value {
                    RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.85), lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var themePage: some View {
        ScrollView {
            VStack(spacing: 22) {
                header("Choose a theme", "You can change this in settings")
                    .padding(.top, 30)
                VStack(spacing: 12) {
                    themeCard(0, "System")
                    themeCard(1, "Light")
                    themeCard(2, "Dark")
                }
                .padding(.horizontal, 24)
                Text("Accent color")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.white.opacity(0.5))
                    .textCase(.uppercase)
                HStack(spacing: 16) {
                    ForEach(AccentChoice.colors.indices, id: \.self) { index in
                        accentDot(index)
                    }
                }
                HStack(spacing: 12) {
                    Button {
                        page = 0
                    } label: {
                        Text("Back")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 36)
                            .frame(height: 52)
                            .background(Capsule().strokeBorder(Color.white.opacity(0.3), lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    nextButton("Next") { page = 2 }
                }
                .padding(.bottom, 30)
            }
        }
    }

    private func themeCard(_ value: Int, _ title: LocalizedStringKey) -> some View {
        Button {
            mode = value
        } label: {
            VStack(spacing: 10) {
                HStack(spacing: 0) {
                    if value != 2 { Rectangle().fill(Color(white: 0.95)) }
                    if value != 1 { Rectangle().fill(Color(white: 0.1)) }
                }
                .frame(height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(title).font(.headline.weight(.bold)).foregroundStyle(.white)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                if mode == value {
                    RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.85), lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func accentDot(_ index: Int) -> some View {
        Button {
            accentIndex = index
        } label: {
            Circle()
                .fill(AccentChoice.colors[index] ?? Color.white)
                .frame(width: 38, height: 38)
                .overlay {
                    if accentIndex == index {
                        Circle().strokeBorder(.white, lineWidth: 3).padding(-6)
                    }
                }
                .padding(6)
        }
        .buttonStyle(.plain)
    }
}
