//
//  SettingsScreen.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import SwiftData
import SwiftUI

struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(Dispatcher.self) private var dispatcher
    @Environment(\.modelContext) private var context
    @State private var export: URL?
    @State private var isDeleting = false
    @State private var failure: String?

    var body: some View {
        @Bindable var settings = settings
        Form {
            if dispatcher.isDemo {
                Section {
                    Text("Это пример с вымышленными заказами. Твои данные не тронуты.").foregroundStyle(Theme.textSecondary)
                    Button("Начать пример сначала", systemImage: "arrow.counterclockwise") { model.open(demo: true) }
                    Button("Выйти из примера", systemImage: "xmark") { model.open(demo: false) }
                }
            } else {
                Section("Магазин") {
                    TextField("Название", text: $settings.shopName)
                    NavigationLink {
                        PointPicker(title: "Магазин", start: settings.shop) { settings.shop = $0 }
                    } label: {
                        PointLabel(isSet: settings.shop != nil)
                    }
                    TextField("Телефон для клиентов", text: $settings.shopPhone).keyboardType(.phonePad)
                }
                tracking
            }
            Section {
                Picker("Средняя скорость", selection: $settings.speed) {
                    ForEach(AppSettings.speeds, id: \.self) { Text("\($0) км/ч").tag($0) }
                }
                Picker("Минут на точку", selection: $settings.minutesPerStop) {
                    ForEach(AppSettings.stopMinutes, id: \.self) { Text("\($0)").tag($0) }
                }
                Toggle("Точка на экране блокировки", isOn: $settings.usesLiveActivity)
                    .onChange(of: settings.usesLiveActivity) { dispatcher.updateActivity() }
                Toggle("Показывать меня на карте", isOn: $settings.showsLocation)
            } header: {
                Text("Маршрут")
            } footer: {
                Text("Время считается по длине дорог. Пробки не учитываются.")
            }
            Section("Оформление") {
                Picker("Тема", selection: $settings.theme) {
                    ForEach(AppTheme.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            if !dispatcher.isDemo {
                Section {
                    Picker("Хранить клиентов", selection: $settings.retention) {
                        ForEach(AppSettings.retentionDays, id: \.self) { Text($0 == 0 ? "Всегда" : "\($0) дней").tag($0) }
                    }
                    Button("Выгрузить все данные", systemImage: "square.and.arrow.up") {
                        do { export = try ClientData.exportFile(from: context) } catch { failure = error.localizedDescription }
                    }
                    if let export { ShareLink(item: export) { Label("Отправить файл", systemImage: "doc") } }
                    Button("Удалить все данные", systemImage: "trash", role: .destructive) { isDeleting = true }
                        .listItemTint(Theme.danger)
                } header: {
                    Text("Данные")
                } footer: {
                    Text("Потом у закрытых заказов стираются имя, телефон, ориентир и точка. Суммы остаются.")
                }
                Section {
                    Button("Посмотреть на примере", systemImage: "play.circle") { model.open(demo: true) }
                    Button("Я отслеживаю заказ", systemImage: "mappin.and.ellipse") { settings.role = .client }
                }
            }
            Section("О приложении") {
                ForEach(LegalDocument.allCases) { document in
                    NavigationLink(document.title) { LegalScreen(document: document) }
                }
                Link("Написать разработчику", destination: AppInfo.contact)
                LabeledContent("Версия", value: AppInfo.version)
                Text(AppInfo.signature).foregroundStyle(Theme.textSecondary)
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Настройки")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert($failure)
        .confirmationDialog("Удалить все заказы, партии и дни? Вернуть их будет нельзя.", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Удалить всё", role: .destructive, action: deleteAll)
        }
    }

    @ViewBuilder private var tracking: some View {
        @Bindable var settings = settings
        let publisher = model.publisher
        Section {
            switch model.keys {
            case .failure(let problem):
                Label(problem.text, systemImage: "key.fill").font(Typography.caption).foregroundStyle(Theme.textSecondary)
            case .success:
                Toggle("Показывать клиентам машину", isOn: $settings.sharesLocation)
                Picker("Хранить на сервере", selection: $settings.trackingDays) {
                    ForEach(AppSettings.trackingDaysChoice, id: \.self) { Text(Format.plural($0, "день", "дня", "дней")).tag($0) }
                }
                if publisher.isLocationDenied, settings.sharesLocation {
                    Label("Геопозиция запрещена в настройках iPhone. Клиенты видят статус и время, но не машину.", systemImage: "location.slash")
                        .font(Typography.caption)
                        .foregroundStyle(Theme.danger)
                }
                if publisher.waitingCount > 0 {
                    LabeledContent("Ждут отправки", value: "\(publisher.waitingCount)")
                    if let problem = publisher.problem {
                        Text(problem.sellerText).font(Typography.caption).foregroundStyle(Theme.danger)
                    }
                }
            }
        } header: {
            Text("Отслеживание для клиентов")
        } footer: {
            if case .success = model.keys {
                Text("Машину видят только клиенты с заказом в пути и только пока идёт маршрут. После доставки точка стирается сразу, заказ через выбранный срок.")
            }
        }
    }

    private func deleteAll() {
        do {
            try ClientData.deleteEverything(in: context)
            model.eraseAll()
        } catch {
            failure = error.localizedDescription
        }
    }
}

enum LegalDocument: String, CaseIterable, Identifiable {
    case privacy, terms, licenses

    var id: Self { self }

    var title: String {
        switch self {
        case .privacy: "Конфиденциальность"
        case .terms: "Соглашение"
        case .licenses: "Лицензии"
        }
    }

    var text: String {
        guard let url = Bundle.main.url(forResource: rawValue, withExtension: "md") else { return "" }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }
}

struct LegalScreen: View {
    let document: LegalDocument

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.spacingM) {
                ForEach(Array(document.text.components(separatedBy: "\n\n").enumerated()), id: \.offset) { _, block in
                    paragraph(block.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
            .padding(Metrics.spacingL)
            .readableWidth()
        }
        .screenBackground()
        .navigationTitle(document.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func paragraph(_ block: String) -> some View {
        if block.hasPrefix("## ") {
            Text(block.dropFirst(3)).font(Typography.headline).foregroundStyle(Theme.textPrimary).accessibilityAddTraits(.isHeader)
        } else if !block.isEmpty, !block.hasPrefix("# ") {
            let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            Text((try? AttributedString(markdown: block, options: options)) ?? AttributedString(block))
                .font(Typography.body)
                .foregroundStyle(Theme.textPrimary)
                .textSelection(.enabled)
        }
    }
}
