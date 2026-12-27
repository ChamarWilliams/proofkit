# Changelog

## 0.6.0

- The seeded random numbers, `test.random`'s values and the fake network were rewritten. Seeds printed by older versions no longer replay the same values.
- The four network profiles have new numbers.

- Documentation page in `docs/`, with its examples run by the tests.
- Fixed: `expect` hung on a table with a `__call` metamethod, such as `source.anything`.

## 0.5.0

- Fixed from review: isolated runs survive text that is not valid UTF-8, `--new` refuses a trailing slash, `t.cleanup` refuses a non-function.
- Named Proofkit (it was luautest) and released under the MIT license.
- A general suite for any project: `--new <name>` creates a test file, a shop example, a plainer starter test. The fake network is its own module, `@proofkit/network`, used as `network.new(t, players)`; nothing else loads it. It was `t.network` in 0.4.0. Examples are now `plain`, `shop` and `network`.
- This came as a commit after 0.5.0 rather than inside the milestones.
- `install --github`, GitHub error annotations, a Wally manifest (not published) and checks on Linux and Windows.

Difference from the plan: the workflow downloads Rokit's own release instead of using a third-party action.

## 0.4.0

- `t.network`, `test.random` and `--seed`.
- `Clock:schedule(time, callback)`. The fake clock keeps its queue sorted.

## 0.3.0

- Fixtures (`test.fixture`, `tests/shared.luau`, built-in `t.clock`) and `test.each`.

Difference from the plan: a fixture can't yield, because Luau can't yield while looking up `t.name`.

## 0.2.0

- Each test gets `t`, with `t.skip` and `t.cleanup`. Old `function(skip)` tests still work.
- `test.before`, `test.after`, per-test `timeout`, `--timeout` and `--isolate`.
- New checks `toError`, `toBeNil`, `toBeAtLeast`, and `never`. Failures show file and line, and `toEqual` lists what differs.
- `Signal` calls listeners in connection order.

Differences from before and from the plan:

- Tests run after their file has loaded, not as each is declared, so `test.before` can come anywhere.
- A listener disconnected while a signal is firing is no longer called by that fire.
- A test that never yields but finishes after its limit fails too.

## 0.1.0

- First standalone version, taken from the Atonement test suite.
