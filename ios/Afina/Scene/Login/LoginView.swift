//
//  LoginView.swift
//  Afina
//

import SwiftUI

struct LoginView: View {
    @ObservedObject var store: LoginViewStore
    /// set when the screen is shown over the tab bar after the session expired
    var onCancel: (() -> Void)?

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 8) {
                Image(systemName: "banknote.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                Text("Afina")
                    .font(.largeTitle.bold())
                Text("Sign in to the API service.\nAfterwards the app works offline.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                TextField("Login", text: Binding(
                    get: { store.state.login },
                    set: { store.send(.loginChanged($0)) }
                ))
                .textContentType(.username)
#if os(iOS) || os(xrOS)
                .textInputAutocapitalization(.never)
#endif
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("login.login")

                SecureField("Password", text: Binding(
                    get: { store.state.password },
                    set: { store.send(.passwordChanged($0)) }
                ))
                .textContentType(.password)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("login.password")
            }

            if let error = store.state.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            Button {
                store.send(.submit)
            } label: {
                HStack {
                    if store.state.isBusy {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(store.state.isBusy ? "Signing in…" : "Sign in")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("login.submit")
            .disabled(!store.state.canSubmit)

            if let onCancel {
                Button("Not now", action: onCancel)
                    .accessibilityIdentifier("login.cancel")
            }

            Spacer()
        }
        .padding(24)
        .accessibilityIdentifier("login.screen")
    }
}
