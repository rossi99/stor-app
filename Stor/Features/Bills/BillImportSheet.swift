import SwiftUI
import UniformTypeIdentifiers

/// Brings bills in from a spreadsheet, showing what would change before anything is saved.
struct BillImportSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.money) private var money
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: BillSheet?
    @State private var problem: String?
    @State private var choosesFile = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    if let sheet { review(sheet) } else { intro }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Spacing.screen)
            }
            .background(Color.storBackground)
            .navigationTitle("Bring in your bills")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                if let sheet {
                    PrimaryButton(title: saveTitle(sheet), isEnabled: true) {
                        if !sheet.drafts.isEmpty {
                            if appState.saveBills(sheet.drafts) { dismiss() }
                        } else if sheet.unchanged > 0 {
                            dismiss()
                        } else {
                            self.sheet = nil
                        }
                    }
                    .accessibilityIdentifier("import.save")
                    .padding(Spacing.screen)
                    .background(Color.storBackground)
                }
            }
            .fileImporter(isPresented: $choosesFile, allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText]) { result in
                guard case .success(let url) = result else { return }
                let isScoped = url.startAccessingSecurityScopedResource()
                defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
                var encoding = String.Encoding.utf8
                guard let text = (try? String(contentsOf: url, encoding: .utf8))
                        ?? (try? String(contentsOf: url, usedEncoding: &encoding))
                        ?? (try? String(contentsOf: url, encoding: .windowsCP1252)) else {
                    problem = "That file couldn’t be opened."
                    return
                }
                read(text)
            }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            Text("Copy the cells from your spreadsheet and paste them here, or choose a CSV file saved from it.").onboardingBody()
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("What it needs").storText(17, weight: .semibold)
                Text("A heading row with **Bill** and **Amount**. It also reads **Group**, **Frequency**, **Category**, **Months** and **Paid from** if you have them.")
                    .onboardingBody()
            }
            .padding(Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .storCard()
            if let problem {
                Text(problem).storText(15, weight: .medium).foregroundStyle(Color.storNegative)
            }
            AdaptiveStack(spacing: Spacing.md) {
                PasteButton(payloadType: String.self) { texts in
                    let text = texts.first ?? ""
                    Task { @MainActor in read(text) }
                }
                .buttonBorderShape(.capsule)
                .tint(Color.storAccent)
                Button("Choose a file") { choosesFile = true }
                    .storText(16, weight: .semibold)
                    .foregroundStyle(Color.storAccent)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("import.file")
            }
            Text("Your sheet is read on this phone. Only the bills you add are sent to Stór.")
                .storText(14).foregroundStyle(Color.storSecondaryLabel)
        }
    }

    private func read(_ text: String) {
        sheet = BillSheet(text: text, existing: appState.plan.bills, yourName: appState.you.name)
        problem = sheet == nil ? "There’s no heading row with Bill and Amount in that. Include the headings when you copy." : nil
    }

    private func saveTitle(_ sheet: BillSheet) -> String {
        let new = sheet.added.count, changed = sheet.changed.count
        if sheet.drafts.isEmpty { return sheet.unchanged > 0 ? "Done" : "Try another sheet" }
        if new == 0 { return "Update \(changed) bill\(changed == 1 ? "" : "s")" }
        return "Add \(new) bill\(new == 1 ? "" : "s")" + (changed > 0 ? ", update \(changed)" : "")
    }

    @ViewBuilder private func review(_ sheet: BillSheet) -> some View {
        if sheet.drafts.isEmpty {
            Text(sheet.unchanged > 0 ? "Everything Stór could read is already in your plan." : "There are no bills to add from that.")
                .onboardingBody()
        }
        section("New", sheet.added.compactMap { $0.bill() }.map { ($0.name, detail($0), money($0.amount, decimals: 2)) })
        section("Changed", sheet.changed.compactMap { change in
            change.draft.bill().map { ($0.name, "Was \(money(change.was.amount, decimals: 2)) \(change.was.cadence.lowercased())",
                                       "\(money($0.amount, decimals: 2)) \($0.cadence.lowercased())") }
        })
        section("Left out", sheet.skipped.map { ($0.name, $0.reason, "") })
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if sheet.unchanged > 0 && !sheet.drafts.isEmpty {
                Text("\(sheet.unchanged) already in your plan and unchanged.")
            }
            if !sheet.hasCategories && !sheet.added.isEmpty {
                Text("Your sheet has no categories, so new bills count as essential unless they’re savings. You can change any of them later.")
            }
        }
        .storText(14).foregroundStyle(Color.storSecondaryLabel)
    }

    private func detail(_ bill: Bill) -> String {
        var parts = [bill.cadence, bill.isPersonal ? "Your cash account" : bill.group]
        if !bill.isPersonal && bill.kind != .bill { parts.append(bill.kind.title) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private func section(_ title: String, _ rows: [(name: String, detail: String, value: String)]) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                MonoLabel("\(title) · \(rows.count)", color: .storSecondaryLabel)
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                        RowSeparator(isVisible: i > 0)
                        AdaptiveStack(spacing: Spacing.md) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.name).storText(15).foregroundStyle(Color.storInk)
                                Text(row.detail).storText(13).foregroundStyle(Color.storSecondaryLabel)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if !row.value.isEmpty { MonoText(row.value, size: 13.5, color: .storInk) }
                        }
                        .padding(.vertical, Spacing.md)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, Spacing.lg)
                .storCard()
            }
        }
    }
}

#if DEBUG
#Preview { BillImportSheet().environment(AppState.preview) }
#endif
