# Soff

[中文文档](README_CN.md)

High-performance binary diff engine for IDA Pro. Exports function features from IDA databases and compares them using 40+ heuristics to identify matching, modified, and unmatched functions across binary versions. Soff also exposes diff results through a local MCP server so agentic tools can query matches, unmatched functions, assembly diffs, and pseudocode diffs.

![Analyze View](img/analyze.png)

## Components

| Component | Description |
|-----------|-------------|
| `soff.dll` / `.so` / `.dylib` | IDA Pro plugin (built against IDA SDK 9.5 by default) |
| `soff_cli` | Command-line diff tool |
| `soff-desktop` | Standalone result viewer (Tauri app) |
| `soff-mcp` | Model Context Protocol server: stdio via `soff_cli mcp`, or HTTP launched from the desktop app |

## Installation

Copy the plugin to your IDA plugins directory:

```
# Windows
copy soff.dll "%IDADIR%\plugins\"

# Linux
cp soff.so "$IDADIR/plugins/"

# macOS
cp soff.dylib "$IDADIR/plugins/"
```

## Usage

### IDA Plugin

After loading the plugin, a top-level **Soff** menu appears in IDA's menu bar:

| Menu Item | Description |
|-----------|-------------|
| **Export current IDB** | Export the current database's function features to a `.sqlite` file |
| **Diff SQLite databases** | Compare two exported `.sqlite` files and produce a `.soff` result |
| **Load Diff Results** | Load a previously saved `.soff` result into the chooser |
| **Save Diff Results As** | Save current diff results to a new `.soff` file |
| **Import Diff Results** | Apply a `.soff` result to the current IDB: rename functions, import types/comments/prototypes from the matched binary |
| **Local Function Diff** | Compare two functions within the same IDB. Generates an HTML diff (text, native graph, or microcode graph) and opens it in the browser |

---

#### Export current IDB

| Field | Description |
|-------|-------------|
| **Output SQLite** | Path for the exported `.sqlite` database |
| **From address** | Start address for export range (default: beginning of binary) |
| **To address** | End address for export range (default: end of binary) |

| Option | Description |
|--------|-------------|
| **Use decompiler** | Export Hex-Rays pseudocode. Enables pseudocode-based heuristics during diff. Requires Hex-Rays license |
| **Export microcode (slow)** | Export Hex-Rays microcode IR. Enables microcode-based matching but significantly increases export time |
| **Exclude library/thunk/nullsub** | Skip library functions, thunk wrappers, and empty stubs |
| **Ignore very small functions** | Skip functions with fewer than 4 instructions |

---

#### Diff SQLite databases

| Field | Description |
|-------|-------------|
| **Primary SQLite** | The original (baseline) exported database |
| **Secondary SQLite** | The modified (patched/updated) exported database |
| **Result DB** | Output path for the `.soff` result file |
| **Max rows** | Maximum number of match results to produce (default: 1000000) |
| **Timeout seconds** | Maximum time for the diff operation (default: 300s) |

| Option | Description |
|--------|-------------|
| **Enable slow heuristics** | Run computationally expensive heuristics (fuzzy hashing, graph comparison). Recommended for thorough analysis |
| **Enable unreliable heuristics** | Include low-confidence matching algorithms. May produce false positives |
| **Enable experimental heuristics** | Use experimental matching strategies still under development |

---

### Desktop Viewer

Open a `.soff` result file to browse matches interactively.

![Soff Results](img/soff.png)

![Graph View](img/graph.png)

---

### CLI

```bash
# Export an IDA database (or raw binary) to a .sqlite feature database.
# Drives IDA in headless mode; requires the Soff plugin in the IDA plugins
# directory. IDA is located via --ida, $IDADIR, or PATH.
soff_cli export app.i64 --out app.sqlite
soff_cli export app.exe --ida /opt/ida --microcode

# Diff two inputs end to end. Each input may be an .i64/.idb database, a raw
# binary (both exported through headless IDA first), or a .sqlite export.
soff_cli diff old.i64 new.i64 --out results.soff
soff_cli diff primary.sqlite secondary.sqlite --out results.soff

# Diff two existing exports directly
soff_cli diff-db primary.sqlite secondary.sqlite --out results.soff

# View summary
soff_cli inspect-db results.soff

# Serve MCP tools over stdio (newline-delimited JSON-RPC 2.0)
soff_cli mcp
```

