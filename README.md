# freight.ml

![freight logo](assets/freight-logo.png)

A Neovim HTTP client plugin written in OCaml. Parses JetBrains-style `.http` files, substitutes environment variables, builds and executes `curl` invocations, and renders responses in scratch buffers — all driven by a persistent OCaml process communicating with Neovim over msgpack RPC.

## Status

The core library, command shell, and HTTP execution are implemented. `:FreightRun` parses the request at cursor, substitutes environment variables, runs curl in the background, and renders the response in a scratch buffer with `B`/`H`/`A`/`V` keymaps to toggle between body, headers, full, and verbose views. `:FreightRunAll` executes every request in the current buffer and renders grouped results that can be opened with Enter.

## Requirements

- Neovim >= 0.11
- curl (runtime, and to download the prebuilt binary)
- Telescope.nvim (optional; required for `:FreightEnv` without an argument)

Only when building from source:

- OCaml >= 5.1
- dune >= 3.21
- opam packages: `angstrom`, `yojson`, `re`, `msgpck`, `eio`, `eio_main`, `eio_posix`

## Installation

Releases ship prebuilt binaries, so an OCaml toolchain is only needed if you
build from source.

| Platform | Prebuilt |
| --- | --- |
| Linux x86_64 (glibc 2.35+) | ✅ |
| Linux aarch64 (glibc 2.35+) | ✅ |
| macOS Apple Silicon | ✅ |
| macOS Intel | build from source |

**lazy.nvim:**

```lua
{
  "aktersnurra/freight.ml",
  build = function() require("freight.install").build() end,
}
```

**vim-plug:**

```vim
Plug 'aktersnurra/freight.ml', { 'do': ':FreightInstall' }
```

The `build` step downloads the binary matching your platform into
`stdpath("data")/freight` and verifies it against the release's `SHA256SUMS`.
If you install without running the build step, the plugin downloads the binary
on first use instead. To (re)install manually:

```vim
:FreightInstall     " download if missing
:FreightInstall!    " force a reinstall
```

### Building from source

Needed on unsupported platforms, or for development:

```sh
git clone https://github.com/aktersnurra/freight.ml
cd freight.ml
opam install . --deps-only
dune build
```

A local `_build/default/bin/main.exe` is used automatically when no release
binary has been installed, so the dev loop needs no extra configuration. Once a
release binary is installed, it always wins: after a plugin update changes the
expected version, starting freight (or `:FreightRestart`) downloads the matching
binary rather than falling back to a local build that may be just as old.

The plugin auto-starts the OCaml process when you open a `*.http` or `*.rest`
file. To start it manually:

```vim
:FreightStart
```

To point Neovim at a binary elsewhere:

```lua
vim.g.freight_executable = '/path/to/main.exe'
```

Run `:checkhealth freight` to see which binary is in use.

## Commands

| Command | Description |
| --- | --- |
| `:FreightInstall` | Download the release binary (`!` to force a reinstall) |
| `:FreightStart` | Start the plugin process manually |
| `:FreightRestart` | Restart the process (reload a rebuilt binary) |
| `:FreightOpen` | Open a scratch request buffer |
| `:FreightRun` | Parse the request at cursor, execute curl in the background, render the response |
| `:FreightRunAll` | Execute every request in the current buffer and show grouped Failed/Successful results |
| `:FreightEnv [name]` | Switch to the named environment, or open a Telescope picker when no name is given |
| `:FreightInspect` | Show the curl metadata for the request at cursor |
| `:FreightView <Body\|Headers\|All\|Verbose>` | Switch the clean scratch response buffer between body, sectioned headers, sectioned all, and verbose curl output (also mapped to `B`, `H`, `A`, `V` keys) |
| `:FreightHelp` | Show Freight buffer-local help and keymaps |
| `:FreightHistory` | Show recent request history |
| `:FreightViewHistory <index>` | Open a response from request history |
| `:FreightViewRunAll <line>` | Open a result from the latest run-all summary; normally used by pressing Enter in `freight://run-all` |
| `:checkhealth freight` | Diagnose the process, curl, and whether the binary is up to date |

