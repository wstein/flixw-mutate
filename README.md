# flixw-mutate

Mutation testing for [Flix](https://flix.dev) projects, as a [flixw](https://github.com/wstein/flixw) plugin (`./flixw mutate`). Status: first version of the engine for functional code (design option 4, mutant schemata); Datalog mutation (option 6) has a first stage in the engine API (drop rule, drop fact, drop body atom; see below), no command-line option. Start with the [design document](docs/design/DESIGN.md). A typeset PDF is built by CI (`docs` workflow, `design-pdf` artifact) or locally with `sh scripts/docs.sh`.

The plugin runs on Java 21 and consumes flixw ABI version 1.
See [release notes](RELEASE_NOTES.md) for the v0.1.0 scope.

## Install v0.1.0

The following commands apply after the owner publishes the `v0.1.0` release with
`plugin.jar` and `SHA256SUMS`. Run them in a flixw project with a compiler lock:

```sh
curl --fail --location --output SHA256SUMS \
  https://github.com/wstein/flixw-mutate/releases/download/v0.1.0/SHA256SUMS
./flixw plugin install mutate 0.1.0 \
  https://github.com/wstein/flixw-mutate/releases/download/v0.1.0/plugin.jar \
  --sha256 "$(awk '$2 == "plugin.jar" {print $1}' SHA256SUMS)"
./flixw mutate --version
./flixw mutate --help
./flixw mutate
```

`SHA256SUMS` supplies the digest of the published JAR; no digest is available until
that artifact has been built. The JAR declares `Flixw-Plugin-Command: mutate`, so installation enables the short
`./flixw mutate` command. `./flixw plugin mutate` remains available if a compiler
command owns that name. The SDK classes are embedded, so installation does
not require a separate SDK release.

The install records the exact build in the project's `.flixw/lock.toml` when one exists.
That record chooses an already-installed artifact; it never downloads a plugin by itself.

## Build

The plugin embeds the SDK module `kit` from the exact source revision in
`sdk-source.properties` (`repository`, full `revision`, `module=kit`). Clone that
repository, check out the `revision`, and point `FLIXW_SDK_SOURCE` at the checkout root:

```sh
export FLIXW_SDK_SOURCE=/path/to/flixw-plugin-sdk   # clean checkout at the pinned revision
sh scripts/package.sh 0.1.0
```

`scripts/check-sdk-source.sh` runs first and fails on a wrong HEAD, a missing path, tracked,
untracked or ignored changes under `kit/src` and `kit/resources`, or consumed bytes that differ from
the pinned Git blobs. There is no download or sibling-checkout fallback; CI checks out the same
revision. `dist/plugin.jar` holds the classes of `kit/src` and of this repository's `src/main/java`,
the files of `kit/resources`, the pin as `dev/flixw/plugin/sdk-source.properties` and this
repository's `LICENSE` as `META-INF/LICENSE` (`package.sh` stops if `kit/resources` already has that
file); no SDK JAR is needed at run time. The pin names a commit because the SDK has no release asset
yet. Replacing it with a versioned release asset and its SHA-256 is a separate step.

This writes `dist/plugin.jar` and `dist/SHA256SUMS`; the same source, pin, version and JDK give
the same JAR (the manifest records the JDK as `Created-By`). `sh scripts/test.sh` runs the
source checks (workflow pins, pin guard, packaged contents, plugin contract, paths with spaces,
reproducibility) in a temporary directory, not in `dist/`.
`FLIXW_MUTATE_DIST` overrides the output directory. The owner publishes `plugin.jar`
and `SHA256SUMS` together as immutable release assets. The tag-triggered `release`
workflow builds them from the tagged source and pinned SDK revision; pushing a tag
and publishing the release remain owner operations.

## Shell and report header

`PluginMain` uses the kit for the flixw context (`Context`), the shared exit codes
(`ExitCodes`: 0 success, 1 policy finding, 2 shell or context error) and `Usage` errors. A run
prints a header with the three version levels:

```text
flixw-mutate plugin=<plugin version> sdk=<pinned SDK commit> flix=<FLIXW_COMPILER_VERSION>
```

