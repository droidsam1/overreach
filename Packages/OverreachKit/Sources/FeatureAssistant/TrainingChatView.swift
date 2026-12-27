import AssistantPresentation
import Domain
import SwiftUI

struct TrainingChatView: View {
    let chat: TrainingChatModel
    let report: AskAIModel
    @Environment(\.dismiss) private var dismiss
    @State private var question = ""
    @State private var sending: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Group {
                if chat.isApproved {
                    conversation
                } else {
                    consent
                }
            }
            .navigationTitle("Server chat (Beta)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .task { await chat.prepare(report.chatContext) }
        .onChange(of: report.chatContext) { _, context in
            chat.reset()
            sending?.cancel()
            Task { await chat.prepare(context) }
        }
        .onDisappear {
            sending?.cancel()
            chat.cancel()
        }
    }

    private var consent: some View {
        Form {
            if let host = chat.host, let preview = chat.preview {
                Section {
                    Text(host).textSelection(.enabled)
                    Text("Review the data and instructions sent to this server.")
                    NavigationLink("Preview shared context") {
                        ScrollView {
                            Text(preview)
                                .font(.footnote.monospaced())
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                        }
                        .navigationTitle("Shared context")
                    }
                    Button("Confirm server and context") {
                        if let context = report.chatContext { chat.approve(context) }
                    }
                    Button("Decline", role: .cancel) {
                        chat.decline()
                        dismiss()
                    }
                } header: {
                    Text("Share with your server")
                }
            }
        }
    }

    private var conversation: some View {
        Form {
            Section {
                Text(TrainingChatModel.replyNotice)
                Text("Prose training advice has not been validated.")
            }
            ForEach(chat.replies) { reply in
                Section {
                    Text(reply.message.content).textSelection(.enabled)
                    if reply.possiblyTruncated {
                        Text(TrainingChatModel.truncationNotice)
                    }
                } header: {
                    if reply.message.role == .assistant {
                        Text("Model reply")
                    } else {
                        Text("Your question")
                    }
                }
            }
            Section {
                TextField("Ask a training question", text: $question, axis: .vertical)
                    .lineLimit(1...6)
                if chat.isSending {
                    Button("Cancel request") {
                        sending?.cancel()
                        chat.cancel()
                    }
                } else {
                    Button("Send question") {
                        let text = question
                        let count = chat.replies.count
                        sending = Task { @MainActor in
                            await chat.send(text, context: report.chatContext)
                            if chat.replies.count > count { question = "" }
                        }
                    }
                    .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if let error = chat.errorMessage {
                    Text(error).foregroundStyle(.secondary)
                }
            }
        }
    }
}
