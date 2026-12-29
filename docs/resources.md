# Mac resources

Open **Macs → Resources** under a Mac. Temperatures remain visible when collapsed. Expand to see up to 20 recent samples of CPU, GPU and memory use, then choose CPU, GPU or Memory under **Top apps**. Scroll for uptime and the next Mac. Offline peers lose their live readings after 16 seconds.

<img src="resources.png" alt="Expanded Resources showing temperatures, CPU and GPU history, memory breakdown and top CPU users" width="390">

## Reading the numbers

- Temperatures average available Apple silicon CPU and GPU sensors in Celsius. A dash means a reading is unavailable. Read-only AppleSMC keys vary by chip and OS. The [Stats sensor definitions](https://github.com/exelban/stats/blob/master/Modules/Sensors/values.swift) informed the key selection.
- Used memory estimates wired, compressed and non-purgeable internal pages. Cached files include file-backed and purgeable pages. Swap is disk space. These categories overlap, so avoid adding them together. Memory pressure reflects how well the system is handling demand.
- The five highest readings in each category group processes by enclosing app or process name. CPU is a share of total capacity across all cores. GPU time can overlap and covers only clients exposing counters. Memory is summed physical footprint. CPU and GPU bars show percentages. Memory bars show each app’s share of physical RAM. Missing counters and short-lived processes can leave gaps.

## Sharing top apps

Install v0.7.0 on both Macs and [pair them over Tailscale](fleet.md). To share these rankings, enable **Settings → Sharing → Share top app names and resource usage** on each sending Mac. This is off by default. All configured peers receive names and measurements when enabled. Resource samples exclude command lines, paths and document titles. Names may reveal what you are working on. A disconnected peer can retain its last cached snapshot.

<img src="sharing.png" alt="Sharing preferences for paired Macs" width="680">

Screenshots use demonstration readings.

## Local diagnostics

For local diagnostics, run `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --resources`. It prints JSON including local app names even if peer sharing is off. Memory values are MiB and app CPU and GPU values are tenths of a percent.
