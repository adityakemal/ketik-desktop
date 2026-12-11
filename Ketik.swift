import AppKit
import SwiftUI
import ApplicationServices
import Carbon

struct ContentView: View {
    @ObservedObject var model: TypingController

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Ketik").font(.largeTitle.weight(.semibold))
                Spacer()
                Text("Tempel teks. Pilih tujuan. Mulai.").foregroundStyle(.secondary)
            }
            Picker("Tujuan", selection: $model.destination) {
                ForEach(TypingDestination.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).disabled(model.active)

            if !model.trusted && !model.isPractice {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "hand.raised").font(.title2)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Izinkan akses keyboard").fontWeight(.semibold)
                        Text("Aktifkan Ketik di System Settings → Privacy & Security → \(model.permissionSection).")
                            .font(.callout).fixedSize(horizontal: false, vertical: true)
                        HStack {
                            Button("Buka pengaturan") { model.openPermission() }
                            Button("Cek izin") { model.refreshPermission() }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Teks sumber").fontWeight(.medium)
                    Spacer()
                    Text("\(model.characterCount) karakter").foregroundStyle(.secondary).monospacedDigit()
                }
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $model.text).font(.system(size: 15)).autocorrectionDisabled()
                        .padding(6).disabled(model.active).accessibilityLabel("Teks sumber")
                    if model.text.isEmpty {
                        Text(model.isPractice ? "Tempel teks atau gunakan contoh latihan bawaan…" : "Tempel teks panjang di sini…")
                            .foregroundStyle(.secondary).padding(.horizontal, 12).padding(.vertical, 14)
                            .allowsHitTesting(false)
                    }
                }
                .frame(minHeight: model.isPractice ? 90 : 140)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor)))
            }

            if model.isPractice {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Hasil latihan").fontWeight(.medium)
                        Spacer()
                        if model.practiceMatchesSource == true {
                            Label("Cocok dengan sumber", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout)
                        }
                    }
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(model.practiceText.isEmpty ? "Hasil simulasi akan muncul di sini." : model.practiceText)
                                    .foregroundStyle(model.practiceText.isEmpty ? .secondary : .primary)
                                    .font(.system(size: 15)).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Color.clear.frame(height: 1).id("end")
                            }.padding(10)
                        }
                        .onChange(of: model.session.index) { _ in proxy.scrollTo("end", anchor: .bottom) }
                    }
                    .frame(height: 115).background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor)))
                    Text("Maks. 600 karakter. Simulasi lokal tanpa izin keyboard; tidak mengirim teks ke aplikasi lain.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Text(model.adaptiveTempo ? "Rentang tempo" : "Target tempo").frame(width: 100, alignment: .leading)
                    Slider(value: $model.wordsPerMinute, in: 15...150, step: 5)
                        .accessibilityLabel("Tempo dasar dalam kata per menit")
                    Text(model.tempoLabel).monospacedDigit().frame(width: 115, alignment: .trailing)
                }
                HStack {
                    Toggle("Tempo adaptif", isOn: $model.adaptiveTempo)
                    Spacer()
                    Text(model.adaptiveTempo ? "Target berubah perlahan per frasa." : "Target rata-rata tetap, jeda tetap bervariasi.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Text("Typo per sesi").frame(width: 100, alignment: .leading)
                    Picker("Typo per sesi", selection: $model.typoAmount) {
                        ForEach(TypoAmount.allCases, id: \.self) { amount in Text(amount.rawValue).tag(amount) }
                    }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 290)
                    Spacer()
                }
                Text(model.active || model.session.phase == .finished ? "\(model.plannedTypos) typo sesi ini; setiap kesalahan langsung dihapus dan dikoreksi."
                     : "Kata dipilih acak; huruf tetangga atau dua huruf tertukar, lalu dikoreksi.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Toggle("Jeda alami · 2–5 detik setelah beberapa kata atau paragraf", isOn: $model.naturalPauses)
                Text("Target tempo tidak termasuk waktu koreksi dan jeda baca.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Kirim Enter untuk baris baru", isOn: $model.sendReturn)
                Text(model.sendReturn ? "Enter bisa mengirim pesan atau formulir. Gunakan hanya pada input banyak baris."
                     : "Baris baru menjadi spasi. Tab selalu menjadi empat spasi.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if !model.isPractice {
                    Text("Jaga fokus dan jangan mengedit teks saat berjalan; koreksi memakai Backspace. Ketik hanya memantau perpindahan aplikasi.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.disabled(model.active)

            Divider()
            HStack(spacing: 26) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Saat ini · 10 detik aktif").font(.caption).foregroundStyle(.secondary)
                    Text(model.liveWPM.map { "\(Int($0.rounded())) WPM" } ?? "— WPM")
                        .font(.title3.weight(.medium)).monospacedDigit()
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.session.phase != .idle || model.isPreparing ? "Sisa perkiraan" : "Perkiraan durasi").font(.caption).foregroundStyle(.secondary)
                    Text(model.session.phase != .idle || model.isPreparing ? TypingController.durationLabel(model.remainingSeconds) : model.initialEstimate)
                        .font(.title3.weight(.medium)).monospacedDigit()
                }
                Spacer()
                if !model.session.characters.isEmpty {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("\(model.session.index) / \(model.session.characters.count)").monospacedDigit()
                        Text(model.isPractice ? "karakter latihan" : "karakter dikirim").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if !model.session.characters.isEmpty {
                ProgressView(value: Double(model.session.index), total: Double(model.session.characters.count))
                    .accessibilityLabel("Progres ketikan")
            }
            Text(model.status).font(.callout).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.updatesFrequently)
            if let error = model.shortcutError {
                Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("⌘⌥Return  Mulai dari input tujuan").font(.callout)
                    Text("⌘⌥P  Jeda / lanjut     ⌘⌥.  Stop").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 10)
                if model.active {
                    Button(model.isPreparing ? "Batalkan" : "Stop") { model.stop() }
                    if !model.isPreparing {
                        Button(model.session.phase == .paused ? "Lanjut" : "Jeda") { model.togglePause() }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    Button(model.isPractice ? "Mulai latihan" : "Mulai · 5 detik") { model.start() }
                        .buttonStyle(.borderedProminent).disabled(!model.canStart)
                }
            }
        }
        .padding(24).frame(minWidth: 680, minHeight: model.isPractice ? 850 : 750)
        .onAppear { model.setup() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.refreshPermission() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: TypingController?
    func applicationDidFinishLaunching(_ notification: Notification) { NSApp.activate(ignoringOtherApps: true) }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { model?.stop() }
}

@main
struct KetikApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = TypingController()

    var body: some Scene {
        Window("Ketik", id: "main") {
            ContentView(model: model).onAppear { delegate.model = model }
        }
        .defaultSize(width: 780, height: 880)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandGroup(after: .appInfo) {
                Button("Pengaturan Accessibility…") { model.openPermission() }
            }
        }
    }
}
