POLICY V2.1 ANNOTATION ROUND 1 - SUBMISSION AND WORKING-COPY CONVENTIONS
======================================================================

This directory isolates the Policy V2.1 annotation round from all historical
artifacts. Historical folders (evaluation/annotation/reviewer_A, .../reviewer_B)
are immutable audit records and must never receive new files.

Directory layout
----------------
  working/reviewer_A/    Reviewer A's working copy of the V2.1 form lives here
  working/reviewer_B/    Reviewer B's working copy of the V2.1 form lives here
  submissions/reviewer_A/  Reviewer A's final submitted form (immutable record)
  submissions/reviewer_B/  Reviewer B's final submitted form (immutable record)

Rules (Policy V2.1, reviewer independence)
------------------------------------------
1. Reviewer A works ONLY with ANNOTATION_FORM_V2_1_REVIEWER_A.json and only in
   working/reviewer_A/. Reviewer B works ONLY with ..._B.json and only in
   working/reviewer_B/. Each reviewer must never open, read, copy, or discuss
   the other reviewer's form or judgments.
2. Start by copying the blank master form from evaluation/policy_v2_1/ into your
   working directory (see REVIEWER_A_GUIDE_V2_1.md / REVIEWER_B_GUIDE_V2_1.md
   for the exact command). Annotate only the working copy.
3. When the form passes the validator with --require-complete, copy it into
   submissions/<reviewer>/ using the naming convention below. A submitted file
   becomes an immutable record: never edit, rename, or delete it afterwards.
   If a correction is ever required, create a NEW timestamped file and document
   the reason in the round directory.
4. Submission naming convention:
   ANNOTATION_FORM_V2_1_REVIEWER_A_SUBMITTED_<UTC timestamp>.json
   Example: ANNOTATION_FORM_V2_1_REVIEWER_A_SUBMITTED_20261102T143000Z.json

Validation (run from the Shopify-Backend-API/recommendation-service root)
-------------------------------------------------------------------------
Reviewer A working check:
  .venv\Scripts\python.exe scripts\validate_v2_1_reviewer_form.py ^
    evaluation\annotation\policy_v2_1\round1\working\reviewer_A\<your-form>.json ^
    --expect-reviewer reviewer_A
(PowerShell: use backtick ` or a single line instead of ^.)

Reviewer A submission gate adds: --require-complete
Reviewer B uses the equivalent *_B paths and --expect-reviewer reviewer_B.

Exit codes: 0 = valid, 1 = invalid (read the FAIL lines), 2 = usage error.
