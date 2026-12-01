//! Experimental no-op skeleton for Prometheus TSDB in Rust.
//!
//! This crate is a placeholder established in the initial repository skeleton
//! for [PROM-116](https://github.com/prometheus/proposals/blob/main/proposals/0116-horizontally-scalable-prometheus.md).
//! Real storage, WAL, and block formats will follow SIG design docs.

/// No-op time series database placeholder.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct NoopTsdb;

impl NoopTsdb {
    /// Creates a new no-op TSDB instance.
    #[must_use]
    pub const fn new() -> Self {
        Self
    }

    /// Accepts a single sample and discards it.
    pub fn append(&mut self, _timestamp_ms: i64, _value: f64) {}

    /// Closes the no-op TSDB instance.
    pub fn close(self) {}
}

#[cfg(test)]
mod tests {
    use super::NoopTsdb;

    #[test]
    fn noop_tsdb_append_and_close() {
        let mut db = NoopTsdb::new();
        db.append(1_700_000_000_000, 42.0);
        db.close();
    }
}
