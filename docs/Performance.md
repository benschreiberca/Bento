# Performance

Run `./benchmark.sh` for three read-only passes over installed third-party apps or supply bundle identifiers as arguments. The command prints aggregate sample counts and timings. It does not output app names or paths. Compare the same machine, permissions, app set and release optimization settings. For a meaningful comparison also verify matched paths, protection states and selection defaults with `./test.sh`.

This measures the primary association scan only. It excludes application discovery, last-used metadata, Spotlight’s separate search, background sizing and UI rendering. It is not an end-to-end uninstall benchmark.

The scanner compares names before constructing file URLs. It checks matched paths again before Trash. The launcher reads Spotlight usage metadata off the main thread. Size estimates use two workers, a per-tree time budget, cancellation and batched updates. The icon cache is bounded. An enabled MCP bridge waits on a local socket, with no HTTP listener.

Profile launch, scrolling, switching reviews, idle energy and memory with Instruments before adding resident services. Measure any proposed native library against the same fixture suite. Introduce a second language only when a measured bottleneck justifies the build and interoperability costs.

## Suite regression checks

Run `bash ci/footprint.sh` on macOS. The synthetic board creates 200 unique 65 KB text clips in a temporary database. Background growth must stay under 16 MiB, the decoded page must stay empty and opening history must return all 200 entries. This is a regression budget for the isolated fixture, separate from total suite memory.

The suite also checks 4,000 socket calls across 20 restarts and an unrelated call behind an idle client. Each private listener accepts at most 16 concurrent workers. Stdio and socket inputs have a 4 MiB frame limit. A bad line must leave subsequent pings usable. The installer checks all six app and bridge versions against the same catalog, including BentoPower.

For a real-machine comparison, measure physical footprint separately from RSS. Record open windows, time since launch, helper count, active sessions and whether a chart was recently opened. Compare the same workload before and after. Do not use short-lived test processes as an estimate of the long-running desktop footprint.
