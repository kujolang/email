# One-click unsubscribe media type

The unsubscribe request validator compares the media type before the first semicolon with `application/x-www-form-urlencoded`. Matching is case-insensitive and permits media type parameters. Invalid types return the existing content type error. Token and body validation retain their existing behavior.

On Kujo 1.10.0 the targeted unit suite and all 40 managed unsubscribe signing-key checks passed before and after. The patched tree passed `make check`. Verification used local fixtures with no outbound delivery. The full Email integration matrix and live verification were outside this pass.
