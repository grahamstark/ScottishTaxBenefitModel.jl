# Data and settings (prototype, branch `data-prototype`)

Two questions, each answered in one place:

| Question | Answered by | Configured in |
|---|---|---|
| Where does dataset X come from? | `DataStore.datadir("X")` (src/DataStore.jl) | `Datasets.toml` (what exists), `LocalPreferences.toml` (this machine) |
| What are the default run settings? | `RunSettings.setting_default` | `settings/defaults.toml` |

## Datasets

Every dataset is a directory (`scottish-frs-data`, `augdata`, ...) with an entry in `Datasets.toml`:

```toml
[scottish-frs-data]
tier = "restricted"                 # or "public"
version = "0.1.7"                   # the data's version, not the package's
synthetic = "scottish-synthetic-data"
sha256 = ""                         # of the .tar.gz; checked on install
url = ""                            # access-controlled download location
```

- **public**: anyone may have it (published statistics, example and synthetic data).
  Served as an ordinary lazy Julia artifact, so it installs with the package.
- **restricted**: derived from licensed record-level data. Never in `Artifacts.toml`,
  never at a public URL.

Code asks for data only through `datadir` / `datafile` (or the old `qualified_artifact`,
which now just calls `datadir`):

```julia
datafile( "augdata", "indexes.tab" )
datadir( "scottish-frs-data" )
```

### Where `datadir` looks

1. **A local data directory**, if set: then `dir/<name>` for every dataset, nothing else.
2. **public**: the artifact, downloaded on first use.
3. **restricted**: an installed copy; else an old artifact already on this machine
   (used, never downloaded: keeps existing installs working); else the dataset's
   synthetic stand-in, with a warning saying how to get the real data.

To see what it's doing, without downloading anything:

```julia
using ScottishTaxBenefitModel
DataStore.data_status()
```

### Working with local data (replaces SCOTBEN_DATA_DEVELOPING / SCOTBEN_ARTIFACT_DIR)

```julia
DataStore.use_local_data( "/mnt/data/ScotBen/artifacts-new-incomes" )  # saved for this project
DataStore.use_installed_data()                                        # back to normal
DataStore.with_local_data( "/mnt/data/ScotBen/artifacts" ) do         # just for this block
    ...
end
```

`use_local_data` writes `local_data_dir` to the active project's `LocalPreferences.toml`.
It's read at run time, so switching needs no recompilation. `Pkg.test()` sees it too.

### Giving someone the restricted data

Either they download with a token you gave them:

```julia
DataStore.install_data( "scottish-frs-data"; token = "..." )   # uses `url` from Datasets.toml
```

or you send them the file (email, shared drive, browser download — the route least
likely to be blocked by security software) and they run:

```julia
DataStore.install_data_from_file( "scottish-frs-data-v0.1.7.tar.gz" )
```

Both check the sha256 in `Datasets.toml` and unpack into the package's scratch space
(`~/.julia/scratchspaces/<ScotBen uuid>/data/`), which survives package updates.

## Settings

`Settings()` takes its defaults from `settings/defaults.toml`, shipped with the package.
Previously they were Preferences in `Project.toml`, which only apply when ScotBen is
itself the active project: in Pluto, the web server or MicrosimTraining, `Settings()`
silently used the fallbacks written in RunSettings.jl instead (`to_y = 2024`,
precomputed weights, all data years, ...). Now it's the same everywhere.

A run that needs different settings sets them on the `Settings` object, as now.

## Not done yet

- Publishing: `Utils.make_artifact` and `scripts/create_full_artifacts_set.jl` still use
  the old naming and the `SCOTBEN_DATA_VERSION`/`SCOTBEN_DATA_DEVELOPING` variables.
  Next step: a `publish_dataset(name)` that packs a directory, records its sha256 in
  `Datasets.toml`, and uploads public ones to GitHub Releases (one name, all platforms).
- Republishing the public datasets as `<name>-v<version>` and removing the old
  unix/windows entries from `Artifacts.toml`.
- Deciding where restricted files live (private GitHub release with per-user tokens,
  or a password-protected server) and filling in `url`.
- `Definitions.load_data_path` / `etc/config.json` (raw FRS location for data builds) could
  become a second preference beside `local_data_dir`.
- Some constants read `augdata` at precompile time (`LA_NAMES`, `HISTORIC_BENEFITS`,
  `DEFAULT_BRMA_2021`). Harmless since augdata is public, but they'd be better as functions.
