import SwiftUI

/// Account, AI, language and legal settings.
struct SettingsView: View {
    @Environment(AuthService.self) private var auth
    @Environment(AppSettings.self) private var settings
    @Environment(RecordingStore.self) private var store
    @Environment(Localizer.self) private var localizer
    @Environment(TodoStore.self) private var todos
    @Environment(BackupStore.self) private var backup
    @Environment(AppLock.self) private var lock
    @Environment(UsageData.self) private var usage
    @State private var editingName = false
    @State private var name = ""
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var deleteError: String?
    @State private var choosingSource = false

    var body: some View {
        @Bindable var settings = settings
        @Bindable var localizer = localizer
        NavigationStack {
            Form {
                Section(tr("profile")) {
                    if let user = auth.user {
                        LabeledContent(tr("signedInAs"), value: user.email)
                    }
                    Button {
                        name = auth.user?.name ?? ""
                        editingName = true
                    } label: {
                        LabeledContent(tr("yourName"), value: auth.user?.name ?? tr("notSet"))
                    }
                    .foregroundStyle(Brand.ink)
                }

                Section {
                    Toggle(isOn: $settings.autoProcess) {
                        VStack(alignment: .leading) {
                            Text(tr("autoProcess"))
                            Text(tr("autoProcessBody")).font(.footnote).foregroundStyle(Brand.inkMuted)
                        }
                    }
                    Picker(tr("summaryStyle"), selection: $settings.summaryStyle) {
                        ForEach(AppSettings.summaryStyles, id: \.self) { style in
                            Text(tr("style" + style.prefix(1).uppercased() + style.dropFirst())).tag(style)
                        }
                    }
                } header: {
                    Text("AI")
                } footer: {
                    Text(tr("privacyTitle"))
                }

                Section {
                    Toggle(isOn: $settings.autoReminders) {
                        VStack(alignment: .leading) {
                            Text(tr("autoReminders"))
                            Text(tr("autoRemindersDetail")).font(.footnote).foregroundStyle(Brand.inkMuted)
                        }
                    }
                    if settings.autoReminders {
                        Picker(tr("reminderLead"), selection: $settings.reminderLeadMinutes) {
                            Text(tr("leadMinutes", ["minutes": 15])).tag(15)
                            Text(tr("leadMinutes", ["minutes": 30])).tag(30)
                            Text(tr("leadHour")).tag(60)
                        }
                    }
                    Toggle(isOn: $settings.morningSummary) {
                        VStack(alignment: .leading) {
                            Text(tr("morningSummary"))
                            Text(tr("morningSummaryDetail", ["time": morningTime.formatted(date: .omitted, time: .shortened)]))
                                .font(.footnote)
                                .foregroundStyle(Brand.inkMuted)
                        }
                    }
                    if settings.morningSummary {
                        DatePicker(tr("morningSummaryTime"), selection: morningBinding, displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text(tr("sectionReminders"))
                }
                .onChange(of: settings.autoReminders || settings.morningSummary) { _, on in
                    if on { Task { await todos.requestPermission() } }
                }

                if auth.isSignedIn {
                    Section {
                        Button {
                            if backup.status == .failed { Task { await backup.sync(pull: true) } }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: backupIcon)
                                    .foregroundStyle(backup.status == .failed ? Brand.recordDot : Brand.brand)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tr("cloudBackup")).foregroundStyle(Brand.ink)
                                    Text(backupText).font(.footnote).foregroundStyle(Brand.inkMuted)
                                }
                                Spacer()
                                if backup.status == .syncing { ProgressView() }
                            }
                        }
                        .disabled(backup.status != .failed)
                    }
                }

                Section(tr("sectionRecording")) {
                    Button { choosingSource = true } label: {
                        HStack {
                            LabeledContent(tr("recordFrom"), value: RecordSourceSheet.summary(reduceNoise: settings.reduceRoomNoise))
                            Image(systemName: "chevron.forward")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .foregroundStyle(Brand.ink)
                }

                Section(tr("sectionSecurity")) {
                    Toggle(isOn: Binding(get: { settings.appLock }, set: { on in Task { await lock.setEnabled(on) } })) {
                        VStack(alignment: .leading) {
                            Text(tr("appLock"))
                            Text(tr("appLockDetail")).font(.footnote).foregroundStyle(Brand.inkMuted)
                        }
                    }
                    if usage.isSupported {
                        Toggle(isOn: Binding(get: { usage.isSharing }, set: { usage.setSharing($0) })) {
                            VStack(alignment: .leading) {
                                Text(tr("shareUsage"))
                                Text(tr("shareUsageBody")).font(.footnote).foregroundStyle(Brand.inkMuted)
                            }
                        }
                    }
                }

                Section(tr("sectionLanguage")) {
                    Picker(tr("appLanguage"), selection: $localizer.choice) {
                        Text(tr("phoneLanguage")).tag(String?.none)
                        Text("English").tag(String?.some("en"))
                        Text("اردو").tag(String?.some("ur"))
                        Text("العربية").tag(String?.some("ar"))
                    }
                    Picker(selection: $settings.transcriptScript) {
                        ForEach(AppSettings.transcriptScripts, id: \.key) { option in
                            Text(tr(option.key)).tag(option.target)
                        }
                    } label: {
                        VStack(alignment: .leading) {
                            Text(tr("transcriptScript"))
                            Text(tr("transcriptScriptDetail")).font(.footnote).foregroundStyle(Brand.inkMuted)
                        }
                    }
                    Picker(tr("spokenLanguage"), selection: $settings.spokenLanguage) {
                        Text(tr("detectAutomatically")).tag(String?.none)
                        ForEach(AppSettings.spokenLanguages, id: \.code) { lang in
                            Text(lang.name).tag(String?.some(lang.code))
                        }
                    }
                }

                Section(tr("sectionAbout")) {
                    Link(tr("privacyPolicy"), destination: LegalLine.privacy)
                    Link(tr("termsOfUse"), destination: LegalLine.terms)
                    NavigationLink(tr("licenses")) { LicensesView() }
                    LabeledContent(tr("version", ["version": Bundle.main.appVersion]), value: "")
                }

                if auth.isSignedIn {
                    Section {
                        Button(tr("signOut")) { confirmSignOut = true }
                        Button(tr("deleteAccount"), role: .destructive) { confirmDelete = true }
                    } footer: {
                        if let deleteError { Text(deleteError).foregroundStyle(Brand.recordDot) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Brand.homeGradient.ignoresSafeArea())
            .navigationTitle(tr("tabSettings"))
            .sheet(isPresented: $choosingSource) {
                RecordSourceSheet(reduceNoise: settings.reduceRoomNoise) { settings.reduceRoomNoise = $0 }
                    .presentationDetents([.medium, .large])
            }
            .alert(tr("yourName"), isPresented: $editingName) {
                TextField(tr("nameField"), text: $name)
                Button(tr("cancel"), role: .cancel) {}
                Button(tr("save")) { Task { try? await auth.setName(name) } }
            } message: {
                Text(tr("nameHint"))
            }
            .alert(tr("signOutTitle"), isPresented: $confirmSignOut) {
                Button(tr("cancel"), role: .cancel) {}
                Button(tr("signOut")) { auth.signOut() }
            } message: {
                Text(tr("signOutBody"))
            }
            .alert(tr("deleteAccountTitle"), isPresented: $confirmDelete) {
                Button(tr("cancel"), role: .cancel) {}
                Button(tr("deleteAccount"), role: .destructive) { Task { await deleteAccount() } }
            } message: {
                Text(tr("deleteAccountSubtitle"))
            }
        }
    }

    private var backupIcon: String {
        switch backup.status {
        case .failed, .notInPlan, .off: "icloud.slash"
        case .syncing: "icloud.and.arrow.up"
        case .synced: "checkmark.icloud"
        }
    }

    private var backupText: String {
        switch backup.status {
        case .off: tr("backupOff")
        case .syncing: tr("backupSyncing")
        case .synced: tr(backup.level == "text" ? "backupTextOnly" : "backupSynced")
        case .failed: tr("backupFailed")
        case .notInPlan: tr("limitBackup")
        }
    }

    /// The morning summary's time today, for the picker.
    private var morningTime: Date {
        Calendar.current.date(byAdding: .minute, value: settings.morningSummaryMinutes, to: Calendar.current.startOfDay(for: Date()))!
    }

    private var morningBinding: Binding<Date> {
        Binding(
            get: { morningTime },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                settings.morningSummaryMinutes = (c.hour ?? 8) * 60 + (c.minute ?? 0)
            }
        )
    }

    private func deleteAccount() async {
        deleteError = nil
        do {
            let api = ConvoraAPI(token: { await auth.token() })
            try await api.deleteAccount()
            try await auth.deleteAccount()
            store.deleteAll()
            backup.reset()
        } catch {
            deleteError = (error as? APIError)?.message ?? (error as? AuthError)?.message ?? tr("somethingWentWrong")
        }
    }
}

extension Bundle {
    var appVersion: String {
        infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }
}

/// "Record from", as on Android. iPhone only lets an app record its
/// microphone, so phone audio is shown off with the reason; the one real
/// choice is iPhone's voice processing.
struct RecordSourceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var reduceNoise: Bool
    let onSave: (Bool) -> Void

    init(reduceNoise: Bool, onSave: @escaping (Bool) -> Void) {
        _reduceNoise = State(initialValue: reduceNoise)
        self.onSave = onSave
    }

    /// What the Settings row shows for the current choice.
    static func summary(reduceNoise: Bool) -> String {
        reduceNoise ? "\(tr("sourceMic")) · \(tr("reduceRoomNoise"))" : tr("sourceMic")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: .constant(false)) {
                        row("iphone", tr("recordPhoneAudio"), tr("iphonePhoneAudioNote"))
                    }
                    .disabled(true)
                    Toggle(isOn: .constant(true)) {
                        row("mic.fill", tr("recordMicrophone"), tr("recordMicrophoneHint"))
                    }
                    .disabled(true)
                    Toggle(isOn: $reduceNoise) {
                        row("waveform", tr("reduceRoomNoise"), tr("reduceRoomNoiseIphoneHint"))
                    }
                    .tint(Brand.brand)
                }
            }
            .navigationTitle(tr("recordFrom"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("save")) {
                        onSave(reduceNoise)
                        dismiss()
                    }
                }
            }
        }
    }

    private func row(_ icon: String, _ title: String, _ detail: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.footnote).foregroundStyle(Brand.inkMuted)
            }
        } icon: {
            Image(systemName: icon).foregroundStyle(Brand.ink)
        }
    }
}
