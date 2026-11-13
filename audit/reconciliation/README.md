# CopyTicksRange reconciliation

Store exporter outputs, reconciliation summaries and discrepancy reports here.

Every reconciliation must identify:
- exact broker profile and server;
- exact symbol including suffix;
- tester ID and observer run ID;
- selected time interval and CopyTicks mode;
- exporter build and terminal build;
- all chunk IDs, ranges, counts, flags and errors.

An INCOMPLETE result is not PASS. A PASS only applies to the queried interval and terminal history available during the check; it does not prove a complete independent market feed.
