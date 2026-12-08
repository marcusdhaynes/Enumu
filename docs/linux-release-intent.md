# Owner-approved Linux release intent

The ordinary release-by-tag path remains available. This alternative is for a maintainer who can merge a GitHub pull request but cannot issue a tag directly.

After this mechanism is reviewed and merged, a later release proposal must be a same-repository PR whose sole change is the addition of a regular file under `.github/release-intents/vX.Y.Z.json`. The file uses canonical two-space JSON with a final newline and exactly these fields:

| Field | Value |
|---|---|
| `schema` | `1` |
| `appId` | `com.somniel.enumu` |
| `version` | Exact npm, Cargo and Tauri version, matching the filename without the leading `v` |
| `artifact` | `Enumu_<version>_amd64.deb` |
| `sourceSha` | Full commit SHA of the current `main` to be released |
| `sourceTree` | Full Git tree SHA for that same commit |

The owner should review the exact file contents and source before merging. If `main` has moved, refresh the two pins and review again; do not bundle an app change, workflow change, or second intention file. An ordinary main merge also follows the repository's preexisting web-preview workflow, separate from native release.

The release workflow accepts only a non-force push to official `main`, verifies the exact newly merged commit was merged by `marcusdhaynes`, and compares its one-file addition with the immediately preceding main revision. A direct push, fork, unmerged/rebased-away commit, nonowner merge, or mismatched source is not accepted. The previously locked package, renderer markers and blank-control checks all run on the pinned source with read-only permissions. The write-scoped job checks package provenance and that no tag/draft/release exists, atomically creates the exact new tag (never updates it), and verifies the bytes of all draft assets before publishing. It checks the tag still points to the qualified source immediately before promotion.

The merge of the isolated intent by the primary owner is the release approval. This is not proof of a second reviewer or a replacement for protecting `main`, workflow files, and release tags. Use required reviews for maintainers or malicious-workflow protection; everyone authorized to alter a trusted workflow already has the repository's release authority. A manual GitHub dispatch restricted to main with a protected environment can be equally explicit if it is available. The intent is an auditable versioned approval, not another general-purpose release switch. The job uses only GitHub's workflow token. If tag rules forbid the token creating the ref, it fails closed; don't weaken tag rules to make it work.

On interruption after the tag/draft is created, do not rerun expecting overwrite. The job intentionally leaves the existing state for the owner to review, and a repeated intent refuses to touch it. No real intent is part of this mechanism change.