## Suggested keymaps

Freight does not install global mappings by default. If you want a compact `<leader>r` prefix for request work:

```lua
vim.keymap.set("n", "<leader>rr", "<cmd>FreightRun<cr>", { desc = "Freight: run request" })
vim.keymap.set("n", "<leader>ra", "<cmd>FreightRunAll<cr>", { desc = "Freight: run all requests" })
vim.keymap.set("n", "<leader>rh", "<cmd>FreightHistory<cr>", { desc = "Freight: history" })
vim.keymap.set("n", "<leader>ri", "<cmd>FreightInspect<cr>", { desc = "Freight: inspect request" })
vim.keymap.set("n", "<leader>re", "<cmd>FreightEnv<cr>", { desc = "Freight: environment" })
vim.keymap.set("n", "<leader>r?", "<cmd>FreightHelp<cr>", { desc = "Freight: help" })
```

## Run-all results

`:FreightRunAll` executes every request in the current buffer and updates `freight://run-all` as each request completes:

```text
Running 2/3 requests…

Failed
2. POST https://api.example.com/widgets — 400 Bad Request

Successful
1. GET https://api.example.com/profile — 200 OK
```

When the run finishes, the header changes to a final summary:

```text
Run all complete: 2 succeeded, 1 failed

Failed
2. POST https://api.example.com/widgets — 400 Bad Request

Successful
1. GET https://api.example.com/profile — 200 OK
3. GET https://api.example.com/health — 200 OK
```

Empty groups are hidden. Press Enter on a result line to open it. Successful responses and HTTP failures such as `400 Bad Request` open the full response view; curl or parse failures open a failure detail buffer. Press `o` on a result line to jump back to the source request in the original `.http` buffer.

## HTTP file format

freight.ml parses the JetBrains `.http` subset:

```http
# @name login
POST https://api.example.com/auth
Content-Type: application/json

{"user": "{{USER}}", "password": "{{PASSWORD}}"}

###

GET https://api.example.com/profile
Authorization: Bearer {{login.response.body.token}}
```

- `###` separates requests within a file
- `# @name <name>` tags a request for chaining
- `@KEY = value` declares a file variable
- `{{KEY}}` substitutes file variables or values from `.env` files
- `< path/to/file.json` sends a file body

The Verbose view uses the trace captured during the original request; opening
it does not resend the request.

### File variables

Declare variables before the first request, including before the first `###`:

```http
@baseUrl = https://api.example.com
@token = example-token

###
GET {{baseUrl}}/profile
Authorization: Bearer {{token}}

###
GET {{baseUrl}}/health
```

Declarations can also appear in the leading metadata of later request blocks.
They apply to the whole file; the last declaration of a name wins. File variables
take precedence over `.env` and bare OS environment variables, and are reloaded
from the current buffer for Run, RunAll, and Inspect. They do not carry over into
other buffers. Declaration lines inside request bodies remain body text. Request metadata
(`# @name` or `# @expect`) must share a block with a request; it is rejected
in a declarations-only block.

Names may contain letters, digits, `_`, `-`, and `.`. Values are trimmed, may be
empty, and may contain `=`.

A declaration value may reference declarations **above** it in the file:

```http
@stage = staging
@host = {{stage}}.example.com
@baseUrl = https://{{host}}/v2
# extend the previous value
@baseUrl = {{baseUrl}}/beta
```

Only earlier `@` declarations are expanded, so cycles can't happen. A reference
to a later declaration, a `.env` variable, a generated value (`{{$uuid}}`) or a
response stays literal, and the request fails fast with an error naming the
declaration it came from — use such references in the request itself instead.
Expansion is a single pass: an inserted value is never re-scanned for further
`{{…}}`.

Each value is fixed where it is declared. With `@host = a`, then
`@url = {{host}}/x`, then `@host = b`, a request sees `{{url}}` as `a/x` but
`{{host}}` as `b` (the last declaration of a name wins).

