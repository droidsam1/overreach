# Local coaching over MCP

The optional adapter exposes the [offline CLI](coaching-cli.md) over local stdio. Export context from the
iPhone's Assistant, review the data groups you selected, and transfer the context JSON to the computer
running the client. Each server process reads one explicitly selected export at launch. Restart it to
refresh the snapshot.

## Setup

Build the [CLI](coaching-cli.md) and use Python 3.9+ on macOS or Linux. Run the server in the client's
environment. For example, a Linux client running in WSL can launch the Linux build.

In Claude Desktop on macOS, use the local MCP config. Substitute your absolute paths and restart the
client. See [Claude local MCP setup](https://support.claude.com/en/articles/10949351-getting-started-with-local-mcp-servers-on-claude-desktop).

```json
{
  "mcpServers": {
    "overreach": {
      "command": "/opt/homebrew/bin/python3",
      "args": [
        "/Users/ana/overreach/scripts/overreach-mcp.py",
        "--coach", "/Users/ana/bin/overreach-coach",
        "--snapshot", "/Users/ana/coaching/context.json"
      ]
    }
  }
}
```

To check weekly availability, add `"--availability", "/Users/ana/coaching/availability.json"` to
the server launch arguments. Use the [CLI availability format](coaching-cli.md#weekly-availability),
with weeks keyed by block week start. The adapter supplies the file to `evaluate_plan`.

With a tool-capable local model, use a host that supports MCP stdio. Add this server entry to
[Continue](https://docs.continue.dev/customize/deep-dives/mcp) and use Agent mode with a local model
that supports tool calls.

```yaml
mcpServers:
  - name: Overreach
    type: stdio
    command: /usr/bin/python3
    args:
      - /home/ana/overreach/scripts/overreach-mcp.py
      - --coach
      - /home/ana/bin/overreach-coach
      - --snapshot
      - /home/ana/coaching/context.json
```

For ChatGPT chat or Claude on web/mobile, use the [file-based coaching workflow](coaching-workflow.md).
ChatGPT custom connectors use remote MCP. Approved ChatGPT desktop plugins can use local stdio through
a separate distribution path. See
[ChatGPT custom MCP servers](https://help.openai.com/en/articles/12584461-connecting-custom-mcp-servers-in-chatgpt),
[ChatGPT desktop-only plugins](https://developers.openai.com/plugins/deploy/desktop-only) and
[Claude remote connectors](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp).

Example prompt: “Summarize my last eight weeks of strength and running. Identify which weeks had complete
coverage and which recovery measures are missing. Then check my proposed plan against schema version 2.”

## Tools

| Tool | Equivalent CLI operation | Arguments |
| --- | --- | --- |
| `get_training_summary` | `report` | None |
| `get_current_plan` | `current` | None |
| `get_exercise_catalog` | `catalog` | None |
| `get_plan_schema` | `schema` | `planVersion` (1 or 2) |
| `evaluate_plan` | `validate` | `planVersion` (1 or 2), `candidate` (inline JSON plan object) |

The adapter takes `overreach.context` v1 and uses the CLI defaults for the evaluation day, time zone and
week start (last export day, UTC, Monday). Tool input schemas are advertised through `tools/list`. Results
use the CLI's [versioned JSON documents](coaching-cli.md#output-and-exit-status), also serialized in text
content for older clients. Evaluation returns proposed, current and changes together. An import-blocking
result retains the evaluation with MCP `isError` set. See [AI exchange](ai-exchange.md) for units, coverage
and plan evaluation semantics.

Treat incomplete coverage, unavailable recovery metrics and partial weeks as uncertainty. The app can
have additional history or a different calendar, so review the preview on the target install. To save an
importable plan, use the [CLI export command](coaching-cli.md#run-a-dry-run-and-export) and open it in
Overreach for review.

## Data access

Passing `--snapshot` authorizes the selected client's tools to receive results derived from that file.
Use a trusted client and executable. Stdio keeps the adapter local. The client may send results to its
model provider or retain them in chat history. Select only groups you intend to share, and review any
custom exercise and routine names. Clients should treat these labels as untrusted data.

The adapter opens the configured regular context file once and holds it in memory. Tool calls use a
fixed list of CLI operations and accept inline proposals. The filesystem scope enforced by the tool
interface includes the launch-time context, optional availability file and one private temporary proposal file per evaluation.
The proposal file is removed after evaluation. The adapter exposes no write tools, app connection,
backups, credentials, raw GPS routes or user-selected paths through MCP. Session, exercise and
check-in notes are removed before the CLI runs. The typed CLI contracts compute results and discard
unknown context fields. Tool arguments are never passed through a shell. Subprocess diagnostic output
is suppressed and tool errors use fixed messages.

Limits are 32 MiB for contexts, 1 MiB for encoded proposals, 2 MiB for stdio request frames, 8 MiB for
accepted CLI output and 30 seconds for a CLI call. Hosted transport would require a separate decision
covering authentication, authorization, retention and deletion.
