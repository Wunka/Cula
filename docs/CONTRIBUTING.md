# Contributing

Cula follows the [Cubyz contributing guidelines](https://github.com/PixelGuys/Cubyz/blob/master/docs/CONTRIBUTING.md).

## Cula-specific notes

- As Cula grows, trusted contributors may take maintainer responsibility for specific areas (e.g. Windows/macOS support, addon explorer, packaging).

### Error Handling

- Explicit error sets are not enforced, but preferred over inferred (`!T`) error sets, especially on public APIs and larger helpers. They make the possible failures visible in the function signature, helping other developers see what errors can happen and making it less likely for new code to fall back to inferred error sets.
- Inferred error sets (`!T`) are acceptable for small or simple helper functions, though they should ideally be replaced with explicit error sets later.

### Versioning

- The launcher version is defined only in `build.zig.zon`, which is the single source of truth. Don't hardcode the version elsewhere; use the `build_zon` module when source code needs it.
- `config.zon` stores the launcher version to support future config migrations. When changing the config format, bump the version in `build.zig.zon` and migrate or handle older configs in `readConfig` instead of silently breaking them.
- Versions must follow Semantic Versioning (`MAJOR.MINOR.PATCH`), as required by Zig's package manifest.
- The project starts at `0.0.0`. We only release `0.1.0` once we can commit to this versioning and forward-migration policy.
- While the project is at `0.y.z` (before `1.0.0`), it is still in initial development: `MINOR` may contain breaking changes, and config migrations only need to work forwards (newer launchers can migrate older configs, but older launchers are not expected to read newer configs). `PATCH` is for backwards-compatible bug fixes.
- From `1.0.0` onward, follow official SemVer: `MAJOR` for incompatible changes (including config schema changes, even if migrated), `MINOR` for backwards-compatible features, and `PATCH` for backwards-compatible bug fixes.
