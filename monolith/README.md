# monolith

Placeholder for the single-node Prometheus monolith binary and monolith-specific composition.

Per [PROM-116](https://github.com/prometheus/proposals/blob/main/proposals/0116-horizontally-scalable-prometheus.md), single-node Prometheus is the default UX and ships as its own lean binary with local storage and zero external coordination dependencies. Crates here must never depend on `distributed/`.
