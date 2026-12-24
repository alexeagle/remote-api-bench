# Benchmarking Remote Execution API backends: prior art

Research notes for `remote-api-bench`: a standalone benchmark suite that runs one REAPI client and workload against any remote execution backend.

Compiled 2026-12-22. GitHub links are pinned to the commits that were read. Numbers come from the linked sources, which were read directly unless marked *unverified*.

## Summary

1. **Nobody has published a like-for-like comparison of backends.** No published run compares Buildbarn, BuildBuddy, EngFlow, NativeLink, Buildfarm or BuildGrid with the same client, workload and worker hardware. The only backend-vs-backend data found is Gerrit's two-month run on GCP RBE and BuildBuddy, and that mostly measures network latency.
2. **Most published numbers are "RBE vs local" on one vendor.** They mainly measure the size of the worker fleet. Reid Kleckner says so about his own NativeLink result.
3. **bazel-bench already has most of the driver.** It runs repeated, interleaved trials, reruns outliers, applies a per-run cache-busting patch, and since Oct 2026 collects remote cache hits and runner counts from BEP. Nobody in its tracker has discussed using it to compare backends.
4. **Buildbarn's only full-stack test is a smoke test, not a benchmark.** bb-deployments runs `@abseil-hello//:hello_test` (~30 actions) against three deployment styles and checks counts in Bazel's log, not timings.
5. **The best per-phase method so far is DataDog's Buildbarn macOS PR.** It reports p50/p95 for setup and fetch, exec, and output upload, checks that outputs are identical, and compares worker modes on real targets. It's the closest template for what a cross-backend suite should report.

## 1. How Buildbarn CI works today

Source: the `buildbarn` GitHub org, read 2026-12-21 and 2026-12-22.