### Multipart uploads

Set `Content-Type: multipart/form-data; boundary=...` and describe each part in
its own block. File parts use `<`; freight lets curl own the boundary, so the
declared `Content-Type` header is dropped from the emitted request.

```http
# @name upload
POST {{BASE_URL}}/imports
Content-Type: multipart/form-data; boundary=boundary

--boundary
Content-Disposition: form-data; name="file"; filename="filled.xlsx"
Content-Type: application/vnd.openxmlformats-officedocument.spreadsheetml.sheet

< ./filled.xlsx
--boundary
Content-Disposition: form-data; name="note"

hello from freight
--boundary--
```

### Saving responses

Trail a request with a redirect to write the response body to a file — handy
for binary downloads that would otherwise be mangled by the text renderer:

```http
# @name template
GET {{BASE_URL}}/imports/template

>> ./price-change-template.xlsx
```

- `>> path` writes the body, refusing to overwrite an existing file
- `>>! path` writes the body, overwriting
- `>>` with no path derives the filename from `Content-Disposition`
- paths resolve relative to the `.http` file's directory

The response buffer shows the status and headers plus a `Saved N bytes to …`
line; the bytes stream straight to disk via curl, so the file is byte-valid.

### Assertions

Declare expectations with `# @expect` metadata. `:FreightRun` annotates the
response with a `✓`/`✗` Assertions section; `:FreightRunAll` counts a request
whose assertions fail as **failed**, turning a runbook into a smoke suite.

```http
# @name create
# @expect status 201
# @expect header Content-Type contains application/json
# @expect body data.id exists
# @expect body data.status == active
POST {{BASE_URL}}/widgets
Content-Type: application/json

{"name": "gadget"}
```

Grammar (`# @expect <target> <predicate>`):

- `status <int>` — exact status
- `header <name> equals|contains <value>` — case-insensitive header check
- `body <path> exists` — `<path>` uses the response-chaining JSONPath subset
- `body <path> ==|!=|contains <value>`

## Environment files

freight.ml walks up from the `.http` file's directory and merges, in order:

1. `.env`
2. `.env.<active_env>` (if an active environment is set)
3. `.env.local`

Later files win. Unknown `{{variables}}` are left unchanged.

```sh
# .env
BASE_URL=https://api.example.com

# .env.local (gitignore this)
PASSWORD=hunter2
```

## Dynamic values

Beyond `.env` files, `{{…}}` also resolves:

- `{{$env.NAME}}` — the OS environment variable `NAME`
- a bare `{{VAR}}` falls back to the OS environment when it is absent from the
  `.env` files (so secrets already in your shell need no `.env` entry)
- `{{$uuid}}` — a random v4 UUID
- `{{$timestamp}}` — Unix epoch seconds
- `{{$isoTimestamp}}` — ISO-8601 UTC, e.g. `2026-07-03T12:00:00Z`
- `{{$randomInt}}` — a random integer in `[0, 1000)`
- `{{$randomInt:a:b}}` — a random integer in `[a, b)`

Precedence, first match wins: generated values → `$env` → response chaining →
file variables → `.env` files → OS-environment fallback. A reference that resolves nowhere is
reported as an unresolved variable and the request fails fast.

## Cookies

Each `.http` buffer gets its own curl cookie jar for the session, automatically.
A response's `Set-Cookie` is stored and replayed on later requests from the same
buffer — so a login-then-call flow against a cookie-session API just works, no
syntax required. The jar is per-buffer and cleared when the process restarts.

## Response chaining

Named request responses are addressable from later requests via
`{{name.response.body.<path>}}` and `{{name.response.headers.<header>}}`. Body
paths support nested objects and arrays:

```http
# @name login
POST {{BASE_URL}}/auth
Content-Type: application/json

{"user": "me"}

###

GET {{BASE_URL}}/orders/{{login.response.body.data.items[0].id}}
Authorization: Bearer {{login.response.body.token}}
```

