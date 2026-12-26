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

A second trial the same day asked the same three questions about one athlete's own backup, with and without the
deterministic analysis, to those two models and to a hosted small model. One run per case, scored by one reviewer
who was not blind to the model:

- The analysis improved the facts reported by the hosted model and by `gemma4:12b`.
- `gpt-oss:20b` still invented figures with the analysis, and both of its weekly plans prescribed a continuous run
  far longer than any the athlete had recorded.
- Sessions in reduced weeks do not count for progression. The analysis does not say so, which made some lifts look
  as if their records were missing.

## Decision

The Assistant can hold a text conversation with one OpenAI-compatible server that the user configures. It is a
**beta** feature: opt-in, absent until configured, and labelled "Beta" in Settings and in the chat.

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
7. **Plan validation is mandatory.** A request for a plan asks for the import format. The reply is evaluated with
   the rules of [ADR-0055](0055-offline-ai-coaching.md) before it is shown as a plan: a rejected one cannot be
   imported, and warnings and unavailable checks appear with it. It then goes through the existing importer, preview
   and explicit confirmation. Training advice given as prose cannot be checked and is labelled as not validated.
   Plan import from chat also needs a new check of running prescriptions against the longest recorded continuous
   run. The evaluation already records that distance and does not yet warn about it.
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
- Validation limits what can be imported, not what the model writes. A user can still read and follow bad advice.
- The analysis should state why sessions were left out of progression, so a model does not read it as missing data.
- A second path to watch: the file exchange stays as it is and remains the way to use hosted chat apps.

Tasks are tracked in the umbrella issue [#924](https://github.com/droidsam1/overreach/issues/924).
