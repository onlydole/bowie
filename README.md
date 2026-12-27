<p align="center">
  <img src="assets/bowie-hero.png" alt="bowie — daily diagnostics and precision cleanup, written in Blood" width="100%" />
</p>

<h1 align="center">bowie</h1>

<p align="center">
  <strong>Reclaim gigabytes of disk space, clear leftover app junk, and monitor Mac &amp; Linux health in seconds — safely.</strong><br />
  Previewed first &middot; Trash-safe &middot; 1.69 ms startup &middot; 1.71 MB single binary &middot; zero telemetry &middot; written in <a href="https://github.com/anomalyco/blood">Blood</a>.
</p>

<p align="center">
  <a href="#benchmarks">Benchmarks</a> &bull;
  <a href="#safety-architecture">Safety Proof</a> &bull;
  <a href="#commands">Commands</a> &bull;
  <a href="#install">Install</a> &bull;
  <a href="#platform-matrix">Platform Matrix</a>
</p>

---

> Named after the **Bowie-Dick test** — a daily diagnostic check that verifies every line is clear of blockages before work begins.

**Bowie** helps you recover gigabytes of wasted storage, clear stale build folders (`node_modules`, `target`, `.venv`), uninstall macOS apps along with their leftover caches, and inspect live system health from a fast arrow-key TUI or scriptable CLI — without ever risking protected files or sending telemetry. Inspired by [MacPaw/cleanmymac-cli](https://github.com/MacPaw/cleanmymac-cli) and [tw93/Mole](https://github.com/tw93/Mole), built in pure [Blood](https://github.com/anomalyco/blood) with zero external packages and zero `unsafe`.

<p align="center">
  <a href="https://github.com/onlydole/bowie/releases/download/v1.0.0/bowie-launch.mp4"><img src="assets/bowie-storyboard.png" alt="Watch the 24s 1080p60 bowie launch film" width="100%" /></a>
</p>

<p align="center">
  <a href="https://github.com/onlydole/bowie/releases/download/v1.0.0/bowie-launch.mp4">▶ Watch the 24s 1080p60 Launch Film (MP4)</a>
</p>

```text
╭─ bowie status ─────────────────────────────────────────────────────────╮
│  Health ● 100 Excellent  macbook-air · macOS · up 3d 14h               │
├────────────────────────────────────────────────────────────────────────┤
│  CPU     █████░░░░░░░░░░░░░   24.8%  load 1.84 / 1.62 (10c)            │
│  MEM     ██████████░░░░░░░░   54.1%  17.3 GB / 32.0 GB (normal)        │
│  DISK    █████████░░░░░░░░░   48.2%  482 GB used · 518 GB free         │
│  POWER   86% (on battery · 42 cycles · 100% cap · Normal)              │
├────────────────────────────────────────────────────────────────────────┤
│  TOP PROCESSES                                                         │
│  WindowServer                     18.4%  pid 142                       │
│  bowie                            12.1%  pid 4821                      │
│  mdworker_shared                   6.3%  pid 908                       │
╰────────────────────────────────────────────────────────────────────────╯
```

---

## Benchmarks

Every number below was measured directly on an **Apple Silicon MacBook Air** (`arm64`, 10 cores, 32 GiB RAM, Blood `0.0.25`, default release build):

| Metric | **bowie** (Blood) | CleanMyMac CLI | Mole (`mo`) |
|---|---:|---:|---:|
| `--version` startup (median, 5 runs) | **1.69 ms** | 21.42 ms (`12.7×` slower) | 71.32 ms (`42.3×` slower) |
| Peak RSS (`--version`) | **2.56 MB** | 11.40 MB (`4.5×` higher) | 6.72 MB (`2.6×` higher) |
| Binary footprint | **1.71 MB** (1 executable) | 1.74 MB | 18.6 KB shell + script tree |
| Linked dynamic libraries (`otool -L`) | **1** (`libSystem.B.dylib`) | — | bash + external CLI deps |
| `analyze` 10,000 files / 500 dirs | **35.3 ms** (`3.52 MB` RSS) | — | — |
| `slim` scan across 49 `/Applications/*.app` | **51.1 ms** (`3.65 MB` RSS) | — | — |
| External packages / `unsafe` / GC | **0 / 0 / 0** | — | — |

<details>
<summary>Measurement details</summary>

- `bowie` binary: `1,712,978` bytes (`Mach-O 64-bit executable arm64`), linking only `/usr/lib/libSystem.B.dylib`.
- `analyze` benchmark: synthetic tree of `10,000` × `1,024`-byte files across `500` directories (`10,240,000` logical bytes), median of 3 runs via `/usr/bin/time -l`. Native Apple C `du -sk` measured `28.0 ms` (`1.49 MB` RSS) on the same tree without JSON output, hardlink deduplication, or safety filtering.
- `slim` benchmark: scanned all 49 `/Applications/*.app` bundles in pure Blood without shelling out to `lipo`, detecting 4 universal binaries totaling `132.3 MB` of reclaimable `x86_64` slices (independently verified against `lipo -info`).

</details>

---

## Safety Architecture

Cleanup tools touch real user data. Bowie enforces safety at **compile time** using Blood's module visibility and algebraic effect system — not just runtime conventions:

### 1. Zero telemetry by construction
Bowie's `main()` provides only filesystem, environment, stdio, clock, and bounded process capabilities. Neither `std.sys.Net` nor `std.sys.Dns` is provided anywhere in the program:

```blood
pub fn main() -> u8 {
    // Capability-minimal host wiring: NO Net, NO Dns! Zero telemetry enforced at root.
    provide {
        std.sys.SystemFs,
        std.sys.SystemEnv,
        std.sys.SystemStdio,
        std.sys.Clock.Live,
        std.sys.SystemProcess,
    } {
        let args: Vec<str> = std.os.args()
        ...
    }
}
```

### 2. Sealed `ValidatedPath` deletion proof
Every deletion sink in `src/safety.blood` accepts only a `ValidatedPath` whose constructor is private to `namespace bowie.safety`. Callers cannot construct one without passing all 6 validation layers:

1. **Lexical & Control-Byte Rejection** — rejects empty paths, relative paths, `..` traversal segments, ASCII C0/DEL control bytes, and C1/bidi spoofing sequences.
2. **APFS Case-Folding & Firmlink Canonicalization** — normalizes `/System/Volumes/Data/...` firmlinks and symlinked prefixes (such as macOS `/tmp` → `/private/tmp`) on **both** target and ignore-list sides.
3. **EDR / MDM / Security Vendor & Credential Protection** — unconditionally blocks CrowdStrike, SentinelOne, Jamf, 1Password, Keychains, `~/.ssh`, `~/.gnupg`, `~/.aws`, `~/.kube`, Poetry virtualenvs, JetBrains Local History, and live PowerLog databases.
4. **Parent & Descendant Ignore Enforcement** — refuses to delete any directory that contains a whitelisted child or glob match, and always protects Bowie's own config and audit log directories.
5. **Disjoint Container Validation** — refuses symlinked cleanup containers (`lstat` + canonical `$HOME` containment) and excludes dedicated child targets from parent sweeps so deselecting a child always protects it.
6. **Anti-TOCTOU Execution Boundary** — re-resolves parent directories, re-verifies `FileId` (`dev`/`inode`), blocks cross-device mounts (`st_dev` check), routes `installer` and `uninstall` through native macOS `/usr/bin/trash` (with collision-free fallback and FreeDesktop `.trashinfo` on Linux), and logs every action to an `0600` JSONL audit log.

Verified with **20 unit/integration tests** (`MemFs` + macOS/Linux fixtures), **200/200 property-based fuzz seeds** (`std.Tape`), and **`0` Blood lint findings**.

---

## Commands

Run `bowie` with no arguments on a TTY to open the interactive Blood Crimson menu, or invoke any command directly:

```bash
# Preview reclaimable caches without touching disk
bowie clean --dry-run

# Interactively review and purge old project artifacts (node_modules, target, .venv, ...)
bowie purge --days 7

# Interactive disk usage explorer (d <N> moves to Trash with confirmation)
bowie analyze ~/Projects

# Live system health dashboard (auto-emits JSON when piped!)
bowie status
bowie status --watch
bowie status | jq '.health_score'

# Inspect macOS universal binaries for reclaimable x86_64 slices (read-only, no lipo)
bowie slim

# Find and move leftover installers (.dmg, .pkg, .iso, .deb, .rpm) to Trash
bowie installer --dry-run

# Interactive macOS app uninstaller (handles binary bplist00 Info.plist, Trash by default)
bowie uninstall
bowie uninstall --list

# Safe system maintenance (DNS + QuickLook/font caches; snapshot thinning opt-in only)
bowie optimize --dry-run

# Manage protected ignore rules (also honors legacy ~/.config/mole/whitelist)
bowie ignore add ~/Library/Caches/my-important-cache
bowie ignore list

# Inspect 0600 JSONL operation audit history & settings
bowie history
bowie config --set-age-days 14

# Generate shell completions
bowie completion zsh > _bowie
```

Every command supports `--json`, `--no-color`, and `--binary` (IEC `KiB`/`MiB`/`GiB`). British spelling `bowie analyse` works too.

---

## Install

### Build from source (macOS & Linux)

Requires the [Blood](https://github.com/anomalyco/blood) compiler (`0.0.25`+):

```bash
git clone https://github.com/onlydole/bowie.git
cd bowie
make install
```

Or build directly without `make`:

```bash
blood build -o bowie
./bowie --version
```

### Verify locally

```bash
make verify
# Runs:
#   blood check --all-errors
#   blood test --show-output
#   blood test -k "property fuzz" --seeds 200
#   blood lint
#   blood build -o bowie
```

---

## Platform Matrix

| Feature | macOS (Apple Silicon & Intel) | Linux (`x86_64` & `arm64`) |
|---|---|---|
| `clean` (system, dev, AI, browser caches) | Full (`~/Library/*`, Homebrew, Xcode, browsers, AI tools) | Full (`~/.cache/*`, dev tools, browsers, AI tools) |
| `purge` (build artifacts + git-tracked & secret guards) | Full | Full |
| `analyze` (hardlink-deduped interactive explorer) | Full | Full |
| `status` (health score, CPU, memory, disk, processes) | Native (`vm_stat`, `sysctl`, `pmset`, `ioreg`, `top`, APFS `df`) | Native (`/proc/stat` delta, `/proc/meminfo`, `/proc/uptime`, thermal) |
| `slim` (Mach-O universal fat-binary inspector) | Native pure-Blood parser (read-only) | Reports macOS-only cleanly |
| `uninstall` (binary `bplist00` + leftovers + Trash) | Native (`/usr/bin/plutil`, `/usr/bin/trash`) | Reports macOS-only cleanly |
| `installer` (Trash-first cleanup) | Native (`/usr/bin/trash` + safe fallback) | Native FreeDesktop Trash + `.trashinfo` |
| `optimize` (bounded safe tasks) | DNS + QuickLook cache (snapshots strictly opt-in) | DNS + `fc-cache` |

---

## Credits & Inspiration

Bowie stands on the shoulders of:
- **[MacPaw/cleanmymac-cli](https://github.com/MacPaw/cleanmymac-cli)** — clean command taxonomy and developer cache coverage.
- **[tw93/Mole](https://github.com/tw93/Mole)** — battle-tested macOS safety rules, EDR protection tables, artifact guards, and health scoring model.
- **[anomalyco/blood](https://github.com/anomalyco/blood)** — the language, algebraic effect system, and property-testing VM that make compile-time safety proofs effortless.

MIT License — see [LICENSE](LICENSE).