Paths use dotted keys, `[n]` or `.n` array indices, and resolve lazily against
the stored response. A path that is missing or points at a non-scalar reports as
an unresolved variable — the request fails fast instead of shelling out to curl.

A body that isn't JSON (say, a token endpoint that returns a bare string) is
available whole, trimmed, as `{{name.response.body}}`:

```http
# @name auth
POST {{BASE_URL}}/token

###

GET {{BASE_URL}}/me
Authorization: Bearer {{auth.response.body}}
```

When a reference can't be resolved, the error says why, one line per variable:
no stored response under that name (it wasn't run, or `:FreightRestart` cleared
it), a non-JSON or empty body, a missing key or index (with the keys or length
available where the path stopped), or a missing header (with the headers present).

## Architecture

freight.ml uses three cleanly separated layers:

**Pure library** (`lib/`) — parsing, environment substitution, curl argument building, response parsing and rendering, response chaining. No IO dependencies beyond Stdlib file reads for `.env` loading.

**Effect boundary** (`bin/freight_effect.ml`) — domain-level OCaml 5 effect handlers with typed wrappers. Handler code performs effects like `current_buffer`, `run_curl`, and `load_env` without knowing which runtime interprets them.

**Eio runtime** (`bin/freight_runtime.ml`, `bin/nvim_rpc.ml`) — the production effect interpreter backed by Eio for concurrency, subprocess execution, and msgpack RPC over stdin/stdout.

This separation means handler logic reads like ordinary OCaml:

```ocaml
let freight_run state =
  let buf, source, cursor_line = current_source () in
  match resolve_request state source cursor_line buf with
  | Error (`Parse err) -> (* show error *)
  | Error `No_request -> (* show error *)
  | Ok request ->
    let loading_buf = Freight_effect.show_scratch ~name ~filetype ~lines in
    Freight_effect.fork "FreightRun" @@ fun () ->
      match Freight_effect.run_curl invocation with
      | Error msg -> (* update scratch with error *)
      | Ok raw -> (* parse response, update scratch, set keymaps *)
```

No `Deferred.t`, no `let%bind`, no `don't_wait_for`. A fake test interpreter can run the same handler code without Neovim, curl, or Eio.

## Development

```sh
# Build
dune build

# Run all tests
dune build @test/runtest

# Run only the property-based tests
dune exec test/test_qcheck.exe

# Run with more QCheck examples
dune exec test/test_qcheck.exe -- --verbose
```

CI runs on every push and pull request via GitHub Actions (OCaml 5.2, ubuntu-latest).

## Project layout

```
lib/        Pure OCaml library (no Eio/Async dependency)
  ast.ml        Core domain types: method_, request, response, parse_error
  parser.ml     Angstrom parser for .http files
  env.ml        .env file loading and {{variable}} substitution
  executor.ml   Pure curl invocation builder
  resolve.ml    Request resolution: cursor selection + env substitution
  response.ml   Curl output parsing and response rendering
  chaining.ml   JSON path extraction and env injection for named requests
  buffer.ml     Neovim buffer name helpers

bin/        Neovim plugin executable
  freight_effect.ml   OCaml 5 effect definitions + typed wrappers
  freight_runtime.ml  Production Eio effect interpreter
  nvim_rpc.ml         Msgpack RPC transport over Eio
  main.ml             Entry point, command registration, dispatch loop
  handlers.ml         Direct-style command handlers (open/run/env/inspect/view)
  scratch.ml          Scratch buffer operations
  request_view.ml     Pure rendering for inspect/error/env display
  state.ml            Mutable plugin state

test/
  test_freight.ml       OUnit2 example-based tests (51 tests)
  test_qcheck.ml        QCheck2 property-based tests (30 properties)
  test_handlers.ml      Handler integration tests via fake effect interpreter
  test_runtime_fake.ml  Deterministic effect interpreter for testing

plugin/freight.lua    Neovim command definitions and autostart autocmd
lua/freight.lua       Job management and RPC channel helpers
```
