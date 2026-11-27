//
//  CoverModifier.swift
//  Afina
//

import SwiftUI

#if os(macOS)
import AppKit
#endif

/// Presents a cover route over the whole screen.
///
/// * iOS / iPadOS / visionOS use the system `.fullScreenCover`.
/// * macOS has no such presentation, so the same content is placed in an overlay
///   that fills the window, dims everything underneath, and can be dismissed by
///   the user (Escape key, backdrop click) as well as programmatically.
struct CoverModifier: ViewModifier {
    @Binding var coverPath: CoverPath

    init(data: Binding<CoverPath>) {
        _coverPath = data
    }

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(CoverFactoryKey.self) { factories in
                self.factories = factories
            }
#if os(iOS) || os(xrOS)
            .fullScreenCover(
                isPresented: Binding(
                    get: { coverPath.cover != nil },
                    set: { if !$0 { close() } }
                ),
                onDismiss: {
                    coverPath.cover?.onDismiss?()
                },
                content: {
                    coverContent
                }
            )
#else
            .overlay {
                if coverPath.cover != nil {
                    WindowCover(content: coverContent, onDismiss: dismiss)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: coverPath.cover != nil)
#endif
    }

    @State private var factories: [String: NavigationViewFactory] = [:]

    @ViewBuilder
    private var coverContent: some View {
        if let cover = coverPath.cover,
           let factory = factories[cover.id] {
            factory.factory(cover.cover)
        } else {
            EmptyView()
        }
    }

    /// Reports the dismissal so the owner can react to it, then clears the route.
    private func dismiss() {
        guard let cover = coverPath.cover else { return }
        close()
        cover.onDismiss?()
    }

    private func close() {
        coverPath.cover = nil
    }
}

#if os(macOS)

// MARK: - AppKit presentation

/// Full window presentation used on platforms without `.fullScreenCover`.
private struct WindowCover<Content: View>: View {
    let content: Content
    let onDismiss: () -> Void

    init(content: Content, onDismiss: @escaping () -> Void) {
        self.content = content
        self.onDismiss = onDismiss
    }

    var body: some View {
        ZStack {
            // dimming layer: also the click target that dismisses the cover
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("common.close")

            // the presented screen keeps the whole window, it must not be click-through
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture {} // swallows clicks that would otherwise dismiss
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EscapeKeyCatcher(onEscape: onDismiss))
        .accessibilityAddTraits(.isModal)
    }
}

/// AppKit keeps Escape in its own responder chain, SwiftUI cannot observe it
/// directly, so a zero sized view installs a local monitor for as long as it is
/// on screen.
private struct EscapeKeyCatcher: NSViewRepresentable {
    let onEscape: () -> Void

    func makeNSView(context: Context) -> NSView {
        context.coordinator.install(onEscape: onEscape)
        return NSView(frame: .zero)
    }

    func updateNSView(_: NSView, context: Context) {
        context.coordinator.install(onEscape: onEscape)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    static func dismantleNSView(_: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }

    final class Coordinator {
        private var monitor: Any?

        func install(onEscape: @escaping () -> Void) {
            remove()
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard event.keyCode == 53 else { return event } // 53 == Escape
                onEscape()
                return nil
            }
        }

        func remove() {
            guard let monitor else { return }
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }

        deinit {
            remove()
        }
    }
}

#endif
