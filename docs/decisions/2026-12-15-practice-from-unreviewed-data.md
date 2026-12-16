# 2026-12-15 Practice exercises are built from the unreviewed table

Status: decided by the implementer under the owner's standing instruction to implement the spec in order; owner may reverse.

- `ai/SPECS.md` 7.5 asks for exercises "based on reviewed material". No reviewed material exists (`docs/data/review-workflow.md`).
- Decision: build the three text exercises (identify, compare, construct) from the loaded table's fields, and label them everywhere as unreviewed upstream data and as recall of the table's labels. Do not wait for reviewed data.
- Alternatives: ship no practice until reviewed data exists (rejected: nothing would be usable); invent reviewed-looking content (rejected: forbidden, no fabricated linguistics).
- Rules kept: every prompt, option and explanation comes from dataset fields; retry is allowed; no pronunciation scoring; counts are session-only; nothing is stored; undersized tables produce a message, not made-up questions.
- Not decided here: audio playback and recording (7.5 second half). They need licensed reference clips and a recording-storage policy from the owner.
- Consequence: when reviewed data arrives, the generator should be restricted to reviewed entries; the engine (`src/core/practice.zig`) is separate from the view for that reason.
