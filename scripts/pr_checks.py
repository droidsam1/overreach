"""Expected Overreach jobs can appear after a faster workflow has already passed."""

CI_JOBS = {
    "Repository rules and translations",
    "Core tests (Linux)",
    "Kit tests, lint and app build (macOS)",
}


def missing_jobs(checks):
    return CI_JOBS.difference(check.get("name") for check in checks)