Headless export options: `--no-decompiler`, `--microcode`,
`--no-exclude-library-thunk`, `--ignore-small-functions`, `--from <addr>`,
`--to <addr>`, `--export-dir <dir>` (diff only). `--export-timeout <sec>`
is an optional safety cap — by default the CLI waits for IDA indefinitely,
which is what you want for large databases.

---

### MCP Server

Soff ships MCP (Model Context Protocol) servers that expose `.soff` result data
and source database details to agentic tools through four read-only tools:

| Tool | Description |
|------|-------------|
| `soff_diff_results` | Query matched function pairs by match type, limit, and offset |
| `soff_diff_unmatched` | Query unmatched primary or secondary functions |
| `soff_diff_asm` | Generate a unified assembly diff for a matched function pair |
| `soff_diff_pseudo` | Generate a unified pseudocode diff for a matched function pair |

**CLI (stdio)** — run the server directly from the command line:

```
soff_cli mcp
```

It speaks newline-delimited JSON-RPC 2.0 on stdin/stdout, which is what stdio
MCP clients expect. Register it with an MCP-capable assistant by pointing it at
the `soff_cli` executable, e.g. for ZCode / Claude Desktop / Cursor:

```json
{
  "mcpServers": {
    "soff": {
      "command": "/path/to/soff_cli",
      "args": ["mcp"]
    }
  }
}
```

**Desktop (HTTP)** — the desktop app can also start a local Streamable HTTP
server for agentic workflows. By default it listens on:

```text
http://127.0.0.1:11339/mcp/
```

Both servers expose the same tools, so agents can query matches, unmatched
functions, and assembly/pseudocode diffs without scraping the desktop UI.

## IDA Chooser Fields

Results appear in the "Soff Diff Results" chooser:

| Column | Description |
|--------|-------------|
| **Type** | Match confidence: `best`, `partial`, or `unreliable` |
| **Ratio** | Similarity score 0.0–1.0. 1.0 = identical |
| **Primary** | Function address in the primary binary |
| **Primary name** | Function name in the primary binary |
| **Secondary** | Function address in the secondary binary |
| **Secondary name** | Function name in the secondary binary |
| **Description** | The heuristic that produced this match |

### Match Types

| Type | Meaning |
|------|---------|
| `best` | High confidence. Hash-based or ratio = 1.0 |
| `partial` | Medium confidence. Structural similarity detected |
| `unreliable` | Low confidence. May be false positive |

### Heuristics (Description column)

**Best:**
`Same RVA and hash` · `Same order and hash` · `Bytes hash` · `Same cleaned assembly` · `Same cleaned pseudo-code` · `Same cleaned microcode` · `Equal assembly or pseudo-code` · `Same RVA` · `Same address, nodes, edges and mnemonics`

**Partial:**
`Same compilation unit` · `Same KOKA hash and constants` · `Same constants` · `Same rare KOKA hash` · `Same rare MD Index` · `Same MD Index and constants` · `Similar pseudo-code and names` · `Pseudo-code fuzzy hash` · `Partial pseudo-code fuzzy hash` · `Same nodes, edges, loops and strongly connected components` · `Same graph` · `Same high complexity` · `Same rare assembly instruction` · `Same rare basic block mnemonics list` · `Topological sort hash` · `Import names hash`

## Build

```bash
# Native (plugin + CLI)
xmake config --ida_plugin=y -y
xmake build -y

# Desktop app
cd desktop && bun install && bun run tauri build
```

The plugin is built against IDA SDK 9.5 by default. The SDK is not committed:
run `sh scripts/fetch-ida-sdk.sh` once to download the pinned snapshot into
`ida-sdk-95-main/` (CI does this automatically). Build against the SDK that
matches your IDA version; to target an older IDA, select the vendored 9.3 or
9.4 SDK:

```bash
xmake config --ida_plugin=y --ida_sdk=ida-sdk-94-main/src -y
# or: sh scripts/build.sh --ida-plugin --ida-sdk ida-sdk-94-main/src
# or: pwsh scripts/build.ps1 -IdaPlugin -IdaSdk ida-sdk-94-main/src
```

One-command build scripts are also available. They build Soff, copy `soff_ffi`
into the Tauri resources directory, then build the desktop app:

```bash
# Windows
pwsh scripts/build.ps1

# macOS / Linux
sh scripts/build.sh
```

Pass `--ida-plugin` to also build the IDA plugin target.

## License

MIT
