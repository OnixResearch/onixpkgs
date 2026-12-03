# Agent Notes

## Scope

onixpkgs holds package definitions: derivations, source pins, and package-local patches and tests. Service modules, machine configuration, inventories, and secrets belong to consumers such as onix-core.

## Package rules

- Name each directory under `pkgs/` after its attribute. `overlay.nix` calls every `pkgs/<name>/default.nix` with `final.callPackage`.
- Refer to another onixpkgs package through a callPackage argument, never by path. `callArgs` in `overlay.nix` maps renamed arguments, such as herdr's `collie`.
- Do not give a package function a default that reaches into a flake input. Pass inputs through `callArgs`.
- Do not bake consumer data, such as machine inventories or secrets, into a package here. Such packages stay with their consumer.
- Keep patches inside the package directory they apply to.
- A package with `src = ./.` or `lib.cleanSource ./.` hashes its whole directory, including `default.nix`. Any edit there rebuilds the package and every closure that contains it.
- `pkgs/lemonade-server/default.nix` must accept either `lemond` or `lemonade-router` as the daemon binary name. Upstream changed names across releases, so install both aliases.
- nix-update bumps only `version` when a package pins a literal `rev = "<commit>"`. Template tag revisions (`rev = "v${version}"`) or refresh the source and dependency hashes by hand.
- `pkgs/iroh-ssh` carries `iroh-ssh-connection-type-evidence.patch`. After a version bump, confirm the patch still applies and that `checks.<system>.iroh-ssh-child-status` passes.
- `pkgs/mesh-llm-headless` is onixos's headless Mesh LLM build, and onixos's guard reads its `share/mesh-llm` provenance. Coordinate any change to it with onixos. It is a different build from `pkgs/mesh-llm`.
- `lib/` holds functions exported under `lib`. They take the package set from the caller and must not import nixpkgs themselves.

## Checks

- Build a changed package with `nix build .#<name>`. Run `nix build .#checks.<system>.formatting` for the treefmt formatting and lint check.
- `nix flake check -L` builds every exported package, including the ROCm llama.cpp builds and the DeepSeek draft conversion. Run it before claiming the whole set builds.
- Run `nix fmt` to apply the formatters. Formatting a file inside a `src = ./.` package changes that package's derivation.
- After changing `lib/kache-nix-rust.nix`, build `checks.x86_64-linux.kache-nix-rust-wrapper-contract`.

## Consumers

- onix-core follows this flake's `nixpkgs`, `llm-agents`, `wrappers`, and `treefmt-nix` inputs from its own lock. Before merging a package change, evaluate the onix-core machines that use the package.
- site (`celld`), trellis (`tracey`), aspen (`kache` and `lib.kacheNixRust`), and onixos (`iroh-ssh` and `mesh-llm-headless`) also use this flake. A package change reaches them when they relock `onixpkgs`. aspen and onixos pin a revision in the input URL, so they need a URL edit.
- Do not push or publish unless explicitly requested. When a push of `main` is requested, push it to both remotes: `origin` on GitHub, which consumers fetch, and the private Radicle remote `rad` (`rad:z4HzpZp4taChnHMVL3gtMjF1iesp1`), for example `jj git push --remote rad --bookmark main`.

## Lifecycle

Use native Cairn under `.cairn/`.

## Cross-Repo Rising-Tide Mandate

- **Never work around upstream bugs locally — fix them upstream:** Whenever an experiment, workflow, or integration uncovers a bug, missing primitive, performance bottleneck, or ergonomic gap in any of our repositories (`OnixResearch/*`, `onixcomputer/*`, `brittonr/*` — including `lattice`, `kiln`, `mneme`, `cairn`, `vein`, `octet`, `noble-lang`, `onix-core`, `OnixOS`, `rsi-lab`, and all `*-lab` repos), spawn a dedicated swarm worker (with a narrow Kiln claim) to fix it upstream in that repository with regression tests and merge to `main`, then immediately update the consuming repository and verify end-to-end.
- **No silent local workarounds:** Do not leave permanent monkey-patches or copy-pasted fallbacks in one repo for defects that belong in another owned repo; every improvement compounds across the entire ecosystem (*rising tides raise all ships*).

## Lattice-First Orchestration Mandate

- **Orchestrate multi-step & multi-lab workflows in Lattice (`*.ncl`), not Python or Bash glue:** Whenever a workflow chains two or more stages, invokes multiple `OnixResearch/*-lab` or fleet binaries, fans out parallel checks/arms, or branches on pass/fail/promotion gates, author and run it as a typed **Lattice Nickel DAG (`*.ncl`)** via `lattice` (calling compiled Rust CLIs directly from Lattice nodes, using native `Condition`, `Merge(All)`, and `Merge(First)` edges) rather than writing sequential Python or Bash orchestrator scripts.
- **Keep leaf helpers thin and atomic:** Python or shell scripts are strictly for single-node atomic compute/adapters (e.g., thin JSON formatting, GPU worker kernels, or single-stage unit logic), never for multi-stage pipeline orchestration, ad-hoc retry loops, or stringing together multiple lab tools.
- **Fix Lattice upstream when orchestration hits a gap:** If a workflow cannot be expressed cleanly in Lattice (e.g., missing node policy, timeout/resume behavior, or conditional merge edge case), apply the **Cross-Repo Rising-Tide Mandate** — fix it upstream in `OnixResearch/lattice` with regression tests and merge to `main` instead of falling back to Python/Bash orchestration.
