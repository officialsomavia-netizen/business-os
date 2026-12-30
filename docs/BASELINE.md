# Phase 0 — Baseline and repository safety

## Repository snapshot
- Repository: `officialsomavia-netizen/business-os` (private).
- Baseline branch: `phase-0/baseline`.
- Original source archive: `legacy/v2/business-os-v2.zip`.
- The archive is the exact V2 upload received for review; it is retained without modification.
- The default `main` branch is not modified by this baseline commit.

## V2 contents
- `app.py`: Python standard-library HTTP application and SQLite persistence.
- `index.html`: browser UI.
- `test.py`: unittest suite.
- `README.md`, `BUILD_LOG.md`, `KNOWN_LIMITATIONS.md`: original project notes.

## Verified historical test baseline
The uploaded V2 archive was executed in an isolated local review environment with:
```bash
python -W default test.py
```
Result: 15 tests passed, 0 failed. No ResourceWarnings were reported in that run.

GitHub Actions also ran the preserved archive test suite on the Phase 0 pull request: job completed successfully. This validates reproducibility of the historical tests in CI; it does not establish security or production readiness.

## Preservation rules
1. Never overwrite or delete `legacy/v2/business-os-v2.zip`.
2. Do not make schema or behavior changes in the legacy archive.
3. New implementation work belongs in separately named branches and new application directories.
4. Keep the booking invariants documented and add equivalent automated tests before changing the booking engine.
5. No deployment, public exposure, paid provider connection, or production customer-data import during Phase 0.

## Phase 0 completion checklist
- [x] Confirm private repository access.
- [x] Create a baseline branch from the initial main commit.
- [x] Preserve the uploaded V2 archive.
- [x] Record architecture risks and implementation roadmap.
- [x] Add automated CI for the legacy test suite; GitHub Actions passed.
- [x] Compare current managed backend options and document a reversible initial choice.
- [x] Establish a security and data migration plan before implementation.

## Exit status
Phase 0 baseline and safety work is complete. Merge this reviewed baseline before branching Phase 1 from the new baseline. No application deployment is implied.
