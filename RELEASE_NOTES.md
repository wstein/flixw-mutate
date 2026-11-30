# v0.1.0

Published as [v0.1.0](https://github.com/wstein/flixw-mutate/releases/tag/v0.1.0).

The first release provides `./flixw mutate` for functional Flix code. It uses mutant
schemata, baseline coverage to select tests, and test ordering within a run.
`--no-selection`, `--no-order`, `--timeout-ms` and `--fail-on-survived` control the run.
The report distinguishes killed, survived, not covered and timeout mutants; see the
[README](README.md) for report and scoring semantics.

Datalog mutation is available through the engine API for dropping a rule, fact or
body atom, with invalid and equivalent outcomes in addition to the functional
outcomes. It has no command-line option. Lattices are not covered.

Engine fixtures have been tested with Flix 0.79.0, 0.80.0 and 0.81.0. Other compiler
versions and Windows remain untested. Java 21 and a flixw compiler lock are required.
The SDK kit is embedded at the source revision in `sdk-source.properties`; no SDK
release is required for this plugin release.

The release assets are
[`plugin.jar`](https://github.com/wstein/flixw-mutate/releases/download/v0.1.0/plugin.jar)
and [`SHA256SUMS`](https://github.com/wstein/flixw-mutate/releases/download/v0.1.0/SHA256SUMS).
Follow the [installation commands](README.md#install-v010).
