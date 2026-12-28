# Contributing

Cula follows the [Cubyz contributing guidelines](https://github.com/PixelGuys/Cubyz/blob/master/docs/CONTRIBUTING.md).

## Cula-specific notes

- As Cula grows, trusted contributors may take maintainer responsibility for specific areas (e.g. Windows/macOS support, addon explorer, packaging).

### Error Handling

- Explicit error sets are not enforced, but preferred over inferred (`!T`) error sets, especially on public APIs and larger helpers. They make the possible failures visible in the function signature, helping other developers see what errors can happen and making it less likely for new code to fall back to inferred error sets.
- Inferred error sets (`!T`) are acceptable for small or simple helper functions, though they should ideally be replaced with explicit error sets later.
