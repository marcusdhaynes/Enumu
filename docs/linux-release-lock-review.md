# Enumu Linux release dependency review

The release build uses Node 22.23.5, npm 10.9.9, and Rust/Cargo 1.100.1. Those are the versions from the previous working Linux packaging job. No direct version range, application identity, source, or app version changed.

The two lockfiles were generated once in a fresh checkout with the public Node and Rust toolchains verified against their publisher checksums:

- `npm install --package-lock-only --ignore-scripts --registry=https://registry.npmjs.org`: lockfile v3 covering 110 registry packages, with integrity digests and no git, file, or alternate-registry source.
- `cargo generate-lockfile --manifest-path src-tauri/Cargo.toml`: 410 checksummed crates.io registry packages plus the local app. No alternate registry or git source.

| Build component | Locked npm | Locked Cargo |
|---|---|---|
| Tauri API/CLI / core | 2.13.0 / 2.13.0 | 2.13.0 |
| Tauri dialog | 2.9.0 | 2.9.0 |
| Tauri build | n/a | 2.8.0 |
| Svelte | 5.60.2 | n/a |
| Vite | 6.4.6 | n/a |
| Serde | n/a | 1.0.230 |

These locks agree with Vite 6.4.6 and all 281 distinct crate/version pairs logged by the previous successful Linux run. That run did not record the complete dependency graph, so unlogged packages are not assumed identical. The locked candidate must independently pass the build, Debian install, launch, and checksum gates before considering a public tag.

- `package-lock.json` SHA-256: `9195df32e9835c00ce6ab797910ae33285dbcf88e7912e577b28b6c75c73078a`
- `src-tauri/Cargo.lock` SHA-256: `34abc640d71c716c3096d6c92d02952769434e34eb34fd27a518f7ec0a8df956`

PR qualification checks out the exact candidate SHA and cannot publish. A later intentional matching version tag on main runs the same build with `npm ci` and Cargo `--locked`, fails if either lock changes, and may publish only that commit's tested amd64 Debian package, its checksum, and its provenance.