1. **One generated workflow per repo.** The Go repos (bb-storage, bb-remote-execution, bb-browser, bb-clientd, bb-remote-asset, bb-autoscaler, bonanza, bb-action-router) generate their GitHub Actions YAML from a shared jsonnet template: [`bb-storage/tools/github_workflows/workflows_template.libsonnet`](https://github.com/buildbarn/bb-storage/blob/429795059de7d3a2c27e0495c0f69a0a5ecd968b/tools/github_workflows/workflows_template.libsonnet).
   - PRs run `bazel test //...` on `ubuntu-latest` and `windows-latest`, cross-build for 9 platforms, and run reformat plus golint.
   - A push to `main` also pushes the `ghcr.io` images and creates a `<timestamp>-<sha>` GitHub release.
   - No workflow runs on a schedule, and none is triggered by another repo.
   - bb-portal has its own backend and frontend workflows.
2. **Only bb-deployments tests the whole stack** (section 2).
   - It only runs on bb-deployments' own PRs and pushes. Component PRs never run it.
   - The component versions it pins are bumped by hand. At [`bb-deployments@8a81733`](https://github.com/buildbarn/bb-deployments/blob/8a81733e6fb3aaafcf2c14f2ef08dc2b141d9f70/MODULE.bazel#L45-L79) they are Nov 2 2026 commits, while bb-storage, bb-remote-execution and bb-portal `main` were at Dec 15–22 commits. Breakage between repos only shows up when someone bumps.
3. **Each component pins its own bb-storage commit** with `git_override`, so only bb-storage itself builds against bb-storage `main`.
4. **Other integration tests:**
   - [`bb-storage/pkg/blobstore/grpcservers/integration`](https://github.com/buildbarn/bb-storage/tree/429795059de7d3a2c27e0495c0f69a0a5ecd968b/pkg/blobstore/grpcservers/integration) starts a real `bb_storage` from runfiles with an in-memory config and exercises the CAS, ByteStream and `bb_copy` APIs. It runs in CI as part of `//...`.
   - bb-remote-execution runs a WinFSP file-system integration test on Windows.
   - [bb-action-router has a KinD e2e suite](https://github.com/buildbarn/bb-action-router/tree/main/e2e), but it is run by hand from a README, not in CI.
   - bonanza has no e2e test.
5. **Go `Benchmark*` functions exist but never run.** Examples are bb-storage's `rendezvous_shard_selector_test.go`, `digest/generator_test.go` and `zstd/bounded_pool_test.go`, plus a few in bonanza and bb-portal. `bazel test` doesn't pass `-test.bench`, so CI never runs them. [ADR 0011](https://github.com/buildbarn/bb-adrs/blob/main/0011-rendezvous-hashing.md) quotes hand-run `FindMissingBlobs` sharding benchmarks.

## 2. Anatomy of the bb-deployments `@abseil-hello` harness

All links are at [`bb-deployments@8a81733`](https://github.com/buildbarn/bb-deployments/tree/8a81733e6fb3aaafcf2c14f2ef08dc2b141d9f70).

1. **Workload:** an `http_archive(name = "abseil-hello")` in [`MODULE.bazel` L34–43](https://github.com/buildbarn/bb-deployments/blob/8a81733e6fb3aaafcf2c14f2ef08dc2b141d9f70/MODULE.bazel#L34-L43). It's abseil's `bazel-hello` directory plus a patch that adds Bazel 9 `load()` statements.
2. **RBE configuration:**
   - The `remote-exec` and `remote-ubuntu-22-04` configs are in [`.bazelrc` L20–41](https://github.com/buildbarn/bb-deployments/blob/8a81733e6fb3aaafcf2c14f2ef08dc2b141d9f70/.bazelrc#L20-L41): `--remote_executor=grpc://localhost:8980`, `--remote_instance_name=fuse`, `--jobs=64`, `--remote_download_toplevel`, and `--dynamic_mode=off`.
   - The exec platform in [`tools/platforms/BUILD.bazel`](https://github.com/buildbarn/bb-deployments/blob/8a81733e6fb3aaafcf2c14f2ef08dc2b141d9f70/tools/platforms/BUILD.bazel) sets `container-image` (`ghcr.io/catthehacker/ubuntu:act-22.04@sha256:…`) and `OSFamily`.
3. **Test scripts:**
   - [`tools/test-deployment-docker-compose.sh` L35–77](https://github.com/buildbarn/bb-deployments/blob/8a81733e6fb3aaafcf2c14f2ef08dc2b141d9f70/tools/test-deployment-docker-compose.sh#L35-L77)
   - [`tools/test-deployment-bare.sh` L61–91](https://github.com/buildbarn/bb-deployments/blob/8a81733e6fb3aaafcf2c14f2ef08dc2b141d9f70/tools/test-deployment-bare.sh#L61-L91), which runs on Linux and Windows
   - [`tools/test-deployment-kubernetes` L49–66](https://github.com/buildbarn/bb-deployments/blob/8a81733e6fb3aaafcf2c14f2ef08dc2b141d9f70/tools/test-deployment-kubernetes#L49-L66), which uses k3d

   Each phase runs `bazel clean`, then `bazel test --disk_cache= @abseil-hello//:hello_test`, then greps `command.log` for `INFO: N processes: … N remote` (cold) or `N remote cache hit` (warm). docker-compose and k8s also send BEP to bb-portal and repeat the run with `--remote_instance_name=hardlinking`.

### What ties it to Buildbarn

1. **Warm-cache check:** it restarts the server to prove that storage persists. You can't do that to a hosted backend.
2. **Exec properties and instance names:** `container-image` and `OSFamily`, and the `fuse` and `hardlinking` instance names, are Buildbarn deployment details.
3. **Workload size:** ~30 actions is a latency probe, not a throughput test.
4. **Measurement:** it checks counts by grepping `command.log`, not timings.

### Porting notes

1. **Cold runs without a server restart:**
   - `--action_env=BENCH_SALT=<uuid>` changes the action key of every action that inherits the action environment.
   - BuildBuddy's Buck2 review used `--remote_instance_name="$RANDOM"`. Whether a backend accepts arbitrary instance names depends on its routing.
   - bazel-bench's `__RANDOM_TOKEN__` patch invalidates only the actions that depend on the patched file.
   - Input blobs stay deduplicated in the CAS in every case, so "cold" means cold action cache and execution, not cold CAS uploads.
2. **Per-backend config:** exec properties, instance name, auth headers, and the toolchain container image.
3. **Measurement:** read BEP `BuildMetrics` (`actionSummary.runnerCount`, action cache statistics) and the execution log (`--execution_log_compact_file`) instead of `command.log`.

## 3. bazel-bench as the driver

Repo: [`bazelbuild/bazel-bench@e10f39e`](https://github.com/bazelbuild/bazel-bench/tree/e10f39e874a8d9a81a12339653a62aee163e8332). I searched all 36 issues and ~166 PRs, plus GitHub-wide mentions of bazel-bench. None of them discusses benchmarking remote-API backends.

### Features that already fit

1. **Config-file units** ([README](https://github.com/bazelbuild/bazel-bench/blob/e10f39e874a8d9a81a12339653a62aee163e8332/README.md#config-file-interface)): units can differ only in `command`, so `--remote_executor=A` vs `B` already works as two units.
2. **Run control:** `runs`, `warmup_runs`, `interleave` (round-robin across units), `max_outlier_reruns` (Modified Z-score/MAD), and `clean`/`shutdown` toggles. See [`utils/benchmark_config.py`](https://github.com/bazelbuild/bazel-bench/blob/e10f39e874a8d9a81a12339653a62aee163e8332/utils/benchmark_config.py#L60-L80).
3. **`--collect_bep`**, added in [#199 "Modernize"](https://github.com/bazelbuild/bazel-bench/pull/199) in Oct 2026, parses `--build_event_json_file`. See [`utils/bep.py`](https://github.com/bazelbuild/bazel-bench/blob/e10f39e874a8d9a81a12339653a62aee163e8332/utils/bep.py#L31-L59) for the full field list.
   - Counts: `actionsExecuted`, `actionCacheHits`/`actionCacheMisses`, `remoteCacheHits`, `diskCacheHits`, and `runner-<name>` (for example `runner-remote`).
   - Durations: `analysisPhaseTime`, `executionPhaseTime`.
   - Heap metrics.
4. **`--patch_file`** replaces `__RANDOM_TOKEN__` with a fresh 32-hex token before each run and reverts it after. That makes it a built-in cache-buster.
5. **Output:** CSV, text, Markdown and JSON reports, with mean, stddev and significance against the first unit.

### Related issues

1. [#94](https://github.com/bazelbuild/bazel-bench/issues/94) (2020, open) asks to split JSON-profile timings into executed locally, executed remotely, cached locally and cached remotely, for CI reports. The maintainer said a flag-guarded PR was welcome. Nobody wrote one.
2. [#152](https://github.com/bazelbuild/bazel-bench/issues/152) (BEP metrics) is still open but was effectively done by #199.
3. [#153](https://github.com/bazelbuild/bazel-bench/issues/153) and [#190](https://github.com/bazelbuild/bazel-bench/pull/190) (open PR) cover incremental builds. Its comments link to hyperfine-based cache busting as a workaround.
4. [#46](https://github.com/bazelbuild/bazel-bench/issues/46) asks for per-task shell commands and build flags.

### What's missing for backend benchmarking

1. **Backend metrics:** queue time, input fetch, exec, output upload, and scheduler and worker utilisation.
2. **Treating the backend as the thing under test.** That needs a backend matrix, credentials and exec properties per backend, and records of worker hardware and fleet size.
3. **More workload shapes** (section 5).

## 4. Published benchmarks and harnesses

### Backend vs backend

1. **Gerrit: GCP RBE vs BuildBuddy on-prem** ([GerritForge blog, 2024-06-26](https://gitenterprise.me/2024/06/26/gerrit-code-review-rbe-moving-to-buildbuddy-on-prem/)).
   - Setup: every Gerrit change ran on both backends in parallel through Jenkins, from Dec 2023 to Feb 2024.
   - Phase 1 (master only): successful builds averaged 18.69 min on GCP and 10.2 min on BuildBuddy. 376 of 390 builds were faster on BuildBuddy.
   - Phase 2 (master and stable branches): 13.91 vs 8.45 min, with 147 of 162 faster.
   - The data-collection script is published (`GerritForge/rbe-data-analytics` on GerritHub).
   - The executors were on one 128-core host in the same data centre as Jenkins. The authors put the win down mostly to latency and predictability.

### Benchmark suites and harnesses

1. **remote-apis-testing** ([GitLab](https://gitlab.com/remote-apis-testing/remote-apis-testing)) is an "acid test" for REAPI clients and servers. It ran Bazel builds of Abseil against Buildbarn, Buildfarm and BuildGrid on Kubernetes to produce a compatibility matrix. It checks compatibility, not performance, and is the nearest precedent for running one workload against many backends.
2. **NativeLink per-commit benchmarks.** NativeLink posted [bounty #1700](https://github.com/TraceMachina/nativelink/issues/1700), modelled on Lucene's nightly benchmarks, for "remote cache only" vs "remote cache + execution". It is now closed and its requirements were cut back to a link to independent benchmarks. Two submissions are still open PRs:
   - [#1864](https://github.com/TraceMachina/nativelink/pull/1864) builds the LLVM `llvm` target with Bazel on GitHub Actions and detects change points with Apache Otava, using a custom worker image. A cold build takes about 4 hours. Repo: [ayewo/nativelink-rbe-benchmarks](https://github.com/ayewo/nativelink-rbe-benchmarks).
   - [#1744](https://github.com/TraceMachina/nativelink/pull/1744) is the dashboard and data pipeline only. A maintainer suggested pinning TensorFlow with its `devel` image as the workload.
3. **[sluongng/buck2-rbe-bench](https://github.com/sluongng/buck2-rbe-bench)** is a synthetic 2,002-target, 4-stage genrule graph with random 0–4 s sleeps, from BuildBuddy's [Buck2 Unboxing](https://www.buildbuddy.io/blog/buck2-review/) post. It is a client comparison (Bazel vs Buck2) against one backend, measured with hyperfine. Methodology notes:
   - Cold runs use `--remote_instance_name="$RANDOM"`.
   - Uploading BEP to BuildBuddy made the warm remote run 1.66x slower (10.3 s vs 6.2 s), so turn BES off for timed runs or measure it separately.
   - Bazel's `tools` vs `srcs` attribute doubled the configured actions. Workload definition matters as much as the backend.
4. **DataDog: Buildbarn macOS NFSv4 vs native worker modes** ([datadog-agent#62719](https://github.com/DataDog/datadog-agent/pull/62719), open, 2026-12-11).
   - Setup: a local 4-runner Buildbarn harness comparing `nfsv4.0-4dir`, `nfsv4.1-4dir`, `native-1dir` and `native-4dir` on real `datadog-agent` targets. It covers a 14-spawn compile, a warm rerun, and a 3-spawn light test.
   - It reports wall time against a baseline, p50/p95 for setup and fetch, exec, and output upload, and `bb_worker` RSS. It also checks that output digests match across modes.
   - Result: NFSv4 cuts setup and upload by ~98–400x but makes compile and link exec ~7x slower at p50.

### Single-backend scaling and "RBE vs local"

1. **Bitrise** ([blog, 2025-08](https://bitrise.io/blog/post/build-faster-with-bazel-on-bitrise-remote-build-execution-beta-now-available)) built Envoy from a cold cache on Linux and macOS, from local up to 20 workers, on identical machine types. At 20 workers on Linux it took 260 s, 13x faster than the baseline. Their RBE uses **Buildbarn** for scheduling and workers, with their own cache.
2. **BuildBuddy v2** ([blog, 2021-05](https://www.buildbuddy.io/blog/introducing-buildbuddy-v2/)): a clean, uncached TensorFlow build (7,000+ actions) dropped from 28 min to 3.47 min between versions of their own service. The same build takes 250 min on a 3.3 GHz i7 MacBook Pro.
3. **Reid Kleckner: LLVM with CMake + recc on NativeLink** ([blog, 2026-03](https://reidkleckner.dev/posts/llvm-recc-nativelink/)).
   - All of LLVM + Clang built in 1026 s locally and 258 s remotely, about 4x. With PCH enabled locally the gap is 2.65x, because recc can't handle PCH. A rebuild with every action cached took 93 s.
   - He also confirmed the cluster with Bazel. He notes the result is mostly about his own (modest, mixed) hardware.
4. **Aspect + EngFlow, TypeScript** (*unverified*: the page wouldn't load; figures from search results, `blog.aspect.build/typescript-with-rbe`): a synthetic 10M-line TypeScript codebase on 100 EngFlow executors took 2m13s, vs 18m53s on a 16-core MBP (8.4x). swc transpilation was reportedly faster locally because of upload and download overhead.
5. **Vendor case studies** (EngFlow, NativeLink, BuildBuddy, Hermetiq) report 5–24x speedups on Chromium and similar builds. None controls for hardware, so they aren't useful as benchmarks.

### Client and backend compatibility issues that skew results

1. **siso on Buildbarn** ([sandbox-technologies/build-tools#4](https://github.com/sandbox-technologies/build-tools/pull/4), 2026-09). Buildbarn doesn't implement `google.longrunning.Operations`. siso v1.5.25 closes the Execute stream and polls `GetOperation`, gets `Unimplemented`, and falls back to compiling locally once Chromium's 2-minute compile deadline passes. 74% and then 23% of remote compiles fell back this way.

   A benchmark that only times the build would score this as "Buildbarn is slow". The suite has to report local fallbacks and remote execution counts per run.

## 5. Methodology lessons

1. **Report time per phase, not just wall time.**
   - REAPI's `ExecutedActionMetadata` carries server-side timestamps for every action: queued, worker start and completed, input fetch start and completed, execution start and completed, and output upload start and completed. Any compliant backend can report them, so they are the portable source.
   - Bazel exposes part of this through spawn metrics in the JSON profile and the execution log. Check what each client actually surfaces.
2. **Separate fleet size from software.**
   - Pin worker count, machine type and region for each backend, and publish them with the results.
   - A reasonable framing is to compare backends at equal worker capacity, then report the scaling curve separately, as Bitrise did.
3. **Use more than one workload shape.**
   - Small actions with wide fan-out (C++ compile; the synthetic genrule graph).
   - Large outputs, which stress CAS throughput.
   - Deep input trees, which stress input materialisation: FUSE/NFS vs hardlinking matters here.
   - Tests that use persistent workers.
   - A latency probe: abseil-hello, or a single action.
4. **Distinguish cold and warm runs** (see the porting notes in section 2). "Cold" should mean cold action cache, with CAS dedup of inputs called out.
5. **Control for noise.** GitHub-hosted runners are noisy. Use dedicated or self-hosted runners, interleave units (bazel-bench `interleave`), run baseline and candidate in the same job, and use change-point detection rather than fixed thresholds over time (Otava in the NativeLink attempt).
6. **Keep client overheads out of the comparison.** Turn BES off or measure it separately, and fix `--jobs`, `--remote_download_*` and the Bazel version across backends.
7. **Check correctness:** compare output digests across backends (DataDog did) and count fallbacks and retries.

## 6. Gaps `remote-api-bench` could fill

1. A **backend matrix**: one workload set run against Buildbarn, BuildBuddy, EngFlow, NativeLink, Buildfarm and BuildGrid at equal worker capacity. This doesn't exist publicly.
2. **Per-phase server timings** from `ExecutedActionMetadata` alongside client wall time, so results separate queue, fetch, exec and upload.
3. **Per-commit or nightly regression tracking for one backend**: what NativeLink's bounty asked for. For Buildbarn it could run from bb-deployments, which already starts the stack three ways.
4. **Upstream contributions to bazel-bench:** a backend-metrics collector (closes #94 for remote) and the backend-as-variable config shape.

## Sources

- Buildbarn: [bb-storage](https://github.com/buildbarn/bb-storage/tree/429795059de7d3a2c27e0495c0f69a0a5ecd968b), [bb-deployments](https://github.com/buildbarn/bb-deployments/tree/8a81733e6fb3aaafcf2c14f2ef08dc2b141d9f70), [bb-action-router e2e](https://github.com/buildbarn/bb-action-router/tree/main/e2e), [bb-adrs 0011](https://github.com/buildbarn/bb-adrs/blob/main/0011-rendezvous-hashing.md)
- bazel-bench: [repo](https://github.com/bazelbuild/bazel-bench/tree/e10f39e874a8d9a81a12339653a62aee163e8332), [#94](https://github.com/bazelbuild/bazel-bench/issues/94), [#152](https://github.com/bazelbuild/bazel-bench/issues/152), [#153](https://github.com/bazelbuild/bazel-bench/issues/153), [#199](https://github.com/bazelbuild/bazel-bench/pull/199)
- [Gerrit: moving to BuildBuddy on-prem](https://gitenterprise.me/2024/06/26/gerrit-code-review-rbe-moving-to-buildbuddy-on-prem/)
- [remote-apis-testing](https://gitlab.com/remote-apis-testing/remote-apis-testing)
- NativeLink: [#1700](https://github.com/TraceMachina/nativelink/issues/1700), [#1744](https://github.com/TraceMachina/nativelink/pull/1744), [#1864](https://github.com/TraceMachina/nativelink/pull/1864), [ayewo/nativelink-rbe-benchmarks](https://github.com/ayewo/nativelink-rbe-benchmarks)
- BuildBuddy: [Buck2 Unboxing](https://www.buildbuddy.io/blog/buck2-review/), [sluongng/buck2-rbe-bench](https://github.com/sluongng/buck2-rbe-bench), [BuildBuddy v2](https://www.buildbuddy.io/blog/introducing-buildbuddy-v2/)
- [DataDog/datadog-agent#62719](https://github.com/DataDog/datadog-agent/pull/62719)
- [Bitrise RBE beta (Envoy benchmark)](https://bitrise.io/blog/post/build-faster-with-bazel-on-bitrise-remote-build-execution-beta-now-available)
- [Reid Kleckner: LLVM with recc and NativeLink](https://reidkleckner.dev/posts/llvm-recc-nativelink/)
- [sandbox-technologies/build-tools#4 (siso on Buildbarn)](https://github.com/sandbox-technologies/build-tools/pull/4)
- *Unverified:* Aspect, "TypeScript Builds 8.4x Faster with Bazel Remote Execution" (`blog.aspect.build/typescript-with-rbe`)
