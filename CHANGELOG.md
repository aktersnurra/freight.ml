# Changelog

## [Unreleased]

## [0.2.0] - 2026-11-30

### Added
- Chain plain-text responses: when a body isn't JSON, `{{name.response.body}}` yields the whole body, trimmed (e.g. `Authorization: Bearer {{auth.response.body}}`).
- `@var = …` declarations can reference earlier declarations (`@host = {{stage}}.example.com`). Only earlier ones expand, so there are no cycles; substitution stays single-pass.

### Changed
- Unresolved-variable errors give a reason per variable: no stored response (with the stored names), a non-JSON or empty body, a missing key or index (with the keys or length where the path stopped), a missing header (with the headers present), the `@` declaration a reference came from, or the sources a plain variable was looked up in.

### Fixed
- A negative array index in a body path (`items[-1]`) no longer crashes the plugin process; it simply doesn't resolve.

## [0.1.2] - 2026-10-14

### Fixed
- Load `@name = value` file variables, including declarations before the first `###`, in Run, RunAll, and Inspect.
- Execute each request once and reuse its captured verbose trace instead of replaying successful requests.
- Display curl diagnostics for malformed URLs and transport failures.
- Reject orphaned request metadata in declarations-only blocks with a source line number.

## [0.1.1] - 2026-10-02

### Fixed
- Sized the `:FreightHelp` float to its longest line, capped to the editor width, instead of clipping descriptions at 40 columns.

## [0.1.0] - 2026-08-26

### Added
- Documented run-all grouped results and Enter-to-open behavior in the README.
- Added run-all commands and keymaps to `:FreightHelp`.
- Added suggested `<leader>r` Freight keymaps to the README.
- Added `o` in run-all results to jump back to the source request.

### Changed
- Polished run-all result buffers with progress updates, hidden empty groups, and full HTTP failure response details.
