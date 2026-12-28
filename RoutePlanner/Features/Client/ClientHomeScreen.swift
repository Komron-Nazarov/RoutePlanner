//
//  ClientHomeScreen.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import RasonCore
import SwiftUI

/// The first screen of a client: a code from the message of the shop.
struct ClientHomeScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @State private var text = ""
    @State private var isWrong = false
    @State private var document: LegalDocument?
    @FocusState private var isTyping: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.spacingL) {
                    Text("Где мой заказ?").font(.largeTitle.bold()).foregroundStyle(Theme.textPrimary)
                    entry
                    if let code = settings.lastCode.flatMap({ TrackingCode($0) }) { recent(code) }
                    if case .failure(let problem) = model.keys { noKeys(problem) }
                }
                .padding(Metrics.spacingL)
                .readableWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Ещё", systemImage: "ellipsis.circle") {
                        Button("Я продавец", systemImage: "shippingbox") { settings.role = .seller }
                        Button("Посмотреть на примере", systemImage: "play.circle") { model.open(demo: true) }
                        ForEach(LegalDocument.allCases) { item in Button(item.title) { document = item } }
                    }
                }
            }
            .sheet(item: $document) { document in
                NavigationStack { LegalScreen(document: document).toolbar { CloseButton() } }
            }
        }
    }

    private var entry: some View {
        VStack(alignment: .leading, spacing: Metrics.spacingM) {
            Text("Вставьте код или всё сообщение от магазина").font(Typography.body).foregroundStyle(Theme.textPrimary)
            TextField("AB23 CD45 EF67", text: $text, axis: .vertical)
                .font(Typography.bodyStrong.monospaced())
                .lineLimit(1...4)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .focused($isTyping)
                .padding(Metrics.spacingL)
                .background(Theme.surfaceSecondary, in: .rect(cornerRadius: Metrics.radiusM))
                .accessibilityLabel("Код заказа")
                .onChange(of: text) {
                    isWrong = false
                    // The return key of a field with several lines.
                    if text.hasSuffix("\n") {
                        text.removeLast()
                        open()
                    }
                }
            if isWrong {
                Label("В коде 12 букв и цифр, без 0, O, 1, I и L. Проверьте сообщение.", systemImage: "exclamationmark.circle.fill")
                    .font(Typography.caption)
                    .foregroundStyle(Theme.danger)
            }
            Button("Найти заказ", action: open)
                .buttonStyle(.filled(.delivery))
                .disabled(text.isEmpty)
            PasteButton(payloadType: String.self) { texts in
                Task { @MainActor in
                    text = texts.first ?? text
                    open()
                }
            }
            .buttonBorderShape(.capsule)
        }
        .card()
    }

    private func recent(_ code: TrackingCode) -> some View {
        Button { model.openedCode = code } label: {
            HStack(spacing: Metrics.spacingM) {
                SquareIcon(symbol: "clock", size: Metrics.bigBadge)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Последний заказ").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    Text(code.grouped).font(Typography.caption.monospaced()).foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Theme.textSecondary).accessibilityHidden(true)
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    private func noKeys(_ problem: TrackingKeys.Problem) -> some View {
        VStack(alignment: .leading, spacing: Metrics.spacingM) {
            Label(problem.text, systemImage: "key.fill")
                .font(Typography.caption)
                .foregroundStyle(Theme.textSecondary)
            Button("Посмотреть на примере") { model.open(demo: true) }.buttonStyle(.filled(.soft))
        }
        .card()
    }

    private func open() {
        guard let code = TrackingCode(anywhereIn: text) else {
            isWrong = !text.isEmpty
            return
        }
        isTyping = false
        text = ""
        model.openedCode = code
    }
}

/// Shows an opened link or code over everything else, so the seller's route stays where it was.
struct OpenedOrder: View {
    let code: TrackingCode
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let server = model.publisher.server ?? model.session?.tracking {
            TrackingScreen(code: code, server: server)
        } else {
            NavigationStack {
                ContentUnavailableView {
                    Label("Отслеживание выключено", systemImage: "key.fill")
                } description: {
                    if case .failure(let problem) = model.keys { Text(problem.text) }
                } actions: {
                    Button("Посмотреть на примере") {
                        dismiss()
                        model.open(demo: true)
                    }
                    .buttonStyle(.bordered)
                }
                .screenBackground()
                .toolbar { CloseButton() }
            }
        }
    }
}

/// The demo on one phone: the seller's day goes on while the client looks.
struct ClientEyes: View {
    let order: ShopOrder
    let code: TrackingCode
    @Environment(AppModel.self) private var model

    var body: some View {
        if let session = model.session, let server = session.tracking {
            TrackingScreen(code: code, server: server, isDemo: true)
                .onAppear { session.dispatcher.demoCourier?.play(until: order) }
                .onDisappear { session.dispatcher.demoCourier?.pause() }
        }
    }
}
