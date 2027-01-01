import SwiftUI

struct TranslateView: View {
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var store = TranslateStore()
    @State private var draft = ""
    @State private var showSettings = false
    @State private var showVoice = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if store.query.isEmpty && !store.busy {
                    VStack(spacing: 6) {
                        Image(systemName: "character.book.closed.fill")
                            .font(.title2)
                            .foregroundStyle(.tint)
                        Text("词典与翻译")
                            .font(.headline)
                        Text("单词出音标释义，句子直出译文")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                    .padding(.bottom, 6)
                }

                if !store.query.isEmpty {
                    Text(store.query)
                        .font(.callout.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.accentColor.opacity(0.22), in: RoundedRectangle(cornerRadius: 12))
                }

                if !store.result.isEmpty {
                    if store.busy {
                        Text(store.result)
                            .font(.body)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text((try? AttributedString(markdown: store.result, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                             ?? AttributedString(store.result))
                            .font(.body)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if store.busy {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.mini)
                        Text("翻译中…")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Button {
                            store.stop()
                        } label: {
                            Label("停止", systemImage: "stop.fill")
                                .font(.caption2.weight(.medium))
                        }
                        .buttonStyle(.bordered)
                        .tint(.red)
                        .controlSize(.mini)
                    }
                    .padding(.vertical, 4)
                }

                if let error = store.error {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(error)
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                        if !store.query.isEmpty {
                            Button {
                                store.retry(settings: settings)
                            } label: {
                                Label("重试", systemImage: "arrow.clockwise")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(.orange)
                            .controlSize(.small)
                            .disabled(store.busy)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                }

                if !store.busy {
                    VStack(spacing: 8) {
                        TextField("输入单词或句子…", text: $draft)
                            .submitLabel(.search)
                            .onSubmit(submitDraft)

                        if !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button(action: submitDraft) {
                                Label("翻译", systemImage: "translate")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                        }

                        Button {
                            showVoice = true
                        } label: {
                            Label("语音翻译", systemImage: "mic.fill")
                                .font(.footnote.weight(.medium))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(.accentColor)
                    }
                    .padding(.top, store.query.isEmpty ? 4 : 8)
                }

                Color.clear.frame(height: 16)
            }
            .padding(.horizontal, 6)
            .padding(.top, 4)
        }
        .background(Color.black)
        .navigationTitle("翻译")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    store.clear()
                    draft = ""
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("清空")
                .disabled(store.query.isEmpty && !store.busy)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("连接设置")
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView().environmentObject(settings) }
        .sheet(isPresented: $showVoice) {
            VoiceView { text in
                store.translate(text, settings: settings)
            }.environmentObject(settings)
        }
        .onChange(of: scenePhase) { _, phase in if phase == .background { store.stop() } }
    }

    private func submitDraft() {
        guard !store.busy else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        store.translate(text, settings: settings)
        draft = ""
    }
}
