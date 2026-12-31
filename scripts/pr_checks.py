"""Expected Overreach jobs can appear after a faster workflow has already passed."""

APPLE_JOB = "Kit tests, lint and app build (macOS)"
ACCESSIBILITY_JOB = "Accessibility audit (iPhone 16)"
# Decides whether the two macOS jobs may be skipped. Not in CI_JOBS: heads checked before it existed lack it.
SCOPE_JOB = "Change scope"
# The audit fails on simulator timeouts and on findings that vary between runs: waited for, reported, not blocking.
ADVISORY_JOBS = {ACCESSIBILITY_JOB}
CI_JOBS = {
    "Repository rules and translations",
    "Core tests (Linux)",
    APPLE_JOB,
    ACCESSIBILITY_JOB,
}


def missing_jobs(checks):
    return CI_JOBS.difference(check.get("name") for check in checks)


def latest_checks(checks):
    """Keep the latest execution of each workflow job or commit status."""
    latest = {}
    undated = []
    for check in checks:
        if "status" in check:
            key = ("run", check.get("workflowName"), check.get("name"))
            started = check.get("startedAt") or ""
        else:
            key = ("status", check.get("context"))
            started = check.get("createdAt") or ""
        if not started or started.startswith("0001-"):
            undated.append(check)
            continue
        current = latest.get(key)
        if current is None or started > current[0]:
            latest[key] = (started, [check])
        elif started == current[0]:
            # Keep ties when the response cannot establish which execution is newer.
            current[1].append(check)
    return undated + [check for _, executions in latest.values() for check in executions]
