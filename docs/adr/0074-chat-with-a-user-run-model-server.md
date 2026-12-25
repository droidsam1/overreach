# 0074 — Chat with a model server the user runs

- **Status:** Proposed
- **Date:** 2026-12-26

## Context

An athlete with a model server on their own computer (Ollama, LM Studio, llama.cpp) can only use it by sharing a
file from Ask AI and carrying the reply back ([ADR-0017](0017-ai-exchange-channel.md)).
[ADR-0006](0006-ai-provider-agnostic.md) already allows an OpenAI-compatible endpoint, and `AIKit` defines
`LLMProvider` with no adapter. The in-app coaching tool workflow
([#768](https://github.com/droidsam1/overreach/issues/768)) waits for a paid benchmark of hosted models. A server the
user runs has no spend and needs no tool calling for a first version.

A trial on 2026-12-26 put 3 weeks of synthetic data, as raw JSON, to `gpt-oss:20b` and `gemma4:12b`, once per
question. Both noticed a planted drop in recovery. They also misread columns, kept loads that the recovery data
argued against and proposed sets the recorded lifts did not support. This is one trial, not a benchmark. It is
enough to say that a small model should not be asked to derive the facts itself.

## Decision

The Assistant can hold a text conversation with one OpenAI-compatible server that the user configures. It is opt-in
and absent until configured.

1. **Transport.** `AIKit` implements `GET /v1/models` and non-streaming `POST /v1/chat/completions`. `LLMProvider`
   and its request and response types move to `Domain`, so `AssistantPresentation` can use them and be tested on
   Linux. `App` supplies the adapter.
2. **HTTPS only.** No App Transport Security exception. The user puts TLS in front of the server with a certificate
   iOS trusts, for example a private network's HTTPS proxy. The app does not follow a redirect to another host.
3. **Settings.** Server address, model and an optional bearer token. The token lives in the Keychain. None of the
   three goes into backups, reports or logs.
4. **Payload.** The first message carries what Ask AI would share, with the same metric selection, exact preview and
   confirmation, plus the deterministic athlete analysis of [ADR-0055](0055-offline-ai-coaching.md). The system
   prompt tells the model to use those computed facts and not to recalculate them. Later turns resend the
   conversation to the same host. Changing the host or the selection asks for confirmation again.
5. **No fallback.** A failed request is reported. The app never sends it to another server or provider.
6. **Truncation.** A server may drop the start of a long prompt without an error, and the OpenAI API has no field
   to size the context. When the reported prompt tokens are far below the estimate for what was sent, the app marks
   the reply as possibly based on partial data and says how to raise the server's context size.
7. **Plans.** A plan in a reply goes through the existing importer, preview and explicit confirmation. Nothing is
   written otherwise.
8. **Wording.** Replies are shown as model text, apart from the app's recommendations, with the health disclaimer
   of [ADR-0052](0052-evidence-review-instead-of-clinical-sign-off.md). Readiness and pain guidance stay
   deterministic.
9. **Conversation.** Kept in memory only. Requests run in the foreground, can be cancelled and time out after
   5 minutes, because a local model can take more than a minute.

Tool calling, streaming, stored conversations and hosted providers are out of scope. Tool calling stays with
[#789](https://github.com/droidsam1/overreach/issues/789), which can reuse this adapter and these settings. This
work does not wait for [#763](https://github.com/droidsam1/overreach/issues/763).

## Consequences

- The athlete gets answers on the phone while the data goes only to a machine they chose. The app cannot verify who
  runs that machine, so consent names the host.
- Setting up HTTPS is a real step, and the computer has to be on and reachable.
- Answer quality depends on the model. The app promises none. The local benchmark reports what was measured.
- A second path to watch: the file exchange stays as it is and remains the way to use hosted chat apps.

Tasks are tracked in the umbrella issue [#924](https://github.com/droidsam1/overreach/issues/924).
