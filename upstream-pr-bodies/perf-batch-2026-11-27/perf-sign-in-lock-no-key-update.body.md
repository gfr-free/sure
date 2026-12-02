Closes #5170

### Problem

`User#with_active_lock!` runs on every sign-in path (web login, API login, OAuth/token issuance). It took `FOR UPDATE` on the user row. Postgres takes a `FOR KEY SHARE` lock on a referenced row for every insert that points at it by foreign key, and `FOR UPDATE` waits for that lock. So while another transaction was inserting rows that reference the user, every sign-in of that user blocked, together with its Puma thread, until that transaction committed. Examples are an import that creates accounts owned by the user in one long transaction, or a chat being written. This is the contention described in #5170.

### Change

`with_lock("FOR NO KEY UPDATE")` instead of `with_lock`. `FOR NO KEY UPDATE` still conflicts with every `UPDATE` and `DELETE` of the user row, and with another `FOR UPDATE` / `FOR NO KEY UPDATE`. That covers deactivation, password change, purge and two concurrent sign-ins, so session issuance stays serialized against all of them. It no longer conflicts with the `FOR KEY SHARE` lock that a foreign-key insert takes.

### Tests

New `test/models/user_active_lock_test.rb` holds the lock in a second real Postgres session:
- an open transaction that inserted a row referencing the user does not block session issuance (fails with `LockWaitTimeout` before this change)
- a concurrent `UPDATE` of the user row still blocks it
- a `FOR UPDATE` lock, as a delete takes it, still blocks it

### Measured

Production mode, demo data. A sign-in while another transaction keeps a row referencing the user open for 2 s took 2,035 ms before and 301 ms after this change. A sign-in with no concurrent writer is unchanged (~270 ms).

### Manual test

Tested by hand on a self-hosted instance with real data, where this change has been running daily since 25 Nov 2026. No regressions observed.
