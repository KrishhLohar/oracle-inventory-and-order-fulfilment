# Oracle runtime

The database was tested in an isolated ARM64 container from Oracle Container Registry running Oracle AI Database 26ai Free, version 23.26.4.0.0, on macOS with Colima. The container used the native ARM64 manifest digest `sha256:838cdeec3210b40ac71016faf4012e1a31fb1aa990bc9cf9958a6c48f94148c3`.

The lifecycle procedure ran through SQL*Plus against FREEPDB1. It covered partial reservation and shipping, replenishment with FIFO allocation, replay conflicts, cancellation, and reconciliation of movement sums to inventory. The race harness used two Oracle sessions against the same balance and observed a valid Oracle blocking session before releasing the first transaction. The verification logs contain the final outcomes.
