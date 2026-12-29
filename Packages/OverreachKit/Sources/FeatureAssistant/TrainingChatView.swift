import AssistantPresentation
import DesignSystem
import Domain
import SwiftUI

struct TrainingChatView: View {
    let chat: TrainingChatModel
    let report: AskAIModel
    @Environment(\.dismiss) private var dismiss
    @State private var question = ""
    @State private var sending: Task<Void, Never>?
    @State private var asksForPlan = false

    var body: some View {
        NavigationStack {
            Group {
                if chat.isApproved {
                    conversation
                } else {
                    consent
                }
            }
            .sheet(isPresented: Binding(
                get: { chat.planner?.importer.isShowingPreview ?? false },
                set: { chat.planner?.importer.isShowingPreview = $0 }
            )) {
                if let importer = chat.planner?.importer {
                    PlanImportPreviewView(model: importer, offersAssistants: false)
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
                    Text(reply.text).textSelection(.enabled)
                    if reply.possiblyTruncated {
                        Text(TrainingChatModel.truncationNotice)
                    }
                    if let plan = reply.plan {
                        planCheck(plan, reply: reply.message.content)
                    }
                } header: {
                    if reply.message.role == .assistant {
                        Text("Model reply")
                    } else {
                        Text("Your question")
                    }
                }
            }
            if let message = chat.planner?.importer.errorMessage {
                Section { InlineNotice(Text(message), tone: .critical) }
            }
            if let result = chat.planner?.importer.resultMessage {
                Section { InlineNotice(Text(result), tone: .positive) }
            }
            Section {
                TextField("Ask a training question", text: $question, axis: .vertical)
                    .lineLimit(1...6)
                Toggle("Ask for a plan I can import", isOn: $asksForPlan)
                if chat.isSending {
                    Button("Cancel request") {
                        sending?.cancel()
                        chat.cancel()
                    }
                } else {
                    Button("Send question") {
                        let text = question
                        let count = chat.replies.count
                        let wantsPlan = asksForPlan
                        sending = Task { @MainActor in
                            await chat.send(text, context: report.chatContext, asksForPlan: wantsPlan)
                            if chat.replies.count > count {
                                question = ""
                                asksForPlan = false
                            }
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

    @ViewBuilder
    private func planCheck(_ plan: ChatPlan, reply: String) -> some View {
        ForEach(plan.issues, id: \.self) { InlineNotice(Text($0), tone: .critical) }
        ForEach(plan.warnings, id: \.self) { InlineNotice(Text($0), tone: .caution) }
        if plan.canImport {
            Button("Review plan import") {
                Task { await chat.planner?.preview(reply) }
            }
            .disabled(chat.planner?.isPreparingPreview == true)
        } else if let correction = plan.correction {
            Button("Use the correction as your next message") {
                question = correction
                asksForPlan = true
            }
        }
    }
}