`plugin` is the JAR's `Implementation-Version`, `sdk` the revision of `sdk-source.properties`
embedded in the JAR, `flix` the flixw ABI variable. Without a lock the compiler variables are
absent: exit 2. Unknown arguments are a shell error (exit 2).
The kit's cache (`KeyedStore`) is embedded but not used yet.

## Mutation run (option 4)

```sh
./flixw mutate [--timeout-ms <ms>] [--no-selection] [--no-order] [--fail-on-survived]
```

The project's `src/**/*.flix` files are mutated, its `test/**/*.flix` files and the `@Test` functions in all
files are the tests. Sites are picked from the typed AST: comparisons (`<`, `<=`, `>`, `>=`, `==`, `!=`),
numeric `+ - * /`, `and`, `or` and `not`. Each site becomes a call into a generated module `FlixwMutant`
(a switch and coverage marker, the Java class `dev.flixw.mutate.Marker` from a small jar handed to the compiler,
called through `unsafe IO`); the operands are not duplicated and the right operand of `and`/`or` stays lazy.
One worker JVM (the project's Java, with the pinned compiler) compiles and loads the rewritten program once.
A baseline run with every switch off records which test evaluates which site. A mutant is a switch number and a
rerun of the tests that evaluate its site, which stops at the first failing test. The tests run by falling
`p / t`: `t` is the duration in the baseline run (under 5 ms counts as 5 ms), `p` the share of earlier mutants of
the same run that the test killed, smoothed as `(kills + 1) / (runs + 2)`; nothing is stored between runs.
`--no-order` runs them in name order. The order changes when a killed mutant ends and which failing test the report
names (it can differ between runs and from a run with `--no-order` or `--no-selection`); it is always a selected
test that fails alone under the mutant. If one test fails under a mutant and another hangs, the mutant is `killed` or
`timeout` by whichever runs first, so the order can turn `timeout` into `killed`; the score counts both alike. Without
a hanging test the outcome of every mutant is the same. A mutant that no test
evaluates is `not covered` (survived without a run). `--no-selection` runs every test for every mutant, for
comparison. The report lists every mutant as `killed`, `survived`, `not covered` or `timeout`, the tests per
mutant (mean, median, maximum) and the test executions against those of a full run (`at most`: computed from the position
in name order of the killing test, an upper bound because the selected tests run in another order and a test before
the killer may fail too; if a selected test that is before the killer in name order did not run, it might hang as well
(a timeout counts all tests) and the bound is all tests; for a timeout the executions are not measured and counted as all selected tests, an upper bound), and the score (killed or timed out, of all mutants). A mutant that exceeds the timeout (default: ten times the
baseline run, at least 2000 ms) ends the worker; the next one loads the program again.

Exit codes: 0 report written, 1 survivors with `--fail-on-survived`, 2 the project does not compile, its tests
fail without a mutation, it has no tests, or a worker failed.

Limits of the run:
- A test counts as failed when it throws. `flix test` (0.79.0) also counts a test with output on stderr as failed;
  the worker does not: a mutant that only makes a test write to stderr survives.
- A schemata run has no `invalid` outcome (Datalog mutants do, below). If the rewritten program does not compile (for example a project module
  named `FlixwMutant`), the run stops with exit 2 and the compiler message.
- The work directory (`flixw-mutate*` in the temporary directory) is removed on exit and on SIGTERM
  (shutdown hook); after SIGKILL it stays. The worker JVM ends when the engine's stdin pipe closes.
- The selection assumes that a test which does not evaluate a mutant's site behaves as in the baseline: tests
  with threads or state shared between tests are not covered by the checks, and the optimiser may merge or move
  calls of the pure-typed switch (the tests compare selected and full runs on two fixtures, no proof). The
  Datalog route (option 6) has no marker: its mutants are applied at the solver.
- Options given twice (`--timeout-ms`, `--no-selection`, `--no-order`, `--fail-on-survived`) are an error; `--fail-on-survived`
  counts `not covered` mutants as survivors.
- `FLIXW_WORKER_JAVA_OPTS` (empty by default) holds JVM options for each worker JVM, split at white space and placed
  before `-cp`: `FLIXW_WORKER_JAVA_OPTS="-Xmx700m -XX:+UseSerialGC"`. Quotes are not interpreted, so an option cannot
  contain white space; an empty or blank value changes nothing. No other JVM gets them, the plugin JVM included;
  `JAVA_TOOL_OPTIONS` would reach every JVM of the run. An option the JVM refuses ends the worker at start with exit 1:
  the run stops with "the worker died: worker exited with code 1" followed by the end of `worker.log`, which holds the
  JVM message. Observed case: on a 4 GiB cgroup shared with other processes, a run holding two worker JVMs was killed
  with exit 137 (out of memory) until the heap was limited this way (work on #28). The value for a machine belongs in
  its own environment, not here.

Datalog hits (engine API `Engine.Config.withDatalog()`, no command-line option yet; first step of option 6, no Datalog mutant
yet): the rules and facts of the constraint sets in `src/` are rows (`RULE`, `FACT`) of the site table, and the baseline run
records which test's solve contained them (level reached, not fired). The worker compiles a hook module with the program and
rewrites the compiled `Fixpoint3.Solver.runSolverInternal` (class-file edit, `SolverPatch`) so that every solve of the
program is recorded; the report adds `datalog sites: ...` and one `not covered` line per rule or fact that no test solved.
A rule is matched to its source by predicate names, so equal signatures in different defs are not told apart: all matching
rows read as reached. Equal fact texts are likewise matched to all rows; a query over a model (`query m select ...` after `solve`) is not recorded, so its rule
reads `not covered`, and so is a `query` directly over a set of facts only (it looks like a query over a model).
If the sources have Datalog rules or facts but the compiled program has no solver class (nothing solves them, or another Flix
version names the class differently), every one reads `not covered` and the engine passes one line starting with `warning:` to
its progress consumer (standard error in the plugin). The hook relies on Fixpoint3 internals: checked on Flix
0.79.0, 0.80.0 and 0.81.0; lattices are not covered.

Datalog mutants (engine API `Engine.Config.withDatalogMutants()`, which includes `withDatalog()`; off by default, no command-line
option yet; first stage of option 6): for each rule one mutant that drops it and one per body atom that drops the atom
(counted over the body atoms only, so guards and functionals stay), for each fact one mutant that drops it. A mutant is not a
rewrite of the program: the patched solver calls `Splice.solve`, which runs the compiled hook function `FlixwDatalog.flixwMutate`
on the constraint set that enters `Fixpoint3.Solver.runSolverInternal`, then the original method. One compile and one load serve all
mutants; a mutant is a few system properties (`flixw.dlm.*`) and a rerun of the tests that solved its rule or fact in the baseline
run (test selection by the hits above, in the test order of the run unless `withoutOrder()`; without selection every test). The outcome of a mutant:
- `killed`: a test fails.
- `invalid`: a solve of the changed set threw (for example a variable that is no longer bound, which Flix 0.79.0 reports as a
  panic in the solver); the mutant is no mutant of the program, is not counted as killed and is left out of the score.
- `equivalent`: all tests pass and the model of every solve equals the model of the baseline (fingerprint of all relations and
  tuples per solve, compared per test; weak mutation: no test can see it); left out of the score.
- `survived`: all tests pass although a model differs. `not covered`: no test solved the rule or fact, or the hook found no
  constraint with that signature or text in the solves of the tests (a fact whose terms are not plain literals, such as `P(1 + 1).`,
  or whose string literal has an escape sequence that Flix prints differently from the source text; the quotes of a plain string
  literal are not part of the match; characters and other literal kinds were not checked).
The report line is `<outcome> file:line:col  rule Head<-Body1,Body2 -> without body atom 2 Body2` (or `-> (removed)`), the
summary gains `, invalid n, equivalent n` when there are such mutants, and the score then reads "except invalid and equivalent
ones". Limits: a rule is found by its signature (head and body atom names), so two source rules with the same signature are one
mutant to the solver (each is dropped or changed in every solve, and both rows report the same outcome); a rule of a query
(`query p select ...`, head `$Result`) is not mutated; negation, guards, functionals, head variables and lattices are not
operators of this stage. A test that throws outside a solve of a changed set (after it, for example on a
result that the mutant emptied) is `killed`. UNKNOWN: Windows, Flix versions other than 0.79.0, 0.80.0 and 0.81.0
(another version may name the solver class differently: no solver class means every rule and fact reads `not covered` and the warning above), provenance
(solves with `runSolverWithProvenance` were not tested), lattices, and whether the plugin's own JVM
behaves as the test JVM does. Compared with the planted mutants of the solver-hook spike (`spikes/solver-hook/mutants.tsv`): 9 of
its 12 (drop rule and drop atom) are compared and equal; the 3 negation flips have no operator here.

Datalog acceptance for [#28](https://github.com/wstein/flixw-mutate/issues/28): run
`sh scripts/test-datalog-acceptance.sh` for the fixture, or add `--material` for the pinned Flix v0.79.0
material at commit `36d923ca325dc466b28c63419667e6026a80f920` (the fetch script verifies
`spikes/common/flix-material.sha256`). The compiler is selected independently: `fetch-flix.sh` defaults to 0.81.0
(SHA-256 `8adc20d60e2a6227aa167782448032eb17a87b5591af7a40c18f3289732c9b74`);
`FLIXW_FLIX_VERSION=0.79.0` or `FLIXW_FLIX_VERSION=0.80.0` selects a previous pinned compiler. All three downloads are
digest-checked. CI runs the main suite on 0.81.0 and the engine fixtures and plugin checks on both previous versions.
The material run
compares every supported Datalog mutant of If, PSolve, Solve.Simple, Solve.Project and Stratification (lattice facts are
listed and left out): the outcome of the selected run equals that of the full run, and the tests selected for a mutant
are the tests whose solves the hook changes (each test alone under the mutant) for a rule or body atom, and at least those
for a fact (a fact whose literals the solver prints differently from the source, such as `1i8`, `'a'`, `()` or `Some(a)`,
is matched by its predicate name: more tests run and the mutant reads `not covered`). Sabotage runs replace the coverage by one
with no hits and by one that reaches every test; the comparison must report a deviation in both. It prints per mutant the
tests selected, the tests executed and both outcomes (including `not covered`), and one `SUMMARY` line per file. The sessions
run one after the other (two worker JVMs at once were killed on an 8 GB machine); `FLIXW_DL_FILES=<names>` limits the
material run to some files. A timeout or any deviation fails the run, except one named open deviation: rules with the same
signature are one mutant at the solver, and when a test makes the changed rule invalid and another test makes it kill, the
outcome is that of the test that runs first, so the order of the selected tests (default: by duration and kill rate) can give
`killed` where a full run in name order gives `invalid` (Stratification, `C<-B,A` without body atom 2; the case with fixed
test orders shows it). The owner's live acceptance remains open until the owner performs and confirms it. Provenance and
lattices remain outside this acceptance. The sources are fetched separately under their original Apache-2.0 license and are
not committed here.

Not built yet: `Some`/`None`, `Ok`/`Err`, swapped match bodies, removed `do Op`, swapped operands, lattice
operators, Datalog negation, guard and head-variable operators (option 6, later stages), PIT-format `mutations.xml`, equivalent-mutant filtering, dependencies from
`flix.toml` packages. The compiler is reached by reflection in `FlixApi`. Engine fixtures have been tested on
Flix 0.79.0, 0.80.0 and 0.81.0; other versions are untested. Flix 0.80.0 makes `val` a keyword, so projects using it as an
identifier must rename it before compiling with that version.

## ABI and safety

Plugins receive their command-line arguments normally and run with the selected project
JVM. Read common context from `FLIXW_*` environment variables; `FLIXW_CONTEXT` names a
fresh UTF-8 JSON file for structured data. Check `FLIXW_ABI_VERSION`, use
`FLIXW_PROJECT_ROOT` for project-relative work, and ignore unknown JSON fields because the
ABI is additive.

The compiler fields are absent when the project has no lock. Do not assume a compiler JAR
is available unless the plugin actually needs one.

A SHA-256 proves that an installed artifact has the expected bytes. It does not make the
plugin safe: plugins are unsandboxed code running as their caller. Publish immutable tag
URLs, ask users to supply `--sha256`, and do not place secrets or whole environment dumps
in output.

See flixw's [plugin contract](https://github.com/wstein/flixw/blob/main/docs/CONTRACT.md#flixw-plugin)
for the complete ABI.

## License

Apache-2.0, see `LICENSE`.
