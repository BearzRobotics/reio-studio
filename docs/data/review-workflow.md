# Review workflow and status labels

Status today: **there is no reviewed data.** The designer of the script has not reviewed the glyph labels; upstream calls its own table an unreviewed draft. The program therefore labels everything accordingly and offers no way to mark data "reviewed".

## Labels the program uses

| Label | Where | Meaning |
|---|---|---|
| attested per upstream | Explorer, Atlas | Upstream's `attested_in_speech` flag. A source claim; its origin is unknown to upstream and unchecked here |
| voicing label (upstream, unconfirmed) | Explorer, Atlas | Upstream's inferred voiced/voiceless pairing |
| not reviewed | Atlas detail | No reviewed data is bundled |
| not available | Atlas detail | The material (articulation text, diagram, examples, recordings, citations) does not exist in the data; it is never generated |
| user / imported | Dictionary | `user`: typed in this program. `imported`: read from a file you chose. Neither means reviewed |

## Planned workflow (not implemented)

A review status per mapping (draft, reviewed, disputed, missing), with the reviewer and revision recorded, requires data and an agreed process from the script's designer. Until then no screen offers it. Do not treat any displayed text as reviewed.
