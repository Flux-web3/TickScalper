# Controlled Exness DEMO runtime smoke test

This is the next project-owner gate.

Use Exness Standard MT5 DEMO, `EXNESS_DEMO`, EURUSD only. Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked.

Required evidence:
- Full Experts log showing initialization, transition to `ARMED`, capture and normal stop.
- 45–60-minute capture.
- Seven original CSVs sharing the same run ID.
- Completed session metadata.
- Terminal and compiler build information.

The smoke test has not yet been reported as passed. Do not begin community pilot distribution until this gate passes review.
