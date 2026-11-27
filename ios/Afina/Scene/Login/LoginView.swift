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
                Text("login.subtitle")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                TextField("login.login", text: Binding(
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

                SecureField("login.password", text: Binding(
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
                    Text(store.state.isBusy ? L10n.t("login.submitting") : L10n.t("login.submit"))
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("login.submit")
            .disabled(!store.state.canSubmit)

            if let onCancel {
                Button("login.cancel", action: onCancel)
                    .accessibilityIdentifier("login.cancel")
            }

            Spacer()
        }
        .padding(24)
        // `children: .contain` keeps the container element addressable as
        // `login.screen` while the fields and the button keep their own
        // identifiers; without it the identifier is copied onto every child.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("login.screen")
    }
}
